@echo off
setlocal
cd /d "%~dp0"
set "INVARIANT_NODE=node.exe"
if exist "%~dp0runtime\node.exe" set "INVARIANT_NODE=%~dp0runtime\node.exe"
"%INVARIANT_NODE%" -e "process.exit(Number(process.versions.node.split('.')[0]) < 24 ? 1 : 0)" >nul 2>nul
if errorlevel 1 (
  echo Install Node.js 24 or newer from https://nodejs.org/en/download and reopen this launcher.
  pause
  exit /b 1
)
"%INVARIANT_NODE%" "%~dp0synchack\client-core\companion.ts"
if errorlevel 1 pause
