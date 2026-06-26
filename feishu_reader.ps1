# FeishuLinkReader.ps1 - Automates reading applink content from Feishu desktop
# Strategy: Paste link into Feishu search → card opens → copy content

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Configuration
$linksFile = "C:\Users\SZ1021016\Documents\Codex\2026-06-18\files-mentioned-by-the-user-codex-2\openclaw-workspace\input_links.txt"
$outputFile = "C:\Users\SZ1021016\Documents\Codex\2026-06-18\files-mentioned-by-the-user-codex-2\openclaw-workspace\output_content.txt"

# Read links
if (!(Test-Path $linksFile)) {
    Write-Output "ERROR: $linksFile not found"
    # Create sample file
    @"
AmoauH4KAYvZaiqz+N3AjMo=
AmoauH4KAYvZaigSeuLADOA=
"@ | Out-File $linksFile -Encoding UTF8
    Write-Output "Created sample input file with found tokens"
    exit 1
}

$tokens = Get-Content $linksFile | Where-Object { $_ -match '\S' }
Write-Output "Loaded $($tokens.Count) links"

# Find Feishu window
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32 {
    [DllImport("user32.dll")] public static extern IntPtr FindWindow(string className, string windowName);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
"@

# Wait for Feishu to be running
$hwnd = [IntPtr]::Zero
for ($i=1; $i -le 30; $i++) {
    $hwnd = [Win32]::FindWindow("Chrome_WidgetWin_1", "飞书")
    if ($hwnd -ne [IntPtr]::Zero) { break }
    Start-Sleep 1
    Write-Output "Waiting for Feishu... ($i)"
}

if ($hwnd -eq [IntPtr]::Zero) {
    Write-Output "ERROR: Feishu window not found"
    exit 1
}

Write-Output "Feishu window found: $hwnd"

# Process each link
$results = @()
$count = 0
foreach ($token in $tokens) {
    $count++
    $url = "https://applink.feishu.cn/client/message/link/open?token=$token"
    Write-Output "[$count/$($tokens.Count)] Processing: $token"
    
    # Bring Feishu to front
    [Win32]::SetForegroundWindow($hwnd)
    Start-Sleep 0.5
    
    # Simulate: focus search/message bar (Ctrl+K or Ctrl+F in Feishu)
    [System.Windows.Forms.SendKeys]::SendWait("^k")
    Start-Sleep 0.5
    
    # Clear existing text and paste URL
    [System.Windows.Forms.SendKeys]::SendWait("^a")
    Start-Sleep 0.2
    [System.Windows.Forms.SendKeys]::SendWait("{DEL}")
    Start-Sleep 0.2
    
    # Paste the link
    [System.Windows.Forms.Clipboard]::SetText($url)
    [System.Windows.Forms.SendKeys]::SendWait("^v")
    Start-Sleep 0.5
    
    # Hit Enter to open
    [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
    Start-Sleep 2  # Wait for card to load
    
    # Try to select all content in the opened card
    [System.Windows.Forms.SendKeys]::SendWait("^a")
    Start-Sleep 0.5
    [System.Windows.Forms.SendKeys]::SendWait("^c")
    Start-Sleep 0.5
    
    # Get clipboard content
    try {
        $content = [System.Windows.Forms.Clipboard]::GetText()
        $results += "[TOKEN: $token]`n$content`n---`n"
        Write-Output "  Got $($content.Length) chars"
    } catch {
        $results += "[TOKEN: $token] ERROR: $_`n---`n"
        Write-Output "  ERROR: $_"
    }
    
    # Close the card view (Escape)
    [System.Windows.Forms.SendKeys]::SendWait("{ESC}")
    Start-Sleep 0.5
}

# Save results
$results -join "`n" | Out-File $outputFile -Encoding UTF8
Write-Output "`nDone! Results saved to $outputFile"
