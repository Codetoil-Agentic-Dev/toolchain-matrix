@echo off
rem Run every .exe in a folder and in all folders below it, and log each one's output and
rem result to a floppy. TESTDIRS.EXE must be on the floppy too.
rem     A:\TESTEXE C:\TESTS          log goes to A:\TESTLOG.TXT (appended to)
rem Give the folder without spaces in its path; folders below it may have them.
rem Close any "illegal operation" box to go on.
if "%1"=="_run" goto run
if "%1"=="_dir" goto dir
if "%1"=="" goto usage
if not exist A:\TESTDIRS.EXE goto nohelp
set TLOG=A:\TESTLOG.TXT
echo. >> %TLOG%
if not exist %TLOG% goto nolog
echo ======== %1 >> %TLOG%
ver >> %TLOG%
A:\TESTDIRS.EXE %1 %0 > C:\TDIRS.BAT
find "_dir" C:\TDIRS.BAT > nul
if errorlevel 1 goto none
rem One blank line, for programs that wait for Enter before they exit.
if not exist C:\TENTER.TMP echo. > C:\TENTER.TMP
call C:\TDIRS.BAT
del C:\TDIRS.BAT
echo ======== done: %1 >> %TLOG%
echo Done. The log is %TLOG%
goto end

:dir
echo. >> %TLOG%
echo ======== folder %3 %4 %5 %6 >> %TLOG%
for %%f in (%2\*.exe) do call %0 _run %%f
goto end

:run
rem Name the program on the floppy first, so a hang or reset still shows which one it was.
echo. >> %TLOG%
echo -------- %2 >> %TLOG%
rem Each program gets its own output file. DirectX programs leave theirs locked (a helper
rem process keeps the handle), and a failed redirect would not run the program at all,
rem leaving the previous exit code to be read as this one's.
if exist %2.out del %2.out
if exist %2.out goto locked
echo Running %2
%2 < C:\TENTER.TMP > %2.out
set TRES=PASS (exit code 0)
if errorlevel 1 set TRES=FAIL (exit code 1)
if errorlevel 2 set TRES=FAIL (exit code 2 or more)
type %2.out >> %TLOG%
echo RESULT %2: %TRES% >> %TLOG%
rem A locked file stays behind; hide the "Access denied" message.
del %2.out > nul
goto end

:locked
echo RESULT %2: NOT RUN (%2.out is locked; restart Windows) >> %TLOG%
goto end

:none
echo No .exe files in %1 >> %TLOG%
echo No .exe files in %1
goto end

:nolog
echo Cannot write %TLOG%. Is a formatted, writable floppy in drive A:?
goto end

:nohelp
echo A:\TESTDIRS.EXE is missing.
goto end

:usage
echo Usage: TESTEXE folder      example: A:\TESTEXE C:\TESTS

:end
