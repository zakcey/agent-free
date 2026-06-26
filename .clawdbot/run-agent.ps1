# run-agent.ps1 - Spawn a coding agent with git worktree isolation
# Usage: .\run-agent.ps1 -TaskName "add-dark-mode" -Description "Add dark mode"
param(
    [Parameter(Mandatory)] [string]$TaskName,
    [Parameter(Mandatory)] [string]$Description,
    [string]$Base = "master",
    [string]$Agent = "codex"
)

$ErrorActionPreference = "Continue"
$ScriptDir = Split-Path $PSCommandPath -Parent
$RepoRoot = Resolve-Path "$ScriptDir\.."
$WorktreeDir = "$RepoRoot\.worktrees\$TaskName"
$Branch = "feature/$TaskName"
$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

. "$ScriptDir\gitee-api.ps1"

Write-Host "=== Clawdbot Agent Spawner (Windows) ===" -ForegroundColor Cyan
Write-Host "Task:       $TaskName"
Write-Host "Branch:     $Branch (from $Base)"
Write-Host "Agent:      $Agent"
Write-Host "Worktree:   $WorktreeDir"

# 1. Create git worktree
Push-Location $RepoRoot
try {
    git fetch origin $Base 2>$null

    if (Test-Path $WorktreeDir) {
        Write-Host "Removing stale worktree..." -ForegroundColor Yellow
        git worktree remove "$WorktreeDir" --force 2>$null
    }

    $result = git worktree add "$WorktreeDir" -b $Branch "origin/$Base" 2>&1
    if ($LASTEXITCODE -ne 0) {
        # Git writes normal output to stderr on Windows, retry with local base
        if (-not (Test-Path "$WorktreeDir")) {
            git worktree add "$WorktreeDir" -b $Branch $Base 2>&1 | Out-Null
        }
    }
    Write-Host "[OK] Worktree created" -ForegroundColor Green
} catch {
    Write-Host "[WARN] Worktree: $_" -ForegroundColor Yellow
}
Pop-Location

# 2. Detect tech stack
Push-Location $WorktreeDir
$stack = @()
if (Test-Path "package.json") { $stack += "Node.js" }
if (Get-ChildItem *.py -ErrorAction SilentlyContinue) { $stack += "Python" }
if (Get-ChildItem *.ps1 -ErrorAction SilentlyContinue) { $stack += "PowerShell" }
$stackStr = ($stack | Select-Object -Unique) -join ", "
if (-not $stackStr) { $stackStr = "generic" }
Pop-Location
Write-Host "Stack:      $stackStr"

# 3. Register task
$taskEntry = [ordered]@{
    id          = $TaskName
    task        = $TaskName
    description = $Description
    agent       = $Agent
    branch      = $Branch
    base        = $Base
    worktree    = $WorktreeDir
    stack       = $stackStr
    status      = "running"
    started     = $Timestamp
    pr          = $null
    attempts    = 0
    maxAttempts = 3
}

$registryData = if (Test-Path $Registry) {
    try { Get-Content $Registry -Raw | ConvertFrom-Json -AsHashtable } catch { @{ tasks = @() } }
} else { @{ tasks = @() } }

$registryData.tasks = @($registryData.tasks | Where-Object { $_.task -ne $TaskName })
$registryData.tasks += $taskEntry
$registryData | ConvertTo-Json -Depth 8 | Set-Content $Registry -Encoding UTF8
Write-Host "[OK] Registry updated" -ForegroundColor Green

# 4. Generate prompt for coding agent
$PROMPT = @"
CODING AGENT TASK
-----------------
Task: $TaskName
Description: $Description

Workspace: $WorktreeDir
Branch: $Branch (based on $Base)
Stack: $stackStr

GIT RULES:
1. You are on branch $Branch. NEVER commit to master.
2. Commit: feat/chore/fix(task): description
3. Before push: git fetch origin master && git rebase origin/master
4. NEVER force-push master. Use --force-with-lease on personal branches.
5. NO credentials, tokens, or large binaries in commits.

DELIVERABLES:
1. Working code in $WorktreeDir
2. Commits pushed to origin/$Branch
3. Create PR on Gitee (microscopic-marveler/openclaw-big)

CONSTRAINTS:
- Focus on the task only
- If blocked, explain and exit cleanly
"@

# 5. Summary
Write-Host ""
Write-Host "=== Agent Ready ===" -ForegroundColor Cyan
Write-Host "Worktree: $WorktreeDir"
Write-Host "Branch:   $Branch"
Write-Host ""

# Sync to canvas dashboard
$CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-swarm-data.json"
try {
    Copy-Item $RegistryPath $CanvasDataPath -Force -ErrorAction Stop
    Write-Host "[DASHBOARD] Data synced to canvas" -ForegroundColor DarkGray
} catch {}

# Regenerate workspace dashboard HTML
& "$ScriptDir\update-dashboard.ps1" 2>$null

return @{
    TaskName = $TaskName
    Worktree = $WorktreeDir
    Branch   = $Branch
    Prompt   = $PROMPT
    Stack    = $stackStr
}
