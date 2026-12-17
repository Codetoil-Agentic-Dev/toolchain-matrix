#!/bin/sh
# Rebuild TESTDIRS.EXE. It links kernel32 and user32 only, so any i686 mingw-w64 will do.
cd "$(dirname "$0")" && ${CC:-i686-w64-mingw32-gcc} -march=pentium -mtune=pentium -Os -s -Wall -Wextra \
    -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables -nostdlib -Wl,-e,_start \
    -Wl,--subsystem,console:4.0 -Wl,--major-os-version,4 -Wl,--minor-os-version,0 \
    testdirs.c -o TESTDIRS.EXE -lkernel32 -luser32
