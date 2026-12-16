# toolchain-matrix

Tests `95dev`'s `toolchain/build-sysroot.sh` against every pair of GCC major release and
mingw-w64 release, then builds `test`, `template` and `directx-test` with each sysroot.

```sh
./run.sh 13 16 15 14 12 11 10       # GCC majors; run it in tmux, it takes hours
```

| Variable    | Default            | Meaning |
|-------------|--------------------|---------|
| `MX`        | `~/mx`             | Work directory: downloads, compilers, logs, built exes |
| `REPO95`    | `~/Win95-Dev/95dev`| Repository under test, including uncommitted changes |
| `MINGW_GIT` | `~/mingw-w64`      | mingw-w64 clone with tags and `master` fetched |
| `MINGW`     | v8.0.3 … v14.0.0, `6bbf64ca2` (master, 2026-12-10) | mingw-w64 refs to test |

GCC sources are downloaded from ftp.gnu.org and checked against the GNU keyring. For each major
other than the distribution's, a C-only `i686-w64-mingw32` cross compiler is built into
`$MX/cc/`, configured like Debian/Ubuntu's (win32 threads, DWARF-2) and sharing the
distribution's `/usr/i686-w64-mingw32` headers and libraries.

Results go to `$MX/logs/results.tsv` (GCC, mingw-w64, time, outcome), logs to
`$MX/logs/gcc<M>-<ref>/`, programs to `$MX/exe/`. Build trees are deleted after each pair.

## Limits

- One point release per GCC major (see `VER` in `run.sh`).
- The host is one distribution; other distributions' compiler configurations are not covered.
- A pass means the sysroot built, passed its checks and the projects linked and passed
  `check-p5`. The programs are not run; copy them from `$MX/exe/` to a Windows 95 machine.
