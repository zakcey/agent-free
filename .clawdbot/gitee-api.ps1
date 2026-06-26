# gitee-api.ps1 â€?Gitee OpenAPI v5 wrapper for Agent Free PR management
# Supports dynamic owner/repo per task
# Default globals set here, overridable per-call via -Owner / -Repo

$script:GITEE_TOKEN = $env:GITEE_TOKEN

function Get-GiteeConfig {
    param([string]$Owner, [string]$Repo)
    return @{
        Token = if ($env:GITEE_TOKEN) { $env:GITEE_TOKEN } else { $script:GITEE_TOKEN }
        Owner = if ($Owner) { $Owner } else { $script:GITEE_OWNER }
        Repo  = if ($Repo)  { $Repo  } else { $script:GITEE_REPO  }
        BaseUrl = "https://gitee.com/api/v5"
    }
}

function Invoke-GiteeApi {
    param(
        [string]$Method = "GET",
        [string]$Path,
        [object]$Body,
        [string]$Owner,
        [string]$Repo
    )
    $cfg = Get-GiteeConfig -Owner $Owner -Repo $Repo
    if (-not $cfg.Token) { Write-Error "GITEE_TOKEN not set"; return $null }
    $base = "$($cfg.BaseUrl)/repos/$($cfg.Owner)/$($cfg.Repo)"
    $uri = "$base$Path"
    if ($uri -match '\?') { $uri += "&access_token=$($cfg.Token)" }
    else { $uri += "?access_token=$($cfg.Token)" }
    $headers = @{ "Content-Type" = "application/json" }
    $params = @{ Uri = $uri; Method = $Method; Headers = $headers }
    if ($Body) { $params.Body = ($Body | ConvertTo-Json -Compress -Depth 6) }
    try {
        return Invoke-RestMethod @params
    } catch {
        Write-Error "Gitee API error: $_"
        return $null
    }
}

function New-GiteePR {
    param([string]$Title, [string]$Head, [string]$Base = "master", [string]$Body = "", [string]$Owner, [string]$Repo)
    $payload = @{ title = $Title; head = $Head; base = $Base; body = $Body; prune_branch = $true }
    Invoke-GiteeApi -Method Post -Path "/pulls" -Body $payload -Owner $Owner -Repo $Repo
}

function Get-GiteePR {
    param([string]$State = "open", [string]$Head = "", [string]$Owner, [string]$Repo)
    $path = "/pulls?state=$State&sort=created&direction=desc"
    if ($Head) { $path += "&head=$Head" }
    Invoke-GiteeApi -Path $path -Owner $Owner -Repo $Repo
}

function Get-GiteePRByNumber {
    param([int]$Number, [string]$Owner, [string]$Repo)
    Invoke-GiteeApi -Path "/pulls/$Number" -Owner $Owner -Repo $Repo
}

function Get-GiteeBranch {
    param([string]$Branch, [string]$Owner, [string]$Repo)
    Invoke-GiteeApi -Path "/branches/$Branch" -Owner $Owner -Repo $Repo
}

function Test-GiteePRMergeable {
    param([int]$Number, [string]$Owner, [string]$Repo)
    $pr = Get-GiteePRByNumber -Number $Number -Owner $Owner -Repo $Repo
    if (-not $pr) { return $false }
    return $pr.mergeable -eq $true
}

function Get-GiteePRComments {
    param([int]$Number, [string]$Owner, [string]$Repo)
    Invoke-GiteeApi -Path "/pulls/$Number/comments?per_page=100" -Owner $Owner -Repo $Repo
}

function Get-GiteePRReviews {
    param([int]$Number, [string]$Owner, [string]$Repo)
    $pr = Get-GiteePRByNumber -Number $Number -Owner $Owner -Repo $Repo
    $comments = Get-GiteePRComments -Number $Number -Owner $Owner -Repo $Repo
    return @{
        prState = $pr.state
        mergeable = $pr.mergeable
        commentCount = if ($comments) { $comments.Count } else { 0 }
        comments = $comments
    }
}

function Test-GiteeConnection {
    param([string]$Owner, [string]$Repo)
    $cfg = Get-GiteeConfig -Owner $Owner -Repo $Repo
    $base = "$($cfg.BaseUrl)/repos/$($cfg.Owner)/$($cfg.Repo)?access_token=$($cfg.Token)"
    try {
        $repo = Invoke-RestMethod -Uri $base
        if ($repo) {
            Write-Host "Gitee connected: $($repo.full_name)" -ForegroundColor Green
            return $true
        }
    } catch {
        Write-Host "Gitee connection failed: $_" -ForegroundColor Red
    }
    return $false
}
