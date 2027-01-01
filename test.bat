@echo off
rem Builds and runs the checks. The Lua ones need a Lua 5.3 (texlua comes with MiKTeX) and are left out without one.
cd /d "%~dp0"
if not exist build mkdir build
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /platform:x64 /out:build\tests.exe /r:System.Core.dll /r:System.Windows.Forms.dll src\Net.cs src\Bridge.cs src\Contact.cs src\Tunnel.cs src\InGame.cs src\Tests.cs || exit /b 1
build\tests.exe || exit /b 1
where texlua >nul 2>nul || exit /b 0
texlua tests\files.lua "game\ACR W2W\Scripts\main.lua" build\sample_in.bin || exit /b 1
texlua tests\motion.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\rally.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\tags.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\screen.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\kick.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\shut.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\dust.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\names.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\laps.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\course.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\contact.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\pause.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\jump.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\lamps.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\watch.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\trail.lua "game/ACR W2W/Scripts" || exit /b 1
if not exist build\door mkdir build\door
texlua tests\door.lua "game/ACR W2W/Scripts" build/door || exit /b 1
if not exist build\empty mkdir build\empty
texlua tests\cars.lua "game/ACR W2W/Scripts" || exit /b 1
texlua tests\menu.lua "game/ACR W2W/Scripts" build/empty/ || exit /b 1
texlua tests\menu.lua "game/ACR W2W/Scripts" build/empty/ triple || exit /b 1
