@echo off
setlocal
if "%~1"=="" goto usage
if not "%~2"=="" goto usage
set "FLUX_RELEASE_VERSION=%~1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\release-ui.ps1"
exit /b %errorlevel%
:usage
echo Usage: build MAJOR.MINOR.PATCH
exit /b 1
