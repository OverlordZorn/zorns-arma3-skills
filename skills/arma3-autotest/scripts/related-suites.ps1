<#
.SYNOPSIS
    Which autotest suites a branch needs, worked out from the code.

.DESCRIPTION
    Reads the mod, changes nothing, starts nothing.

    1. What changed: the branch since it left -Base, uncommitted and new files included.
    2. What that reaches: the changed addons and every addon that needs one of them. "Needs" is requiredAddons[] in config.cpp,
       plus the functions and variables of other addons that its code uses (EFUNC, EGVAR, prefix_addon_...).
    3. Which suites test those addons: from the mod's table if it has one (-Table), otherwise from the names in the suite.

    In doubt a suite is related: it names no addon, builds names at runtime, or goes through config classes of the whole mod.
    A shared file of the mission, include\ or the base addon means all suites. Not counted: script_version.hpp, textures,
    stringtables, docs, tools, other missions.

    It can't see everything: leftovers of one suite can break another one. The regular full runs stay.

.EXAMPLE
    .\related-suites.ps1 -Root C:\repos\my-mod
.EXAMPLE
    .\related-suites.ps1 -Root C:\repos\my-mod -Files addons/core/XEH_preInit.sqf     # what would this change need?
.EXAMPLE
    .\related-suites.ps1 -Root C:\repos\my-mod -WriteTable > addon-suites.md          # draft of the table, check it by hand
