# check-agents.ps1 — Agent swarm health check (multi-repo, Gitee native)
# Cron: every 10 minutes via OpenClaw
# Each task carries its own repo/owner info

param([switch]$Quiet)

$ScriptDir = Split-Path $PSCommandPath -Parent
$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss zzz")

. "$ScriptDir\gitee-api.ps1"

Write-Host "=== Agent Swarm Health Check — $Timestamp ===" -ForegroundColor Cyan

if (-not (Test-Path $Registry)) {
    Write-Host "No active tasks." -ForegroundColor Green
    exit 0
}

try { $data = Get-Content $Registry -Raw | ConvertFrom-Json }
catch { Write-Host "Registry parse error" -ForegroundColor Red; exit 1 }

$tasks = @($data.tasks)
$activeTasks = $tasks | Where-Object { $_.status -ne "done" -and $_.status -ne "merged" -and $_.status -ne "completed" }

if ($activeTasks.Count -eq 0) {
    Write-Host "No active tasks." -ForegroundColor Green
    exit 0
}

Write-Host "Active tasks: $($activeTasks.Count)"
Write-Host ""

$issuesFound = 0
$completedTasks = @()

foreach ($task in $activeTasks) {
    Write-Host "── $($task.task) [$($task.repoName)]" -ForegroundColor Yellow
    Write-Host "  Description: $($task.description)"

    # Check 1: Worktree exists
    if ($task.worktree -and (Test-Path $task.worktree)) {
        Write-Host "  Worktree:    OK" -ForegroundColor Green
    } else {
        Write-Host "  Worktree:    MISSING" -ForegroundColor Red
        $issuesFound++
    }

    # Check 2: Branch pushed
    $owner = if ($task.apiOwner) { $task.apiOwner } else { $task.owner }
    $repo  = if ($task.apiRepo)  { $task.apiRepo  } else { $task.repo }
    $branchExists = $false
    if ($env:GITEE_TOKEN -and $owner -and $repo) {
        try {
            if (Get-GiteeBranch -Branch $task.branch -Owner $owner -Repo $repo) { $branchExists = $true }
        } catch {}
    }

    if ($branchExists) {
        Write-Host "  Branch:      $($task.branch)" -ForegroundColor Green
    } else {
        Write-Host "  Branch:      not pushed yet / unknown" -ForegroundColor Gray
    }

    # Check 3: PR
    $prNumber = $null
    if ($task.pr -and $task.pr -ne "null") {
        $prNumber = [int]$task.pr
    } elseif ($env:GITEE_TOKEN -and $branchExists) {
        try {
            $prs = Get-GiteePR -Head $task.branch -Owner $owner -Repo $repo
            if ($prs -and $prs.Count -gt 0) { $prNumber = $prs[0].number }
        } catch {}
    }

    if ($prNumber) {
        try {
            $pr = Get-GiteePRByNumber -Number $prNumber -Owner $owner -Repo $repo
            $prLabel = "PR #$prNumber ($($pr.state))"
            Write-Host "  PR:          $prLabel — $($pr.title)"

            if ($pr.mergeable) {
                Write-Host "  Mergeable:   Yes" -ForegroundColor Green
            } else {
                Write-Host "  Mergeable:   Conflicts" -ForegroundColor Red
            }

            $comments = Get-GiteePRComments -Number $prNumber -Owner $owner -Repo $repo
            $approvalComments = 0
            if ($comments) {
                $approvalComments = ($comments | Where-Object {
                    $_.body -match "(?i)(LGTM|approved|looks.good|通过|审查通过|✅)"
                }).Count
                Write-Host "  Reviews:     $($comments.Count) comments ($approvalComments approvals)"
            }

            $dodMet = $pr.mergeable -and $approvalComments -ge 1 -and $pr.state -eq "open"
            if ($dodMet) {
                Write-Host "  DoD READY FOR MERGE" -ForegroundColor Green
                $completedTasks += @{
                    task = $task.task; prNumber = $prNumber; prTitle = $pr.title
                    repo = "$owner/$repo"; branch = $task.branch
                }
            } else {
                $missing = @()
                if (-not ($pr.mergeable)) { $missing += "mergeable" }
                if ($approvalComments -lt 1) { $missing += "approved" }
                if ($pr.state -ne "open") { $missing += "open" }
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

Write-Host ("────────────────────────")
Write-Host "Issues: $issuesFound | DoD ready: $($completedTasks.Count)"
Write-Host ""

if ($completedTasks.Count -gt 0) {
    foreach ($c in $completedTasks) {
        Write-Host "DOD: PR #$($c.prNumber) ($($c.task)) on $($c.repo)" -ForegroundColor Green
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
                                content = "**$($c.prTitle)**`nRepo: $($c.repo)`nBranch: $($c.branch)`nMergeable / Approved: YES"
                                tag = "lark_md"
                            }
                        }
                    )
                }
            } | ConvertTo-Json -Depth 6 -Compress
            try {
                Invoke-RestMethod -Uri $env:FEISHU_WEBHOOK_URL -Method Post -Body $card -ContentType "application/json" | Out-Null
                Write-Host "  Feishu notification sent" -ForegroundColor Green
            } catch {
                Write-Host "  Feishu send failed: $_" -ForegroundColor Red
            }
        }
    }
}

if ($issuesFound -gt 0) { Write-Host "WARN: $issuesFound issue(s)" -ForegroundColor Red }

# Sync dashboard
$CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-swarm-data.json"
try { Copy-Item $Registry $CanvasDataPath -Force -ErrorAction Stop } catch {}
& "$ScriptDir\update-dashboard.ps1" 2>$null

Write-Host "=== Check complete ===" -ForegroundColor Cyan
exit $issuesFound
