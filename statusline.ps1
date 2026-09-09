# Claude Code statusLine script (PowerShell / Windows)
# Shows: context window usage, tracked repos + branch/dirty/ahead-behind, 5h & weekly rate limits.
#
# Configure via settings.json:
#   "statusLine": { "type": "command", "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:\\path\\to\\statusline.ps1\"" }

# --- Edit this list with the repos you want tracked ---
$Repos = @(
    "C:\path\to\repo-one",
    "C:\path\to\repo-two",
    "C:\path\to\repo-three"
)

$data = [Console]::In.ReadToEnd() | ConvertFrom-Json

# --- ANSI colors ---
$ESC    = [char]27
$RED    = "$ESC[31m"
$YELLOW = "$ESC[33m"
$GREEN  = "$ESC[32m"
$RESET  = "$ESC[0m"
$BLINK  = "$ESC[5m"

$CompactWarningThreshold = 70

function Get-ColorForPct($p) {
    if ($p -ge 80) { return $RED }
    elseif ($p -ge 50) { return $YELLOW }
    else { return $GREEN }
}

# --- Context window usage ---
$used  = $data.context_window.total_input_tokens
$limit = $data.context_window.context_window_size
$pct   = $data.context_window.used_percentage
$model = $data.model.display_name

if ($null -eq $used) { $used = 0 }
if ($null -eq $limit) { $limit = 200000 }
if ($null -eq $pct) { $pct = 0 }
if ($null -eq $model) { $model = "Claude" }

$pct = [math]::Floor([double]$pct)
$filled = [math]::Floor($pct / 10)
$empty  = 10 - $filled
$ctxColor = Get-ColorForPct $pct

if ($pct -ge $CompactWarningThreshold) {
    # Native terminal blink attribute (\e[5m). Support varies by terminal;
    # some ignore it and just render the text in solid red instead.
    $bar = "${BLINK}${RED}COMPACT RECOMMENDED!${RESET}"
} else {
    $bar = ('#' * $filled) + ('-' * $empty)
}

# --- Per-repo branch, dirty flag, ahead/behind ---
function Get-RepoLabel($repoPath) {
    if (-not (Test-Path $repoPath)) { return $null }
    try {
        $branch = git -C "$repoPath" branch --show-current 2>$null
        $repoName = Split-Path -Leaf $repoPath
        if ([string]::IsNullOrEmpty($branch)) { return "[${repoName}:?]" }

        # Ahead/behind vs upstream. Uses the last local fetch, does NOT fetch over the network.
        $aheadBehindLabel = ""
        $raw = git -C "$repoPath" rev-list --left-right --count "@{u}...HEAD" 2>$null
        if (-not [string]::IsNullOrEmpty($raw)) {
            $parts = $raw -split "\s+"
            if ($parts.Count -eq 2) {
                $behind = [int]$parts[0]
                $ahead  = [int]$parts[1]
                $pieces = @()
                if ($ahead -gt 0)  { $pieces += "^$ahead" }
                if ($behind -gt 0) { $pieces += "v$behind" }
                if ($pieces.Count -gt 0) { $aheadBehindLabel = " " + ($pieces -join " ") }
            }
        }

        # Dirty working tree flag
        $dirty = git -C "$repoPath" status --porcelain 2>$null
        $dirtyLabel = ""
        if (-not [string]::IsNullOrEmpty($dirty)) { $dirtyLabel = "*" }

        return "[${repoName}:${branch}${dirtyLabel}${aheadBehindLabel}]"
    } catch { return $null }
}

$repoLines = @()
foreach ($repoPath in $Repos) {
    $label = Get-RepoLabel $repoPath
    if ($label) { $repoLines += $label }
}

# --- Rate limits (Pro/Max plans only; field is absent otherwise) ---
function Format-TimeLeft($epochSeconds) {
    if ($null -eq $epochSeconds) { return "" }
    try {
        $resetDate = [DateTimeOffset]::FromUnixTimeSeconds([int64]$epochSeconds).ToLocalTime()
        $span = $resetDate - (Get-Date)
        if ($span.TotalSeconds -le 0) { return "" }
        $h = [math]::Floor($span.TotalHours)
        $m = $span.Minutes
        return " (resets ${h}h${m}m)"
    } catch { return "" }
}

$rateLabel = ""
$fiveHour    = $data.rate_limits.five_hour.used_percentage
$fiveHourRst = $data.rate_limits.five_hour.resets_at
$weekly      = $data.rate_limits.seven_day.used_percentage
$weeklyRst   = $data.rate_limits.seven_day.resets_at

if ($null -ne $fiveHour -or $null -ne $weekly) {
    $fh = if ($null -ne $fiveHour) { [math]::Floor([double]$fiveHour) } else { $null }
    $wk = if ($null -ne $weekly) { [math]::Floor([double]$weekly) } else { $null }

    $fhStr = if ($null -ne $fh) {
        $c = Get-ColorForPct $fh
        "${c}5h:${fh}%${RESET}$(Format-TimeLeft $fiveHourRst)"
    } else { "5h:-" }

    $wkStr = if ($null -ne $wk) {
        $c = Get-ColorForPct $wk
        "${c}wk:${wk}%${RESET}$(Format-TimeLeft $weeklyRst)"
    } else { "wk:-" }

    $rateLabel = " | $fhStr $wkStr"
}

$contextLine = "[$model] Ctx: $used/$limit (${ctxColor}${pct}%${RESET}) [$bar]$rateLabel"

$allLines = $repoLines + $contextLine
Write-Output ($allLines -join "`n")
