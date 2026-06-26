$vars = @("GITEE_TOKEN","FEISHU_WEBHOOK_URL","GITEE_OWNER","GITEE_REPO")
foreach ($v in $vars) {
    $val = [Environment]::GetEnvironmentVariable($v)
    Write-Host "$v = $([bool]$val) (len=$($val.Length))"
}
