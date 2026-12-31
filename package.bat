@echo off
rem Makes ACR_W2W.zip for the players: open Install.bat in it, or unpack it into the game's acr\Binaries\Win64 folder.
cd /d "%~dp0"
call "%~dp0build.bat" || exit /b 1
set P=build\pack
set M=%P%\ue4ss\Mods\ACR W2W
if exist %P% rmdir /s /q %P%
mkdir "%M%\Scripts" "%M%\net" "%M%\loading"
copy /y README.md "%M%" >nul || exit /b 1
copy /y "game\ACR W2W\Scripts\*.lua" "%M%\Scripts" >nul || exit /b 1
copy /y "game\ACR W2W\tile.png" "%M%" >nul || exit /b 1
copy /y "game\ACR W2W\loading\*.jpg" "%M%\loading" >nul || exit /b 1
copy /y "game\ACR W2W\net\*.dll" "%M%\net" >nul || exit /b 1
copy /y lib\juice.txt "%M%\net" >nul || exit /b 1
copy /y setup\setup.ps1 "%M%" >nul || exit /b 1
copy /y setup\*.bat %P% >nul || exit /b 1
type nul > "%M%\enabled.txt"
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; foreach($l in Get-Content game\loader\files.txt){ if($l){ $a,$b=$l.Trim().Split('|'); $t=Join-Path (Resolve-Path '%P%') $b; [void](New-Item -ItemType Directory -Force (Split-Path $t)); $i=New-Object IO.Compression.GZipStream([IO.File]::OpenRead((Resolve-Path ('game\loader\'+$a))),[IO.Compression.CompressionMode]::Decompress); $o=[IO.File]::Create($t); $i.CopyTo($o); $o.Close(); $i.Close() } }" || exit /b 1
if exist ACR_W2W.zip del ACR_W2W.zip
"%SystemRoot%\System32\tar.exe" -a -c -f ACR_W2W.zip -C %P% Install.bat Uninstall.bat dwmapi.dll ue4ss || exit /b 1
rmdir /s /q %P%
echo Made ACR_W2W.zip
