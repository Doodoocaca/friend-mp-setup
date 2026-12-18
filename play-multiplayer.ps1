# Starts VODKA Multiplayer: brings FasterMP (SixM) to the build current.json picks, then
# opens the multiplayer VODKA launcher and starts the game.
# The "VODKA Multiplayer" desktop shortcut runs this. install.ps1 puts it in
# %LOCALAPPDATA%\VODKA-Multiplayer. -UpdateOnly installs/updates FasterMP without starting.
# After starting, a hidden copy of this script (-Watch) waits for the multiplayer game to exit and
# then closes the multiplayer launcher window: only one VODKA launcher can be open per user, so a
# leftover multiplayer window would come up when he next opens his normal (single-player) VODKA.
#
# Never blocks playing: without internet it starts with the FasterMP it already has.
# Windows PowerShell 5.1 compatible, ASCII only.

param([switch]$UpdateOnly, [switch]$Watch)

$ScriptVersion = 1
$Repo = 'Doodoocaca/friend-mp-setup'
$SixmRepo = 'traidy2222/sixm'
$SixmFiles = @('sixm.dll', 'sixm_host.dll')
$NoUpdateMarker = 'Created by VODKA Multiplayer: FasterMP updates come from current.json.'

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Mp = $PSScriptRoot
$Mods = Join-Path $Mp 'mods'
$StateFile = Join-Path $Mp 'multiplayer-state.json'
$SixmData = Join-Path $env:LOCALAPPDATA 'larp\mods-data\sixm'
$NoUpdate = Join-Path $SixmData 'no-update.txt'
$Headers = @{ 'User-Agent' = 'friend-mp-setup' }

function Say([string]$Text) { Write-Host $Text }
function Warn([string]$Text) { Write-Host $Text -ForegroundColor Yellow }
function Stop-With([string]$Text) {
    Write-Host ''
    Write-Host $Text -ForegroundColor Red
    Write-Host ''
    Read-Host 'Press Enter to close' | Out-Null
    exit 1
}

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding $false))
}

function Get-Prop($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return $p.Value }
    return $null
}

# Get-FileHash can be missing in Windows PowerShell when PowerShell 7 modules shadow it.
function Get-Sha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { $bytes = $sha.ComputeHash($stream) } finally { $stream.Dispose(); $sha.Dispose() }
    return ([BitConverter]::ToString($bytes) -replace '-', '').ToLowerInvariant()
}

function Get-Text([string]$Uri, [hashtable]$Extra) {
    $h = $Headers.Clone()
    if ($Extra) { foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] } }
    $content = (Invoke-WebRequest -UseBasicParsing -Uri $Uri -Headers $h -TimeoutSec 20).Content
    if ($content -is [byte[]]) { $content = [Text.Encoding]::UTF8.GetString($content) }
    return $content
}

# Our repo's file, read through the API: raw.githubusercontent.com can serve a copy that is
# a few minutes old right after a push.
function Get-RepoFile([string]$Name) {
    return Get-Text "https://api.github.com/repos/$Repo/contents/$Name" @{ 'Accept' = 'application/vnd.github.raw' }
}

function Install-File([string]$Url, [string]$Sha256, [string]$Dest) {
    $Sha256 = $Sha256.ToLowerInvariant()
    if ((Get-Sha256 $Dest) -eq $Sha256) { return $false }
    $tmp = "$Dest.download"
    Invoke-WebRequest -UseBasicParsing -Uri $Url -Headers $Headers -OutFile $tmp -TimeoutSec 600
    $got = Get-Sha256 $tmp
    if ($got -ne $Sha256) {
        Remove-Item -LiteralPath $tmp -Force
        throw "Download of $(Split-Path -Leaf $Dest) was damaged (checksum mismatch). Try again."
    }
    Move-Item -LiteralPath $tmp -Destination $Dest -Force
    return $true
}

function Read-State {
    if (Test-Path -LiteralPath $StateFile) {
        try { return Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json } catch { }
    }
    return $null
}

function Save-State([string]$Mode, [string]$Build) {
    $json = ConvertTo-Json -InputObject ([ordered]@{ mode = $Mode; build = $Build })
    Write-Utf8NoBom $StateFile $json
}

