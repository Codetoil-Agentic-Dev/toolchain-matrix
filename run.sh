#!/usr/bin/env bash
# Test 95dev's toolchain/build-sysroot.sh on every GCC x mingw-w64 pair.
# usage: run.sh [gcc-major...]      (default: every one below; see README.md)
# Run it as your own user; it uses sudo only to set up each pair's mount namespace.
#
# Nothing from the distribution's i686-w64-mingw32 toolchain is used. Each pair gets its own
# binutils + GCC + mingw-w64 headers and CRT built from source, and runs in a private mount
# namespace where that suite sits at /usr/i686-w64-mingw32 and the distribution's is hidden.
set -uo pipefail
SELF=$(realpath "${BASH_SOURCE[0]}")
HERE=$(dirname "$SELF")
MX=${MX:-$HOME/mx}                               # work directory (large, disposable)
REPO95=${REPO95:-$HOME/Win95-Dev/95dev}          # repository under test (its working tree)
# Latest release of every mingw-w64 series; checksums are pinned in mingw-w64.sha256.
MINGW=${MINGW:-"14.0.0 13.0.0 12.0.0 11.0.1 10.0.0 9.0.0 8.0.3 7.0.0 6.0.1"}
MINGW_URL=https://sourceforge.net/projects/mingw-w64/files/mingw-w64/mingw-w64-release
BINUTILS=${BINUTILS:-2.47}
KEEP_SUITES=${KEEP_SUITES:-0}                    # 1 = keep each pair's compiler suite
T=i686-w64-mingw32
declare -A VER=([5]=5.5.0 [6]=6.5.0 [7]=7.5.0 [8]=8.5.0 [9]=9.5.0 [10]=10.5.0
 [11]=11.5.0 [12]=12.5.0 [13]=13.4.0 [14]=14.4.0 [15]=15.3.0 [16]=16.2.0)
ALL_GCC="16 15 14 13 12 11 10 9 8 7 6 5"
say(){ echo "$(date +%T) $*" | tee -a $MX/logs/progress; }

# ---- root, in a new mount namespace: swap the suite in, then drop back to the user ----------
if [ "${1:-}" = --ns ]; then
  suite=$2; shift 2
  mount --bind $suite/target /usr/$T || exit 1
  for d in /usr/lib/gcc/$T /usr/lib/gcc-cross/$T /usr/share/mingw-w64; do
    [ ! -d $d ] || mount -t tmpfs none $d || exit 1
  done
  for f in /usr/bin/$T-*; do [ ! -e "$f" ] || mount --bind /bin/false "$(realpath "$f")" || exit 1; done
  exec setpriv --reuid="$SUDO_UID" --regid="$SUDO_GID" --init-groups "$@"
fi

# ---- user, inside the namespace ------------------------------------------------------------
stage(){ echo "=== stage: $*"; }
build_suite(){ # $1 = suite dir, $2 = GCC source, $3 = mingw-w64 source
  local p=$1/prefix o=$1/obj j=$(nproc) B=$MX/binutils/bin
  mkdir -p $p/bin $o/{headers,gcc,crt} && ln -s /usr/$T $p/$T && ln -s $B/$T-* $p/bin/ || return 1
  export PATH=$p/bin:$PATH
  stage headers; cd $o/headers && $3/mingw-w64-headers/configure --host=$T --prefix=/usr/$T && make install || return 1
  stage gcc; cd $o/gcc && $2/configure --target=$T --prefix=$p --with-headers --enable-languages=c,c++ \
      --enable-threads=win32 --disable-sjlj-exceptions --with-dwarf2 --disable-multilib --enable-shared \
      --enable-version-specific-runtime-libs --disable-bootstrap --disable-nls --disable-libgomp \
      --with-as=$B/$T-as --with-ld=$B/$T-ld &&
    make -j$j all-gcc && make install-gcc || return 1
  stage crt; cd $o/crt && $3/mingw-w64-crt/configure --host=$T --prefix=/usr/$T --enable-lib32 --disable-lib64 &&
    make -j$j && make install || return 1
  stage libgcc; cd $o/gcc && make -j$j all-target-libgcc && make install-target-libgcc || return 1
}

