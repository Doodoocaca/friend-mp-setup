# VODKA Multiplayer setup (FasterMP / SixM).
#
# Run it by pasting this one line into PowerShell:
#   irm https://raw.githubusercontent.com/Doodoocaca/friend-mp-setup/main/install.ps1 | iex
#
# What it does:
#   - finds the VODKA you installed with VODKA-Setup.exe (single player) and copies the program
#     (not your saves) to %LOCALAPPDATA%\VODKA-Multiplayer
#   - gives the copy its OWN save folder, so multiplayer never touches your story save
#   - lets the copy use the SAME shader cache as single player (no second 20 GB)
#   - installs FasterMP into the copy only; your single-player VODKA stays mod-free
#   - puts a "VODKA Multiplayer" shortcut on your desktop
# Running it again repairs the copy. It never deletes saves.
#
# Windows PowerShell 5.1 compatible, ASCII only. Run through "iex", so no "exit" anywhere:
# that would close the PowerShell window.

& {
try {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Repo = 'Doodoocaca/friend-mp-setup'
$Mp = Join-Path $env:LOCALAPPDATA 'VODKA-Multiplayer'

function Say([string]$Text) { Write-Host $Text }
function Good([string]$Text) { Write-Host $Text -ForegroundColor Green }
function Warn([string]$Text) { Write-Host $Text -ForegroundColor Yellow }

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding $false))
}

function Get-Prop($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return $p.Value }
    return $null
}

function Set-Prop($Object, [string]$Name, $Value) {
    $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
}

function Test-VodkaRunning {
    foreach ($name in 'vodka', 'vodka-launcher') {
        if (Get-Process -Name $name -ErrorAction SilentlyContinue) { return $true }
    }
    return $false
}

