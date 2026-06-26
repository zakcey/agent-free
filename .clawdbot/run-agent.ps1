# run-agent.ps1 — Spawn a coding agent with git worktree isolation (Windows + Gitee + Codex)
# Usage: .\run-agent.ps1 -TaskName "add-dark-mode" -Description "Add dark mode toggle to settings" [-Base "master"]
param(
    [Parameter(Mandatory)] [string]$TaskName,
    [Parameter(Mandatory)] [string]$Description,
    [string]$Base = "master",
    [string]$Agent = "codex"  # codex | claude | auto
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path $PSCommandPath -Parent
$RepoRoot = Resolve-Path "$ScriptDir\.."
$WorktreeDir = "$RepoRoot\.worktrees\$TaskName"
$Branch = "feature/$TaskName"
$Registry = "$ScriptDir\active-tasks.json"
$Timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

# Load Gitee API
. "$ScriptDir\gitee-api.ps1"

Write-Host "╔══════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║   Clawdbot Agent Spawner (Win)       ║" -ForegroundColor Cyan
Write-Host "╚══════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Task:       $TaskName"
Write-Host "  Branch:     $Branch (← $Base)"
Write-Host "  Agent:      $Agent"
Write-Host "  Worktree:   $WorktreeDir"

# ── 1. Create git worktree ──
Push-Location $RepoRoot
try {
    # Ensure base branch is available
    git fetch origin $Base 2>$null

    # Remove stale worktree if exists
    if (Test-Path $WorktreeDir) {
        Write-Host "  Removing stale worktree..." -ForegroundColor Yellow
        git worktree remove "$WorktreeDir" --force 2>$null
    }

    git worktree add "$WorktreeDir" -b $Branch "origin/$Base" 2>$null
    if ($LASTEXITCODE -ne 0) {
        git worktree add "$WorktreeDir" -b $Branch $Base 2>$null
    }
    Write-Host "  ✔ Worktree created" -ForegroundColor Green
} catch {
    Write-Host "  ⚠ Worktree: $_" -ForegroundColor Yellow
}
Pop-Location

# ── 2. Detect tech stack ──
Push-Location $WorktreeDir
$stack = @()
if (Test-Path "package.json") {
    $pkg = Get-Content package.json | ConvertFrom-Json
    $stack += "Node.js"
    if ($pkg.dependencies.PSObject.Properties.Name -contains "react") { $stack += "React" }
    if ($pkg.dependencies.PSObject.Properties.Name -contains "vue") { $stack += "Vue" }
}
if (Get-ChildItem *.py -ErrorAction SilentlyContinue) { $stack += "Python" }
if (Get-ChildItem *.ps1 -ErrorAction SilentlyContinue) { $stack += "PowerShell" }
if (Get-ChildItem *.html -ErrorAction SilentlyContinue) { $stack += "HTML/JS" }
$stackStr = ($stack | Select-Object -Unique) -join ", "
if (-not $stackStr) { $stackStr = "generic (check files)" }
Pop-Location
Write-Host "  Stack:      $stackStr"

# ── 3. Register task ──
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
Write-Host "  ✔ Registry updated" -ForegroundColor Green

# ── 4. Generate Agent Prompt ──
$PROMPT = @"
You are a coding agent working on: **$TaskName**

## Task Description
$Description

## Workspace
- Root: `$WorktreeDir`
- Branch: `$Branch` (based on `$Base`)

## Tech Stack
$stackStr

## Git Rules (MANDATORY)
1. You are on branch `$Branch`. NEVER commit to master.
2. Commit format: `feat($TaskName): <description>` or `fix($TaskName): <description>`
3. Before pushing: `git fetch origin master && git rebase origin/master`
4. NEVER force-push master. Personal branches: `--force-with-lease` only.
5. Do NOT commit credentials, tokens, or large binaries.

## Deliverables
1. Working code changes in `$WorktreeDir`
2. All changes committed with clear messages
3. Branch pushed: `git push origin $Branch`
4. PR created on Gitee (repo: microscopic-marveler/openclaw-big)

## How to Create PR
When done, run PowerShell:
```powershell
. .\.clawdbot\gitee-api.ps1
New-GiteePR -Title "feat: $Description" -Head "$Branch" -Body "## Changes`n`n$Description`n`n## Testing`n`n- [ ] Tested locally"
```

## Constraints
- Focus on the task. Don't refactor unrelated code.
- If blocked, explain why and exit cleanly.
- Add comments for non-obvious logic.
"@

# ── 5. Summary ──
Write-Host ""
Write-Host "═══ Agent Ready ═══" -ForegroundColor Cyan
Write-Host "  Worktree: $WorktreeDir"
Write-Host "  Branch:   $Branch (pushed? no)"
Write-Host "  Registry: $Registry"
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Spawn Codex agent with the prompt below"
Write-Host "  2. Agent codes → commits → pushes → creates PR"
Write-Host "  3. Cron checks every 10 min for DoD"
Write-Host ""

# Return data for orchestrator
return @{
    TaskName = $TaskName
    Worktree = $WorktreeDir
    Branch   = $Branch
    Prompt   = $PROMPT
    Stack    = $stackStr
}
