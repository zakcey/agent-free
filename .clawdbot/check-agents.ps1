# check-agents.ps1 — Agent swarm health check (Windows + Gitee native)
# Cron: every 10 minutes via OpenClaw
# Checks: worktree, branch pushed, PR state, mergeability, comments
# Only alerts on Definition of Done or critical failures

param([switch]$Quiet)

$ScriptDir = Split-Path $PSCommandPath -Parent
$RepoRoot = Resolve-Path "$ScriptDir\.."
$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss zzz")

# Load Gitee API
. "$ScriptDir\gitee-api.ps1"

Write-Host "=== Agent Swarm Health Check — $Timestamp ===" -ForegroundColor Cyan

if (-not $env:GITEE_TOKEN) {
    Write-Host "⚠ GITEE_TOKEN not set. PR/CI checks unavailable." -ForegroundColor Yellow
}

if (-not (Test-Path $Registry)) {
    Write-Host "No active tasks." -ForegroundColor Green
    exit 0
}

try { $data = Get-Content $Registry -Raw | ConvertFrom-Json }
catch { Write-Host "Registry parse error" -ForegroundColor Red; exit 1 }

$tasks = @($data.tasks)
$activeTasks = $tasks | Where-Object { $_.status -ne "merged" -and $_.status -ne "completed" }

if ($activeTasks.Count -eq 0) {
    Write-Host "No active tasks." -ForegroundColor Green
    exit 0
}

Write-Host "Active tasks: $($activeTasks.Count)"
Write-Host ""

$issuesFound = 0
$completedTasks = @()

foreach ($task in $activeTasks) {
    Write-Host "── $($task.task)" -ForegroundColor Yellow
    Write-Host "  Description: $($task.description)"

    # Check 1: Worktree exists
    if (Test-Path $task.worktree) {
        Write-Host "  Worktree:    ✔ exists" -ForegroundColor Green
    } else {
        Write-Host "  Worktree:    ✘ MISSING" -ForegroundColor Red
        $issuesFound++
    }

    # Check 2: Branch pushed to remote
    Push-Location $RepoRoot
    $branchExists = $false
    try {
        if ($env:GITEE_TOKEN) {
            $remoteBranch = Get-GiteeBranch -Branch $task.branch
            if ($remoteBranch) { $branchExists = $true }
        }
    } catch {}
    if (-not $branchExists) {
        try {
            $null = git rev-parse --verify "origin/$($task.branch)" 2>$null
            if ($LASTEXITCODE -eq 0) { $branchExists = $true }
        } catch {}
    }
    Pop-Location

    if ($branchExists) {
        Write-Host "  Branch:      ✔ $($task.branch)" -ForegroundColor Green
    } else {
        Write-Host "  Branch:      ⚠ not pushed yet" -ForegroundColor Yellow
    }

    # Check 3: PR via Gitee API
    $prNumber = $null
    if ($task.pr -and $task.pr -ne "null") {
        $prNumber = [int]$task.pr
    } elseif ($env:GITEE_TOKEN -and $branchExists) {
        try {
            $prs = Get-GiteePR -Head $task.branch
            if ($prs -and $prs.Count -gt 0) {
                $prNumber = $prs[0].number
            }
        } catch {}
    }

    if ($prNumber) {
        try {
            $pr = Get-GiteePRByNumber -Number $prNumber
            Write-Host "  PR:          #$prNumber ($($pr.state)) — $($pr.title)"

            # Mergeability
            if ($pr.mergeable) {
                Write-Host "  Mergeable:   ✔ Yes" -ForegroundColor Green
            } else {
                Write-Host "  Mergeable:   ✘ Conflicts" -ForegroundColor Red
            }

            # Comments as review proxy
            $comments = Get-GiteePRComments -Number $prNumber
            $approvalComments = 0
            if ($comments) {
                $approvalComments = ($comments | Where-Object { $_.body -match "(?i)(LGTM|approved|looks.good|通过|审查通过|✅)" }).Count
                Write-Host "  Reviews:     $($comments.Count) comments ($approvalComments approvals)"
            }

            # ── Definition of Done (Gitee adapted) ──
            $dodMergeable = $pr.mergeable -eq $true
            $dodReviewed = $approvalComments -ge 1  # Gitee lacks formal review system, use comment approval as proxy
            $dodState = $pr.state -eq "open"

            if ($dodMergeable -and $dodReviewed -and $dodState) {
                Write-Host "  ✔ DEFINITION OF DONE MET!" -ForegroundColor Green
                $completedTasks += @{
                    task     = $task.task
                    prNumber = $prNumber
                    prTitle  = $pr.title
                    branch   = $task.branch
                }
            } else {
                $missing = @()
                if (-not $dodMergeable) { $missing += "mergeable" }
                if (-not $dodReviewed) { $missing += "approved" }
                if (-not $dodState) { $missing += "open" }
                Write-Host "  In progress (missing: $($missing -join ', '))" -ForegroundColor Gray
            }
        } catch {
            Write-Host "  PR:          #$prNumber (API error)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  PR:          not yet created" -ForegroundColor Gray
    }

    Write-Host ""
}

# ── Summary ──
Write-Host ("─" * 40)
Write-Host "Issues: $issuesFound | DoD ready: $($completedTasks.Count)"
Write-Host ""

# ── Notification: Definition of Done ──
if ($completedTasks.Count -gt 0) {
    foreach ($c in $completedTasks) {
        Write-Host "→ DoD: PR #$($c.prNumber) ($($c.task)) Ready for merge" -ForegroundColor Green

        # Feishu webhook (if configured)
        if ($env:FEISHU_WEBHOOK_URL) {
            $card = @{
                msg_type = "interactive"
                card = @{
                    header = @{
                        title = @{ content = "PR #$($c.prNumber) Ready for Merge"; tag = "plain_text" }
                        template = "red"
                    }
                    elements = @(
                        @{
                            tag = "div"
                            text = @{
                                content = "**$($c.prTitle)**`nBranch: ``$($c.branch)`` `nMergeable: ✅ Comments: ✅ `nTask: $($c.task)"
                                tag = "lark_md"
                            }
                        }
                    )
                }
            } | ConvertTo-Json -Depth 6 -Compress

            try {
                Invoke-RestMethod -Uri $env:FEISHU_WEBHOOK_URL -Method Post -Body $card -ContentType "application/json" | Out-Null
                Write-Host "  ↳ Feishu notification sent" -ForegroundColor Green
            } catch {
                Write-Host "  ↳ Feishu send failed: $_" -ForegroundColor Red
            }
        } else {
            Write-Host "  (no webhook configured — set `$env:FEISHU_WEBHOOK_URL to enable)" -ForegroundColor Gray
        }
    }
}

if ($issuesFound -gt 0) {
    Write-Host "⚠ $issuesFound issue(s) detected" -ForegroundColor Red
}

# Sync to canvas dashboard
$CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-swarm-data.json"
try {
    Copy-Item $Registry $CanvasDataPath -Force -ErrorAction Stop
    Write-Host "[DASHBOARD] Data synced to canvas" -ForegroundColor DarkGray
} catch {
    Write-Host "[DASHBOARD] Sync failed: $_" -ForegroundColor DarkGray
}

# Regenerate workspace dashboard HTML
& "$ScriptDir\update-dashboard.ps1" 2>$null

Write-Host "=== Check complete ===" -ForegroundColor Cyan
exit $issuesFound
