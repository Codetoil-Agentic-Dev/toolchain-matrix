@echo off
rem Run every .exe in a folder and in all folders below it, and log each one's output and
rem result to a floppy. TESTDIRS.EXE must be on the floppy too.
rem     A:\TESTEXE D:\                log goes to A:\TESTLOG.TXT (appended to)
rem Run it from a writable folder (A:\ will do): working files go in the current directory.
rem Give the folder without spaces in its path; folders below it may have them.
rem Close any "illegal operation" box to go on.
if "%1"=="_run" goto run
if "%1"=="" goto usage
if not exist A:\TESTDIRS.EXE goto nohelp
set TLOG=A:\TESTLOG.TXT
echo. >> %TLOG%
if not exist %TLOG% goto nolog
echo ======== %1 >> %TLOG%
ver >> %TLOG%
rem One blank line, for programs that wait for Enter before they exit. Also shows whether the
rem current directory can be written to.
if not exist TENTER.TMP echo. > TENTER.TMP
if not exist TENTER.TMP goto nowrite
A:\TESTDIRS.EXE %1 %0 > TDIRS.BAT
find "_run" TDIRS.BAT > nul
if errorlevel 1 goto none
call TDIRS.BAT
del TDIRS.BAT
echo ======== done: %1 >> %TLOG%
echo Done. The log is %TLOG%
goto end

:run
rem Name the program on the floppy first, so a hang or reset still shows which one it was.
echo. >> %TLOG%
echo -------- %2 >> %TLOG%
rem %3 is this program's own output file in the current directory, so the programs can be on a
rem CD. TESTDIRS picks
rem a name not in use: DirectX programs leave theirs locked.
echo Running %2
%2 < TENTER.TMP > %3
rem Without the file the redirect failed and nothing ran; the exit code would be stale.
if not exist %3 goto notrun
set TRES=PASS (exit code 0)
if errorlevel 1 set TRES=FAIL (exit code 1)
if errorlevel 2 set TRES=FAIL (exit code 2 or more)
type %3 >> %TLOG%
echo RESULT %2: %TRES% >> %TLOG%
rem DirectX programs' output stays locked; the "Access denied" this prints is harmless.
del %3
goto end

:notrun
echo RESULT %2: NOT RUN (cannot write %3) >> %TLOG%
goto end

:none
echo No .exe files in %1 >> %TLOG%
echo No .exe files in %1
goto end

:nolog
echo Cannot write %TLOG%. Is a formatted, writable floppy in drive A:?
goto end

:nowrite
echo Cannot write to the current directory. Run this from a writable folder, such as A:\
goto end

:nohelp
echo A:\TESTDIRS.EXE is missing.
goto end

:usage
echo Usage: TESTEXE folder      example: A:\TESTEXE D:\

:end
