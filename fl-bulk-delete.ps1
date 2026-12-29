#Requires -Version 5.1
<#
.SYNOPSIS
    FL Studio Channel Rack Shortcuts (Bulk Delete, Bulk Clone, Copy/Paste Plugin)
.DESCRIPTION
    Adds missing Channel Rack shortcuts to FL Studio on Windows:
      - Delete (default)   : Bulk-delete selected (green) channels (Alt+Del + auto-confirm)
      - Ctrl+D (default)   : Bulk-clone selected (green) channels (Alt+C)
      - Ctrl+C / Ctrl+V    : Optional plugin clone via Copy/Paste (config: ctrl_cv_clone)
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir "config.json"

function Load-Config {
    $defaults = [PSCustomObject]@{
        delete_hotkey       = "Delete"
        clone_hotkey        = "Ctrl+D"
        ctrl_cv_clone       = $true
        auto_confirm_delete = $true
        confirm_delay_ms    = 180
        start_paused        = $false
    }
    if (Test-Path $ConfigPath) {
        try {
            $json = Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $json.delete_hotkey) { $defaults.delete_hotkey = [string]$json.delete_hotkey }
            elseif ($null -ne $json.hotkey) { $defaults.delete_hotkey = [string]$json.hotkey }
            if ($null -ne $json.clone_hotkey) { $defaults.clone_hotkey = [string]$json.clone_hotkey }
            if ($null -ne $json.ctrl_cv_clone) { $defaults.ctrl_cv_clone = [bool]$json.ctrl_cv_clone }
            if ($null -ne $json.auto_confirm_delete) { $defaults.auto_confirm_delete = [bool]$json.auto_confirm_delete }
            elseif ($null -ne $json.auto_confirm) { $defaults.auto_confirm_delete = [bool]$json.auto_confirm }
            if ($null -ne $json.confirm_delay_ms) { $defaults.confirm_delay_ms = [int]$json.confirm_delay_ms }
            if ($null -ne $json.start_paused) { $defaults.start_paused = [bool]$json.start_paused }
        } catch {
            # Fall back to defaults if config.json has a syntax error
        }
    }
    return $defaults
}

function Parse-Hotkey([string]$spec) {
    if ([string]::IsNullOrWhiteSpace($spec)) { return $null }
    $parts = $spec.Split("+") | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }
    $ctrl = $false
    $shift = $false
    $alt = $false
    $keyToken = ""

    foreach ($p in $parts) {
        switch -Regex ($p.ToLowerInvariant()) {
            "^(ctrl|control)$" { $ctrl = $true }
            "^shift$"          { $shift = $true }
            "^alt$"            { $alt = $true }
            default            { $keyToken = $p }
        }
    }

    $vk = 0
    switch -Regex ($keyToken.ToLowerInvariant()) {
        "^(del|delete)$"    { $vk = 0x2E }
        "^(bs|backspace)$"  { $vk = 0x08 }
        "^f(\d+)$"          {
            $num = [int]$Matches[1]
            if ($num -ge 1 -and $num -le 24) { $vk = 0x6F + $num }
        }
        "^[a-z0-9]$"        { $vk = [int][char]$keyToken.ToUpperInvariant() }
        default             {
            try {
                $parsed = [System.Windows.Forms.Keys]::Parse([System.Windows.Forms.Keys], $keyToken, $true)
                $vk = [int]$parsed
            } catch {
                $vk = 0
            }
        }
    }

    if ($vk -eq 0) { return $null }
    return [PSCustomObject]@{
        Ctrl  = $ctrl
        Shift = $shift
        Alt   = $alt
        VK    = $vk
        Label = $spec
    }
}

