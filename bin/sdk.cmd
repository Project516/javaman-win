@echo off
setlocal
set SDKMAN_SHIM=1
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0sdk.ps1" %*
exit /b %errorlevel%
