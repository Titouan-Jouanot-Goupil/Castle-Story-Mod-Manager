# Castle Story Mod Manager
#   ModManager.ps1                          interactive menu (what "Mod Manager.bat" opens)
#   ModManager.ps1 -Action List             show every mod and its state
#   ModManager.ps1 -Action Enable  -Name x  install mod x (with its settings.lua)
#   ModManager.ps1 -Action Disable -Name x  remove mod x from the game
#   ModManager.ps1 -Action Update [-Name x] reinstall outdated mods (all, or just x)
#
# Mods live in mods\<name>\ (meta.json + serverside.lua [+ clientside.lua] [+ settings.lua]).
# Enabling builds the mod into <game>\Info\Lua\Mods\<name>\; the game itself loads
# every folder there at startup. Original game files are never modified, and only
# folders whose meta.json __CODENAME matches a mod in mods\ are ever deleted.

param(
    [ValidateSet('Menu', 'List', 'Enable', 'Disable', 'Update')]
    [string]$Action = 'Menu',
    [string]$Name
)

$ErrorActionPreference = 'Stop'
$AppId = '227860'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$modsSrc = Join-Path $here 'mods'

# ---------------------------------------------------------------- game folder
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

# ---------------------------------------------------------------- helpers
function Read-Meta([string]$dir) {
    $meta = Join-Path $dir 'meta.json'
    if (-not (Test-Path $meta)) { return $null }
    try { return (Get-Content $meta -Raw | ConvertFrom-Json) } catch { return $null }
}

# Version = the `local VERSION = "x"` line in serverside.lua.
function Get-ModVersion([string]$dir) {
    $lua = Join-Path $dir 'serverside.lua'
    if (Test-Path $lua) {
        $m = [regex]::Match((Get-Content $lua -Raw), 'local\s+VERSION\s*=\s*"([^"]+)"')
        if ($m.Success) { return 'v' + $m.Groups[1].Value }
    }
    return 'v?'
}

