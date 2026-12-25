<#
.SYNOPSIS
    Looks for what would waste an Arma run, before you ask for the slot. Only reads, starts nothing.

.DESCRIPTION
    - the launch profiles: they exist, their mission exists, the game can't pause (-noPause)
    - links in the Arma folder that make this run load another checkout or nothing
    - the mission: log prefix of a test mission, playable slots of a multiplayer mission, waitUntil without a limit
    - room in the Screenshots folders (picture missions)

    Exit code 0: nothing found, 1: at least one WARNING. A NOTE is worth a look but may be fine.

.EXAMPLE
    .\preflight.ps1 -Root C:\repos\my-mod                                 # default autotest
.EXAMPLE
    .\preflight.ps1 -Root C:\repos\my-mod -Launch default,brandshots      # the profiles as in: hemtt launch default brandshots
#>
param(
    [string] $Root = '.',
    [string[]] $Launch = @('default', 'autotest'),
    [string] $ArmaDir = ''
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path
# "-File" hands a list over as one string
$Launch = @($Launch | ForEach-Object { $_ -split '[,\s]+' } | Where-Object { $_ })
$script:warnings = 0
function Write-Warn($text) { $script:warnings++; "WARNING  $text" }
function Write-Note($text) { "NOTE     $text" }

# ---- launch profiles
$file = Join-Path $Root '.hemtt\launch.toml'
if (-not (Test-Path -LiteralPath $file)) { throw "No .hemtt\launch.toml in $Root" }
$profiles = @{}; $name = ''
foreach ($line in [IO.File]::ReadAllLines($file)) {
    if ($line -match '^\s*\[([\w-]+)\]') { $name = $Matches[1]; $profiles[$name] = '' }
    elseif ($name -and $line -notmatch '^\s*#') { $profiles[$name] += "$line`n" }
}
$text = ''; $mission = ''
foreach ($p in $Launch) {
    $chain = @()
    while ($p -and $p -notin $chain) {
        if (-not $profiles.ContainsKey($p)) { Write-Warn "launch.toml has no profile [$p]"; break }
        $chain += $p
        $p = [regex]::Match($profiles[$p], '(?m)^\s*extends\s*=\s*"([^"]+)"').Groups[1].Value
    }
    foreach ($c in $chain) { $text += $profiles[$c] }
    # the mission of the last profile counts
    foreach ($c in $chain) { $m = [regex]::Match($profiles[$c], '(?m)^\s*mission\s*=\s*"([^"]+)"').Groups[1].Value; if ($m) { $mission = $m; break } }
}
if ($text -notmatch '(?i)-noPause\b') { Write-Warn "no -noPause in [$($Launch -join '], [')]: without focus the game stops, sometimes already on the loading screen" }

# ---- links in the Arma folder
if (-not $ArmaDir) { $ArmaDir = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\bohemia interactive\arma 3' -ErrorAction SilentlyContinue).main }
if ($ArmaDir -and (Test-Path -LiteralPath $ArmaDir)) {
    $toml = [IO.File]::ReadAllText((Join-Path $Root '.hemtt\project.toml'))
    $own = '{0}\{1}' -f [regex]::Match($toml, '(?m)^\s*mainprefix\s*=\s*"([^"]+)"').Groups[1].Value, [regex]::Match($toml, '(?m)^\s*prefix\s*=\s*"([^"]+)"').Groups[1].Value
    foreach ($main in Get-ChildItem -LiteralPath $ArmaDir -Directory | Where-Object { $_.Name -notmatch '^(!Workshop|Addons|Dll|Dta|Missions|MPMissions|Keys|BattlEye|Launcher|logs)$' }) {
        foreach ($link in Get-ChildItem -LiteralPath $main.FullName -Force -ErrorAction SilentlyContinue | Where-Object LinkType) {
            $path = "$($main.Name)\$($link.Name)"; $target = "$($link.Target)"
            if ($path -eq $own) {
                if (-not $target.StartsWith("$Root\", 'OrdinalIgnoreCase')) { Write-Note "$path points at $target. A build (no -Quick) sets it to this checkout" }
            } elseif ($path -in 'z\ace', 'x\cba', 'z\acre', 'z\zen') {
                # HEMTT loads with file patching: every mod gets the scripts of that checkout instead of the installed ones
                Write-Warn "$path points at $target. Every mod that needs it loads that checkout and can hang on a popup. Whose is it? If nobody needs it now, its owner removes the link, not the target"
            } elseif (-not (Test-Path -LiteralPath $target)) { Write-Note "$path points at a folder that is gone: $target" }
        }
    }
} else { Write-Note 'Arma folder not found, links not checked. Pass -ArmaDir' }

# ---- the mission
$dir = if ($mission) { Join-Path $Root ".hemtt\missions\$mission" }
if (-not $mission) { Write-Warn "no mission in [$($Launch -join '], [')]" }
elseif (-not (Test-Path -LiteralPath $dir)) { Write-Warn "the mission $mission doesn't exist in .hemtt\missions" }
else {
    $scripts = @(Get-ChildItem -LiteralPath $dir -Recurse -File -Include '*.sqf', '*.hpp')
    $all = ($scripts | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
    if ($mission -like 'autotest*' -and $all -notmatch '\[ AUTOTEST \]|autotest_fnc_runAll') { Write-Warn "$mission doesn't log with [ AUTOTEST ]. The runner reports `"no DONE line`" even if everything passed" }
    if ($mission -like 'mptest*') {
        $sqm = Join-Path $dir 'mission.sqm'
        $slots = if (Test-Path -LiteralPath $sqm) { [regex]::Matches([IO.File]::ReadAllText($sqm), 'isPlayable\s*=\s*1').Count } else { 0 }
        if ($slots -lt 2) { Write-Warn "$slots playable slots in mission.sqm (isPlayable=1). The round needs two" }
    }
    # the framework waits without a limit on purpose, its runner has one
    foreach ($s in $scripts | Where-Object { $_.Extension -eq '.sqf' -and $_.FullName -notmatch '\\(autotest|framework)\\[^\\]+$' -and $_.Name -notlike 'init*' }) {
        $code = [IO.File]::ReadAllText($s.FullName)
        foreach ($w in [regex]::Matches($code, '\bwaitUntil\s*\{((?>[^{}]+|\{(?<open>)|\}(?<-open>))*(?(open)(?!)))\}')) {
            $lineStart = $code.LastIndexOf("`n", $w.Index) + 1
            if ($code.Substring($lineStart, $w.Index - $lineStart) -match '//|^\s*\*') { continue }
            if ($w.Groups[1].Value -match '(?i)time|frameNo|deadline|_end\b|_until\b') { continue }
            Write-Note "waitUntil without a limit: $($s.FullName.Substring($Root.Length + 1)):$($code.Substring(0, $w.Index).Split("`n").Count)"
        }
    }
}

# ---- room for pictures: the game stops saving at the limit, without an error in the mission
if ($mission -match 'shots|pictures|headgear') {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $folders = @(Join-Path $docs 'Arma 3') + @(Get-ChildItem -LiteralPath (Join-Path $docs 'Arma 3 - Other Profiles') -Directory -ErrorAction SilentlyContinue | ForEach-Object FullName)
    foreach ($f in $folders) {
        $shots = Join-Path $f 'Screenshots'
        if (-not (Test-Path -LiteralPath $shots)) { continue }
        $limit = 250
        Get-ChildItem -LiteralPath $f -Filter '*.Arma3Profile' -File | Select-String -Pattern '^\s*maxScreenShotFolderSizeMB\s*=\s*(\d+)' | ForEach-Object { $limit = [int] $_.Matches[0].Groups[1].Value }
        $size = [math]::Round((Get-ChildItem -LiteralPath $shots -Recurse -File | Measure-Object Length -Sum).Sum / 1MB)
        $line = "$(Split-Path $f -Leaf)\Screenshots holds $size of $limit MB"
        # about 17 MB for a picture at 3440 px
        if ($limit - $size -lt [math]::Min(2000, $limit / 2)) { Write-Warn "$line, room for about $([math]::Max(0, [math]::Floor(($limit - $size) / 17))) pictures at 3440 px. Move your own pictures out first" }
    }
}

if ($script:warnings) { "$($script:warnings) warnings for: hemtt launch $($Launch -join ' ')"; exit 1 }
"Nothing in the way of: hemtt launch $($Launch -join ' ')"
exit 0
