# agent-log.ps1 — Real-time Codex output capturer + task progress updater
# Called by run-agent.ps1 after spawning worktree, before running Codex

param(
    [Parameter(Mandatory)] [string]$TaskName,
    [Parameter(Mandatory)] [string]$Worktree,
    [Parameter(Mandatory)] [string]$Description,
    [switch]$Watch  # Watch mode: tail logs and update dashboard in real-time
)

$ScriptDir = Split-Path $PSCommandPath -Parent
$LogDir = "$ScriptDir\..\.agent-logs"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }

$LogFile = "$LogDir\$TaskName.log"
$ProgressFile = "$LogDir\$TaskName.progress.json"

# Reset log
"" | Set-Content $LogFile -Encoding UTF8

function Write-Progress {
    param([string]$Stage, [string]$Message, [int]$Percent)
    $progress = @{
        task        = $TaskName
        stage       = $Stage
        message     = $Message
        percent     = $Percent
        timestamp   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        logLines    = @()
    }
    # Include last 20 log lines
    if (Test-Path $LogFile) {
        $progress.logLines = Get-Content $LogFile -Tail 20 -Encoding UTF8
    }
    $progress | ConvertTo-Json -Depth 4 | Set-Content $ProgressFile -Encoding UTF8

    # Also update the registry-based dashboard data
    $Registry = "$ScriptDir\active-tasks.json"
    if (Test-Path $Registry) {
        try {
            $data = Get-Content $Registry -Raw | ConvertFrom-Json
            $task = $data.tasks | Where-Object { $_.id -eq $TaskName } | Select-Object -First 1
            if ($task) {
                $task | Add-Member -NotePropertyName 'progress' -NotePropertyValue @{
                    stage = $Stage; message = $Message; percent = $Percent
                } -Force
                $data | ConvertTo-Json -Depth 8 | Set-Content $Registry -Encoding UTF8
            }
        } catch {}
    }
}

function Invoke-CodexAgent {
    param([string]$Prompt)

    Write-Progress -Stage "analyzing" -Message "正在分析项目结构..." -Percent 5

    # Run codex with stdout captured line by line
    $codexArgs = @("exec", $Prompt, "--dangerously-bypass-approvals-and-sandbox")
    $processInfo = New-Object System.Diagnostics.ProcessStartInfo
    $processInfo.FileName = "codex"
    $processInfo.Arguments = $codexArgs -join " "
    $processInfo.WorkingDirectory = $Worktree
    $processInfo.RedirectStandardOutput = $true
    $processInfo.RedirectStandardError = $true
    $processInfo.UseShellExecute = $false
    $processInfo.CreateNoWindow = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $processInfo

    $stage = "coding"
    $percent = 10

    # Register event handlers for stdout
    $sb = {
        if (-not [string]::IsNullOrEmpty($EventArgs.Data)) {
            $line = $EventArgs.Data
            Add-Content -Path $using:LogFile -Value $line -Encoding UTF8

            # Detect stage transitions from Codex output
            if ($line -match "(?i)(analyzing|reading|exploring|scanning|检查|分析|阅读)") {
                $using:percent = [Math]::Min($using:percent + 5, 40)
                Write-Progress -Stage "analyzing" -Message $line.Substring(0, [Math]::Min(80, $line.Length)) -Percent $using:percent
            }
            elseif ($line -match "(?i)(writing|creating|editing|modifying|生成|编写|创建|修改)") {
                $using:percent = [Math]::Min($using:percent + 10, 70)
                Write-Progress -Stage "coding" -Message $line.Substring(0, [Math]::Min(80, $line.Length)) -Percent $using:percent
            }
            elseif ($line -match "(?i)(testing|running|verifying|testing|测试|验证|运行)") {
                $using:percent = [Math]::Min($using:percent + 10, 90)
                Write-Progress -Stage "testing" -Message $line.Substring(0, [Math]::Min(80, $line.Length)) -Percent $using:percent
            }
            elseif ($line -match "(?i)(committing|pushing|提交|推送|commit|push)") {
                Write-Progress -Stage "committing" -Message $line.Substring(0, [Math]::Min(80, $line.Length)) -Percent 95
            }
        }
    }

    $subEvent = Register-ObjectEvent -InputObject $process -EventName "OutputDataReceived" -Action $sb
    $errEvent = Register-ObjectEvent -InputObject $process -EventName "ErrorDataReceived" -Action {
        if (-not [string]::IsNullOrEmpty($EventArgs.Data)) {
            Add-Content -Path $using:LogFile -Value "[STDERR] $($EventArgs.Data)" -Encoding UTF8
        }
    }

    try {
        Write-Progress -Stage "coding" -Message "Codex 开始执行..." -Percent 10
        $process.Start() | Out-Null
        $process.BeginOutputReadLine()
        $process.BeginErrorReadLine()
        $process.WaitForExit()

        Write-Progress -Stage "completed" -Message "Codex 执行完成" -Percent 100
        return @{ ExitCode = $process.ExitCode; LogFile = $LogFile }
    } finally {
        Unregister-Event -SourceIdentifier $subEvent.Name -ErrorAction SilentlyContinue
        Unregister-Event -SourceIdentifier $errEvent.Name -ErrorAction SilentlyContinue
        $process.Dispose()
    }
}

# Main
if ($Watch) {
    # Watch mode: just tail the log for real-time display
    Write-Host "Watching $TaskName logs (Ctrl+C to stop)..." -ForegroundColor Cyan
    while ($true) {
        Clear-Host
        Write-Host "=== Agent: $TaskName ===" -ForegroundColor Cyan
        if (Test-Path $ProgressFile) {
            $p = Get-Content $ProgressFile -Raw | ConvertFrom-Json
            Write-Host "Stage: $($p.stage) ($($p.percent)%)" -ForegroundColor Yellow
            Write-Host "Status: $($p.message)" -ForegroundColor Green
            Write-Host ""
            Write-Host "--- Recent Log ---" -ForegroundColor Gray
            Write-Host $p.logLines
        }
        Start-Sleep -Seconds 3
    }
} else {
    # Export for consumption by run-agent.ps1
    return @{
        LogFile      = $LogFile
        ProgressFile = $ProgressFile
        InvokeCodex  = ${function:Invoke-CodexAgent}
    }
}
