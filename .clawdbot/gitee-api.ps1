# gitee-api.ps1 — Gitee OpenAPI wrapper for agent swarm PR management
# Replaces gh CLI for Gitee repos
# Usage: dot-source in other scripts, or call functions directly

$script:GITEE_TOKEN = $env:GITEE_TOKEN
$script:GITEE_OWNER = "microscopic-marveler"
$script:GITEE_REPO = "openclaw-big"
$script:GITEE_API = "https://gitee.com/api/v5"

# ── Helpers ──
function Invoke-GiteeApi {
    param([string]$Method = "GET", [string]$Path, [object]$Body)
    $headers = @{ "Content-Type" = "application/json" }
    $uri = "$GITEE_API/repos/$GITEE_OWNER/$GITEE_REPO$Path"
    if ($Body) { $uri += "?access_token=$GITEE_TOKEN" }
    else { $uri += if ($uri.Contains("?")) { "&access_token=$GITEE_TOKEN" } else { "?access_token=$GITEE_TOKEN" } }
    $params = @{ Uri = $uri; Method = $Method; Headers = $headers }
    if ($Body) { $params.Body = ($Body | ConvertTo-Json -Compress -Depth 6) }
    try {
        $r = Invoke-RestMethod @params
        return $r
    } catch {
        Write-Error "Gitee API error: $_"
        return $null
    }
}

# ── PR Management ──
function New-GiteePR {
    param([string]$Title, [string]$Head, [string]$Base = "master", [string]$Body = "")
    $payload = @{ title = $Title; head = $Head; base = $Base; body = $Body; prune_branch = $true }
    Invoke-GiteeApi -Method Post -Path "/pulls" -Body $payload
}

function Get-GiteePR {
    param([string]$State = "open", [string]$Head = "")
    $path = "/pulls?state=$State&sort=created&direction=desc"
    if ($Head) { $path += "&head=$Head" }
    Invoke-GiteeApi -Path $path
}

function Get-GiteePRByNumber {
    param([int]$Number)
    Invoke-GiteeApi -Path "/pulls/$Number"
}

# ── Branch ──
function Get-GiteeBranch {
    param([string]$Branch)
    Invoke-GiteeApi -Path "/branches/$Branch"
}

# ── CI / Status Checks ──
# Gitee doesn't have native CI status API like GitHub. 
# We check PR mergeable state and comments as proxy.
function Test-GiteePRMergeable {
    param([int]$Number)
    $pr = Get-GiteePRByNumber -Number $Number
    if (-not $pr) { return $false }
    return $pr.mergeable -eq $true
}

function Get-GiteePRComments {
    param([int]$Number)
    Invoke-GiteeApi -Path "/pulls/$Number/comments?per_page=100"
}

function Get-GiteePRReviews {
    param([int]$Number)
    # Gitee uses "操作记录" (operate_logs) instead of formal reviews
    # This returns a simplified review summary
    $pr = Get-GiteePRByNumber -Number $Number
    $comments = Get-GiteePRComments -Number $Number
    return @{
        prState = $pr.state
        mergeable = $pr.mergeable
        commentCount = $comments.Count
        comments = $comments
    }
}

# ── Self-test ──
function Test-GiteeConnection {
    $repo = Invoke-GiteeApi -Path ""
    if ($repo) {
        Write-Host "✅ Gitee connected: $($repo.full_name)" -ForegroundColor Green
        return $true
    }
    Write-Host "❌ Gitee connection failed" -ForegroundColor Red
    return $false
}