# --- 1. Find the single-player VODKA -------------------------------------------------------
function Find-SinglePlayer {
    $candidates = @()
    foreach ($key in 'HKCU:\Software\VODKA', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\VODKA') {
        $item = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
        if ($item) {
            foreach ($field in 'InstallDir', 'InstallLocation') {
                $v = Get-Prop $item $field
                if ($v) { $candidates += $v.Trim('"') }
            }
        }
    }
    $candidates += (Join-Path $env:LOCALAPPDATA 'VODKA')
    $desktop = [Environment]::GetFolderPath('Desktop')
    $lnk = Join-Path $desktop 'VODKA.lnk'
    if (Test-Path -LiteralPath $lnk) {
        $target = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath
        if ($target) { $candidates += (Split-Path -Parent $target) }
    }
    foreach ($dir in $candidates) {
        if (-not $dir) { continue }
        $full = [IO.Path]::GetFullPath($dir)
        if ($full.TrimEnd('\') -ieq $Mp.TrimEnd('\')) { continue }
        if ((Test-Path -LiteralPath (Join-Path $full 'vodka.exe')) -and
            (Test-Path -LiteralPath (Join-Path $full 'vodka-launcher.exe'))) {
            return $full
        }
    }
    return $null
}

# The single-player launcher's settings: beside it when portable, else %APPDATA%\app.skuza.vodka.
function Find-SinglePlayerConfig([string]$SpDir) {
    foreach ($p in (Join-Path $SpDir 'launcher-config.json'),
                   (Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json')) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return $null
}

Say ''
Say '=== VODKA Multiplayer setup ==='
Say ''

if (Test-VodkaRunning) {
    throw 'VODKA is open. Close the game and the VODKA launcher, then paste the line again.'
}

$Sp = Find-SinglePlayer
if (-not $Sp) {
    throw ('Could not find your VODKA install. Install VODKA with VODKA-Setup.exe first, ' +
           'start it once, then paste the line again.')
}
Say "Single-player VODKA: $Sp"

$spConfigPath = Find-SinglePlayerConfig $Sp
if (-not $spConfigPath) {
    throw ('VODKA has no settings yet. Open VODKA once, choose your game folder and play ' +
           'single player once, then paste the line again.')
}
$spConfig = Get-Content -LiteralPath $spConfigPath -Raw | ConvertFrom-Json
$spPaths = Get-Prop $spConfig 'paths'
$gameDir = Get-Prop $spPaths 'gameDir'
$spData = Get-Prop $spPaths 'dataDir'
$spCache = Get-Prop $spPaths 'cacheDir'
if (-not $gameDir) {
    throw 'VODKA does not know your game folder yet. Open VODKA, choose it on the Play page, then paste the line again.'
}
if (-not $spCache) {
    # The launcher's own default when nothing was saved.
    $spCache = Join-Path (Split-Path -Parent $spConfigPath) 'cache'
}
Say "Game folder:         $gameDir"
Say "Shader cache:        $spCache (shared)"

# --- 2. Keep single player mod-free --------------------------------------------------------
$spMods = Join-Path $Sp 'mods'
$stray = @(Get-ChildItem -LiteralPath $spMods -Filter 'sixm*.dll' -ErrorAction SilentlyContinue)
if ($stray.Count -gt 0) {
    $parked = Join-Path $Sp 'mods-moved-by-multiplayer-setup'
    New-Item -ItemType Directory -Force -Path $parked | Out-Null
    foreach ($f in $stray) { Move-Item -LiteralPath $f.FullName -Destination $parked -Force }
    Warn "FasterMP was in your single-player mods folder. Moved it to $parked"
}
$spExtraMods = Get-Prop $spPaths 'modsDir'
if ($spExtraMods -and (Get-ChildItem -LiteralPath $spExtraMods -Filter 'sixm*.dll' -ErrorAction SilentlyContinue)) {
    Warn "Single player also loads mods from $spExtraMods and FasterMP is in there. Remove it from there by hand."
}

# --- 3. Copy the VODKA program (no saves, no cache, no mods) --------------------------------
Say ''
Say "Copying VODKA to $Mp ..."
New-Item -ItemType Directory -Force -Path $Mp | Out-Null
$skip = @('data', 'cache', 'mods', 'launcher-config.json', 'Uninstall.exe', '.vodka-install.lock',
          'vodka-portable.txt', 'mods-moved-by-multiplayer-setup')
foreach ($item in Get-ChildItem -LiteralPath $Sp -Force) {
    if ($skip -contains $item.Name) { continue }
    if ($item.Name -like '*.old') { continue }
    Copy-Item -LiteralPath $item.FullName -Destination $Mp -Recurse -Force
}
# Portable mode: this copy keeps its launcher settings beside itself instead of sharing
# the single-player launcher's settings.
Write-Utf8NoBom (Join-Path $Mp 'vodka-portable.txt') ''
New-Item -ItemType Directory -Force -Path (Join-Path $Mp 'mods') | Out-Null

# --- 4. Own save folder ---------------------------------------------------------------------
$mpData = Join-Path $Mp 'data'
New-Item -ItemType Directory -Force -Path (Join-Path $mpData '7952987A') | Out-Null
# Same in-game options (graphics, audio, controls) as single player, but no saves.
if ($spData) {
    $spSettings = Join-Path $spData '7952987A\settings.ini'
    $mpSettings = Join-Path $mpData '7952987A\settings.ini'
    if ((Test-Path -LiteralPath $spSettings) -and -not (Test-Path -LiteralPath $mpSettings)) {
        Copy-Item -LiteralPath $spSettings -Destination $mpSettings
    }
}

# --- 5. Launcher settings for the copy ------------------------------------------------------
$mpConfigPath = Join-Path $Mp 'launcher-config.json'
if (Test-Path -LiteralPath $mpConfigPath) {
    # Repair run: keep his multiplayer settings, only fix the folders.
    $mpConfig = Get-Content -LiteralPath $mpConfigPath -Raw | ConvertFrom-Json
} else {
    # First run: start from his single-player launcher settings (graphics, controls...).
    $mpConfig = Get-Content -LiteralPath $spConfigPath -Raw | ConvertFrom-Json
}
$paths = Get-Prop $mpConfig 'paths'
if ($null -eq $paths) { $paths = New-Object PSObject; Set-Prop $mpConfig 'paths' $paths }
Set-Prop $paths 'gameDir' $gameDir
Set-Prop $paths 'larpExe' (Join-Path $Mp 'vodka.exe')
Set-Prop $paths 'dataDir' $mpData
Set-Prop $paths 'cacheDir' $spCache
Set-Prop $paths 'shaderReplace' (Join-Path $Mp 'shader-replace')
Set-Prop $paths 'modsDir' ''
# Single player's key bindings file (if it has one) is shared on purpose: same controls.
$launch = Get-Prop $mpConfig 'launch'
if ($launch -and (Get-Prop $launch 'mfgUnlocker')) { Set-Prop $launch 'mfgUnlocker' '' }
$json = ConvertTo-Json -InputObject $mpConfig -Depth 64
$null = $json | ConvertFrom-Json   # must still parse
Write-Utf8NoBom $mpConfigPath $json

# --- 6. Multiplayer start script + FasterMP ---------------------------------------------------
$play = Join-Path $Mp 'play-multiplayer.ps1'
$api = "https://api.github.com/repos/$Repo/contents/play-multiplayer.ps1"
$headers = @{ 'Accept' = 'application/vnd.github.raw'; 'User-Agent' = 'friend-mp-setup' }
$script = (Invoke-WebRequest -UseBasicParsing -Uri $api -Headers $headers -TimeoutSec 60).Content
if ($script -is [byte[]]) { $script = [Text.Encoding]::UTF8.GetString($script) }
$null = [scriptblock]::Create($script)   # refuse a broken download
Write-Utf8NoBom $play $script

Say ''
Say 'Installing FasterMP ...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $play -UpdateOnly
if ($LASTEXITCODE -ne 0) { throw 'Installing FasterMP failed (see above). Paste the line again to retry.' }

# --- 7. Desktop shortcut ----------------------------------------------------------------------
$desktop = [Environment]::GetFolderPath('Desktop')
$shell = New-Object -ComObject WScript.Shell
$lnk = $shell.CreateShortcut((Join-Path $desktop 'VODKA Multiplayer.lnk'))
$lnk.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$play`""
$lnk.WorkingDirectory = $Mp
$lnk.IconLocation = (Join-Path $Mp 'vodka-launcher.exe') + ',0'
$lnk.Description = 'VODKA with FasterMP multiplayer (separate saves)'
$lnk.Save()

Say ''
Good 'Done!'
Good '  "VODKA"             = single player, your story save, no mods'
Good '  "VODKA Multiplayer" = FasterMP, its own saves, updates itself'
Say  'Only one of them can be open at a time.'
Say  'If the multiplayer launcher offers to import saves, choose No.'
Say ''
} catch {
    Write-Host ''
    Write-Host ('Setup stopped: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Your story save was not touched. Fix the problem above and paste the line again.' -ForegroundColor Red
}
}
