$totalSize = 0
$totalFiles = 0
Get-PSDrive -PSProvider FileSystem | ForEach-Object {
    $root = $_.Root
    # Try $Recycle.Bin
    $rb = Join-Path $root '$Recycle.Bin'
    if (Test-Path $rb) {
        Get-ChildItem $rb -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $script:totalSize += $_.Length
            $script:totalFiles++
        }
    }
    # Try $RECYCLE.BIN
    $rb2 = Join-Path $root '$RECYCLE.BIN'
    if (Test-Path $rb2 -and $rb2 -ne $rb) {
        Get-ChildItem $rb2 -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $script:totalSize += $_.Length
            $script:totalFiles++
        }
    }
}
Write-Output "SIZE_BYTES=$totalSize"
Write-Output "FILE_COUNT=$totalFiles"
