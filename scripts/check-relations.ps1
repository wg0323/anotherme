#Requires -Version 5.1
<#
  anotherme skill relations linter -- L1 consistency checks.

  L0 (check-skills.ps1) answers "does every link resolve?".
  This script answers "do the skills agree with each other?". It reports,
  it does not judge: overlapping descriptions, mutual references and shared
  ownership rows are listed for a human to decide.

  Checks:
    1. reference graph: out/in degree, orphan skills, mutual pairs, cycles
    2. ownership tables: a question claimed by several skills with different owners
    3. description overlap: character 2-gram overlap for every skill pair
    4. common_rule.md: skill names that do not exist, skills never mentioned
    5. evals/evals.json: schema check for the L2 scenario files

  Report: docs/relations-report.md (docs/ is git-ignored).
  Exit code 1 only on hard errors (broken evals.json, unknown skill name in
  common_rule.md). Everything else is advisory.

  NOTE: keep this file pure ASCII. Windows PowerShell 5.1 reads .ps1 files
  as ANSI unless they carry a BOM, so CJK literals would break on some
  machines. Build the few CJK fragments from code points with U().
#>
[CmdletBinding()]
param(
    [string]$ReportPath = ''
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$repo      = Split-Path -Parent $PSScriptRoot
$skillsDir = Join-Path $repo 'skills'

if (-not (Test-Path -LiteralPath $skillsDir)) {
    Write-Host "[ERROR] skills directory not found: $skillsDir"
    exit 1
}
if (-not $ReportPath) {
    $ReportPath = Join-Path (Join-Path $repo 'docs') 'relations-report.md'
}

function U([int[]]$cp) { -join ($cp | ForEach-Object { [char]$_ }) }

# CJK fragments used to find ownership tables ("<fen><gong>")
$KW_OWNERSHIP = U 0x5206, 0x5DE5

$SKILL_SUFFIX = @('-spec', '-gate', '-execution', '-stack', '-fidelity',
                  '-troubleshooting', '-writing', '-design', '-research',
                  '-reliability', '-notes')

$errors = New-Object 'System.Collections.Generic.List[string]'
$warns  = New-Object 'System.Collections.Generic.List[string]'

function Read-Text([string]$p) {
    $t = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)
    if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
    return $t
}

function Get-Ngrams([string]$text, [int]$n) {
    $t = $text.ToLowerInvariant() -replace '[\s\p{P}\p{S}]', ''
    $set = New-Object 'System.Collections.Generic.HashSet[string]'
    for ($i = 0; $i + $n -le $t.Length; $i++) {
        [void]$set.Add($t.Substring($i, $n))
    }
    return $set
}

function Get-OverlapCoefficient($a, $b) {
    $min = [Math]::Min($a.Count, $b.Count)
    if ($min -eq 0) { return 0.0 }
    $inter = 0
    foreach ($x in $a) { if ($b.Contains($x)) { $inter++ } }
    return [double]$inter / [double]$min
}

function Get-CyclesFrom([string]$start, [string]$current, $path, $edges, $cycles, [int]$maxLen) {
    if ($path.Count -gt $maxLen) { return }
    if (-not $edges.ContainsKey($current)) { return }
    foreach ($next in $edges[$current]) {
        if ($next -eq $start -and $path.Count -ge 3) {
            $cycles.Add((($path -join ' -> ') + ' -> ' + $start))
            continue
        }
        if ($path.Contains($next)) { continue }
        if ([string]::CompareOrdinal($next, $start) -lt 0) { continue }
        $path.Add($next)
        Get-CyclesFrom $start $next $path $edges $cycles $maxLen
        $path.RemoveAt($path.Count - 1)
    }
}

$dirs  = @(Get-ChildItem -LiteralPath $skillsDir -Directory |
           Where-Object { $_.Name -notlike '_*' } |
           Sort-Object Name)
$known = @($dirs | ForEach-Object { $_.Name })

$grams       = @{}
$edges       = @{}
$inDegree    = @{}
$ownership   = New-Object 'System.Collections.Generic.List[object]'
$hasOwnTable = New-Object 'System.Collections.Generic.List[string]'
$evalStats   = @{ WithEvals = 0; Scenarios = 0 }

foreach ($k in $known) { $inDegree[$k] = 0 }

