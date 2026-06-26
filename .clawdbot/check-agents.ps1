# check-agents.ps1 — Health check for all active agent sessions (Windows-native)
# Checks: worktree existence, branch status, PR/CI/reviews via gh CLI
# Cron: every 10 minutes via OpenClaw (already set)
# Exit 0 = ok, 1 = issues found

param([switch]$Quiet)

$ScriptDir = Split-Path $PSCommandPath -Parent
$RepoRoot = Resolve-Path "$ScriptDir\.."
$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss zzz")

Write-Host "=== Agent Swarm Health Check — $Timestamp ===" -ForegroundColor Cyan

if (-not (Test-Path $Registry)) {
    Write-Host "No active tasks registry." -ForegroundColor Green
    exit 0
}

try {
    $data = Get-Content $Registry -Raw | ConvertFrom-Json
} catch {
    Write-Host "Registry parse error: $_" -ForegroundColor Red
    exit 1
}

$tasks = @($data.tasks)
if ($tasks.Count -eq 0) {
    Write-Host "No active tasks." -ForegroundColor Green
    exit 0
}

Write-Host "Active tasks: $($tasks.Count)"
Write-Host ""

$issuesFound = 0
$completedTasks = @()

foreach ($task in $tasks) {
    if ($task.status -eq "merged" -or $task.status -eq "completed") { continue }

    Write-Host "── $($task.task)" -ForegroundColor Yellow
    Write-Host "  Description: $($task.description)"

    # Check 1: Worktree exists
    if (Test-Path $task.worktree) {
        Write-Host "  Worktree:    ✔ exists" -ForegroundColor Green
    } else {
        Write-Host "  Worktree:    ✘ MISSING" -ForegroundColor Red
        $issuesFound++
    }

    # Check 2: Branch exists
    Push-Location $RepoRoot
    $branchExists = $false
    try {
        $null = git rev-parse --verify "origin/$($task.branch)" 2>$null
        if ($LASTEXITCODE -eq 0) { $branchExists = $true }
    } catch {}
    try {
        $null = git rev-parse --verify $task.branch 2>$null
        if ($LASTEXITCODE -eq 0) { $branchExists = $true }
    } catch {}
    Pop-Location

    if ($branchExists) {
        Write-Host "  Branch:      ✔ $($task.branch)" -ForegroundColor Green
    } else {
        Write-Host "  Branch:      ⚠ not pushed yet" -ForegroundColor Yellow
    }

    # Check 3: PR via gh CLI
    $prNumber = $null
    if ($task.pr -and $task.pr -ne "null") {
        $prNumber = $task.pr
    } else {
        try {
            $prResult = gh pr list --head $task.branch --state open --json number --jq '.[0].number' 2>$null | Out-String
            $prResult = $prResult.Trim()
            if ($prResult -match '^\d+$') { $prNumber = $prResult }
        } catch {}
    }

    if ($prNumber) {
        try {
            $prData = gh pr view $prNumber --json state,title,statusCheckRollup,reviews 2>$null | ConvertFrom-Json
            Write-Host "  PR:          #$prNumber ($($prData.state))"

            # CI checks
            $ciChecks = @($prData.statusCheckRollup)
            $ciPassed = ($ciChecks | Where-Object { $_.status -eq "COMPLETED" -and $_.conclusion -eq "SUCCESS" }).Count
            $ciTotal = $ciChecks.Count
            $ciColor = if ($ciPassed -eq $ciTotal -and $ciTotal -gt 0) { "Green" } else { "Yellow" }
            Write-Host "  CI:          $ciPassed/$ciTotal passed" -ForegroundColor $ciColor

            # Reviews
            $reviews = @($prData.reviews)
            $approvals = ($reviews | Where-Object { $_.state -eq "APPROVED" }).Count
            Write-Host "  Reviews:     $approvals approved"

            # DoD check
            $ciAllGreen = ($ciPassed -eq $ciTotal -and $ciTotal -gt 0)
            $reviewsOk = ($approvals -ge 3)

            if ($ciAllGreen -and $reviewsOk -and $prData.state -eq "OPEN") {
                Write-Host "  ✔ DEFINITION OF DONE MET!" -ForegroundColor Green
                $completedTasks += @{
                    task     = $task.task
                    prNumber = $prNumber
                    prTitle  = $prData.title
                    branch   = $task.branch
                }
            } else {
                Write-Host "  Still in progress" -ForegroundColor Gray
            }
        } catch {
            Write-Host "  PR:          #$prNumber (gh CLI error)" -ForegroundColor Yellow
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

        # Feishu webhook if configured
        if ($env:FEISHU_WEBHOOK_URL) {
            $body = @{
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
                                content = "**$($c.prTitle)**`nBranch: ``$($c.branch)`` `nCI: ✅ Reviews: ✅ `nTask: $($c.task)"
                                tag = "lark_md"
                            }
                        }
                    )
                }
            } | ConvertTo-Json -Depth 6

            try {
                Invoke-RestMethod -Uri $env:FEISHU_WEBHOOK_URL -Method Post -Body $body -ContentType "application/json" | Out-Null
                Write-Host "  ↳ Feishu notification sent" -ForegroundColor Green
            } catch {
                Write-Host "  ↳ Feishu notification failed: $_" -ForegroundColor Red
            }
        }
    }
}

if ($issuesFound -gt 0) {
    Write-Host "⚠ $issuesFound issue(s) detected" -ForegroundColor Red
}

Write-Host "=== Check complete ===" -ForegroundColor Cyan
exit $issuesFound
