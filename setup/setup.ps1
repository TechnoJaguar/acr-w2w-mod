# Puts ACR W2W into the game or takes it out. Started by Install.bat and Uninstall.bat.
param([switch]$Remove, [string]$Bin) # Bin: the game's acr\Binaries\Win64, found through Steam when left out
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path; $mod = 'ue4ss\Mods\ACR W2W'
function Say($text, $colour = 'White') { Write-Host $text -ForegroundColor $colour }
function Unmark($what) { if (Test-Path -LiteralPath $what) { @(Get-Item -LiteralPath $what -Force) + @(Get-ChildItem -LiteralPath $what -Recurse -Force) | Where-Object { -not $_.PSIsContainer } | ForEach-Object { try { Unblock-File -LiteralPath $_.FullName } catch { } } } } # a zip from a browser: Windows marks all that is in it as downloaded, and .NET then refuses W2WNet.dll
function Find-Game {
    if (Test-Path (Join-Path $root 'acr.exe')) { return $root }
    $steam = foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') { $p = Get-ItemProperty $k -ErrorAction SilentlyContinue; if ($p) { $p.SteamPath; $p.InstallPath } }
    foreach ($s in $steam | Where-Object { $_ } | Select-Object -Unique) {
        $libraries = @($s); $list = Join-Path $s 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $list) { $libraries += [regex]::Matches([IO.File]::ReadAllText($list), '"path"\s+"([^"]+)"') | ForEach-Object { $_.Groups[1].Value.Replace('\\', '\') } }
        foreach ($l in $libraries) { $b = "$l\steamapps\common\Assetto Corsa Rally\acr\Binaries\Win64"; if (Test-Path -LiteralPath "$b\acr.exe") { return (Resolve-Path -LiteralPath $b).Path } }
    }
}
try {
    if (-not $Bin) { $Bin = Find-Game }
    while (-not $Bin -or -not (Test-Path -LiteralPath (Join-Path $Bin 'acr.exe'))) {
        Say "Can't find the game by itself. In Steam: right-click the game > Manage > Browse local files, open acr\Binaries\Win64" 'Yellow'
        $Bin = ([string](Read-Host 'and paste the path of that folder here (empty = stop)')).Trim().Trim('"'); if (-not $Bin) { exit 1 }
    }
    Say "Game: $Bin"
    if (Get-Process acr -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path -eq (Join-Path $Bin 'acr.exe') }) { Say 'The game is running. Close it and try again.' 'Red'; exit 1 }
    $to = Join-Path $Bin $mod; $here = $root -eq (Resolve-Path -LiteralPath $Bin).Path
    if ($Remove) {
        if (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Recurse -Force; Say 'ACR W2W is out of the game.' 'Green'; Say 'The mod loader (dwmapi.dll and the ue4ss folder) stays, because other mods may use it.' } else { Say 'ACR W2W is not in the game.' }
        exit 0
    }
    if ($here) { Unmark $to; Unmark "$Bin\dwmapi.dll"; Say 'It is in the right place already. Just start the game.' 'Green'; exit 0 }
    if (-not (Test-Path -LiteralPath "$Bin\ue4ss\UE4SS.dll") -and ((Test-Path -LiteralPath "$Bin\UE4SS.dll") -or (Test-Path -LiteralPath "$Bin\dwmapi.dll"))) {
        Say "Another mod loader, or UE4SS in an older layout, is in the game's folder. Nothing was changed, so that your other mods keep working." 'Red'; exit 1
    }
    $loader = Test-Path -LiteralPath "$Bin\ue4ss\UE4SS.dll"
    if ($loader) {
        Say 'The mod loader is there already and stays as it is.'
        if (-not (Test-Path -LiteralPath "$Bin\dwmapi.dll")) { Copy-Item -LiteralPath "$root\dwmapi.dll" $Bin }
        $helper = 'ue4ss\Mods\shared\UEHelpers\UEHelpers.lua'; if (-not (Test-Path -LiteralPath "$Bin\$helper")) { [void](New-Item -ItemType Directory -Force (Split-Path "$Bin\$helper")); Copy-Item -LiteralPath "$root\$helper" "$Bin\$helper" }
    } else {
        [void](New-Item -ItemType Directory -Force "$Bin\ue4ss"); Get-ChildItem -LiteralPath "$root\ue4ss" | Copy-Item -Destination "$Bin\ue4ss" -Recurse -Force; Copy-Item -LiteralPath "$root\dwmapi.dll" $Bin; Say 'The mod loader (UE4SS) is in.'
    }
    if (Test-Path -LiteralPath $to) { Get-ChildItem -LiteralPath $to -Force | Where-Object Name -ne 'link' | Remove-Item -Recurse -Force } # an older version; what the player has set stays
    [void](New-Item -ItemType Directory -Force $to); Get-ChildItem -LiteralPath "$root\$mod" | Where-Object Name -ne 'link' | Copy-Item -Destination $to -Recurse -Force
    Unmark $to; Unmark "$Bin\dwmapi.dll"; if (-not $loader) { Unmark "$Bin\ue4ss" }
    Say 'Done. Start the game from Steam and open Multiplayer > Wheel to Wheel.' 'Green'
} catch [UnauthorizedAccessException] { Say "Windows doesn't allow writing there. Right-click the file and choose Run as administrator." 'Red'; exit 1 }
catch { Say "It didn't work: $_" 'Red'; exit 1 }
