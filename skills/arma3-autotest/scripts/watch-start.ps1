<#
.SYNOPSIS
    Watches the start of an Arma test and stops it when it can't work any more.

.DESCRIPTION
    Start it in the background right after tools\autotest.ps1 or tools\mptest-local.ps1 of the same checkout. It finds
    that checkout's own game by its command line and never touches another one.

    Singleplayer: the tests have to start (INIT line in the RPT) within -Minutes after the game's start.
    -Multiplayer: client 1 has to reach Steam, and the server has to hear from it within -Minutes after "START client1".

    If not, it closes the game (multiplayer: client 1). The runner notices that, closes the rest of its own processes and
    gives the verdict FAILED. Exit code 0: started, 1: stopped, 2: no game of this checkout seen within -BuildMinutes.

.EXAMPLE
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod -Multiplayer
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod -Minutes 30      # big modset
#>
param(
    # The checkout or worktree the runner was started in.
    [Parameter(Mandatory = $true)] [string] $Root,
    [switch] $Multiplayer,
    # Give up this many minutes after the start. 0: 2 for singleplayer, 3 for multiplayer.
    [double] $Minutes = 0,
    # Wait this long for the game to appear (the build comes first).
    [double] $BuildMinutes = 10,
    # Only for testing this script.
    [string] $ProcessName = 'arma3_x64',
    [string] $RptDir = (Join-Path $env:LOCALAPPDATA 'Arma 3')
)

$ErrorActionPreference = 'Stop'
if ($Minutes -le 0) { $Minutes = if ($Multiplayer) { 3 } else { 2 } }
$out = (Join-Path (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\') '.hemttout').Replace('/', '\')
$began = (Get-Date).AddMinutes(-1)    # the runner may be a moment ahead

# a running game keeps its RPT open: read it shared
function Read-Shared([string] $file) {
    $stream = New-Object IO.FileStream($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
    $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
    try { $reader.ReadToEnd() } finally { $reader.Dispose() }
}

# this checkout's games: HEMTT passes <root>\.hemttout/dev as a mod, mptest-local.ps1 its run folder as -profiles
function Find-Game([string] $part) {
    Get-CimInstance Win32_Process -Filter "Name = '$ProcessName.exe'" | Where-Object {
        $_.CreationDate -ge $began -and $_.CommandLine -and
        $_.CommandLine.Replace('/', '\').IndexOf("$out\$part", [StringComparison]::OrdinalIgnoreCase) -ge 0
    } | Sort-Object CreationDate | Select-Object -Last 1
}

function Stop-Dead($game, [string] $reason) {
    Write-Host "$(Get-Date -Format HH:mm:ss) STOPPED: $reason - closing pid $($game.ProcessId)"
    Stop-Process -Id $game.ProcessId -Force -ErrorAction SilentlyContinue
    exit 1
}

$part = if ($Multiplayer) { 'mptest-local\' } else { 'dev' }
$deadline = (Get-Date).AddMinutes($BuildMinutes)
while (-not ($game = Find-Game $part)) {
    if ((Get-Date) -gt $deadline) { Write-Host "No game of $Root within $BuildMinutes min"; exit 2 }
    Start-Sleep -Seconds 2
}

if (-not $Multiplayer) {
    $deadline = $game.CreationDate.AddMinutes($Minutes)
    while ($true) {
        $rpt = Get-ChildItem -LiteralPath $RptDir -Filter 'arma3_x64_*.rpt' |
            Where-Object { [Math]::Abs(($_.CreationTime - $game.CreationDate).TotalSeconds) -lt 15 } | Select-Object -First 1
        # '[ INIT  ]' of the autotest framework, '| RUN | INIT |' of the shared one (zt)
        if ($rpt -and (Read-Shared $rpt.FullName) -match '\[ INIT +\]|\| RUN \| INIT \|') { Write-Host "Tests started ($($rpt.Name))"; exit 0 }
        if (-not (Get-Process -Id $game.ProcessId -ErrorAction SilentlyContinue)) { Write-Host 'The game quit before the tests started'; exit 1 }
        if ((Get-Date) -gt $deadline) { Stop-Dead $game "no test started within $Minutes min (popup, broken mission, missing mod?)" }
        Start-Sleep -Seconds 2
    }
}

# the run folder: the newest one, the server is its first process
$run = Get-ChildItem -LiteralPath (Join-Path $out 'mptest-local') -Directory | Sort-Object Name | Select-Object -Last 1
$deadline = $null
while ($true) {
    $client = Find-Game "mptest-local\$($run.Name)\client1"
    if ($client) {
        if (-not $deadline) { $deadline = $client.CreationDate.AddMinutes($Minutes) }
        $rpts = @(Get-ChildItem -LiteralPath (Join-Path $run.FullName 'client1') -Filter '*.rpt' -ErrorAction SilentlyContinue)
        if ($rpts -and (Read-Shared $rpts[0].FullName) -match 'SteamAPI initialization failed') {
            Stop-Dead $client 'client 1 has no Steam (start the runner from the Terminal panel)'
        }
        $server = Get-ChildItem -LiteralPath (Join-Path $run.FullName 'server') -Filter '*.rpt' -ErrorAction SilentlyContinue | Select-Object -First 1
        # the first line about client 1 comes from its own machine
        if ($server -and (Read-Shared $server.FullName) -match '_client1\b') { Write-Host "Client 1 is in the mission ($($run.Name))"; exit 0 }
        if ((Get-Date) -gt $deadline) { Stop-Dead $client "client 1 not in the mission within $Minutes min (playable slot, wrong mod list?)" }
    } elseif (-not (Find-Game "mptest-local\$($run.Name)")) { Write-Host 'The round ended before client 1 was in the mission'; exit 1 }
    Start-Sleep -Seconds 2
}