# SixM updates itself from the official releases unless no-update.txt exists.
function Set-SelfUpdate([bool]$On) {
    if ($On) {
        if (Test-Path -LiteralPath $NoUpdate) {
            $text = Get-Content -LiteralPath $NoUpdate -Raw
            if ($text -and $text.Trim() -eq $NoUpdateMarker) { Remove-Item -LiteralPath $NoUpdate -Force }
        }
    } else {
        New-Item -ItemType Directory -Force -Path $SixmData | Out-Null
        Write-Utf8NoBom $NoUpdate $NoUpdateMarker
    }
}

function Sync-Official {
    $release = Get-Text "https://api.github.com/repos/$SixmRepo/releases/latest" | ConvertFrom-Json
    $assets = @($release.assets)
    $sums = $null
    $changed = $false
    foreach ($name in $SixmFiles) {
        $asset = $assets | Where-Object { $_.name -eq $name } | Select-Object -First 1
        if (-not $asset) { throw "The official FasterMP release $($release.tag_name) has no $name." }
        $sha = ''
        $digest = Get-Prop $asset 'digest'
        if ($digest -and $digest.StartsWith('sha256:')) { $sha = $digest.Substring(7) }
        if (-not $sha) {
            if ($null -eq $sums) {
                $sumAsset = $assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' } | Select-Object -First 1
                if (-not $sumAsset) { throw "Can't check the official FasterMP download (no checksums)." }
                $sums = Get-Text $sumAsset.browser_download_url
            }
            foreach ($line in ($sums -split "`n")) {
                $parts = $line.Trim() -split '\s+\*?'
                if ($parts.Count -ge 2 -and $parts[-1] -eq $name) { $sha = $parts[0] }
            }
            if (-not $sha) { throw "Can't check the official FasterMP download ($name not in checksums)." }
        }
        if (Install-File $asset.browser_download_url $sha (Join-Path $Mods $name)) { $changed = $true }
    }
    Set-SelfUpdate $true
    Save-State 'official' $release.tag_name
    if ($changed) { Say "FasterMP updated to the official $($release.tag_name)." }
    else { Say "FasterMP: official $($release.tag_name) (up to date)." }
}

function Sync-Custom($Sixm) {
    $build = [string](Get-Prop $Sixm 'build')
    $files = @(Get-Prop $Sixm 'files')
    if ($files.Count -eq 0) { throw 'current.json names a custom FasterMP build without files.' }
    # Stop SixM's own updater first, so it can't replace the build we pick.
    Set-SelfUpdate $false
    $changed = $false
    $wanted = @()
    foreach ($f in $files) {
        $name = [string]$f.name
        if ($name -notmatch '^[A-Za-z0-9_.-]+\.dll$') { throw "current.json has a bad file name: $name" }
        $wanted += $name
        if (Install-File ([string]$f.url) ([string]$f.sha256) (Join-Path $Mods $name)) { $changed = $true }
    }
    # A custom build without a separate host (sixm.dll carries it): drop an old official one.
    foreach ($name in $SixmFiles) {
        $path = Join-Path $Mods $name
        if (($wanted -notcontains $name) -and (Test-Path -LiteralPath $path)) {
            Remove-Item -LiteralPath $path -Force
            $changed = $true
        }
    }
    Save-State 'custom' $build
    if ($changed) { Say "FasterMP updated to build $build." }
    else { Say "FasterMP: build $build (up to date)." }
}

