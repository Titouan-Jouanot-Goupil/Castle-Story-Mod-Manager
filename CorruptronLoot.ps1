# On/off switch for the Corruptron Loot mod (Castle Story).
#   CorruptronLoot.ps1 -Action Enable|Disable|Status [-Name corruptronloot]
# Enable copies the mod folder into <game>\Info\Lua\Mods\, Disable removes it.
# No original game file is ever modified.

param(
    [ValidateSet('Enable', 'Disable', 'Status')]
    [string]$Action = 'Status',
    [string]$Name = 'corruptronloot'
)

$ErrorActionPreference = 'Stop'
$AppId = '227860'

function Find-GameDir {
    $roots = @()
    foreach ($key in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
        try {
            $p = Get-ItemProperty $key -ErrorAction Stop
            if ($p.SteamPath) { $roots += $p.SteamPath }
            if ($p.InstallPath) { $roots += $p.InstallPath }
        } catch {}
    }
    $libraries = @()
    foreach ($r in ($roots | Select-Object -Unique)) {
        $libraries += $r
        $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $libraries += $m.Groups[1].Value -replace '\\\\', '\'
            }
        }
    }
    foreach ($lib in ($libraries | Select-Object -Unique)) {
        $acf = Join-Path $lib "steamapps\appmanifest_$AppId.acf"
        if (Test-Path $acf) {
            $m = [regex]::Match((Get-Content $acf -Raw), '"installdir"\s+"([^"]+)"')
            if ($m.Success) {
                $dir = Join-Path $lib ("steamapps\common\" + $m.Groups[1].Value)
                if (Test-Path (Join-Path $dir 'Info\Lua')) { return (Resolve-Path $dir).Path }
            }
        }
    }
    throw "Castle Story install not found through Steam (app $AppId)."
}

function Get-TreeHash([string]$dir) {
    $base = (Resolve-Path $dir).Path
    $lines = Get-ChildItem $base -Recurse -File | Sort-Object FullName | ForEach-Object {
        $rel = $_.FullName.Substring($base.Length).TrimStart('\')
        "$rel=" + (Get-FileHash $_.FullName -Algorithm SHA256).Hash
    }
    return ($lines -join "`n")
}

# Version = the `local VERSION = "x"` line in serverside.lua (single source of truth).
function Get-ModVersion([string]$dir) {
    $lua = Join-Path $dir 'serverside.lua'
    if (Test-Path $lua) {
        $m = [regex]::Match((Get-Content $lua -Raw), 'local\s+VERSION\s*=\s*"([^"]+)"')
        if ($m.Success) { return 'v' + $m.Groups[1].Value }
    }
    return 'v? (older than 0.3)'
}

# Only ever delete a folder that is really this mod.
function Test-IsOurMod([string]$dir) {
    $meta = Join-Path $dir 'meta.json'
    if (-not (Test-Path $meta)) { return $false }
    try { return ((Get-Content $meta -Raw | ConvertFrom-Json).__CODENAME -eq $Name) } catch { return $false }
}

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = @((Join-Path $here "mod\$Name"), (Join-Path $here "probe\$Name")) |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $source) { throw "No mod named '$Name' in mod\ or probe\." }

$game = Find-GameDir
$modsDir = Join-Path $game 'Info\Lua\Mods'
$target = Join-Path $modsDir $Name

if ($Action -ne 'Status' -and (Get-Process -Name 'Castle Story' -ErrorAction SilentlyContinue)) {
    Write-Host "Castle Story is running. Quit the game first (mods load at startup)." -ForegroundColor Yellow
    exit 2
}

$projectVersion = Get-ModVersion $source

switch ($Action) {
    'Enable' {
        if (Test-Path $target) {
            if (-not (Test-IsOurMod $target)) { throw "$target exists but is not '$Name'; not touching it." }
            $old = Get-ModVersion $target
            Remove-Item $target -Recurse -Force
            Write-Host "Removed installed $Name $old."
        }
        Copy-Item $source $target -Recurse
        Write-Host "$Name $projectVersion is now ON." -ForegroundColor Green
    }
    'Disable' {
        if (Test-Path $target) {
            if (-not (Test-IsOurMod $target)) { throw "$target exists but is not '$Name'; not touching it." }
            $old = Get-ModVersion $target
            Remove-Item $target -Recurse -Force
            Write-Host "$Name $old is now OFF." -ForegroundColor Green
        } else {
            Write-Host "$Name was already OFF." -ForegroundColor Green
        }
    }
}

# Always finish with the status.
Write-Host "Game folder: $game"
if (Test-Path $target) {
    $installed = Get-ModVersion $target
    if ((Get-TreeHash $target) -eq (Get-TreeHash $source)) {
        Write-Host "Status: $Name is ON - installed $installed (same as project)." -ForegroundColor Cyan
    } else {
        Write-Host "Status: $Name is ON but OUTDATED - installed $installed, project $projectVersion (files differ). Run Enable again to update." -ForegroundColor Yellow
    }
} else {
    Write-Host "Status: $Name is OFF (project version: $projectVersion)." -ForegroundColor Cyan
}
