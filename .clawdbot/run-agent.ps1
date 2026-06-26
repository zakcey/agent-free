# run-agent.ps1 — Windows-native: spawn coding agent via git worktree + OpenClaw sub-agent
# Usage: .\run-agent.ps1 -TaskName "fix-login-bug" -Description "Fix login timeout" [-Base "master"]
param(
    [Parameter(Mandatory)] [string]$TaskName,
    [Parameter(Mandatory)] [string]$Description,
    [string]$Base = "master"
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path $PSCommandPath -Parent
$RepoRoot = Resolve-Path "$ScriptDir\.."
$WorktreeDir = "$RepoRoot\.worktrees\$TaskName"
$Branch = "feature/$TaskName"
$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

Write-Host "=== Clawdbot Agent Spawner (Windows) ===" -ForegroundColor Cyan
Write-Host "Task:       $TaskName"
Write-Host "Branch:     $Branch (from $Base)"
Write-Host "Worktree:   $WorktreeDir"

# ── Create git worktree ──
Push-Location $RepoRoot
try {
    git fetch origin $Base 2>$null
    git worktree add $WorktreeDir -b $Branch origin/$Base 2>$null
    if ($LASTEXITCODE -ne 0) {
        git worktree add $WorktreeDir -b $Branch $Base
    }
    Write-Host "Worktree:   created" -ForegroundColor Green
} catch {
    Write-Host "Worktree error: $_" -ForegroundColor Yellow
}
Pop-Location

# ── Detect tech stack ──
Push-Location $WorktreeDir
$stack = @()
if (Test-Path "package.json") { $stack += "Node.js" }
if (Get-ChildItem *.py -ErrorAction SilentlyContinue | Where-Object { $_ }) { $stack += "Python" }
if (Get-ChildItem *.ps1 -ErrorAction SilentlyContinue | Where-Object { $_ }) { $stack += "PowerShell" }
$stackStr = $stack -join ", "
if (-not $stackStr) { $stackStr = "generic" }
Pop-Location

Write-Host "Stack:      $stackStr"

# ── Register task ──
$taskEntry = @{
    task        = $TaskName
    description = $Description
    branch      = $Branch
    base        = $Base
    worktree    = $WorktreeDir
    stack       = $stackStr
    status      = "running"
    started     = $Timestamp
    pr          = $null
}

$registryData = if (Test-Path $Registry) {
    try { Get-Content $Registry -Raw | ConvertFrom-Json -AsHashtable } catch { @{ tasks = @() } }
} else { @{ tasks = @() } }

$registryData.tasks = @($registryData.tasks | Where-Object { $_.task -ne $TaskName })
$registryData.tasks += $taskEntry
$registryData | ConvertTo-Json -Depth 6 | Set-Content $Registry -Encoding UTF8

Write-Host "Registry:   updated" -ForegroundColor Green

# ── Agent prompt ──
$PROMPT = @"
You are a coding agent working on: **$TaskName**

## Task
$Description

## Workspace
$WorktreeDir

## Git Rules (from GIT-WORKFLOW.md)
1. Branch: `$Branch` (from `$Base`)
2. Commits: `feat/fix/chore: <description>` — conventional commits
3. Before push: `git fetch origin master && git rebase origin/master`
4. NEVER force-push master. Personal branches: `--force-with-lease` only
5. Push when done. Create MR against master.
6. Clean up after merge: delete remote branch, `git worktree remove`

## Tech Stack
$stackStr

## Deliverables
1. Working code in `$WorktreeDir`
2. Pushed branch `$Branch`
3. MR created via `gh pr create` with description of changes
"@

Write-Host ""
Write-Host "=== Agent spawned ===" -ForegroundColor Cyan
Write-Host "Worktree: $WorktreeDir"
Write-Host ""
Write-Host "Next: spawn OpenClaw sub-agent with this task, or open a terminal at the worktree."
Write-Host ""
Write-Host "──── PROMPT ────"
Write-Host $PROMPT
Write-Host "──── END ────"

return @{
    TaskName   = $TaskName
    Worktree   = $WorktreeDir
    Branch     = $Branch
    Prompt     = $PROMPT
}
