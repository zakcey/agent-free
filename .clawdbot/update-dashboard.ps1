# update-dashboard.ps1 — Regenerate agent-swarm-dashboard.html with live task + log data
param([switch]$Force)

$Workspace = Resolve-Path "$PSScriptRoot\.."
$RegistryPath = "$PSScriptRoot\active-tasks.json"
$TemplatePath = "$PSScriptRoot\dashboard-template.html"
$OutputPath = "$Workspace\agent-swarm-dashboard.html"
$LogDir = "$Workspace\.agent-logs"

# Read current task data
if (-not (Test-Path $RegistryPath)) {
    Write-Host "No active-tasks.json found" -ForegroundColor Yellow
    $tasksJson = '{"tasks":[]}'
} else {
    $tasksJson = Get-Content $RegistryPath -Raw -Encoding UTF8
}

# Augment tasks with progress data from agent logs
try {
    $data = $tasksJson | ConvertFrom-Json
    foreach ($task in $data.tasks) {
        if ($task.status -eq 'running') {
            $progressFile = "$LogDir\$($task.id).progress.json"
            if (Test-Path $progressFile) {
                $progress = Get-Content $progressFile -Raw | ConvertFrom-Json
                $task | Add-Member -NotePropertyName 'progress' -NotePropertyValue @{
                    stage = $progress.stage
                    message = $progress.message
                    percent = $progress.percent
                } -Force
            }
        }
    }
    $tasksJson = $data | ConvertTo-Json -Depth 8 -Compress
} catch {}

# Read template
if (-not (Test-Path $TemplatePath)) {
    Write-Host "Template not found: $TemplatePath" -ForegroundColor Red
    exit 1
}
$template = Get-Content $TemplatePath -Raw -Encoding UTF8

# Inject data
$output = $template -replace '__DATA_PLACEHOLDER__', $tasksJson

# Write output
$output | Set-Content $OutputPath -Encoding UTF8 -Force
Write-Host "[DASHBOARD] Regenerated with $(($data.tasks | Measure-Object).Count) task(s)" -ForegroundColor Green
