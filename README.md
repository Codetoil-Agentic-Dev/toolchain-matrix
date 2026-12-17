# toolchain-matrix

Tests `95dev`'s `toolchain/build-sysroot.sh` against every pair of GCC major release and
mingw-w64 release, then builds `test`, `template` and `directx-test` with each sysroot.

```sh
sudo apt install gcc g++ make m4 flex bison libgmp-dev libmpfr-dev libmpc-dev \
  gpg curl xz-utils bzip2 cmake ninja-build

REPO95=/path/to/95dev ./run.sh            # everything; run it in tmux
MINGW=14.0.0 REPO95=/path/to/95dev ./run.sh 16   # one pair, to check the setup first
```

Run it as your own user. It asks for your `sudo` password once, and keeps the timestamp fresh.

| Variable      | Default             | Meaning |
|---------------|---------------------|---------|
| `MX`          | `~/mx`              | Work directory: downloads, logs, built programs |
| `REPO95`      | `~/Win95-Dev/95dev` | Repository under test, including uncommitted changes |
| `MINGW`       | 6.0.1 to 14.0.0     | mingw-w64 releases to test (latest of each series) |
| `BINUTILS`    | `2.47`              | binutils release for every pair |
| `KEEP_SUITES` | `0`                 | `1` keeps each pair's compiler suite, with its build tree, in `$MX/suite/` |

By default the pairs are the latest release of every mingw-w64 series from 6.0.1 to 14.0.0
against GCC 5 to 16: 9 x 12 = 108 pairs. A pair that builds takes a full toolchain build, plus
GCC's compiler again inside `build-sysroot.sh`, so expect the whole run to take about a day. It
can be interrupted and rerun.

With `KEEP_SUITES=1` nothing of a pair's suite is deleted, including GCC's build tree in
`$MX/suite/<pair>/obj`. That is several GB per pair, so a full run then needs a few hundred GB
free under `$MX`.

**Nothing from the distribution's `i686-w64-mingw32` toolchain is used.** For each pair the
harness builds binutils (one version, `BINUTILS`, default 2.47), a C and C++ GCC (win32 threads,
DWARF-2; the compilers and libgcc, no libstdc++) and that mingw-w64 release's headers and CRT, all
from source. It then runs in a private mount namespace in which this suite is mounted at
`/usr/i686-w64-mingw32` (where `95dev`'s toolchain file expects it) and the distribution's GCC,
binutils, headers and libraries are hidden. The host itself is not changed. mingw-w64 comes from
the release tarballs on SourceForge (see <https://www.mingw-w64.org/source/>), checked against the
checksums in `mingw-w64.sha256`. Those were recorded from downloads on 2026-12-16; releases from
4.0.6 on also matched the signature of key `CAF5641F74F7DFBA88AE205693BDB53CD4EBC740`, while 1.x
to 3.x are not signed. GNU sources are checked against the GNU keyring. The unreleased mingw-w64
`master` is not tested.

GCC releases older than the host's compiler are built through `gcc`/`g++` wrappers that select
an older language standard.

## Results

`$MX/logs/results.tsv` has one line per pair: GCC, mingw-w64, time, **compatible**, result.

- **Compatible** means that binutils, this GCC (C and C++ front ends) and this mingw-w64 release
  build a working toolchain from source. `no (headers|gcc|crt|libgcc)` names the step that failed.
  Which GCC versions suit a mingw-w64 release is decided by this test, separately for each
  release.
- **Result** is how `build-sysroot.sh` and the three projects did. Incompatible pairs are
  `not tested`.

`$MX/logs/summary.txt` lists, for each mingw-w64 release, its compatible GCC versions and those
with which the script passes. Logs are in `$MX/logs/gcc<M>-<version>/`, programs in `$MX/exe/`.
Each pair's suite, with GCC's build tree, is deleted after the pair unless `KEEP_SUITES=1`; the
mingw-w64 build tree always is. A rerun skips pairs already in `results.tsv`; delete their lines
to repeat them.

## Limits

- GCC before 5 is not included.
- mingw-w64 before 6.0 is not included: `build-sysroot.sh` uses a `configure` option
  (`--with-default-msvcrt`) that mingw-w64 has only from 6.0 on.
- C++ is built only so that `95dev`'s toolchain file, which queries `i686-w64-mingw32-g++`
  whenever one is on the path, finds a working one. A GCC whose C++ front end does not build
  with the host compiler is therefore reported as incompatible, even if its C compiler builds.
- One point release per GCC major (see `VER` in `run.sh`).
- The native compiler that builds the suites, and CMake and Ninja, are the host's.
- "Incompatible" describes this build recipe and these point releases. A failure can also be the
  harness's or the native compiler's; check `suite.log`.
- A pass means the sysroot built, passed its checks and the projects linked and passed
  `check-p5`. The programs are not run; copy them from `$MX/exe/` to a Windows 95 machine.

## Running the programs on Windows 95

`run.sh` only builds the programs. `run-tests/TESTEXE.BAT` runs every `.exe` in a folder and in all
folders below it on a Windows 95 machine, and logs each one's output and result to a floppy. Copy
`$MX/exe` to the machine and run:

```
A:\TESTEXE C:\EXE
```

The log is `A:\TESTLOG.TXT`, appended to on each run, with a heading for every folder. The floppy
needs both the batch file and `TESTDIRS.EXE`, which lists the folders (`COMMAND.COM` cannot):

```sh
mkfs.fat -C testexe.img 1440 && mcopy -i testexe.img run-tests/TESTEXE.BAT run-tests/TESTDIRS.EXE ::
```

`run-tests/build.sh` rebuilds `TESTDIRS.EXE` from `testdirs.c`.

- `PASS` means exit code 0.
- The programs can be on a CD (`A:\TESTEXE D:\`). Run it from a writable folder, such as `A:\`:
  working files, including each program's output (`TTnnnnn.OUT`), go in the current directory.
  A DirectX program's output file stays locked until Windows restarts, so restart before removing
  the floppy.
- Programs are shown under 8.3 paths, such as `GCC16-~1.0`; each folder's heading has its long name.
- The folder you name must have no spaces in its path.
- The script waits while an "illegal operation" box is open, but carries on past a "DLL not
  found" box.
