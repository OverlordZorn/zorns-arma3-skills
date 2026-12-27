<#
.SYNOPSIS
    Cuts a recording into its scenes, at the black pictures between them, and makes a sheet of pictures for each.

.DESCRIPTION
    A scene is what lies between two black parts. What comes before the first or after the last one is dropped.
    Per scene: <name>.mp4 (H.264, no sound, plays in a GitHub pull request) and <name>-sheet.png, 30 pictures at a fixed
    time step, read from left to right and from top to bottom.
    Exit code 0: cut. 1: no scene found, or not as many as names.

.EXAMPLE
    .\cut-video.ps1 -Raw C:\repos\my-mod\.hemttout\video\breathvideo\breathvideo-raw.mkv -Names wall,noon,evening
#>
param(
    [Parameter(Mandatory)] [string] $Raw,
    # One name per scene, in the order of the recording. Default: scene1, scene2 ...
    [string[]] $Names = @(),
    # Default: the folder of the recording.
    [string] $Out = '',
    [int] $Height = 720,
    # Quality of x264: lower is better and larger.
    [int] $Crf = 19,
    # How dark a pixel has to be to count as black, 0 to 1. Lower it when a night scene is taken for a break.
    [double] $Black = 0.05,
    # Shorter parts are no scenes.
    [double] $MinSeconds = 0.5
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$Raw = (Resolve-Path -LiteralPath $Raw).Path
if (-not $Out) { $Out = Split-Path $Raw }
$null = New-Item -ItemType Directory -Force $Out
# "-File" hands a list over as one string
$Names = @($Names | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

function Invoke-Ffmpeg([string[]] $arguments) {
    $ErrorActionPreference = 'Continue'
    & ffmpeg -hide_banner -loglevel error -nostdin -y @arguments
    if ($LASTEXITCODE -ne 0) { throw "ffmpeg failed ($LASTEXITCODE)" }
}

# every black part of 0.2 s or more, as lines lavfi.black_start=<s> and lavfi.black_end=<s>
$found = Invoke-Ffmpeg @('-i', $Raw, '-an', '-vf', "blackdetect=d=0.2:pix_th=$($Black.ToString($inv)),metadata=print:file=-", '-f', 'null', '-')
$scenes = @(); $from = $null
foreach ($line in $found) {
    if ($line -match 'lavfi\.black_end=([\d.]+)') { $from = [double]::Parse($Matches[1], $inv) }
    elseif ($line -match 'lavfi\.black_start=([\d.]+)' -and $null -ne $from) {
        $to = [double]::Parse($Matches[1], $inv)
        if ($to - $from -ge $MinSeconds) { $scenes += , @($from, $to) }
        $from = $null
    }
}
if (-not $scenes) { 'FAILED: no scene between two black parts. Look at the recording, and at -Black'; exit 1 }
if ($Names -and $Names.Count -ne $scenes.Count) {
    "FAILED: $($scenes.Count) scenes, but $($Names.Count) names"
    $scenes | ForEach-Object { [string]::Format($inv, '  {0:0.00} to {1:0.00} s', $_[0], $_[1]) }
    exit 1
}

for ($i = 0; $i -lt $scenes.Count; $i++) {
    $name = if ($Names) { $Names[$i] } else { "scene$($i + 1)" }
    # a little less at both ends, so that no black picture is left
    $at = $scenes[$i][0] + 0.05; $length = $scenes[$i][1] - $scenes[$i][0] - 0.1
    $mp4 = Join-Path $Out "$name.mp4"; $sheet = Join-Path $Out "$name-sheet.png"
    Invoke-Ffmpeg @('-ss', $at.ToString('0.000', $inv), '-i', $Raw, '-t', $length.ToString('0.000', $inv), '-an', '-vf', "scale=-2:${Height}:flags=lanczos,format=yuv420p",
        '-c:v', 'libx264', '-preset', 'slow', '-crf', "$Crf", '-movflags', '+faststart', $mp4)
    Invoke-Ffmpeg @('-i', $mp4, '-vf', "fps=$((30 / $length).ToString('0.0000', $inv)),scale=480:-2,tile=6x5", '-frames:v', '1', $sheet)
    $mb = (Get-Item -LiteralPath $mp4).Length / 1MB
    [string]::Format($inv, '{0}: {1:0.0} s, {2:0.0} MB, sheet: one picture every {3:0.00} s', $mp4, $length, $mb, ($length / 30))
    if ($mb -gt 10) { '  NOTE: over 10 MB, GitHub refuses that on a free plan. Shorten the scene, or raise -Crf' }
}
exit 0
