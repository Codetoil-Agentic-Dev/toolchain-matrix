#!/usr/bin/env bash
# Test 95dev's toolchain/build-sysroot.sh on every GCC x mingw-w64 pair.
# usage: run.sh <gcc-major>...      (see README.md)
set -uo pipefail
[ $# -gt 0 ] || { echo "usage: $(basename "$0") <gcc-major>..." >&2; exit 2; }
MX=${MX:-$HOME/mx}                               # work directory (large, disposable)
REPO95=${REPO95:-$HOME/Win95-Dev/95dev}          # repository under test (its working tree)
MINGW_GIT=${MINGW_GIT:-$HOME/mingw-w64}          # mingw-w64 clone with the refs fetched
T=i686-w64-mingw32; ORIG_PATH=$PATH; DISTRO_MAJOR=$($T-gcc -dumpversion); DISTRO_MAJOR=${DISTRO_MAJOR%%[.-]*}
for c in gpg curl tar git cmake ninja make $T-gcc; do command -v $c >/dev/null || { echo "missing: $c" >&2; exit 1; }; done
mkdir -p $MX/{dl,src,cc,logs,exe,mingw,pairs}
MINGW=${MINGW:-"v8.0.3 v9.0.0 v10.0.0 v11.0.1 v12.0.0 v13.0.0 v14.0.0 6bbf64ca2"}
declare -A VER=([10]=10.5.0 [11]=11.5.0 [12]=12.5.0 [13]=13.4.0 [14]=14.4.0 [15]=15.3.0 [16]=16.2.0)
say(){ echo "$(date +%T) $*" | tee -a $MX/logs/progress; }

fetch(){ # verified GCC source for $1
  local v=${VER[$1]} d=$MX/dl/gcc$1
  [ -f $MX/src/gcc-$v/.ok ] && return 0
  mkdir -p $d && cd $d || return 1
  for f in gcc-$v.tar.xz gcc-$v.tar.xz.sig; do [ -f $f ] || curl -sSfL -o $f https://ftp.gnu.org/gnu/gcc/gcc-$v/$f || return 1; done
  [ -f $MX/dl/gnu-keyring.gpg ] || curl -sSfL -o $MX/dl/gnu-keyring.gpg https://ftp.gnu.org/gnu/gnu-keyring.gpg || return 1
  gpg --no-default-keyring --keyring $MX/dl/gnu-keyring.gpg --verify gcc-$v.tar.xz.sig gcc-$v.tar.xz 2> $MX/logs/gpg-$v || return 1
  tar -xf gcc-$v.tar.xz -C $MX/src && touch $MX/src/gcc-$v/.ok
}

compiler(){ # host cross compiler for $1, set up like the distro's (win32 threads, dwarf2)
  local v=${VER[$1]} p=$MX/cc/gcc$1 o=$MX/obj-cc
  [ -f $p/.ok ] && return 0
  rm -rf $p $o; mkdir -p $p $o
  ln -s /usr/$T $p/$T
  ( cd $o && $MX/src/gcc-$v/configure --target=$T --prefix=$p --with-headers --enable-languages=c \
      --enable-threads=win32 --disable-sjlj-exceptions --with-dwarf2 --disable-multilib --enable-shared \
      --enable-version-specific-runtime-libs --disable-bootstrap --disable-nls --disable-libgomp --with-tune=generic \
      --with-as=/usr/bin/$T-as --with-ld=/usr/bin/$T-ld &&
    make -j"$(nproc)" all-gcc all-target-libgcc && make install-gcc install-target-libgcc ) > $MX/logs/compiler-$1.log 2>&1 || return 1
  rm -rf $o; touch $p/.ok
}

pair(){ # $1 = gcc major, $2 = mingw-w64 ref
  local m=$1 r=$2 v=${VER[$1]} id=gcc$1-$2 p t0=$SECONDS res=ok
  local L=$MX/logs/$id W=$MX/pairs/$id S=$MX/mingw/$r
  rm -rf $L $W; mkdir -p $L $W $MX/exe/$id
  [ -d $S ] || git -C $MINGW_GIT worktree add -q --detach $S $r || return
  mkdir $W/95dev && tar -C $REPO95 --exclude=./.git --exclude=./toolchain/sysroot --exclude='cmake-build-*' -cf - . \
    | tar -C $W/95dev -xf - || { say "$id: copy of $REPO95 failed"; return; }
  if ! $W/95dev/toolchain/build-sysroot.sh $S $MX/src/gcc-$v > $L/sysroot.log 2>&1; then
    res="sysroot FAIL: $(grep -E '^build-sysroot:|^== |NO CODE|NOT crtdll|^WARNING' $L/sysroot.log | tail -2 | tr '\n' ' ')"
    find $S/build-$(hostname) -name '*.log' -size +0 -exec sh -c 'tail -n 60 "$1" > "$2/$(basename $(dirname "$1"))-$(basename "$1")"' _ {} $L \;
  fi
  if grep -q '== 3/3 verify' $L/sysroot.log; then   # verify ran: build the projects even if it complained
    for p in test template directx-test; do
      ( cd $W/95dev/$p && cmake --preset win95-release --fresh && cmake --build --preset win95-release ) > $L/$p.log 2>&1 \
        && cp $W/95dev/$p/cmake-build-win95-release/*.exe $MX/exe/$id/ || res="$res; $p FAIL"
    done
  fi
  printf '%s\t%s\t%ss\t%s\n' $m $r $((SECONDS-t0)) "$res" | tee -a $MX/logs/results.tsv
  rm -rf $W $S/build-$(hostname)
}

for m in "$@"; do
  export PATH=$ORIG_PATH
  say "gcc $m: source";   fetch $m    || { say "gcc $m: SOURCE FAILED"; continue; }
  if [ $m != $DISTRO_MAJOR ]; then
    say "gcc $m: compiler"; compiler $m || { say "gcc $m: COMPILER FAILED"; continue; }
    export PATH=$MX/cc/gcc$m/bin:$ORIG_PATH
  fi
  for r in $MINGW; do say "gcc $m x $r"; pair $m $r; done
  rm -rf $MX/src/gcc-${VER[$m]}
done
say "DONE $*"
