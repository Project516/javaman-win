@echo off
rem Installs through the cmd shim and checks that errors exit nonzero.
call sdk version || exit /b 1
if defined SDKMAN_SHIM exit /b 1
call sdk install java 21.0.5-tem || exit /b 1
call sdk install maven 3.9.9 || exit /b 1
call sdk install maven 3.9.8 || exit /b 1
call sdk install maven 1.0.bogus && exit /b 1
call sdk uninstall maven .. && exit /b 1
if not exist "%SDKMAN_DIR%\candidates\maven\3.9.9" exit /b 1
exit /b 0