function Get-TreeHash([string]$dir) {
    $base = (Resolve-Path $dir).Path
    $lines = Get-ChildItem $base -Recurse -File | Sort-Object FullName | ForEach-Object {
        $rel = $_.FullName.Substring($base.Length).TrimStart('\')
        "$rel=" + (Get-FileHash $_.FullName -Algorithm SHA256).Hash
    }
    return ($lines -join "`n")
}

# Build the installable copy of a mod into $outDir:
# - settings.lua and *.md stay in the project (players edit settings here, not in the game)
# - the `--@@SETTINGS@@` line of serverside.lua receives settings.lua as a Lua long
#   string; the mod parses it at runtime with load() inside pcall, so a typo in
#   settings.lua is logged and the mod's defaults are used instead.
function Build-Mod([string]$src, [string]$outDir) {
    if (Test-Path $outDir) { Remove-Item $outDir -Recurse -Force }
    New-Item -ItemType Directory -Path $outDir | Out-Null
    Get-ChildItem $src -Force | Where-Object { $_.Name -ne 'settings.lua' -and $_.Extension -ne '.md' } |
        ForEach-Object { Copy-Item $_.FullName (Join-Path $outDir $_.Name) -Recurse }
    $lua = Join-Path $outDir 'serverside.lua'
    $settings = Join-Path $src 'settings.lua'
    if ((Test-Path $lua) -and (Test-Path $settings)) {
        $code = [IO.File]::ReadAllText($lua)
        $marker = [regex]::Match($code, '(?m)^.*--@@SETTINGS@@.*$')
        if ($marker.Success) {
            $text = [IO.File]::ReadAllText($settings)
            $eq = ''
            while ($text.Contains("]$eq]")) { $eq += '=' }   # safe long-bracket level
            $line = "local SETTINGS_SOURCE = [$eq[`n$text`n]$eq]"
            $code = $code.Substring(0, $marker.Index) + $line + $code.Substring($marker.Index + $marker.Length)
            [IO.File]::WriteAllText($lua, $code, (New-Object Text.UTF8Encoding $false))
        }
    }
}

# ---------------------------------------------------------------- mod discovery
function Get-Mods {
    $list = @()
    if (-not (Test-Path $modsSrc)) { return $list }
    foreach ($d in (Get-ChildItem $modsSrc -Directory | Where-Object { $_.Name -notlike '_*' } | Sort-Object Name)) {
        $meta = Read-Meta $d.FullName
        $problem = $null
        if ($null -eq $meta) { $problem = 'missing or invalid meta.json' }
        elseif ($meta.__CODENAME -ne $d.Name) { $problem = "meta.json __CODENAME is '$($meta.__CODENAME)', must be '$($d.Name)'" }
        elseif (-not (Test-Path (Join-Path $d.FullName 'serverside.lua'))) { $problem = 'missing serverside.lua' }
        $display = $d.Name
        if ($meta -and $meta.__DISPLAYNAME) { $display = $meta.__DISPLAYNAME }
        $list += [pscustomobject]@{ Name = $d.Name; Display = $display; Source = $d.FullName; Problem = $problem }
    }
    return $list
}

function Get-State($mod) {
    $target = Join-Path $script:gameMods $mod.Name
    if (-not (Test-Path $target)) { return 'OFF' }
    $meta = Read-Meta $target
    if ($null -eq $meta -or $meta.__CODENAME -ne $mod.Name) { return 'CONFLICT' }
    $fresh = Join-Path ([IO.Path]::GetTempPath()) "castle-mod-build-$PID-$($mod.Name)"
    Build-Mod $mod.Source $fresh
    $same = (Get-TreeHash $target) -eq (Get-TreeHash $fresh)
    Remove-Item $fresh -Recurse -Force
    if ($same) { return 'ON' } else { return 'OUTDATED' }
}

function Test-GameRunning {
    if (Get-Process -Name 'Castle Story' -ErrorAction SilentlyContinue) {
        Write-Host "Castle Story is running. Quit the game first (mods load at startup)." -ForegroundColor Yellow
        return $true
    }
    return $false
}

function Find-Mod([string]$n) {
    $m = Get-Mods | Where-Object { $_.Name -eq $n }
    if (-not $m) { throw "No mod named '$n' in mods\. Run with -Action List to see them." }
    return $m
}

# ---------------------------------------------------------------- actions
function Enable-Mod($mod) {
    if ($mod.Problem) { Write-Host "$($mod.Name): cannot enable, $($mod.Problem)." -ForegroundColor Red; return }
    $target = Join-Path $script:gameMods $mod.Name
    if (Test-Path $target) {
        $meta = Read-Meta $target
        if ($null -eq $meta -or $meta.__CODENAME -ne $mod.Name) {
            Write-Host "$target exists but is not '$($mod.Name)'; not touching it." -ForegroundColor Red; return
        }
        $old = Get-ModVersion $target
        Remove-Item $target -Recurse -Force
        Write-Host "  removed installed $($mod.Name) $old"
    }
    Build-Mod $mod.Source $target
    Write-Host "$($mod.Display) $(Get-ModVersion $mod.Source) is now ON." -ForegroundColor Green
}

function Disable-Mod($mod) {
    $target = Join-Path $script:gameMods $mod.Name
    if (-not (Test-Path $target)) { Write-Host "$($mod.Display) was already OFF." -ForegroundColor Green; return }
    $meta = Read-Meta $target
    if ($null -eq $meta -or $meta.__CODENAME -ne $mod.Name) {
        Write-Host "$target exists but is not '$($mod.Name)'; not touching it." -ForegroundColor Red; return
    }
    $old = Get-ModVersion $target
    Remove-Item $target -Recurse -Force
    Write-Host "$($mod.Display) $old is now OFF." -ForegroundColor Green
}

function Show-List([switch]$Numbered) {
    $mods = @(Get-Mods)
    Write-Host ""
    Write-Host "Game: $script:game" -ForegroundColor DarkGray
    Write-Host ""
    $i = 0
    foreach ($m in $mods) {
        $i++
        $prefix = if ($Numbered) { "[$i] " } else { "" }
        if ($m.Problem) {
            Write-Host ("{0}{1,-28} BROKEN    {2}" -f $prefix, $m.Display, $m.Problem) -ForegroundColor Red
            continue
        }
        $state = Get-State $m
        $ver = Get-ModVersion $m.Source
        $note = ''
        $color = 'Gray'
        switch ($state) {
            'ON'       { $color = 'Green' }
            'OUTDATED' { $color = 'Yellow'; $note = "installed $(Get-ModVersion (Join-Path $script:gameMods $m.Name)); mod or settings.lua changed, update it" }
            'CONFLICT' { $color = 'Red'; $note = 'a different folder with this name is in the game, not touching it' }
        }
        Write-Host ("{0}{1,-28} {2,-9} {3,-7} {4}" -f $prefix, $m.Display, $state, $ver, $note) -ForegroundColor $color
    }
    if ($mods.Count -eq 0) { Write-Host "No mods in $modsSrc" -ForegroundColor Yellow }
    # folders in the game's Mods dir that this tool does not manage
    $managed = $mods | ForEach-Object { $_.Name }
    $others = Get-ChildItem $script:gameMods -Directory -ErrorAction SilentlyContinue |
        Where-Object { $managed -notcontains $_.Name } | ForEach-Object { $_.Name }
    if ($others) { Write-Host ""; Write-Host ("Other folders in the game's Mods (not managed here): " + ($others -join ', ')) -ForegroundColor DarkGray }
    Write-Host ""
    return $mods
}

function Update-Mods([string]$only) {
    $n = 0
    foreach ($m in (Get-Mods)) {
        if ($only -and $m.Name -ne $only) { continue }
        if ($m.Problem) { continue }
        if ((Get-State $m) -eq 'OUTDATED') { Enable-Mod $m; $n++ }
    }
    if ($n -eq 0) { Write-Host "Nothing to update." -ForegroundColor Green }
}

function Show-Menu {
    while ($true) {
        Clear-Host
        Write-Host "=== Castle Story Mod Manager ===" -ForegroundColor Cyan
        $mods = @(Show-List -Numbered)
        Write-Host "Type a number to turn that mod ON/OFF, U to update outdated mods, R to refresh, Q to quit."
        $choice = (Read-Host "Choice").Trim()
        if ($choice -match '^[qQ]$') { return }
        if ($choice -match '^[rR]$' -or $choice -eq '') { continue }
        if (Test-GameRunning) { Read-Host "Press Enter" | Out-Null; continue }
        if ($choice -match '^[uU]$') {
            Update-Mods
        } elseif ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $mods.Count) {
            $m = $mods[[int]$choice - 1]
            if ((Get-State $m) -eq 'OFF') { Enable-Mod $m } else { Disable-Mod $m }
        } else {
            Write-Host "Unknown choice '$choice'." -ForegroundColor Yellow
        }
        Read-Host "Press Enter to continue" | Out-Null
    }
}

# ---------------------------------------------------------------- main
$script:game = Find-GameDir
$script:gameMods = Join-Path $script:game 'Info\Lua\Mods'

switch ($Action) {
    'Menu'    { Show-Menu }
    'List'    { Show-List | Out-Null }
    'Enable'  { if (-not $Name) { throw "-Name is required" }; if (Test-GameRunning) { exit 2 }; Enable-Mod (Find-Mod $Name) }
    'Disable' { if (-not $Name) { throw "-Name is required" }; if (Test-GameRunning) { exit 2 }; Disable-Mod (Find-Mod $Name) }
    'Update'  { if (Test-GameRunning) { exit 2 }; Update-Mods $Name }
}
