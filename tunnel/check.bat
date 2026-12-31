@echo off
rem Two players on this PC, over the real service: first the direct way, then only through the relay. check.bat [seconds]
cd /d "%~dp0.."
if not exist build mkdir build
set T=%1
if "%T%"=="" set T=300
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /platform:x64 /out:build\drive.exe /r:System.Core.dll src\Net.cs src\Bridge.cs src\Contact.cs src\Tunnel.cs tunnel\lab\Drive.cs || exit /b 1
copy /y lib\juice.dll build >nul || exit /b 1
set U=https://acrw2w.simmsp.com
set W2W_RELAY_ONLY=
call :two direct 20
set W2W_RELAY_ONLY=1
call :two relay %T%
exit /b 0
:two
if exist build\%1.code del build\%1.code
start "" /b cmd /c "build\drive.exe host %U% build\%1.code %2 > build\%1.host.txt 2>&1"
set /a G=%2-6
build\drive.exe guest %U% build\%1.code %G% > build\%1.guest.txt 2>&1
ping -n 9 127.0.0.1 >nul
echo [%1 host] & findstr /b "RESULT library" build\%1.host.txt
echo [%1 guest] & findstr /b "up RESULT library" build\%1.guest.txt
exit /b 0