Add-Type @"
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public static class FlHookHelper {
    public delegate IntPtr LowLevelKeyboardProc(int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetWindowsHookEx(int idHook, LowLevelKeyboardProc lpfn, IntPtr hMod, uint dwThreadId);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnhookWindowsHookEx(IntPtr hhk);

    [DllImport("user32.dll")]
    private static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    private static extern IntPtr GetParent(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct GUITHREADINFO {
        public int cbSize;
        public int flags;
        public IntPtr hwndActive;
        public IntPtr hwndFocus;
        public IntPtr hwndCapture;
        public IntPtr hwndMenuOwner;
        public IntPtr hwndMoveSize;
        public IntPtr hwndCaret;
        public RECT rcCaret;
    }

    [DllImport("user32.dll")]
    private static extern bool GetGUIThreadInfo(uint idThread, ref GUITHREADINFO lpgui);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll")]
    private static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    private static extern uint MapVirtualKey(uint uCode, uint uMapType);

    private const int WH_KEYBOARD_LL = 13;
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_SYSKEYDOWN = 0x0104;
    private const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
    private const uint KEYEVENTF_KEYUP = 0x0002;

    public const byte VK_MENU = 0x12;
    public const byte VK_CONTROL = 0x11;
    public const byte VK_SHIFT = 0x10;
    public const byte VK_DELETE = 0x2E;
    public const byte VK_RETURN = 0x0D;
    public const byte VK_C = 0x43;
    public const byte VK_V = 0x56;

    // Static reference prevents GC of the callback delegate
    private static readonly LowLevelKeyboardProc _proc = HookCallback;
    private static IntPtr _hookId = IntPtr.Zero;

    public static volatile bool IsPaused = false;
    public static volatile bool IsSending = false;
    public static volatile int PendingAction = 0; // 1 = delete, 2 = clone

    private static int _delVk = 0;
    private static bool _delCtrl, _delShift, _delAlt;
    private static int _clnVk = 0;
    private static bool _clnCtrl, _clnShift, _clnAlt;
    private static bool _ctrlCvClone = true;
    private static long _cloneArmedTicks = 0;

    public static void Configure(
        int delVk, bool delCtrl, bool delShift, bool delAlt,
        int clnVk, bool clnCtrl, bool clnShift, bool clnAlt,
        bool ctrlCvClone
    ) {
        _delVk = delVk; _delCtrl = delCtrl; _delShift = delShift; _delAlt = delAlt;
        _clnVk = clnVk; _clnCtrl = clnCtrl; _clnShift = clnShift; _clnAlt = clnAlt;
        _ctrlCvClone = ctrlCvClone;
    }

    public static bool InstallHook() {
        if (_hookId != IntPtr.Zero) return true;
        _hookId = SetWindowsHookEx(WH_KEYBOARD_LL, _proc, IntPtr.Zero, 0);
        return _hookId != IntPtr.Zero;
    }

    public static void UninstallHook() {
        if (_hookId != IntPtr.Zero) {
            UnhookWindowsHookEx(_hookId);
            _hookId = IntPtr.Zero;
        }
    }

    private static bool IsKeyDown(int vKey) {
        return (GetAsyncKeyState(vKey) & 0x8000) != 0;
    }

    public static string GetForegroundProcessName(out string className, out IntPtr hwnd) {
        hwnd = GetForegroundWindow();
        var sb = new StringBuilder(256);
        GetClassName(hwnd, sb, 256);
        className = sb.ToString();
        uint pid = 0;
        GetWindowThreadProcessId(hwnd, out pid);
        if (pid == 0) return "";
        try {
            return Process.GetProcessById((int)pid).ProcessName;
        } catch {
            return "";
        }
    }

    private static bool IsFlStudioProcess(string procName) {
        return string.Equals(procName, "FL64", StringComparison.OrdinalIgnoreCase)
            || string.Equals(procName, "FL", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsChannelRackFocused() {
        IntPtr hwnd = GetForegroundWindow();
        if (hwnd == IntPtr.Zero) return false;
        uint pid = 0;
        uint tid = GetWindowThreadProcessId(hwnd, out pid);
        if (pid == 0) return false;
        try {
            string name = Process.GetProcessById((int)pid).ProcessName;
            if (!IsFlStudioProcess(name)) return false;
        } catch {
            return false;
        }

        var gui = new GUITHREADINFO();
        gui.cbSize = Marshal.SizeOf(typeof(GUITHREADINFO));
        if (!GetGUIThreadInfo(tid, ref gui)) return false;

        // Do not intercept while typing in a rename/search/text input box
        if (gui.hwndCaret != IntPtr.Zero) return false;

        IntPtr cur = gui.hwndFocus != IntPtr.Zero ? gui.hwndFocus : gui.hwndActive;
        if (cur == IntPtr.Zero) cur = hwnd;

        var cls = new StringBuilder(128);
        GetClassName(cur, cls, 128);
        string focusClass = cls.ToString();
        if (focusClass.IndexOf("Edit", StringComparison.OrdinalIgnoreCase) >= 0) {
            return false;
        }

        // Walk up the parent chain; only activate inside FL Studio's Channel Rack (TStepSeqForm)
        for (int i = 0; i < 16 && cur != IntPtr.Zero; i++) {
            cls.Clear();
            GetClassName(cur, cls, 128);
            if (string.Equals(cls.ToString(), "TStepSeqForm", StringComparison.OrdinalIgnoreCase)) {
                return true;
            }
            cur = GetParent(cur);
        }
        return false;
    }

    private static bool MatchKey(int vk, bool ctrl, bool shift, bool alt, int targetVk, bool tCtrl, bool tShift, bool tAlt) {
        return targetVk != 0 && vk == targetVk && ctrl == tCtrl && shift == tShift && alt == tAlt;
    }

    private static IntPtr HookCallback(int nCode, IntPtr wParam, IntPtr lParam) {
        if (nCode >= 0 && !IsPaused && !IsSending) {
            int msg = wParam.ToInt32();
            if (msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN) {
                int vkCode = Marshal.ReadInt32(lParam);
                bool ctrl  = IsKeyDown(VK_CONTROL);
                bool shift = IsKeyDown(VK_SHIFT);
                bool alt   = IsKeyDown(VK_MENU);

                if (IsChannelRackFocused()) {
                    if (MatchKey(vkCode, ctrl, shift, alt, _delVk, _delCtrl, _delShift, _delAlt)) {
                        PendingAction = 1;
                        return (IntPtr)1;
                    }
                    if (MatchKey(vkCode, ctrl, shift, alt, _clnVk, _clnCtrl, _clnShift, _clnAlt)) {
                        PendingAction = 2;
                        return (IntPtr)1;
                    }
                    if (_ctrlCvClone && ctrl && !shift && !alt) {
                        if (vkCode == VK_C) {
                            _cloneArmedTicks = DateTime.UtcNow.Ticks;
                        } else if (vkCode == VK_V) {
                            if (_cloneArmedTicks > 0 && (DateTime.UtcNow.Ticks - _cloneArmedTicks) <= TimeSpan.FromSeconds(15).Ticks) {
                                _cloneArmedTicks = 0;
                                PendingAction = 2;
                                return (IntPtr)1;
                            }
                        }
                    }
                }
            }
        }
        return CallNextHookEx(_hookId, nCode, wParam, lParam);
    }

    private static void ReleaseModifiers() {
        if (IsKeyDown(VK_CONTROL)) keybd_event(VK_CONTROL, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (IsKeyDown(VK_SHIFT)) keybd_event(VK_SHIFT, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (IsKeyDown(VK_MENU)) keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }

    public static void SendAltKey(byte vk, bool extended) {
        ReleaseModifiers();
        uint extFlag = extended ? KEYEVENTF_EXTENDEDKEY : 0;
        byte altScan = (byte)MapVirtualKey(VK_MENU, 0);
        byte keyScan = (byte)MapVirtualKey(vk, 0);
        keybd_event(VK_MENU, altScan, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(25);
        keybd_event(vk, keyScan, extFlag, UIntPtr.Zero);
        System.Threading.Thread.Sleep(25);
        keybd_event(vk, keyScan, extFlag | KEYEVENTF_KEYUP, UIntPtr.Zero);
        System.Threading.Thread.Sleep(25);
        keybd_event(VK_MENU, altScan, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }

    public static void SendEnter() {
        byte enterScan = (byte)MapVirtualKey(VK_RETURN, 0);
        keybd_event(VK_RETURN, enterScan, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(20);
        keybd_event(VK_RETURN, enterScan, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }
}
"@

function Apply-Configuration {
    $script:Config = Load-Config
    $script:DeleteHotkey = Parse-Hotkey $script:Config.delete_hotkey
    $script:CloneHotkey  = Parse-Hotkey $script:Config.clone_hotkey

    $delVk = if ($script:DeleteHotkey) { $script:DeleteHotkey.VK } else { 0 }
    $delC  = if ($script:DeleteHotkey) { $script:DeleteHotkey.Ctrl } else { $false }
    $delS  = if ($script:DeleteHotkey) { $script:DeleteHotkey.Shift } else { $false }
    $delA  = if ($script:DeleteHotkey) { $script:DeleteHotkey.Alt } else { $false }

    $clnVk = if ($script:CloneHotkey) { $script:CloneHotkey.VK } else { 0 }
    $clnC  = if ($script:CloneHotkey) { $script:CloneHotkey.Ctrl } else { $false }
    $clnS  = if ($script:CloneHotkey) { $script:CloneHotkey.Shift } else { $false }
    $clnA  = if ($script:CloneHotkey) { $script:CloneHotkey.Alt } else { $false }

    [FlHookHelper]::Configure($delVk, $delC, $delS, $delA, $clnVk, $clnC, $clnS, $clnA, $script:Config.ctrl_cv_clone)
}

Apply-Configuration
[FlHookHelper]::IsPaused = $script:Config.start_paused
[FlHookHelper]::InstallHook() | Out-Null

$script:Timer = New-Object System.Windows.Forms.Timer
$script:Timer.Interval = 20
$script:Timer.Add_Tick({
    $action = [FlHookHelper]::PendingAction
    if ($action -eq 0) { return }
    [FlHookHelper]::PendingAction = 0

    [FlHookHelper]::IsSending = $true
    try {
        if ($action -eq 1) {
            $beforeClass = ""
            $beforeHwnd = [IntPtr]::Zero
            [FlHookHelper]::GetForegroundProcessName([ref]$beforeClass, [ref]$beforeHwnd) | Out-Null

            [FlHookHelper]::SendAltKey([FlHookHelper]::VK_DELETE, $true)

            if ($script:Config.auto_confirm_delete) {
                Start-Sleep -Milliseconds $script:Config.confirm_delay_ms
                $afterClass = ""
                $afterHwnd = [IntPtr]::Zero
                $procName = [FlHookHelper]::GetForegroundProcessName([ref]$afterClass, [ref]$afterHwnd)
                if ($procName -match "^FL(64)?$" -and ($afterHwnd -ne $beforeHwnd -or $afterClass -eq "TMessageForm" -or $afterClass -eq "#32770")) {
                    [FlHookHelper]::SendEnter()
                }
            }
        }
        elseif ($action -eq 2) {
            [FlHookHelper]::SendAltKey([FlHookHelper]::VK_C, $false)
        }
    } finally {
        [FlHookHelper]::IsSending = $false
    }
})
$script:Timer.Start()

# System Tray UI
$trayIcon = New-Object System.Windows.Forms.NotifyIcon
$trayIcon.Icon = [System.Drawing.SystemIcons]::Application
$trayIcon.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$toggleItem = New-Object System.Windows.Forms.ToolStripMenuItem
$reloadItem = New-Object System.Windows.Forms.ToolStripMenuItem("Reload config.json")
$editItem   = New-Object System.Windows.Forms.ToolStripMenuItem("Edit config.json")
$exitItem   = New-Object System.Windows.Forms.ToolStripMenuItem("Exit")

function Update-TrayState {
    if ([FlHookHelper]::IsPaused) {
        $toggleItem.Text = "Resume FL Shortcuts"
        $trayIcon.Text = "FL Channel Rack Shortcuts [Paused]"
    } else {
        $toggleItem.Text = "Pause FL Shortcuts"
        $delLbl = if ($script:DeleteHotkey) { $script:DeleteHotkey.Label } else { "Off" }
        $clnLbl = if ($script:CloneHotkey) { $script:CloneHotkey.Label } else { "Off" }
        $trayIcon.Text = "FL Shortcuts [Del: $delLbl | Clone: $clnLbl]"
    }
}

$toggleItem.Add_Click({
    [FlHookHelper]::IsPaused = -not [FlHookHelper]::IsPaused
    Update-TrayState
})

$reloadItem.Add_Click({
    Apply-Configuration
    Update-TrayState
})

$editItem.Add_Click({
    Start-Process notepad.exe $ConfigPath
})

$exitItem.Add_Click({
    $script:Timer.Stop()
    $trayIcon.Visible = $false
    [FlHookHelper]::UninstallHook()
    [System.Windows.Forms.Application]::Exit()
})

$menu.Items.AddRange(@($toggleItem, $reloadItem, $editItem, (New-Object System.Windows.Forms.ToolStripSeparator), $exitItem))
$trayIcon.ContextMenuStrip = $menu
Update-TrayState

try {
    [System.Windows.Forms.Application]::Run()
} finally {
    $script:Timer.Stop()
    $trayIcon.Visible = $false
    [FlHookHelper]::UninstallHook()
}
