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
| `MINGW`       | all 14 series       | mingw-w64 releases to test |
| `BINUTILS`    | `2.47`              | binutils release for every pair |
| `KEEP_SUITES` | `0`                 | `1` keeps each pair's compiler suite in `$MX/suite/` |

By default the pairs are the latest release of every mingw-w64 series (1.0.10 to 14.0.0) against
GCC 4.4 to 16: 14 x 18 = 252 pairs. A pair that builds takes a full toolchain build, so expect
the whole run to take days. It can be interrupted and rerun.

**Nothing from the distribution's `i686-w64-mingw32` toolchain is used.** For each pair the
harness builds binutils (one version, `BINUTILS`, default 2.47), a C-only GCC (win32 threads,
DWARF-2) and that mingw-w64 release's headers and CRT, all from source. It then runs in a private
mount namespace in which this suite is mounted at `/usr/i686-w64-mingw32` (where `95dev`'s
toolchain file expects it) and the distribution's GCC, binutils, headers and libraries are hidden.
The host itself is not changed. mingw-w64 comes from the release tarballs on SourceForge (see
<https://www.mingw-w64.org/source/>), checked against the checksums in `mingw-w64.sha256`. Those
were recorded from downloads on 2026-12-16; releases from 4.0.6 on also matched the signature of
key `CAF5641F74F7DFBA88AE205693BDB53CD4EBC740`, while 1.x to 3.x are not signed. GNU sources are
checked against the GNU keyring. The unreleased mingw-w64 `master` is not tested.

GCC releases older than the host's compiler are built through `gcc`/`g++` wrappers that select
an older language standard.

## Results

`$MX/logs/results.tsv` has one line per pair: GCC, mingw-w64, time, **compatible**, result.

- **Compatible** means that binutils, this GCC and this mingw-w64 release build a working
  toolchain from source. `no (headers|gcc|crt|libgcc)` names the step that failed. Which GCC
  versions suit a mingw-w64 release is decided by this test, separately for each release.
- **Result** is how `build-sysroot.sh` and the three projects did. Incompatible pairs are
  `not tested`.

`$MX/logs/summary.txt` lists, for each mingw-w64 release, its compatible GCC versions and those
with which the script passes. Logs are in `$MX/logs/gcc<M>-<version>/`, programs in `$MX/exe/`.
Build trees are deleted after each pair. A rerun skips pairs already in `results.tsv`; delete
their lines to repeat them.

## Limits

- No pair has yet completed with this harness, and the old-release handling has never run.
- GCC before 4.4 is not included.
- `build-sysroot.sh` uses a `configure` option (`--with-default-msvcrt`) that mingw-w64 has only
  from 6.0 on, so it is expected to fail with older releases.
- One point release per GCC major (see `VER` in `run.sh`).
- The native compiler that builds the suites, and CMake and Ninja, are the host's.
- "Incompatible" describes this build recipe and these point releases. A failure can also be the
  harness's or the native compiler's; check `suite.log`.
- A pass means the sysroot built, passed its checks and the projects linked and passed
  `check-p5`. The programs are not run; copy them from `$MX/exe/` to a Windows 95 machine.
