# run-agent.ps1 - Spawn a coding agent with git worktree isolation (multi-repo)
# Usage: .\run-agent.ps1 -TaskName "add-dark-mode" -Description "Add dark mode" [-RepoUrl "..."] [-RepoName "..."] [-Manual]

param(
    [Parameter(Mandatory)] [string]$TaskName,
    [Parameter(Mandatory)] [string]$Description,
    [string]$Base = "master",
    [string]$Agent = "codex",
    [string]$RepoUrl = "",
    [string]$RepoName = "",
    [switch]$Manual = $false,
    [switch]$Preview = $true
)

$ErrorActionPreference = "Continue"
$ScriptDir = Split-Path $PSCommandPath -Parent

# Determine target repository
$defaultRepoUrl = "https://gitee.com/microscopic-marveler/openclaw-big.git"
$defaultRepoName = "openclaw-big"
if (-not $RepoUrl) {
    $RepoUrl = $defaultRepoUrl
    $RepoName = $defaultRepoName
}
if (-not $RepoName) {
    $RepoName = ($RepoUrl -split '/')[-1] -replace '\.git$', ''
}

# Worktrees go OUTSIDE any clone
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

# Parse owner/repo from URL
$apiOwner, $apiRepo = "", ""
if ($RepoUrl -match "gitee\.com/([^/]+)/([^/]+?)(\.git)?$") {
    $apiOwner = $matches[1]
    $apiRepo = $matches[2]
}

$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

Write-Host "=== Agent Free Spawner ===" -ForegroundColor Cyan
Write-Host "Task:       $TaskName"
Write-Host "Repo:       $apiOwner/$apiRepo"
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

# 4. Generate prompt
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
- Output will be auto-previewed in browser -- polish the UI
- Skip E2E tests unless explicitly asked -- just write clean working code
- If blocked, explain and exit cleanly
"@

# 5. Branch: manual or auto
if ($Manual) {
    Write-Host ""
    Write-Host "MANUAL MODE -- Open in VSCode:" -ForegroundColor Green
    Write-Host "  code $WorktreeDir"
    Write-Host ""
    Write-Host "Use Codex sidebar to write code, then tell me 'done' to continue PR flow."
    Write-Host ""

    $CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-free-data.json"
    try { Copy-Item $Registry $CanvasDataPath -Force -ErrorAction Stop } catch {}
    & "$ScriptDir\update-dashboard.ps1" 2>$null

    return @{
        TaskName   = $TaskName
        Worktree   = $WorktreeDir
        Branch     = $Branch
        Prompt     = $PROMPT
        Stack      = $stackStr
        RepoName   = $RepoName
        Manual     = $Manual
        PreviewUrl = $null
    }
}

# ===== AUTO MODE: SPAWN CODING AGENT =====
$LogDir = "$ScriptDir\..\.agent-logs"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = "$LogDir\$TaskName.log"

Write-Host ""
Write-Host "=== Spawning Codex ===" -ForegroundColor Green
Write-Host "Log: $LogFile"

Push-Location $WorktreeDir

try {
    Write-Host "[CODEX] Running codex exec..."
    codex exec --dangerously-bypass-hook-trust --message $Description *>&1 | Tee-Object -FilePath $LogFile

    Write-Host "[GIT] Committing..."
    git add -A *>&1 | Out-File $LogFile -Append -Encoding UTF8
    $shortDesc = if ($Description.Length -gt 50) { $Description.Substring(0,50) + "..." } else { $Description }
    git commit -m "feat($TaskName): $shortDesc" *>&1 | Out-File $LogFile -Append -Encoding UTF8
    git push origin $Branch *>&1 | Out-File $LogFile -Append -Encoding UTF8

    if ($LASTEXITCODE -eq 0) {
        # Create PR
        $prScript = Join-Path $ScriptDir 'gitee-api.ps1'
        if (Test-Path $prScript) {
            $prResult = & $prScript -Owner $apiOwner -Repo $apiRepo -Title "feat: $TaskName" -Head $Branch -Base 'master' -Body $Description *>&1
            $prNum = $null
            if ($prResult -match 'number["\s:]+(\d+)') { $prNum = $Matches[1] }
            Write-Host "[PR] Created: $prNum" -ForegroundColor Green
            $finalStatus = if ($prNum) { 'pr_created' } else { 'committed' }
        } else {
            $finalStatus = 'committed'
        }
    } else {
        $finalStatus = 'failed'
    }
} catch {
    Write-Host "[FAIL] $_" -ForegroundColor Red
    $_ | Out-File $LogFile -Append -Encoding UTF8
    $finalStatus = 'failed'
}
Pop-Location

# 6. Update registry
$registryData = if (Test-Path $Registry) {
    try { Get-Content $Registry -Raw | ConvertFrom-Json -AsHashtable } catch { @{ tasks = @() } }
} else { @{ tasks = @() } }
$taskEntry = $registryData.tasks | Where-Object { $_.id -eq $TaskName }
if ($taskEntry) {
    $taskEntry.status = $finalStatus
    if ($prNum) {
        $taskEntry.pr = $prNum
        $taskEntry.prUrl = "https://gitee.com/$apiOwner/$apiRepo/pulls/$prNum"
    }
    $taskEntry.completed = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $registryData | ConvertTo-Json -Depth 8 | Set-Content $Registry -Encoding UTF8
    Write-Host "[REGISTRY] Updated — status: $finalStatus"
}

# 7. Sync canvas
$CanvasDataPath = "$env:USERPROFILE\.openclaw\canvas\agent-free-data.json"
try { Copy-Item $Registry $CanvasDataPath -Force -ErrorAction Stop } catch {}
& "$ScriptDir\update-dashboard.ps1" 2>$null

# 8. Preview HTML if exists
if ($Preview) {
    $htmlFiles = Get-ChildItem $WorktreeDir -Filter "*.html" -File -ErrorAction SilentlyContinue
    if ($htmlFiles -and $htmlFiles.Count -gt 0) {
        $firstNew = $htmlFiles | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        Write-Host "[PREVIEW] Opening $($firstNew.Name)..."
        Start-Process $firstNew.FullName
    }
}

Write-Host ""
Write-Host "=== Agent Free Task Complete: $TaskName ($finalStatus) ===" -ForegroundColor Green
