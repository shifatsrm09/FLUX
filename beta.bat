@echo off
setlocal
if not "%~1"=="" (
    echo Usage: beta
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\release-ui.ps1" -Beta
exit /b %errorlevel%