foreach ($d in $dirs) {
    $name = $d.Name
    $file = Join-Path $d.FullName 'SKILL.md'
    if (-not (Test-Path -LiteralPath $file)) { continue }

    $text = Read-Text $file

    # ---- description ----------------------------------------------------
    $fm = [regex]::Match($text, '(?s)\A---\r?\n(.*?)\r?\n---')
    $descText = ''
    if ($fm.Success) {
        $head  = $fm.Groups[1].Value -split "`r?`n"
        $start = -1
        for ($i = 0; $i -lt $head.Count; $i++) {
            if ($head[$i] -match '^description:') { $start = $i; break }
        }
        if ($start -ge 0) {
            $buf = @($head[$start] -replace '^description:\s*', '')
            for ($i = $start + 1; $i -lt $head.Count; $i++) {
                if ($head[$i] -match '^[A-Za-z_][A-Za-z0-9_-]*:') { break }
                $buf += $head[$i].Trim()
            }
            $descText = ($buf -join ' ').Trim()
        }
    }
    $grams[$name] = Get-Ngrams $descText 2

    # ---- reference edges ------------------------------------------------
    $files  = @($file)
    $refDir = Join-Path $d.FullName 'references'
    if (Test-Path -LiteralPath $refDir) {
        $files += @(Get-ChildItem -LiteralPath $refDir -Filter '*.md' -File |
                    Sort-Object Name | ForEach-Object { $_.FullName })
    }

    $targets = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($f in $files) {
        $t = if ($f -eq $file) { $text } else { Read-Text $f }

        foreach ($m in [regex]::Matches($t, '`([a-z][a-z0-9]*(?:-[a-z0-9]+)+)`')) {
            $tok = $m.Groups[1].Value
            if ($tok -eq $name) { continue }
            if ($known -contains $tok) { [void]$targets.Add($tok) }
        }

        foreach ($m in [regex]::Matches($t, '`references/([^`\s]+)`')) {
            $rel = $m.Groups[1].Value
            $own = Join-Path $refDir $rel
            if (Test-Path -LiteralPath $own) { continue }
            $st     = [Math]::Max(0, $m.Index - 60)
            $before = ($t.Substring($st, $m.Index - $st) -replace "`r?`n", ' ')
            $pm     = [regex]::Match($before, '`([a-z][a-z0-9-]+)`[^`]{0,10}$')
            if (-not $pm.Success) { continue }
            $owner = $pm.Groups[1].Value
            if ($owner -eq $name) { continue }
            if ($known -contains $owner) { [void]$targets.Add($owner) }
        }

        # ---- ownership table rows ---------------------------------------
        if ($t.Contains($KW_OWNERSHIP)) {
            $hasOwnTable.Add($name)
            foreach ($line in ($t -split "`r?`n")) {
                if (-not $line.TrimStart().StartsWith('|')) { continue }
                $cells = @($line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
                if ($cells.Count -lt 2) { continue }
                if (($cells | Where-Object { $_ -notmatch '^[-:\s]*$' }).Count -eq 0) { continue }
                $rowSkills = @()
                foreach ($c in $cells) {
                    foreach ($m in [regex]::Matches($c, '`([a-z][a-z0-9]*(?:-[a-z0-9]+)+)`')) {
                        $tok = $m.Groups[1].Value
                        if ($known -contains $tok -and $tok -ne $name) { $rowSkills += $tok }
                    }
                }
                if ($rowSkills.Count -eq 0) { continue }
                $question = ($cells[0] -replace '`', '') -replace '\s+', ' '
                $ownership.Add([pscustomobject]@{
                    From     = $name
                    File     = (Split-Path -Leaf $f)
                    Question = $question.Trim()
                    Targets  = (($rowSkills | Sort-Object -Unique) -join ', ')
                })
            }
        }
    }

    $edges[$name] = $targets
    foreach ($tgt in $targets) { $inDegree[$tgt] = $inDegree[$tgt] + 1 }

    # ---- evals.json -----------------------------------------------------
    $evalPath = Join-Path (Join-Path $d.FullName 'evals') 'evals.json'
    if (-not (Test-Path -LiteralPath $evalPath)) {
        $warns.Add("[$name] no evals/evals.json (no L2 scenario yet)")
    }
    else {
        $raw = $null
        try { $raw = Get-Content -LiteralPath $evalPath -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { $errors.Add("[$name] evals/evals.json is not valid JSON"); $raw = $null }

        if ($null -ne $raw) {
            if ($raw.skill_name -ne $name) {
                $errors.Add("[$name] evals.json skill_name '$($raw.skill_name)' differs from folder name")
            }
            $items = @($raw.evals)
            if ($items.Count -eq 0) {
                $errors.Add("[$name] evals.json has no evals array entries")
            }
            $idx = 0
            foreach ($e in $items) {
                $idx++
                if ($null -eq $e.id -or ($e.id -isnot [int])) {
                    $errors.Add("[$name] eval #$idx has no integer id")
                }
                if ([string]::IsNullOrWhiteSpace([string]$e.prompt)) {
                    $errors.Add("[$name] eval #$idx has an empty prompt")
                }
                if ([string]::IsNullOrWhiteSpace([string]$e.expected_output)) {
                    $errors.Add("[$name] eval #$idx has an empty expected_output")
                }
                $exp = @($e.expectations)
                if ($exp.Count -eq 0) {
                    $errors.Add("[$name] eval #$idx has no expectations")
                }
                else {
                    foreach ($x in $exp) {
                        if ([string]::IsNullOrWhiteSpace([string]$x)) {
                            $errors.Add("[$name] eval #$idx has a blank expectation")
                            break
                        }
                    }
                }
                if ($null -ne $e.files -and @($e.files).Count -gt 0) {
                    $warns.Add("[$name] eval #$idx declares input files; L2 scenarios are meant to run without real files")
                }
            }
            $evalStats.WithEvals = $evalStats.WithEvals + 1
            $evalStats.Scenarios = $evalStats.Scenarios + $items.Count
        }
    }
}

# ---- 1. reference graph ---------------------------------------------------
$orphans = @($known | Where-Object {
    ($edges[$_].Count -eq 0) -and ($inDegree[$_] -eq 0)
})
$mutual = New-Object 'System.Collections.Generic.List[string]'
for ($i = 0; $i -lt $known.Count; $i++) {
    for ($j = $i + 1; $j -lt $known.Count; $j++) {
        $a = $known[$i]; $b = $known[$j]
        if ($edges[$a].Contains($b) -and $edges[$b].Contains($a)) {
            $mutual.Add("$a <-> $b")
        }
    }
}
$cycles = New-Object 'System.Collections.Generic.List[string]'
foreach ($s in $known) {
    $path = New-Object 'System.Collections.Generic.List[string]'
    $path.Add($s)
    Get-CyclesFrom $s $s $path $edges $cycles 5
}

# ---- 2. ownership conflicts ----------------------------------------------
# Several skills deferring to the same owner is consistent; a conflict needs
# the same question pointing at different owners.
$claimed = @($ownership | Group-Object Question | Where-Object {
    $froms   = @($_.Group | ForEach-Object { $_.From }    | Sort-Object -Unique)
    $targets = @($_.Group | ForEach-Object { $_.Targets } | Sort-Object -Unique)
    ($froms.Count -gt 1) -and ($targets.Count -gt 1)
})

# ---- 3. description overlap ----------------------------------------------
$pairs = New-Object 'System.Collections.Generic.List[object]'
for ($i = 0; $i -lt $known.Count; $i++) {
    for ($j = $i + 1; $j -lt $known.Count; $j++) {
        $a = $known[$i]; $b = $known[$j]
        $ov = Get-OverlapCoefficient $grams[$a] $grams[$b]
        if ($ov -gt 0) {
            $pairs.Add([pscustomobject]@{ A = $a; B = $b; Overlap = $ov })
        }
    }
}
$topPairs = @($pairs | Sort-Object Overlap -Descending | Select-Object -First 15)

$gramFreq = @{}
foreach ($k in $known) {
    foreach ($g in $grams[$k]) {
        if (-not $gramFreq.ContainsKey($g)) { $gramFreq[$g] = 0 }
        $gramFreq[$g] = $gramFreq[$g] + 1
    }
}
$boilerLine = [Math]::Floor(0.7 * $known.Count)
$boilerSet  = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($e in $gramFreq.GetEnumerator()) {
    if ($e.Value -gt $boilerLine) { [void]$boilerSet.Add($e.Key) }
}

# ---- 4. common_rule.md ----------------------------------------------------
$crMentioned = New-Object 'System.Collections.Generic.HashSet[string]'
$crPath = Join-Path $repo 'common_rule.md'
if (Test-Path -LiteralPath $crPath) {
    $ct = Read-Text $crPath
    foreach ($m in [regex]::Matches($ct, '`([a-z][a-z0-9]*(?:-[a-z0-9]+)+)`')) {
        $tok = $m.Groups[1].Value
        if ($known -contains $tok) { [void]$crMentioned.Add($tok); continue }
        foreach ($s in $SKILL_SUFFIX) {
            if ($tok.EndsWith($s)) {
                $errors.Add("[common_rule] names unknown skill '$tok'")
                break
            }
        }
    }
}
$crMissing = @($known | Where-Object { -not $crMentioned.Contains($_) })

# ---- report ----------------------------------------------------------------
$sb = New-Object 'System.Text.StringBuilder'
function Add-Line([string]$s) { [void]$sb.AppendLine($s) }

Add-Line "# Skill relations report"
Add-Line ""
Add-Line "generated by scripts/check-relations.ps1 -- advisory, needs a human decision"
Add-Line ""
Add-Line "- skills: $($known.Count)"
Add-Line "- skills with evals.json: $($evalStats.WithEvals) (scenarios: $($evalStats.Scenarios))"
Add-Line "- hard errors: $($errors.Count)"
Add-Line ""

Add-Line "## 1. Reference graph"
Add-Line ""
Add-Line "| skill | out | in |"
Add-Line "| --- | --- | --- |"
foreach ($k in $known) {
    Add-Line "| $k | $($edges[$k].Count) | $($inDegree[$k]) |"
}
Add-Line ""
Add-Line "orphan skills (no reference in, no reference out): $(if ($orphans.Count) { $orphans -join ', ' } else { 'none' })"
Add-Line ""
Add-Line "mutual pairs (normal for split-of-labour, check they are not circular ownership):"
if ($mutual.Count -eq 0) { Add-Line "- none" } else { foreach ($m in $mutual) { Add-Line "- $m" } }
Add-Line ""
Add-Line "reference cycles of length 3-5: $($cycles.Count) (plain cross-references are expected in a split-of-labour graph; only the ownership conflicts in section 2 matter)"
foreach ($c in @($cycles | Select-Object -First 5)) { Add-Line "- $c" }
if ($cycles.Count -gt 5) { Add-Line "- ... $($cycles.Count - 5) more not listed" }
Add-Line ""

Add-Line "## 2. Ownership conflicts (same question, different owner)"
Add-Line ""
if ($claimed.Count -eq 0) {
    Add-Line "none -- rows that defer to the same skill from several skills are consistent, not conflicts"
} else {
    foreach ($g in $claimed) {
        Add-Line "- question: $($g.Name)"
        foreach ($r in $g.Group) { Add-Line "  - $($r.From) ($($r.File)) -> $($r.Targets)" }
    }
}
Add-Line ""
Add-Line "skills carrying an ownership table: $(($hasOwnTable | Sort-Object -Unique) -join ', ')"
Add-Line ""

Add-Line "## 3. Description overlap (character 2-gram overlap coefficient)"
Add-Line ""
Add-Line "| skill A | skill B | overlap | shared vocabulary (boilerplate removed) |"
Add-Line "| --- | --- | --- | --- |"
foreach ($p in $topPairs) {
    $shared = @()
    foreach ($g in $grams[$p.A]) {
        if (-not $grams[$p.B].Contains($g)) { continue }
        if ($boilerSet.Contains($g)) { continue }
        if ($g -notmatch '[^\x00-\x7F]') { continue }
        $shared += $g
    }
    $sharedText = (@($shared | Sort-Object | Select-Object -First 8) -join ' ')
    Add-Line ("| {0} | {1} | {2:N2} | {3} |" -f $p.A, $p.B, $p.Overlap, $sharedText)
}
Add-Line ""
Add-Line "boilerplate 2-grams dropped (shared by more than $boilerLine of $($known.Count) descriptions): $((@($boilerSet) | Sort-Object) -join ' ')"
Add-Line ""

Add-Line "## 4. common_rule.md"
Add-Line ""
Add-Line "skills never mentioned in common_rule.md: $(if ($crMissing.Count) { $crMissing -join ', ' } else { 'none' })"
Add-Line ""

Add-Line "## 5. evals.json"
Add-Line ""
Add-Line "warnings:"
if ($warns.Count -eq 0) { Add-Line "- none" } else { foreach ($w in $warns) { Add-Line "- $w" } }
Add-Line ""
Add-Line "errors:"
if ($errors.Count -eq 0) { Add-Line "- none" } else { foreach ($e in $errors) { Add-Line "- $e" } }

$reportDir = Split-Path -Parent $ReportPath
if (-not (Test-Path -LiteralPath $reportDir)) {
    New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
}
[IO.File]::WriteAllText($ReportPath, $sb.ToString(), (New-Object 'System.Text.UTF8Encoding'($false)))

Write-Host ''
Write-Host "skills scanned: $($known.Count)"
Write-Host "evals.json: $($evalStats.WithEvals) skills, $($evalStats.Scenarios) scenarios"
Write-Host "mutual pairs: $($mutual.Count)   cycles: $($cycles.Count)   orphan skills: $($orphans.Count)"
Write-Host "ownership conflicts: $($claimed.Count)"
Write-Host "top description overlap: $(if ($topPairs.Count) { '{0} / {1} = {2:N2}' -f $topPairs[0].A, $topPairs[0].B, $topPairs[0].Overlap } else { 'n/a' })"
Write-Host "report: $ReportPath"
foreach ($e in $errors) { Write-Host "[ERROR] $e" }
foreach ($w in $warns)  { Write-Host "[WARN]  $w" }
Write-Host ''
Write-Host "errors: $($errors.Count)   warnings: $($warns.Count)"

if ($errors.Count -gt 0) { exit 1 }
Write-Host 'OK'
exit 0
