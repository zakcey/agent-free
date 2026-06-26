# finish-agent.ps1 — After manual VSCode coding is done, handle commit + push + PR
# Usage: .\finish-agent.ps1 -TaskName "countdown-timer"

param(
    [Parameter(Mandatory)] [string]$TaskName,
    [string]$CommitMsg = ""
)

$ErrorActionPreference = "Continue"
$ScriptDir = Split-Path $PSCommandPath -Parent
$Registry = "$ScriptDir\active-tasks.json"

if (-not (Test-Path $Registry)) { Write-Host "No registry found" -ForegroundColor Red; exit 1 }
$data = Get-Content $Registry -Raw | ConvertFrom-Json
$task = $data.tasks | Where-Object { $_.task -eq $TaskName } | Select-Object -First 1
if (-not $task) { Write-Host "Task '$TaskName' not found" -ForegroundColor Red; exit 1 }

. "$ScriptDir\gitee-api.ps1"

Write-Host "=== Finishing Agent: $TaskName ===" -ForegroundColor Cyan
Write-Host "Repo:   $($task.apiOwner)/$($task.apiRepo)"
Write-Host "Branch: $($task.branch)"
Write-Host ""

$Worktree = $task.worktree
if (-not (Test-Path $Worktree)) {
    Write-Host "Worktree missing: $Worktree" -ForegroundColor Red
    exit 1
}

Push-Location $Worktree

# 1. Check for changes
$changes = git status --porcelain
if (-not $changes) {
    Write-Host "No changes to commit — skipping to PR creation" -ForegroundColor Yellow
} else {
    # 2. Stage + commit
    git add -A
    if (-not $CommitMsg) {
        $CommitMsg = "feat: $TaskName"
    }
    git commit -m $CommitMsg 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Commit failed" -ForegroundColor Red
        Pop-Location
        exit 1
    }
    Write-Host "[OK] Committed: $CommitMsg" -ForegroundColor Green

    # 3. Push
    $pushResult = git push origin $($task.branch) 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Push failed: $pushResult" -ForegroundColor Red
        Pop-Location
        exit 1
    }
    Write-Host "[OK] Pushed to origin/$($task.branch)" -ForegroundColor Green
}

# 4. Create Gitee PR
$owner = $task.apiOwner
$repo  = $task.apiRepo
$pr = New-GiteePR -Title $CommitMsg -Head $task.branch -Base $task.base -Body $task.description -Owner $owner -Repo $repo
if ($pr) {
    Write-Host "[OK] PR #$($pr.number) created: $($pr.html_url)" -ForegroundColor Green

    # Update registry
    $task.pr = $pr.number
    $task.status = "pr_created"
    $task.completed = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    $data | ConvertTo-Json -Depth 8 | Set-Content $Registry -Encoding UTF8
    Write-Host "[OK] Registry updated" -ForegroundColor Green
} else {
    Write-Host "[FAIL] PR creation failed" -ForegroundColor Red
}

Pop-Location

# Sync dashboard
$CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-swarm-data.json"
try { Copy-Item $Registry $CanvasDataPath -Force -ErrorAction Stop } catch {}
& "$ScriptDir\update-dashboard.ps1" 2>$null
Copy-Item "$ScriptDir\..\agent-swarm-dashboard.html" "$env:USERPROFILE\.openclaw\canvas\documents\agent-swarm\index.html" -Force 2>$null

Write-Host ""
Write-Host "=== Done: PR #$($pr.number) ===" -ForegroundColor Cyan
