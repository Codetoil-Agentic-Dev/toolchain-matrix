@echo off
rem Run every .exe in a folder and log each one's output and result to a floppy.
rem     A:\TESTEXE C:\TESTS          log goes to A:\TESTLOG.TXT (appended to)
rem Use a folder path without spaces. Close any "illegal operation" box to go on.
if "%1"=="_run" goto run
if "%1"=="" goto usage
set TLOG=A:\TESTLOG.TXT
echo. >> %TLOG%
if not exist %TLOG% goto nolog
echo ======== %1 >> %TLOG%
ver >> %TLOG%
if not exist %1\*.exe goto none
rem One blank line, for programs that wait for Enter before they exit.
if not exist C:\TENTER.TMP echo. > C:\TENTER.TMP
for %%f in (%1\*.exe) do call %0 _run %%f
echo ======== done: %1 >> %TLOG%
echo Done. The log is %TLOG%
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
del %2.out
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

:usage
echo Usage: TESTEXE folder      example: A:\TESTEXE C:\TESTS

:end
