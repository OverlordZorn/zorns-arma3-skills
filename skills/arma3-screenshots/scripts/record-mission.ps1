<#
.SYNOPSIS
    Launches a mission with hemtt and records the game's picture while its scenes play.

.DESCRIPTION
    Arma has to be in front the whole time, so nobody can use the PC during the run. The recording takes what is on the
    screen, also a window or a notification on top of the game: look at the pictures before you hand anything on.

    The mission controls the recording with two lines in the RPT:
      [<Mission>] ready      the screen is black, the scenes start in 5 s: the recording starts
      [<Mission>] recorded   the last scene is over, the screen is black again: the recording stops
    and quits the game by itself afterwards. A tag before it is fine: [mymod][<Mission>] ready.

    The recording also stops when the game loses the focus or quits, and after -MaxSeconds.

    Result: <Out>\<Mission>-raw.mkv and <Mission>.rpt. Cut it with cut-video.ps1.
    Exit code 0: recorded. 1: failed or not usable, the reason is in the last line. 2: not started, the PC is busy.

.EXAMPLE
    .\record-mission.ps1 -Mission breathvideo -Root C:\repos\my-mod
.EXAMPLE
    .\record-mission.ps1 -Mission breathvideo -Root C:\repos\my-mod -Modset ace -HemttArgs '-b -F' -RemoveLink
#>
param(
    # The launch profile of the mission in .hemtt\launch.toml, chained last.
    [Parameter(Mandatory)] [string] $Mission,
    # The checkout to launch.
    [string] $Root = '.',
    # The launch profiles before it, separated by spaces.
    [string] $Modset = 'default',
    # More options for hemtt launch, e.g. '-b -F' (binarize, no file patching).
    [string] $HemttArgs = '',
    # Folder for the recording and the logs. Default: .hemttout\video\<Mission> of the checkout.
    [string] $Out = '',
    # Regular expressions for the RPT lines that start and stop the recording.
    [string] $StartPattern = '',
    [string] $StopPattern = '',
    # Stop recording after this time, when the stop line doesn't come.
    [int] $MaxSeconds = 120,
    # Close the game after this time, counted from the launch, build included.
    [double] $MaxMinutes = 14,
    [int] $Fps = 60,
    # The largest part with this ratio in the middle of the window is recorded.
    [double] $Aspect = 16 / 9,
    # ddagrab's number of the screen that shows the game. 0 is normally the primary one.
    [int] $Screen = 0,
    # Delete the link <Arma 3>\<mainprefix>\<prefix> after the run, if it points to this checkout.
    [switch] $RemoveLink,
    # Don't check for a loaded Ollama model.
    [switch] $NoGpuCheck,
    [string] $ProcessName = 'arma3_x64',
    [string] $RptDir = "$env:LOCALAPPDATA\Arma 3"
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\')
if (-not $Out) { $Out = Join-Path $Root ".hemttout\video\$Mission" }
if (-not $StartPattern) { $StartPattern = "\[$([regex]::Escape($Mission))\] ready" }
if (-not $StopPattern) { $StopPattern = "\[$([regex]::Escape($Mission))\] recorded" }
foreach ($tool in 'hemtt', 'ffmpeg') { if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { "FAILED: $tool is not on the path"; exit 1 } }
$launchToml = Join-Path $Root '.hemtt\launch.toml'
if (-not (Test-Path -LiteralPath $launchToml) -or -not (Select-String -LiteralPath $launchToml -Pattern "^\s*\[$([regex]::Escape($Mission))\]" -Quiet)) { "FAILED: no profile [$Mission] in $launchToml"; exit 1 }

# ---- one game at a time, and the GPU has to be free
if (Get-Process $ProcessName -ErrorAction SilentlyContinue) { 'BUSY: Arma is already running, nothing started'; exit 2 }
if (-not $NoGpuCheck -and (Get-Command ollama -ErrorAction SilentlyContinue)) {
    # a stopped Ollama writes to stderr only
    $ErrorActionPreference = 'Continue'
    $models = @(& ollama ps 2>$null | Select-Object -Skip 1 | Where-Object { "$_".Trim() })
    $ErrorActionPreference = 'Stop'
    if ($models) { "BUSY: a local Ollama model is loaded and holds the GPU, nothing started: $(("$($models[0])" -split '\s+')[0])"; exit 2 }
}

$null = New-Item -ItemType Directory -Force $Out
$Out = (Resolve-Path -LiteralPath $Out).Path
$raw = Join-Path $Out "$Mission-raw.mkv"
# an old recording must not pass for the new one
if (Test-Path -LiteralPath $raw) { Remove-Item -LiteralPath $raw }

Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class GameWindow {
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool on);
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] struct PT { public int X, Y; }
  [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h, ref PT p);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  // x, y, width, height of the picture without the window frame, in screen pixels
  public static int[] Client(IntPtr h) { RECT r; GetClientRect(h, out r); PT p = new PT(); ClientToScreen(h, ref p); return new int[] { p.X, p.Y, r.R, r.B }; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
  public static string FrontClass() { var s = new System.Text.StringBuilder(256); GetClassName(GetForegroundWindow(), s, 256); return s.ToString(); }
  public static uint FrontPid() { uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p); return p; }
  public static void Raise(IntPtr h) {
    uint p; uint other = GetWindowThreadProcessId(GetForegroundWindow(), out p); uint me = GetCurrentThreadId();
    AttachThreadInput(me, other, true); BringWindowToTop(h); SetForegroundWindow(h); AttachThreadInput(me, other, false);
  }
}
'@
[void][GameWindow]::SetProcessDPIAware()

