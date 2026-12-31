@echo off
rem Builds the network library the game loads, with the compilers that come with Windows. Nothing to install.
cd /d "%~dp0"
set N=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319
set TO=game\ACR W2W\net
if not exist "%TO%" mkdir "%TO%"
"%N%\csc.exe" /nologo /optimize /target:library /platform:x64 /out:"%TO%\W2WNet.dll" /r:System.Core.dll /r:System.Windows.Forms.dll src\Net.cs src\Bridge.cs src\Contact.cs src\Tunnel.cs src\InGame.cs || exit /b 1
"%N%\ilasm.exe" /nologo /quiet /dll /x64 /pe64 /output="%TO%\W2WDoor.dll" src\Door.il || exit /b 1
copy /y lib\juice.* "%TO%" >nul || exit /b 1
echo Built