function Get-MpProcess([string]$Name) {
    return @(Get-Process -Name $Name -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($Mp + '\', [StringComparison]::OrdinalIgnoreCase) })
}

# Runs hidden. Waits while the multiplayer launcher is open; once a multiplayer game has run and
# exited, closes that launcher. If he closes the launcher himself, there's nothing left to do.
function Watch-Launcher {
    $sawGame = $false
    $goneSince = $null
    # The launcher was only just started: give it time to show up.
    for ($i = 0; $i -lt 30 -and (Get-MpProcess 'vodka-launcher').Count -eq 0; $i++) { Start-Sleep -Seconds 2 }
    while ((Get-MpProcess 'vodka-launcher').Count -gt 0) {
        if ((Get-MpProcess 'vodka').Count -gt 0) {
            $sawGame = $true
            $goneSince = $null
        } elseif ($sawGame) {
            # Grace: the launcher may run vodka.exe once to prepare shaders, then again to play.
            if ($null -eq $goneSince) { $goneSince = Get-Date }
            elseif (((Get-Date) - $goneSince).TotalSeconds -ge 30) { break }
        }
        Start-Sleep -Seconds 3
    }
    $launchers = Get-MpProcess 'vodka-launcher'
    if ($launchers.Count -eq 0) { return }
    # Ask the window to close, like clicking X.
    foreach ($p in $launchers) { $null = $p.CloseMainWindow() }
    Start-Sleep -Seconds 15
    # Still open (e.g. closing to the tray): end it, but never while a game is running again.
    if ((Get-MpProcess 'vodka').Count -eq 0) {
        Get-MpProcess 'vodka-launcher' | Stop-Process -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------------------------------------
if ($Watch) {
    try { Watch-Launcher } catch { }
    exit 0
}

Say '=== VODKA Multiplayer ==='

if (-not (Test-Path -LiteralPath (Join-Path $Mp 'vodka-launcher.exe'))) {
    Stop-With 'This script must stay in the VODKA-Multiplayer folder. Run the setup line again.'
}
New-Item -ItemType Directory -Force -Path $Mods | Out-Null

if (-not $UpdateOnly) {
    # Only one VODKA at a time: the other one shares the shader cache and its launcher would
    # take this start request.
    $others = @(Get-Process -Name 'vodka', 'vodka-launcher' -ErrorAction SilentlyContinue |
        Where-Object { -not $_.Path -or -not $_.Path.StartsWith($Mp + '\', [StringComparison]::OrdinalIgnoreCase) })
    if ($others.Count -gt 0) {
        Stop-With 'Single-player VODKA is open. Close the game and the VODKA launcher, then start VODKA Multiplayer again.'
    }
    if ((Get-MpProcess 'vodka').Count -gt 0) {
        Say 'VODKA Multiplayer is already running.'
        Start-Sleep -Seconds 3
        exit 0
    }
}

$manifest = $null
try {
    $manifest = Get-RepoFile 'current.json' | ConvertFrom-Json
} catch {
    Warn "Couldn't check for FasterMP updates ($($_.Exception.Message))."
}

# A newer version of this script: replace it and start again.
if ($manifest -and [int](Get-Prop $manifest 'script') -gt $ScriptVersion) {
    try {
        $new = Get-RepoFile 'play-multiplayer.ps1'
        $null = [scriptblock]::Create($new)
        Write-Utf8NoBom $PSCommandPath $new
        Say 'Updated the multiplayer start script.'
        $rest = @()
        if ($UpdateOnly) { $rest += '-UpdateOnly' }
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath @rest
        exit $LASTEXITCODE
    } catch {
        Warn "Couldn't update the start script ($($_.Exception.Message)). Going on with this one."
    }
}

$haveSixm = Test-Path -LiteralPath (Join-Path $Mods 'sixm.dll')
if ($manifest) {
    try {
        $sixm = Get-Prop $manifest 'sixm'
        if ($sixm -is [string] -and $sixm -eq 'official') { Sync-Official }
        elseif ($sixm -and -not ($sixm -is [string])) { Sync-Custom $sixm }
        else { throw "current.json has an unknown 'sixm' value." }
        $haveSixm = $true
    } catch {
        if (-not $haveSixm) { Stop-With "Couldn't install FasterMP: $($_.Exception.Message)" }
        Warn "Couldn't update FasterMP ($($_.Exception.Message)). Starting with the build you have."
    }
    $note = Get-Prop $manifest 'note'
    if ($note) { Write-Host $note -ForegroundColor Cyan }
} elseif (-not $haveSixm) {
    Stop-With "FasterMP isn't installed yet and there's no internet connection. Try again when you're online."
} else {
    $state = Read-State
    if ($state) { Say "Starting with FasterMP $($state.build)." }
}

if ($UpdateOnly) { exit 0 }

# The launcher hands these to the game; make sure nothing on this PC overrides our mods folder.
Remove-Item Env:LARP_MODS_DIR, Env:LARP_NO_MODS -ErrorAction SilentlyContinue
Say 'Starting VODKA Multiplayer ...'
Start-Process -FilePath (Join-Path $Mp 'vodka-launcher.exe') -ArgumentList '--play' -WorkingDirectory $Mp
# One watcher is enough; an older one from a previous start may still be waiting.
$watching = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and
        $_.CommandLine.Contains($PSCommandPath) -and $_.CommandLine.Contains('-Watch') })
if ($watching.Count -eq 0) {
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Watch')
}
Start-Sleep -Seconds 2
exit 0
