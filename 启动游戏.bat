@echo off
setlocal

set "SCRIPT_DIR=%~dp0"
set "BUILD_DIR=%SCRIPT_DIR%SjsjHost\bin\Debug\net8.0-windows"

:: Copy icon to output if missing
if not exist "%BUILD_DIR%\icon.png" (
    copy /Y "%SCRIPT_DIR%icon.png" "%BUILD_DIR%\icon.png" >nul 2>&1
)

:: Register Flash OCX if needed
reg query "HKCU\Software\Classes\CLSID\{D27CDB6E-AE6D-11cf-96B8-444553540000}\InprocServer32" /ve >nul 2>&1
if %errorlevel% neq 0 (
    echo Registering Flash OCX...
    regsvr32 /s "%SCRIPT_DIR%Flash32_34_0_0_380.ocx"
)

:: Launch game client
echo Starting...
start "" "%BUILD_DIR%\SjsjHost.exe" %*

endlocal