# GCC releases older than the native compiler need an older language standard to compile. Put
# gcc/g++ wrappers in PATH; they affect only native (build-machine) compilation.
native_compat(){ # $1 = gcc major, $2 = directory for the wrappers
  local cxx= c=
  case $1 in
    4.*)     cxx="-std=gnu++98 -fpermissive" c="-std=gnu99 -fgnu89-inline -fcommon" ;;
    [5-9])   cxx="-std=gnu++11 -fpermissive" c="-std=gnu11 -fcommon" ;;
    10|11|12|13) cxx="-std=gnu++14" c="-std=gnu17" ;;
    *) return 0 ;;
  esac
  mkdir -p $2
  printf '#!/bin/sh\nexec %s %s "$@"\n' "$(command -v g++)" "$cxx" > $2/g++
  printf '#!/bin/sh\nexec %s %s "$@"\n' "$(command -v gcc)" "$c"   > $2/gcc
  chmod +x $2/g++ $2/gcc; export PATH=$2:$PATH
}

if [ "${1:-}" = --pair ]; then   # $2 = gcc major, $3 = mingw-w64 ref
  m=$2 r=$3 v=${VER[$2]} id=gcc$2-$3 t0=$SECONDS res=ok compat=yes
  L=$MX/logs/$id W=$MX/pairs/$id S=$MX/src/mingw-w64-v$r suite=$MX/suite/$id
  export MAKEINFO=true
  native_compat $m $suite/native
  if ! (build_suite $suite $MX/src/gcc-$v $S) > $L/suite.log 2>&1; then
    compat="no ($(grep '^=== stage:' $L/suite.log | tail -1 | cut -d' ' -f3))" res="not tested"
  else
    export PATH=$suite/prefix/bin:$PATH
    { command -v $T-gcc; $T-gcc --version | head -1; $T-as --version | head -1
      echo | $T-gcc -x c -E -v - 2>&1 | sed -n '/search starts/,/End of/p'; } > $L/suite-used.txt
    mkdir $W/95dev && tar -C $REPO95 --exclude=./.git --exclude=./toolchain/sysroot --exclude='cmake-build-*' -cf - . \
      | tar -C $W/95dev -xf - || { say "$id: copy of $REPO95 failed"; exit 1; }
    if ! $W/95dev/toolchain/build-sysroot.sh $S $MX/src/gcc-$v > $L/sysroot.log 2>&1; then
      find $S/build-$(hostname) -name '*.log' -size +0 -exec sh -c 'tail -n 60 "$1" > "$2/$(basename $(dirname "$1"))-$(basename "$1")"' _ {} $L \;
      if grep -q '== 3/3 verify' $L/sysroot.log; then   # the check ran: name what it flagged
        why=$(sed -n '/^== 3\/3 verify/,$p' $L/sysroot.log | awk '
          /^   [^ ]/ {lib=$1; if ($0 ~ /NO CODE|NOT crtdll/) printf "%s ", $0; next}
          /^      [^ ]/ {printf "%s:%s ", lib, $1}' | cut -c1-400)
        # Keep the flagged members and their offending instructions, by function: the sysroot
        # is deleted with the pair. Members go to $L/flagged/ (small).
        lib=$W/95dev/toolchain/sysroot/$(hostname)/lib
        mkdir -p $L/flagged
        for x in $why; do
          case $x in *.a:*.o) ;; *) continue ;; esac
          echo "== $x"
          ( cd $L/flagged && $T-ar x $lib/${x%%:*} ${x#*:} && $T-objdump -d --no-show-raw-insn ${x#*:} ) 2>&1 | awk '
            /^[0-9a-f]+ <.*>:$/ {fn=$2; next}
            /[ \t](cmov|fcmov|fcomi|fucomi|sysenter|rdpmc|nopw|nopl|emms|ldmxcsr|stmxcsr|fxsave|fxrstor)|%[xy]?mm[0-9]/ {print "  " fn " " $0}' | head -40
        done > $L/flagged.txt
      else                                              # it stopped earlier: last step and first error
        # The first error in the failed step's own logs. Not config.log: configure's feature tests
        # fail on purpose (e.g. "unrecognized command-line option '-Wpragma-pack'").
        step=$(grep -E '^build-sysroot:|^== ' $L/sysroot.log | tail -1)
        case $step in
          *headers*)     logs="headers-configure.log headers-make.log" ;;
          *crt*)         logs="crt-configure.log crt-make.log crt-install.log" ;;
          *GCC*)         logs="gcc-configure.log gcc-make-gcc.log gcc-make-libs.log" ;;
          *winpthreads*) logs="winpthreads-configure.log winpthreads-make.log winpthreads-install.log" ;;
          *)             logs= ;;                   # steps that compile directly log to sysroot.log
        esac
        err=$(cd $L && grep -hm1 -E ' error:|undefined reference|\*\*\* ' $logs sysroot.log 2>/dev/null | head -1 | cut -c1-200)
        why="$step $err"
      fi
      res="sysroot FAIL: $(tr -s ' \t\n' ' ' <<<"$why")"
    fi
    if grep -q '== 3/3 verify' $L/sysroot.log; then   # verify ran: build the projects even if it complained
      for proj in test template directx-test; do
        ( cd $W/95dev/$proj && cmake --preset win95-release --fresh && cmake --build --preset win95-release ) > $L/$proj.log 2>&1 \
          && cp $W/95dev/$proj/cmake-build-win95-release/*.exe $MX/exe/$id/ || res="$res; $proj FAIL"
      done
    fi
  fi
  printf '%s\t%s\t%ss\t%s\t%s\n' $m $r $((SECONDS-t0)) "$compat" "$res" | tee -a $MX/logs/results.tsv
  exit 0
fi

# ---- user, outside: sources, binutils, then one namespace per pair --------------------------
[ $# -gt 0 ] || set -- $ALL_GCC
for m in "$@"; do [ -n "${VER[$m]:-}" ] || { echo "unknown GCC release: $m (have: $ALL_GCC)" >&2; exit 2; }; done
[ $EUID != 0 ] || { echo "run as your own user, not with sudo" >&2; exit 1; }
for c in gpg curl tar gzip bzip2 xz sha256sum cmake ninja make gcc g++ m4 flex bison sudo unshare setpriv; do
  command -v $c >/dev/null || { echo "missing: $c" >&2; exit 1; }
done
for h in gmp.h mpfr.h mpc.h; do
  echo "#include <$h>" | gcc -include stdio.h -E -x c - >/dev/null 2>&1 || { echo "missing header $h (libgmp-dev libmpfr-dev libmpc-dev)" >&2; exit 1; }
done
[ -f $REPO95/toolchain/build-sysroot.sh ] || { echo "no 95dev checkout at $REPO95 (set REPO95)" >&2; exit 1; }
sudo -v || { echo "needs sudo (mount namespace)" >&2; exit 1; }
# Keep the sudo timestamp fresh; the run takes far longer than it lasts.
( while sleep 50; do sudo -n -v 2>/dev/null || exit; done ) & KEEPALIVE=$!
trap 'kill $KEEPALIVE 2>/dev/null' EXIT
mkdir -p $MX/{dl,src,logs,exe,pairs,suite}
# Mount points; only created on a host that has no distribution mingw-w64.
[ -d /usr/$T ] || sudo mkdir /usr/$T

fetch(){ # $1 = name-version, $2 = directory below ftp.gnu.org/gnu
  local n=$1 url=https://ftp.gnu.org/gnu x a=
  [ -f $MX/src/$n/.ok ] && return 0
  ( cd $MX/dl || exit 1
    for x in tar.xz tar.bz2; do                      # GCC 4.x has no .tar.xz
      [ -f $n.$x ] || { curl -sSfL -o $n.$x.part $url/$2/$n.$x && mv $n.$x.part $n.$x; } || continue
      a=$n.$x; break
    done
    [ -n "$a" ] || exit 1
    [ -f $a.sig ] || curl -sSfL -o $a.sig $url/$2/$a.sig || exit 1
    [ -f gnu-keyring.gpg ] || curl -sSfL -o gnu-keyring.gpg $url/gnu-keyring.gpg || exit 1
    gpg --no-default-keyring --keyring ./gnu-keyring.gpg --verify $a.sig $a 2> $MX/logs/gpg-$n || exit 1
    rm -rf $MX/src/$n && tar -xf $a -C $MX/src ) && touch $MX/src/$n/.ok
}

fetch_mingw(){ # $1 = mingw-w64 release
  local n=mingw-w64-v$1 a
  [ -f $MX/src/$n/.ok ] && return 0
  a=$(awk -v n="$n.tar." 'index($2,n)==1 {print $2}' $HERE/mingw-w64.sha256)
  [ -n "$a" ] || { say "no pinned checksum for $n"; return 1; }
  ( cd $MX/dl || exit 1
    [ -f $a ] || { curl -sSfL -o $a.part $MINGW_URL/$a && mv $a.part $a; } || exit 1
    grep "  $a\$" $HERE/mingw-w64.sha256 | sha256sum -c --quiet || exit 1
    rm -rf $MX/src/$n && tar -xf $a -C $MX/src ) && touch $MX/src/$n/.ok
}

binutils(){
  [ -x $MX/binutils/bin/$T-ld ] && return 0
  fetch binutils-$BINUTILS binutils || return 1
  rm -rf $MX/obj-binutils; mkdir -p $MX/obj-binutils
  ( cd $MX/obj-binutils && $MX/src/binutils-$BINUTILS/configure --target=$T --prefix=$MX/binutils \
      --disable-multilib --disable-nls --disable-werror --disable-gdb --disable-gprofng &&
    make -j"$(nproc)" MAKEINFO=true && make install MAKEINFO=true ) > $MX/logs/binutils.log 2>&1 || return 1
  rm -rf $MX/obj-binutils $MX/src/binutils-$BINUTILS
}

say "binutils $BINUTILS"; binutils || { say "BINUTILS FAILED"; exit 1; }
for m in "$@"; do
  v=${VER[$m]}
  say "gcc $m: source"; fetch gcc-$v gcc/gcc-$v || { say "gcc $m: SOURCE FAILED"; continue; }
  for r in $MINGW; do
    ! awk -F'\t' -v m=$m -v r=$r '$1==m && $2==r {f=1} END {exit !f}' $MX/logs/results.tsv 2>/dev/null \
      || continue                                  # done in an earlier run
    say "gcc $m x $r"
    id=gcc$m-$r; S=$MX/src/mingw-w64-v$r; suite=$MX/suite/$id
    fetch_mingw $r || { say "$id: mingw-w64 $r SOURCE FAILED"; continue; }
    rm -rf $MX/logs/$id $MX/pairs/$id $suite $S/build-$(hostname)
    mkdir -p $MX/logs/$id $MX/pairs/$id $MX/exe/$id $suite/target
    sudo unshare --mount -- "$SELF" --ns $suite env HOME="$HOME" PATH="$PATH" MX="$MX" REPO95="$REPO95" \
      "$SELF" --pair $m $r || say "$id: could not run"
    rm -rf $MX/pairs/$id $S/build-$(hostname)
    [ $KEEP_SUITES = 1 ] || rm -rf $suite
  done
  rm -rf $MX/src/gcc-$v
done
summary(){
  echo; printf '%-10s %-45s %s\n' mingw-w64 "compatible GCC" "of those, build-sysroot.sh passes with"
  for r in $MINGW; do
    printf '%-10s %-45s %s\n' $r \
      "$(awk -F'\t' -v r=$r '$2==r && $4=="yes" {print $1}' $MX/logs/results.tsv | sort -V | xargs)" \
      "$(awk -F'\t' -v r=$r '$2==r && $5=="ok" {print $1}' $MX/logs/results.tsv | sort -V | xargs)"
  done
}
summary | tee $MX/logs/summary.txt
say "DONE $*"
