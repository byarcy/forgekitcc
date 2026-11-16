@echo off
rem ForgeKitCC launcher. Without arguments it opens the interactive menu.
rem "env" and "run" are handled here so the variables stay in the current console.
if /i "%~1"=="env" goto :env
if /i "%~1"=="run" goto :run
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0forgekitcc.ps1" %*
exit /b %errorlevel%

:env
if defined FORGEKITCC_ENV (
  echo ForgeKitCC is already loaded in this console.
  exit /b 0
)
call :load || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0forgekitcc.ps1" internal-notify
echo ForgeKitCC build console: cl, clang-cl, cmake, ninja, python, code (if installed)
exit /b 0

:run
rem forgekitcc run <command> [args...]: runs one command with the build environment loaded and
rem returns its exit code. The console is left as it was. No new window, no update notice.
if "%~2"=="" (
  echo usage: forgekitcc run ^<command^> [arguments]
  exit /b 1
)
setlocal DisableDelayedExpansion
if not defined FORGEKITCC_ENV call :load || (endlocal & exit /b 1)
rem Unquoted "set": the arguments carry their own quotes, and a quoted "set" would unbalance them.
set FKCC_CMD=%*
set FKCC_CMD=%FKCC_CMD:*run =%
rem Delayed expansion inserts the command after cmd has parsed this line, so quotes and
rem characters such as & inside the arguments reach the command untouched; /s keeps the quotes.
setlocal EnableDelayedExpansion
cmd /d /s /c "!FKCC_CMD!"
endlocal & endlocal & exit /b %errorlevel%

:load
set "FKCC_SETUP="
set "FKCC_PATHS="
for /f "usebackq tokens=1* delims==" %%a in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0forgekitcc.ps1" internal-env`) do set "%%a=%%b"
if not defined FKCC_SETUP (
  echo MSVC is not installed. Run: forgekitcc update
  exit /b 1
)
call "%FKCC_SETUP%" >nul
set "PATH=%FKCC_PATHS%;%PATH%"
set "FKCC_SETUP="
set "FKCC_PATHS="
exit /b 0
