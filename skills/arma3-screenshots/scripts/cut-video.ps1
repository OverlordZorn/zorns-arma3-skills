<#
.SYNOPSIS
    Cuts a recording into its scenes, at the black pictures between them, and makes a sheet of pictures for each.

.DESCRIPTION
    A scene is what lies between two black parts. What comes before the first or after the last one is dropped.
    Per scene: <name>.gif for the text of a pull request, or <name>.mp4 (H.264, no sound), and <name>-sheet.png,
    30 pictures at a fixed time step, read from left to right and from top to bottom.
    A GIF that gets larger than -MaxMB is made again with fewer pictures per second, then smaller, until it fits.
    Exit code 0: cut. 1: no scene found, not as many as names, or a GIF that doesn't fit.

.EXAMPLE
    .\cut-video.ps1 -Raw C:\repos\my-mod\.hemttout\video\breathvideo\breathvideo-raw.mkv -Names wall,noon,evening
.EXAMPLE
    .\cut-video.ps1 -Raw breathvideo-raw.mkv -Names wall,noon,evening -Only wall -Crop 1900:1069:0:0 -Format both
#>
param(
    [Parameter(Mandatory)] [string] $Raw,
    # One name per scene, in the order of the recording. Default: scene1, scene2 ...
    [string[]] $Names = @(),
    # Cut only these of the names, e.g. again with another -Crop.
    [string[]] $Only = @(),
    [ValidateSet('gif', 'mp4', 'both')] [string] $Format = 'gif',
    # Part of the recording to keep, in its pixels: width:height:x:y. Cut away empty border, so the subject gets larger.
    [ValidatePattern('^(\d+:\d+:\d+:\d+)?$')] [string] $Crop = '',
    # Largest GIF, in MB. GitHub takes pictures up to 10 MB.
    [double] $MaxMB = 10,
    # Default: the folder of the recording.
    [string] $Out = '',
    # MP4: height in pixels, and quality of x264 (lower is better and larger).
    [int] $Height = 720,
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
$Only = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
foreach ($o in $Only) { if ($Names -notcontains $o) { "FAILED: -Only $o is not one of -Names"; exit 1 } }
$cropFilter = if ($Crop) { "crop=$Crop," } else { '' }
# A GIF counts its time in 1/100 s, so only some rates are even. Fewer pictures first, then a smaller one. The slight
# blur takes out noise, which costs the most space; bayer keeps the files far smaller than the other ways to dither.
$gifSteps = @(
    @{ Fps = '20'; Width = 720; Blur = '2:2:6:6'; Bayer = 4 }
    @{ Fps = '100/6'; Width = 720; Blur = '3:3:8:8'; Bayer = 5 }
    @{ Fps = '12.5'; Width = 720; Blur = '3:3:8:8'; Bayer = 5 }
    @{ Fps = '10'; Width = 640; Blur = '3:3:8:8'; Bayer = 5 }
    @{ Fps = '10'; Width = 480; Blur = '3:3:8:8'; Bayer = 5 }
)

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

$tooLarge = $false
for ($i = 0; $i -lt $scenes.Count; $i++) {
    $name = if ($Names) { $Names[$i] } else { "scene$($i + 1)" }
    if ($Only -and $Only -notcontains $name) { continue }
    # a little less at both ends, so that no black picture is left
    $from = $scenes[$i][0] + 0.05; $length = $scenes[$i][1] - $scenes[$i][0] - 0.1
    $cut = @('-ss', $from.ToString('0.000', $inv), '-i', $Raw, '-t', $length.ToString('0.000', $inv), '-an')
    $made = ''
    if ($Format -ne 'gif') {
        $made = Join-Path $Out "$name.mp4"
        Invoke-Ffmpeg ($cut + @('-vf', "${cropFilter}scale=-2:min($Height\,ih):flags=lanczos,format=yuv420p", '-c:v', 'libx264', '-preset', 'slow', '-crf', "$Crf", '-movflags', '+faststart', $made))
        $mb = (Get-Item -LiteralPath $made).Length / 1e6
        [string]::Format($inv, '{0}: {1:0.0} s, {2:0.0} MB', $made, $length, $mb)
        if ($mb -gt 10) { '  NOTE: over 10 MB, GitHub refuses that on a free plan. Shorten the scene, or raise -Crf' }
    }
    if ($Format -ne 'mp4') {
        $made = Join-Path $Out "$name.gif"
        foreach ($s in $gifSteps) {
            Invoke-Ffmpeg ($cut + @('-vf', ("${cropFilter}fps=$($s.Fps),scale=min($($s.Width)\,iw):-2:flags=lanczos,hqdn3d=$($s.Blur),split[a][b];" +
                "[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=$($s.Bayer):diff_mode=rectangle"), $made))
            $mb = (Get-Item -LiteralPath $made).Length / 1e6
            if ($mb -le $MaxMB) { break }
        }
        [string]::Format($inv, '{0}: {1:0.0} s, {2:0.0} MB, {3} px wide at most, {4} pictures/s', $made, $length, $mb, $s.Width, $s.Fps)
        if ($mb -gt $MaxMB) { $tooLarge = $true; "  TOO LARGE: over $($MaxMB.ToString($inv)) MB even in the smallest size. Shorten the scene or use -Crop" }
    }
    $sheet = Join-Path $Out "$name-sheet.png"
    # from the finished file, so that the sheet shows what gets handed over
    Invoke-Ffmpeg @('-i', $made, '-vf', "fps=$((30 / $length).ToString('0.0000', $inv)),scale=480:-2,tile=6x5", '-frames:v', '1', $sheet)
    [string]::Format($inv, '{0}: one picture every {1:0.00} s', $sheet, ($length / 30))
}
if ($tooLarge) { 'FAILED: a GIF is too large, see above'; exit 1 }
exit 0
