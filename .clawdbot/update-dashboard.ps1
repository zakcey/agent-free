# update-dashboard.ps1 — Regenerate agent-swarm-dashboard.html with live task data
param([switch]$Force)

$Workspace = Resolve-Path "$PSScriptRoot\.."
$RegistryPath = "$PSScriptRoot\active-tasks.json"
$TemplatePath = "$PSScriptRoot\dashboard-template.html"
$OutputPath = "$Workspace\agent-swarm-dashboard.html"

# Read current task data
if (-not (Test-Path $RegistryPath)) {
    Write-Host "No active-tasks.json found" -ForegroundColor Red
    exit 1
}
$tasksJson = Get-Content $RegistryPath -Raw -Encoding UTF8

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
Write-Host "[DASHBOARD] Regenerated $OutputPath with $(($tasksJson | ConvertFrom-Json).tasks.Count) task(s)" -ForegroundColor Green