#>
param(
    [string] $Root = '.',
    # the branch it is merged into. Default: origin/main, else main. Not fetched
    [string] $Base = '',
    # table of the mod: "| Addon | Needs | Needed by | Suites | ...". A suite that isn't in it is always related
    [string] $Table = 'docs\addon-suites.md',
    # these files instead of the changes of the branch, paths from the root of the mod
    [string[]] $Files = @(),
    [switch] $WriteTable
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path

function Invoke-Git {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { & git -C $Root --no-optional-locks -c core.quotepath=off @args 2>$null } finally { $ErrorActionPreference = $old }
}
function Read-Code($path) {
    $text = [IO.File]::ReadAllText($path)
    $text = [regex]::Replace($text, '(?s)/\*.*?\*/', '')
    # "//" inside a string is an address, not a comment
    [regex]::Replace($text, '(?m)(^|[\s;{}(),])//.*$', '$1')
}
function Get-Code($dir, $include) {
    if (Test-Path -LiteralPath $dir) { Get-ChildItem -LiteralPath $dir -Recurse -File | Where-Object { $_.Extension -in $include } }
}

# ---- the mod
$toml = Join-Path $Root '.hemtt\project.toml'
if (-not (Test-Path -LiteralPath $toml)) { throw "No HEMTT project: $Root" }
$prefix = [regex]::Match([IO.File]::ReadAllText($toml), '(?m)^\s*prefix\s*=\s*"([^"]+)"').Groups[1].Value
$addons = @(Get-ChildItem -LiteralPath (Join-Path $Root 'addons') -Directory | Where-Object { Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Filter 'config.cpp' } | ForEach-Object Name)
$byLength = @($addons | Sort-Object Length -Descending)

# own addons in a piece of code, and whether something in it can't be assigned to one
function Get-Used($code) {
    $used = @{}; $doubt = @()
    foreach ($m in [regex]::Matches($code, "(?i)\b$([regex]::Escape($prefix))_(\w*)")) {
        $rest = $m.Groups[1].Value
        $hit = $byLength | Where-Object { $rest -eq $_ -or $rest -like "$($_)_*" } | Select-Object -First 1
        if ($hit) { $used[$hit] = $true; continue }
        # the name goes on at runtime: "storm_sfx_" + _effect
        $open = @($addons | Where-Object { $rest -eq '' -or ($rest.EndsWith('_') -and $_ -like "$rest*") })
        if ($open) { $doubt += $m.Value }
        # a function of the mod without the name of an addon
        elseif ($rest -like 'fnc_*') { $doubt += $m.Value }
    }
    foreach ($m in [regex]::Matches($code, '\b(\w*)\(\s*(\w+)\s*,')) {
        $macro = $m.Groups[1].Value
        # texts of another addon don't change what a test sees
        if ($macro -cmatch '^Q*E[A-Z]+$' -and $macro -notmatch 'STRING' -and $m.Groups[2].Value -in $addons) { $used[$m.Groups[2].Value] = $true }
    }
    if ($code -cmatch '\bQ*(PFUNC|PVAR)\(') { $doubt += 'PFUNC/PVAR' }
    [pscustomobject]@{ Used = @($used.Keys | Sort-Object); Doubt = @($doubt | Sort-Object -Unique) }
}

$needs = @{}
$soft = @{}
foreach ($a in $addons) {
    $dir = Join-Path $Root "addons\$a"
    $required = @{}
    foreach ($config in Get-ChildItem -LiteralPath $dir -Recurse -File -Filter 'config.cpp') {
        foreach ($list in [regex]::Matches((Read-Code $config.FullName), '(?s)requiredAddons\[\]\s*\+?=\s*\{(.*?)\}\s*;')) {
            # QPVAR(core), QUOTE(DOUBLES(PREFIX,core)), "storm_core"
            foreach ($m in [regex]::Matches($list.Groups[1].Value, "(?i)(\w+)\s*\)|`"$([regex]::Escape($prefix))_(\w+)`"")) {
                $name = $m.Groups[1].Value + $m.Groups[2].Value
                if ($name -in $addons -and $name -ne $a) { $required[$name] = $true }
            }
        }
    }
    $needs[$a] = @($required.Keys | Sort-Object)
    $code = (Get-Code $dir '.sqf', '.hpp', '.cpp', '.inc' | ForEach-Object { Read-Code $_.FullName }) -join "`n"
    $soft[$a] = @((Get-Used $code).Used | Where-Object { $_ -ne $a -and $_ -notin $needs[$a] })
}

# every addon that $changed reaches, with the way there: @{ fx_weather = 'changed'; presets = 'needs fx_weather' }
function Get-Reached($changed) {
    $reached = [ordered]@{}
    foreach ($c in $changed) { $reached[$c] = 'changed' }
    $queue = [Collections.Queue]::new(@($changed))
    while ($queue.Count) {
        $c = $queue.Dequeue()
        foreach ($a in $addons) {
            if ($reached.Contains($a)) { continue }
            if ($c -in $needs[$a]) { $reached[$a] = "needs $c" } elseif ($c -in $soft[$a]) { $reached[$a] = "uses $c" } else { continue }
            $queue.Enqueue($a)
        }
    }
    $reached
}
# needed by every other addon (requiredAddons only)
function Get-AllNeeds($a) {
    $seen = @{}; $todo = [Collections.Queue]::new(@($needs[$a]))
    while ($todo.Count) { $n = $todo.Dequeue(); if (-not $seen[$n]) { $seen[$n] = $true; $needs[$n] | ForEach-Object { $todo.Enqueue($_) } } }
    @($seen.Keys)
}
$allNeeds = @{}; foreach ($a in $addons) { $allNeeds[$a] = Get-AllNeeds $a }
$baseAddons = @($addons | Where-Object { $b = $_; $addons.Count -gt 1 -and -not ($addons | Where-Object { $_ -ne $b -and $b -notin $allNeeds[$_] -and $_ -notin $allNeeds[$b] }) })

# ---- the table of the mod
$tablePath = if ([IO.Path]::IsPathRooted($Table)) { $Table } else { Join-Path $Root $Table }
$fromTable = $null
if (-not $WriteTable -and (Test-Path -LiteralPath $tablePath)) {
    $fromTable = @{}
    foreach ($line in [IO.File]::ReadAllLines($tablePath)) {
        $cells = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        if ($cells.Count -lt 4 -or $cells[0].Trim('`') -notin $addons) { continue }
        foreach ($m in [regex]::Matches($cells[3], '\w+')) { $fromTable[$m.Value] = @($fromTable[$m.Value]) + $cells[0].Trim('`') | Where-Object { $_ } }
    }
}

# ---- the autotest missions and their suites
$launch = Join-Path $Root '.hemtt\launch.toml'
$profiles = @{}; $section = ''
if (Test-Path -LiteralPath $launch) {
    foreach ($line in [IO.File]::ReadAllLines($launch)) {
        if ($line -match '^\s*\[(\w+)\]') { $section = $Matches[1] }
        elseif ($line -match '^\s*mission\s*=\s*"([^"]+)"' -and -not $profiles[$Matches[1]]) { $profiles[$Matches[1]] = $section }
    }
}
$missions = foreach ($dir in Get-ChildItem -LiteralPath (Join-Path $Root '.hemtt\missions') -Directory -Filter 'autotest.*' -ErrorAction SilentlyContinue) {
    $description = Join-Path $dir.FullName 'description.ext'
    if (-not (Test-Path -LiteralPath $description)) { continue }
    # everything between the braces of the class, the inner ones counted
    $block = [regex]::Match((Read-Code $description), '(?s)class\s+autotest_suite\s*\{((?>[^{}]+|\{(?<open>)|\}(?<-open>))*(?(open)(?!)))\}')
    # helpers of the mission, and which helpers and suites use them
    $helpers = @{}
    foreach ($f in @(Get-Code (Join-Path $dir.FullName 'helpers') '.sqf', '.hpp') + @(Get-Code (Join-Path $dir.FullName 'tests') '.sqf', '.hpp' | Where-Object { $_.Name -notlike 'fn_*' })) { $helpers[$f.Name] = Read-Code $f.FullName }
    function Get-Helpers($code) {
        $found = @{}; $todo = [Collections.Queue]::new(@($code))
        while ($todo.Count) {
            $c = $todo.Dequeue()
            foreach ($h in $helpers.Keys) {
                $name = [regex]::Escape(($h -replace '^fn_|\.\w+$', ''))
                if (-not $found[$h] -and $c -match "_fnc_$name\b|$([regex]::Escape($h))") { $found[$h] = $true; $todo.Enqueue($helpers[$h]) }
            }
        }
        @($found.Keys)
    }
    $suites = foreach ($m in [regex]::Matches($block.Groups[1].Value, 'class\s+(\w+)\s*\{\s*\}')) {
        $name = $m.Groups[1].Value
        $file = Join-Path $dir.FullName "tests\fn_$name.sqf"
        $code = if (Test-Path -LiteralPath $file) { Read-Code $file } else { '' }
        $used = Get-Used $code
        $own = @($used.Used | Where-Object { $_ -notin $baseAddons })
        $always = ''
        if ($null -ne $fromTable) {
            $tested = @($fromTable[$name] | Where-Object { $_ })
            if (-not $tested) { $always = 'not in the table' }
        } else {
            $tested = $used.Used
            if ($used.Doubt) { $always = "can't tell what `"$($used.Doubt[0])`" belongs to" }
            elseif (-not $tested) { $always = 'names no addon' }
            # one or two addons: it looks at the classes of those. None or many: at everything that is loaded
            elseif ($own.Count -notin 1, 2 -and $code -match '(?i)\b(configClasses|configProperties|allVariables|BIS_fnc_getCfgSubClasses)\b') { $always = 'goes through config classes of the whole mod' }
        }
        [pscustomobject]@{ Name = $name; Tested = @($tested); Always = $always; Helpers = @(Get-Helpers $code) }
    }
    $lost = @(Get-Code (Join-Path $dir.FullName 'tests') '.sqf' | Where-Object { $_.Name -like 'fn_*' } | ForEach-Object { $_.BaseName.Substring(3) } | Where-Object { $_ -notin $suites.Name })
    [pscustomobject]@{ Name = $dir.Name; Profile = $profiles[$dir.Name]; Suites = @($suites); Lost = $lost }
}
$missions = @($missions)
if (-not $missions) { throw "No mission .hemtt\missions\autotest.* in $Root" }

# ---- the table as a draft
if ($WriteTable) {
    $tick = { param($names) ($names | Where-Object { $_ } | ForEach-Object { "``$_``" }) -join ', ' }
    $parts = @{}
    foreach ($f in Get-ChildItem -Path (Join-Path $Root '.hemtt\missions\mptest.*\functions\fn_scenario*.sqf') -ErrorAction SilentlyContinue) {
        foreach ($a in (Get-Used (Read-Code $f.FullName)).Used) { $parts[$a] = @($parts[$a] | Where-Object { $_ }) + $f.BaseName.Substring(3) }
    }
    '| Addon | Needs | Needed by | Suites | Multiplayer |'
    '|---|---|---|---|---|'
    foreach ($a in $addons) {
        $by = @($addons | Where-Object { $a -in $needs[$_] }); $uses = @($addons | Where-Object { $a -in $soft[$_] })
        $byText = if ($a -in $baseAddons) { 'every other addon' } else { ((& $tick $by), $(if ($uses) { "used by $(& $tick $uses)" }) | Where-Object { $_ }) -join '; ' }
        $own = @($missions.Suites | Where-Object { -not $_.Always -and $a -in $_.Tested -and ($a -notin $baseAddons -or -not ($_.Tested | Where-Object { $_ -notin $baseAddons })) } | ForEach-Object Name)
        $mp = if ($a -in $baseAddons) { 'all' } else { & $tick $parts[$a] }
        "| ``$a`` | $(& $tick $needs[$a]) | $byText | $(& $tick $own) | $mp |"
    }
    ''
    'Always related:'
    ''
    foreach ($s in $missions.Suites | Where-Object Always) { "- ``$($s.Name)``: $($s.Always)" }
    exit 0
}

# ---- what changed
if ($Files) { $changed = @($Files); $from = 'the given files' } else {
    if (-not $Base) { $Base = if (Invoke-Git rev-parse --verify --quiet origin/main) { 'origin/main' } else { 'main' } }
    $start = Invoke-Git merge-base $Base HEAD
    if (-not $start) { throw "No common commit with $Base in $Root" }
    # not what is the same on $Base by now, for example merged with another branch
    $differs = @(Invoke-Git diff --name-only --no-renames $Base)
    $changed = @(Invoke-Git diff --name-only --no-renames $start | Where-Object { $_ -in $differs }) + @(Invoke-Git ls-files --others --exclude-standard)
    $from = "$(Invoke-Git rev-parse --abbrev-ref HEAD) since $Base ($($start.Substring(0, 7))), uncommitted files included"
}
$changed = @($changed | Where-Object { $_ } | ForEach-Object { $_.Replace('\', '/') } | Sort-Object -Unique)

# the same file before the branch, or $null
function Get-Before($file) { if ($start) { (Invoke-Git show "$($start):$file") -join "`n" } }
# the profiles an autotest is launched with
function Get-Profiles($text) {
    $keep = $false
    (@($text -split "`r?`n" | ForEach-Object { if ($_ -match '^\s*\[(\w+)\]') { $keep = $Matches[1] -match '^(base|default|autotest\w*)$' }; if ($keep -and $_ -match '^\s*[^#\s]') { $_.Trim() } }) -join "`n")
}

$hitAddons = [ordered]@{}; $hitSuites = @{}; $allOf = @{}; $all = ''; $ignored = 0
foreach ($file in $changed) {
    $name = Split-Path $file -Leaf
    if ($name -eq 'script_version.hpp' -or $file -match '\.(paa|psd|png|tga|jpg|md|txt)$' -or $name -eq 'stringtable.xml') { $ignored++ }
    elseif ($file -match '^addons/([^/]+)/') { $hitAddons[$Matches[1]] = 1 + $hitAddons[$Matches[1]] }
    elseif ($file -match '^include/' -or $file -eq '.hemtt/project.toml') { if (-not $all) { $all = "$file changed" } }
    elseif ($file -eq '.hemtt/launch.toml') {
        $now = if (Test-Path -LiteralPath $launch) { [IO.File]::ReadAllText($launch) } else { '' }
        if (-not $start -or (Get-Profiles (Get-Before $file)) -ne (Get-Profiles $now)) { if (-not $all) { $all = 'the launch profile of the autotest changed' } } else { $ignored++ }
    }
    elseif ($file -match '^\.hemtt/missions/(autotest\.[^/]+)/(.+)$') {
        $mission = $Matches[1]; $inside = $Matches[2]; $m = $missions | Where-Object Name -eq $mission
        if (-not $m) { $ignored++; continue }
        if ($inside -match '^tests/fn_(\w+)\.sqf$') { $hitSuites["$mission/$($Matches[1])"] = 'its file changed' }
        elseif ($inside -match '^(helpers|tests)/' -and ($m.Suites | Where-Object { $name -in $_.Helpers })) {
            foreach ($s in $m.Suites | Where-Object { $name -in $_.Helpers }) { if (-not $hitSuites["$mission/$($s.Name)"]) { $hitSuites["$mission/$($s.Name)"] = "its helper $name changed" } }
        }
        else {
            # what doesn't count: comments, one more suite or helper in the list, the camera that the game saves into mission.sqm
            $strip = {
                param($t)
                $t = $t -replace '(?s)/\*.*?\*/', '' -replace '(?m)(^|\s)//.*$', ''
                if ($inside -eq 'description.ext') { $t = $t -replace 'class\s+\w+\s*\{\s*\}\s*;', '' }
                if ($inside -eq 'mission.sqm') { $t = $t -replace '(?s)class\s+EditorData\s*\{(?>[^{}]+|\{(?<open>)|\}(?<-open>))*(?(open)(?!))\}\s*;', '' }
                $t -replace '\s+', ''
            }
            $path = Join-Path $Root $file
            $now = if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllText($path) } else { '' }
            if ($start -and (& $strip (Get-Before $file)) -eq (& $strip $now)) { $ignored++ } else { $allOf[$mission] = "$inside changed, it belongs to all suites" }
        }
    }
    else { $ignored++ }
}
foreach ($a in @($hitAddons.Keys)) {
    if ($a -notin $addons) { if (-not $all) { $all = "addon $a is gone or has no config.cpp" } }
    elseif ($a -in $baseAddons -and -not $all) { $all = "every addon needs $a" }
}

"Changed: $from"
"  This is the list for the final run, right before the pull request. While working: only the suite that checks the change"
"  Addons: $(if ($hitAddons.Count) { ($hitAddons.Keys | ForEach-Object { "$_ ($($hitAddons[$_]))" }) -join ', ' } else { 'none' })"
if ($ignored) { "  Not counted: $ignored files (build number, textures, texts, docs, tools, other missions)" }
$reached = Get-Reached @($hitAddons.Keys | Where-Object { $_ -in $addons })
$more = @($reached.Keys | Where-Object { $reached[$_] -ne 'changed' })
if ($more -and -not $all) { "  Reaches: $(($more | ForEach-Object { "$_ ($($reached[$_]))" }) -join ', ')" }
if ($null -ne $fromTable) { "  Suites from $Table" }
foreach ($a in $hitAddons.Keys) {
    if ($a -in $addons -and $a -notin $baseAddons -and -not ($missions.Suites | Where-Object { $a -in $_.Tested })) { "  WARNING: no suite names the addon $a. Its change isn't tested" }
}

foreach ($m in $missions) {
    ''
    if ($m.Lost) { "$($m.Name): WARNING, not in the suite list of description.ext: $($m.Lost -join ', ')" }
    $rows = foreach ($s in $m.Suites) {
        $why = ''
        $hit = @($s.Tested | Where-Object { $reached.Contains($_) } | Sort-Object { $reached[$_] -ne 'changed' })
        if ($all) { $why = $all }
        elseif ($allOf[$m.Name]) { $why = $allOf[$m.Name] }
        elseif ($hit) { $why = if ($reached[$hit[0]] -eq 'changed') { "$($hit[0]) changed" } else { "$($hit[0]) $($reached[$hit[0]])" } }
        elseif ($hitSuites["$($m.Name)/$($s.Name)"]) { $why = $hitSuites["$($m.Name)/$($s.Name)"] }
        elseif ($hitAddons.Count -and $s.Always) { $why = "in doubt: $($s.Always)" }
        if ($why) { [pscustomobject]@{ Suite = $s.Name; Why = $why; Own = [bool]($hit -or $hitSuites["$($m.Name)/$($s.Name)"] -or ($hitAddons.Count -and $s.Always)) } }
    }
    $rows = @($rows)
    if (-not $m.Suites) { "$($m.Name): no suites found in description.ext (class autotest_suite)"; continue }
    "$($m.Name): $($rows.Count) of $($m.Suites.Count) suites"
    if (-not $rows) { '  Nothing to run'; continue }
    if ($rows.Count -eq $m.Suites.Count -and @($rows.Why | Sort-Object -Unique).Count -eq 1) { "  All of them: $($rows[0].Why)" }
    else {
        $width = ($rows.Suite | Measure-Object Length -Maximum).Maximum
        $rows | ForEach-Object { "  $($_.Suite.PadRight($width))  $($_.Why)" }
        $rest = @($m.Suites.Name | Where-Object { $_ -notin $rows.Suite })
        if ($rest) { "  Not related: $($rest -join ', ')" }
    }
    $command = '.\tools\autotest.ps1 default'
    if ($m.Profile -and $m.Profile -ne 'autotest') { $command += " -Mission $($m.Profile)" }
    if ($rows.Count -lt $m.Suites.Count) { $command += " -Suite $($rows.Suite -join ',')" }
    "  $command"
    $few = @($rows | Where-Object Own)
    if ($allOf[$m.Name] -and -not $all -and $few -and $few.Count -lt $rows.Count) {
        "  Only if you know that $(($allOf[$m.Name] -split ' ')[0]) can't matter to the others: -Suite $($few.Suite -join ',')"
    }
}

exit 0    # not the exit code of the last git call, which fails for a file that is new
