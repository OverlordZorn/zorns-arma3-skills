<#
.SYNOPSIS
    Watches the start of an Arma test and stops it when it can't work any more.

.DESCRIPTION
    Start it in the background right after tools\autotest.ps1 or tools\mptest-local.ps1 of the same checkout. It finds
    that checkout's own game by its command line and never touches another one.

    Singleplayer: the mission has to write its first line into the RPT within -Minutes after the game's start. That is
    the INIT line of an autotest, or the first '[<mission>] ...' line of any other mission (a shots mission). The line
    'starting the preview' doesn't count: a game that is paused on the loading screen has it too. The RPT is picked by
    the command line in its header, so another game that starts at the same moment can't be mistaken for this one.
    -Multiplayer: the server has to load the mission and ask for client 1 ("START client1"), client 1 has to reach Steam,
    and the server has to hear from it within -Minutes after its start.

    If not, it closes the game (multiplayer: the process that can't go on). The runner notices that, closes the rest of its own processes and
    gives the verdict FAILED. Exit code 0: started, 1: stopped or quit early, 2: no game of this checkout seen within
    -BuildMinutes.

.EXAMPLE
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod -Multiplayer
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod -Minutes 30      # big modset
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod -Games 2         # a runner that starts two games in a row
    & <skill>\scripts\watch-start.ps1 -Root C:\...\my-mod -Pattern '\[MYTAG\] ready'   # a mission with its own log lines
#>
param(
    # The checkout or worktree the runner was started in.
    [Parameter(Mandatory = $true)] [string] $Root,
    [switch] $Multiplayer,
    # Give up this many minutes after the start. 0: 3. A busy PC loads three times slower (101 s seen).
    [double] $Minutes = 0,
    # Wait this long for the game to appear (the build comes first).
    [double] $BuildMinutes = 10,
    # Singleplayer: regex of the first line that proves the mission runs, instead of the two above.
    [string] $Pattern = '',
    # Singleplayer: the runner starts this many games, one after the other. Each one is watched.
    [int] $Games = 1,
    # Only for testing this script.
    [string] $ProcessName = 'arma3_x64',
    [string] $RptDir = (Join-Path $env:LOCALAPPDATA 'Arma 3')
)

$ErrorActionPreference = 'Stop'
if ($Minutes -le 0) { $Minutes = 3 }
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

# The RPT of this game. Its third line is the game's command line: only a file that names this checkout counts.
# The creation time only narrows the choice, two games can start within the same seconds.
function Find-Rpt($game) {
    Get-ChildItem -LiteralPath $RptDir -Filter '*.rpt' |
        Where-Object { [Math]::Abs(($_.CreationTime - $game.CreationDate).TotalSeconds) -lt 15 } |
        Sort-Object { [Math]::Abs(($_.CreationTime - $game.CreationDate).TotalSeconds) } |
        Where-Object { (Get-Header (Read-Shared $_.FullName)).IndexOf("$out\dev", [StringComparison]::OrdinalIgnoreCase) -ge 0 } |
        Select-Object -First 1
}

function Get-Header([string] $text) { (($text -split '\r?\n', 7 | Select-Object -First 6) -join ' ').Replace('/', '\') }

function Watch-Game($game) {
    $deadline = $game.CreationDate.AddMinutes($Minutes)
    while ($true) {
        # first the process, then the log: a game that quits in between has written its lines by then
        $alive = Get-Process -Id $game.ProcessId -ErrorAction SilentlyContinue
        $rpt = Find-Rpt $game
        if ($rpt) {
            $text = Read-Shared $rpt.FullName
            $sign = $Pattern
            if (-not $sign) {
                # '[ INIT  ]' of the autotest framework, '| RUN | INIT |' of the shared one (zt)
                $sign = '\[ INIT +\]|\| RUN \| INIT \|'
                if ((Get-Header $text) -match '\\missions\\([^\\"]+?)\.[^\\".]+\\mission\.sqm') {
                    $sign += "|\[$([regex]::Escape($Matches[1]))\] (?!starting the preview)"
                }
            }
            if ($text -match $sign) { Write-Host "Started ($($rpt.Name))"; return }
        }
        if (-not $alive) { Write-Host 'The game quit before the mission wrote a line'; exit 1 }
        if ((Get-Date) -gt $deadline) {
            Stop-Dead $game "the mission wrote no line within $Minutes min (popup, paused without -noPause, broken mission, missing mod?)"
        }
        Start-Sleep -Seconds 2
    }
}

if (-not $Multiplayer) {
    for ($i = 1; $true; $i++) {
        Watch-Game $game
        if ($i -ge $Games) { exit 0 }
        Wait-Process -Id $game.ProcessId -ErrorAction SilentlyContinue
        $began = $game.CreationDate.AddSeconds(1)
        $deadline = (Get-Date).AddMinutes($BuildMinutes)
        while (-not ($game = Find-Game $part)) {
            if ((Get-Date) -gt $deadline) { Write-Host "Game $($i + 1) of $Games did not start within $BuildMinutes min"; exit 2 }
            Start-Sleep -Seconds 2
        }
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
    } else {
        $srv = Find-Game "mptest-local\$($run.Name)\server"
        if (-not $srv) { Write-Host 'The round ended before client 1 was in the mission'; exit 1 }
        $log = Get-ChildItem -LiteralPath (Join-Path $run.FullName 'server') -Filter '*.rpt' -ErrorAction SilentlyContinue | Select-Object -First 1
        # logged over and over while the server waits for a mission it can't load, once in every healthy round too
        if ($log -and [regex]::Matches((Read-Shared $log.FullName), 'You cannot play/edit this mission').Count -ge 3) {
            Stop-Dead $srv 'the server cannot load the mission, an addon is missing (wrong build or branch?)'
        }
        # normal is 20 to 80 s
        if ((Get-Date) -gt $srv.CreationDate.AddMinutes($Minutes + 2)) {
            Stop-Dead $srv "the server didn't ask for client 1 within $($Minutes + 2) min"
        }
    }
    Start-Sleep -Seconds 2
}
