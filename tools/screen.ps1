# Screen helpers for in-game testing.
#   screen.ps1 shot <out.png> [scale]     capture primary screen (scaled down, default 0.5)
#   screen.ps1 click <x> <y>              left-click at full-res screen coords
#   screen.ps1 key <vk-hex>               tap a virtual key (e.g. 0x1B = Esc)
#   screen.ps1 focus <process-name>       bring process main window to front
param([string]$cmd, [string]$a1, [string]$a2, [string]$a3)

Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint f, IntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
[W]::SetProcessDPIAware() | Out-Null

switch ($cmd) {
  "shot" {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $scale = if ($a2) { [double]$a2 } else { 0.5 }
    $w = [int]($b.Width * $scale); $h = [int]($b.Height * $scale)
    $small = New-Object System.Drawing.Bitmap $bmp, $w, $h
    $small.Save($a1, [System.Drawing.Imaging.ImageFormat]::Png)
    "saved $a1 (${w}x${h} from $($b.Width)x$($b.Height))"
  }
  "click" {
    [W]::SetCursorPos([int]$a1, [int]$a2) | Out-Null
    Start-Sleep -Milliseconds 80
    [W]::mouse_event(0x2, 0, 0, 0, [IntPtr]::Zero)
    Start-Sleep -Milliseconds 60
    [W]::mouse_event(0x4, 0, 0, 0, [IntPtr]::Zero)
    "clicked $a1,$a2"
  }
  "key" {
    # send both VK and hardware scan code (KEYEVENTF_SCANCODE = 0x8); games often read scan codes
    $vk = [byte][Convert]::ToInt32($a1, 16)
    $scan = [byte](Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t);' -Name M -Namespace U -PassThru)::MapVirtualKey($vk, 0)
    [W]::keybd_event($vk, $scan, 0x8, [IntPtr]::Zero); Start-Sleep -Milliseconds 80
    [W]::keybd_event($vk, $scan, 0xA, [IntPtr]::Zero)
    "key $a1"
  }
  "focus" {
    $p = Get-Process $a1 -ErrorAction Stop | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    [W]::ShowWindow($p.MainWindowHandle, 9) | Out-Null
    [W]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
    "focused $($p.ProcessName)"
  }
}
