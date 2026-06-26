# run-agent.ps1 - Spawn a coding agent with git worktree isolation (multi-repo)
# Usage: .\run-agent.ps1 -TaskName "add-dark-mode" -Description "Add dark mode" [-RepoUrl "..."] [-RepoName "..."]

param(
    [Parameter(Mandatory)] [string]$TaskName,
    [Parameter(Mandatory)] [string]$Description,
    [string]$Base = "master",
    [string]$Agent = "codex",
    [string]$RepoUrl = "",          # Git URL for target project repo
    [string]$RepoName = "",         # Short name, derived from URL if blank
    [switch]$Manual = $false,       # Manual mode: prepare workspace only, user runs Codex in VSCode
    [switch]$Preview = $true        # Auto-open preview in browser for HTML files after agent runs
)

$ErrorActionPreference = "Continue"
$ScriptDir = Split-Path $PSCommandPath -Parent

# ─ Determine target repository ─
$defaultRepoUrl = "https://gitee.com/microscopic-marveler/openclaw-big.git"
$defaultRepoName = "openclaw-big"
if (-not $RepoUrl) {
    $RepoUrl = $defaultRepoUrl
    $RepoName = $defaultRepoName
}
if (-not $RepoName) {
    # Extract repo name from URL: .../owner/repo.git -> repo
    $RepoName = ($RepoUrl -split '/')[-1] -replace '\.git$', ''
}

# Worktrees go OUTSIDE any clone, in a shared pool
$WorktreePool = "$ScriptDir\..\.worktrees"
if (-not (Test-Path $WorktreePool)) { New-Item -ItemType Directory -Path $WorktreePool -Force | Out-Null }
$WorktreeDir = "$WorktreePool\$RepoName-$TaskName"
$Branch = "feature/$TaskName"

# Clone/update target repo
$TargetRepo = "$ScriptDir\..\.repos\$RepoName"
$needsClone = -not (Test-Path "$TargetRepo\.git")

if ($needsClone) {
    Write-Host "[REPO] Cloning $RepoUrl into $TargetRepo ..." -ForegroundColor Gray
    git clone $RepoUrl $TargetRepo 2>&1 | Out-Null
}

Push-Location $TargetRepo
git fetch origin $Base 2>$null
Pop-Location

. "$ScriptDir\gitee-api.ps1"

# Parse owner/repo from URL for Gitee API
$apiOwner, $apiRepo = "", ""
if ($RepoUrl -match "gitee\.com/([^/]+)/([^/]+?)(\.git)?$") {
    $apiOwner = $matches[1]
    $apiRepo = $matches[2]
}

$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

Write-Host "=== Clawdbot Agent Spawner ===" -ForegroundColor Cyan
Write-Host "Task:       $TaskName"
Write-Host "Repo:       $apiOwner/$apiRepo ($RepoUrl)"
Write-Host "Branch:     $Branch (from $Base)"
Write-Host "Agent:      $Agent"
Write-Host "Worktree:   $WorktreeDir"

# 1. Create git worktree
Push-Location $TargetRepo
try {
    if (Test-Path $WorktreeDir) {
        Write-Host "Removing stale worktree..." -ForegroundColor Yellow
        git worktree remove "$WorktreeDir" --force 2>$null
    }

    $result = git worktree add "$WorktreeDir" -b $Branch "origin/$Base" 2>&1
    if ($LASTEXITCODE -ne 0) {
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
    repoUrl     = $RepoUrl
    repoName    = $RepoName
    apiOwner    = $apiOwner
    apiRepo     = $apiRepo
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
3. Create PR on Gitee ($apiOwner/$apiRepo)

CONSTRAINTS:
- Focus on the task only
- Output will be auto-previewed in browser via file:// — polish the UI
- Skip Playwright/E2E tests unless explicitly asked — just write clean working code
- If blocked, explain and exit cleanly
"@

# 5. Summary
Write-Host ""
Write-Host "=== Agent Ready ===" -ForegroundColor Cyan
Write-Host "Worktree: $WorktreeDir"
Write-Host "Branch:   $Branch"
if ($Manual) {
    Write-Host ""
    Write-Host "MANUAL MODE — Open in VSCode:" -ForegroundColor Green
    Write-Host "  code $WorktreeDir"
    Write-Host ""
    Write-Host "Use Codex sidebar to write code, then tell me 'done' to continue PR flow."
}
Write-Host ""

# 6. Auto-preview: open in browser if HTML
$previewUrl = $null
if ($Preview -and (-not $Manual)) {
    $htmlFiles = Get-ChildItem $WorktreeDir -Filter "*.html" -File | Where-Object { $_.Name -ne "index.html" -or (Get-ChildItem $WorktreeDir -Filter "*.html" -File).Count -eq 1 }
    if ($htmlFiles) {
        $previewFile = $htmlFiles[0].FullName
        Write-Host ""
        Write-Host "[PREVIEW] Opening in browser..." -ForegroundColor Green
        Start-Process $previewFile
        $previewUrl = "file:///$($previewFile -replace '\\', '/')"
    }
}

# Sync to canvas dashboard
$CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-swarm-data.json"
try {
    Copy-Item $Registry $CanvasDataPath -Force -ErrorAction Stop
    Write-Host "[DASHBOARD] Data synced to canvas" -ForegroundColor DarkGray
} catch {}

# Regenerate workspace dashboard HTML
& "$ScriptDir\update-dashboard.ps1" 2>$null

return @{
    TaskName   = $TaskName
    Worktree   = $WorktreeDir
    Branch     = $Branch
    Prompt     = $PROMPT
    Stack      = $stackStr
    RepoName   = $RepoName
    Manual     = $Manual
    PreviewUrl = $previewUrl
}