# ---- the encoder: NVIDIA's costs the game next to nothing, x264 works everywhere but takes CPU time
$ErrorActionPreference = 'Continue'
& ffmpeg -hide_banner -loglevel quiet -f lavfi -i color=black:size=1280x720:rate=60 -frames:v 2 -c:v h264_nvenc -f null - 2>$null
$nvenc = $LASTEXITCODE -eq 0
$ErrorActionPreference = 'Stop'
$encoder = if ($nvenc) { '-c:v h264_nvenc -preset p5 -rc constqp -qp 14' } else { '-vf hwdownload,format=bgra,format=yuv420p -c:v libx264 -preset ultrafast -crf 14' }
"encoder: $(if ($nvenc) { 'h264_nvenc' } else { 'libx264 (no NVIDIA encoder), check the recording for dropped frames' })"

# hemtt passes this checkout's .hemttout\dev to the game: its command line and the RPT's header name it
$dev = Join-Path $Root '.hemttout\dev'
function Test-Own([string] $text) { $text.Replace('/', '\').IndexOf($dev, [StringComparison]::OrdinalIgnoreCase) -ge 0 }
function Find-Rpt { Get-ChildItem $RptDir -Filter '*.rpt' | Where-Object { $_.LastWriteTime -gt $start -and (Test-Own ((Get-Content -LiteralPath $_.FullName -TotalCount 6 -Encoding UTF8) -join ' ')) } | Sort-Object CreationTime | Select-Object -Last 1 }
# Who is in front instead of the game. No window title: it can hold private text.
function Get-FrontText {
    $id = [GameWindow]::FrontPid(); $class = [GameWindow]::FrontClass()
    if (-not $id) { return 'no window is in front' }
    $p = Get-CimInstance Win32_Process -Filter "ProcessId = $id"
    $parent = if ($p) { (Get-CimInstance Win32_Process -Filter "ProcessId = $($p.ParentProcessId)").Name }
    "in front: $($p.Name) (pid $id, window class $class, started by $(if ($parent) { $parent } else { 'a program that has ended' }))"
}
# Windows has no front window for a moment while it switches: only a second look counts then
function Test-LostFocus {
    if ([GameWindow]::FrontPid() -eq 0) { Start-Sleep -Milliseconds 100 }
    [GameWindow]::FrontPid() -ne $game.Id
}
function Stop-Recording {
    if ($rec -and -not $rec.HasExited) {
        # q lets ffmpeg finish the file
        try { $rec.StandardInput.Write('q'); $rec.StandardInput.Flush() } catch { }
        if (-not $rec.WaitForExit(10000)) { $rec.Kill(); $rec.WaitForExit() }
    }
}

$start = Get-Date
$deadline = $start.AddMinutes($MaxMinutes)
$game = $null; $rpt = $null; $rec = $null; $recErrors = $null; $problem = ''; $stopped = $false
"hemtt launch $Modset $Mission $HemttArgs".TrimEnd()
$hemtt = Start-Process hemtt -ArgumentList "launch $Modset $Mission $HemttArgs".TrimEnd() -WorkingDirectory $Root -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out\hemtt.log" -RedirectStandardError "$Out\hemtt.err"
$null = $hemtt.Handle
try {
    while (-not $game -and -not $problem) {
        Start-Sleep -Seconds 1
        $own = Get-CimInstance Win32_Process -Filter "Name = '$ProcessName.exe'" | Where-Object { Test-Own "$($_.CommandLine)" } | Select-Object -First 1
        if ($own) { $game = Get-Process -Id $own.ProcessId -ErrorAction SilentlyContinue; if ($game) { $null = $game.Handle } }
        elseif ($hemtt.HasExited -and ((Get-Date) - $hemtt.ExitTime).TotalSeconds -gt 60) { $problem = "hemtt ended without a game, see $Out\hemtt.log" }
        elseif ((Get-Date) -gt $deadline) { $problem = "no game within $MaxMinutes min" }
    }
    if ($game) { "game started, pid $($game.Id)" }

    while ($game -and -not $game.HasExited) {
        if ((Get-Date) -gt $deadline) { $problem = "the game didn't quit within $MaxMinutes min"; break }
        Start-Sleep -Milliseconds 250
        $game.Refresh()
        if ($game.HasExited) { break }
        if (-not $rpt) { $rpt = Find-Rpt; if (-not $rpt) { continue } }

        if (-not $rec) {
            if (-not (Select-String -LiteralPath $rpt.FullName -Pattern $StartPattern -Quiet)) { continue }
            $window = $game.MainWindowHandle
            if ([GameWindow]::FrontPid() -ne $game.Id) { [GameWindow]::Raise($window); Start-Sleep -Milliseconds 500 }
            if ([GameWindow]::FrontPid() -ne $game.Id) { $problem = "Arma is not in front, nothing recorded; $(Get-FrontText)"; break }
            $c = [GameWindow]::Client($window)
            # the largest part with the wanted ratio, in even numbers
            $h = [math]::Min($c[3], [math]::Floor($c[2] / $Aspect)); $h -= $h % 2
            $w = [math]::Floor($h * $Aspect); $w -= $w % 2
            # ddagrab counts from the corner of its screen
            $b = [System.Windows.Forms.Screen]::FromHandle($window).Bounds
            $x = $c[0] - $b.X + [math]::Floor(($c[2] - $w) / 2)
            $y = $c[1] - $b.Y + [math]::Floor(($c[3] - $h) / 2)
            if ($h -lt 100 -or $x -lt 0 -or $y -lt 0 -or $x + $w -gt $b.Width -or $y + $h -gt $b.Height) { $problem = "the game's window is minimized or not completely on one screen, nothing recorded"; break }
            $info = New-Object System.Diagnostics.ProcessStartInfo 'ffmpeg'
            $info.Arguments = "-y -hide_banner -loglevel warning -f lavfi -i ddagrab=output_idx=${Screen}:framerate=${Fps}:draw_mouse=0:video_size=${w}x${h}:offset_x=${x}:offset_y=${y} -t $MaxSeconds $encoder `"$raw`""
            $info.UseShellExecute = $false; $info.CreateNoWindow = $true
            $info.RedirectStandardInput = $true; $info.RedirectStandardError = $true
            $rec = [System.Diagnostics.Process]::Start($info)
            $recErrors = $rec.StandardError.ReadToEndAsync()
            "recording ${w}x${h} at $x,$y"
            if ($h -lt 720) { "NOTE: only $h pixels high, the video gets blurry" }
        } elseif (-not $stopped) {
            # focus first: the game stays in front for a moment after the stop line
            if (Test-LostFocus) { $front = Get-FrontText; Stop-Recording; $stopped = $true; $problem = "Arma lost the focus, recording stopped. The end of the file may show another window; $front" }
            elseif (Select-String -LiteralPath $rpt.FullName -Pattern $StopPattern -Quiet) { Stop-Recording; $stopped = $true; 'recording stopped by the mission' }
            elseif ($rec.HasExited) { $stopped = $true; $problem = "the recording ended before the line '$StopPattern': -MaxSeconds $MaxSeconds too short, or ffmpeg failed" }
        }
    }
} finally {
    # also after Ctrl+C
    Stop-Recording
    if ($game -and -not $game.HasExited) { 'closing our own game'; Stop-Process -Id $game.Id -Force -Confirm:$false; $null = $game.WaitForExit(15000) }
    if (-not $hemtt.HasExited -and -not $hemtt.WaitForExit(5000)) { Stop-Process -Id $hemtt.Id -Force -Confirm:$false }

    if ($RemoveLink) {
        $toml = Join-Path $Root '.hemtt\project.toml'
        $names = foreach ($key in 'mainprefix', 'prefix') { $m = Select-String -LiteralPath $toml -Pattern "^$key\s*=\s*`"([^`"]+)`""; if ($m) { $m.Matches[0].Groups[1].Value } }
        $arma = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\bohemia interactive\arma 3' -ErrorAction SilentlyContinue).main
        $link = if ($arma -and @($names).Count -eq 2) { Get-Item -LiteralPath (Join-Path $arma ($names -join '\')) -Force -ErrorAction SilentlyContinue }
        if (-not $link) { 'link: none found' }
        # only the link, never the folder it points to
        elseif ($link.LinkType -and "$(@($link.Target)[0])".TrimEnd('\') -eq $dev) { [System.IO.Directory]::Delete($link.FullName, $false); 'link removed' }
        else { "link left alone, it points to $(@($link.Target)[0])" }
    }
}

if (-not $rpt) { $rpt = Find-Rpt }
if ($rpt) {
    Copy-Item -LiteralPath $rpt.FullName "$Out\$Mission.rpt"
    "RPT: $Out\$Mission.rpt"
    Select-String -LiteralPath "$Out\$Mission.rpt" -Pattern "\[$([regex]::Escape($Mission))\]" | ForEach-Object { "  $($_.Line)" }
    $errors = @(Select-String -LiteralPath "$Out\$Mission.rpt" -Pattern 'Error in expression|Warning Message:' -Context 0, 4 | Select-Object -First 10)
    if ($errors) { 'script errors and warnings:'; $errors | ForEach-Object { $_.ToString() } }
}
if ($recErrors -and "$($recErrors.Result)".Trim()) { 'ffmpeg:'; "$($recErrors.Result)".Trim() }
"took $([math]::Round(((Get-Date) - $start).TotalMinutes, 1)) min"

if (-not $problem) {
    if (-not $rec) { $problem = "the line '$StartPattern' never came, nothing recorded" }
    elseif (-not $stopped) { $problem = "the game quit before the line '$StopPattern'. The end of the file may show the desktop" }
    elseif (-not (Test-Path -LiteralPath $raw) -or (Get-Item -LiteralPath $raw).Length -eq 0) { $problem = 'ffmpeg wrote no file' }
}
if ($problem) { "FAILED: $problem"; exit 1 }
"RECORDED: $raw"
exit 0
