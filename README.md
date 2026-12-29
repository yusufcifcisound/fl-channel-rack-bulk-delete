# FL Studio Channel Rack Shortcuts (Bulk Delete, Bulk Clone, Copy/Paste)

Quality-of-life shortcuts for FL Studio's Channel Rack on Windows — with **zero external dependencies**:

- **`Delete` (Bulk Delete):** Delete all selected (green) channels in one keypress (triggers `Alt + Del` + safe auto-confirm).
- **`Ctrl + D` (Bulk Clone):** Duplicate all selected (green) channels at once (triggers `Alt + C`).
- **`Ctrl + C` → `Ctrl + V` (Copy/Paste Plugin):** Copy/clone the selected channel(s) with `Ctrl + C` then `Ctrl + V` (configurable in `config.json`).
- **Select All Channels Tip:** In FL Studio's Channel Rack, **double-click** any channel's green selector light to select all channels at once!


## Demo

![Channel Rack Bulk Delete Demo](demo.gif)

[Watch Full HD Video (MP4)](demo.mp4)

## Features

- **Zero External Dependencies:** Pure PowerShell + Win32 low-level keyboard hook (works out of the box on Windows 10/11).
- **Channel Rack Focused Only:** Only active when FL Studio's Channel Rack is focused — Piano Roll, Playlist, Mixer, and text/rename inputs are unaffected.
- **Safe Auto-Confirm:** Automatically presses `Enter` **only** if FL Studio opens a confirmation dialog.
- **System Tray Icon:** Pause/Resume, edit `config.json`, reload config, or exit in one click.

## Usage

1. Clone or download this repository:
   ```powershell
   git clone https://github.com/yusufcifcisound/fl-channel-rack-bulk-delete.git
   cd fl-channel-rack-bulk-delete
   ```
2. Double-click **`start.vbs`** (runs silently in the background with a System Tray icon).
3. In FL Studio's Channel Rack:
   - Drag over the green channel selectors (or double-click one to select all).
   - Press **`Delete`** to bulk-delete them, **`Ctrl + D`** to bulk-clone them, or **`Ctrl + C` → `Ctrl + V`** to clone.

> **Tip:** All shortcuts automatically stay out of your way when you switch to the Piano Roll, Playlist, Mixer, or when renaming channels. You can still customize hotkeys in `config.json` or click **Pause** in the System Tray anytime.

### Optional: Run Automatically with Windows
```powershell
.\install-startup.ps1
```
To remove from Windows Startup:
```powershell
.\uninstall-startup.ps1
```

## Configuration (`config.json`)

```json
{
  "delete_hotkey": "Delete",
  "clone_hotkey": "Ctrl+D",
  "ctrl_cv_clone": true,
  "auto_confirm_delete": true,
  "confirm_delay_ms": 180,
  "start_paused": false
}
```

- `delete_hotkey`: Key for bulk-deleting selected channels (`"Delete"`, `"Ctrl+Delete"`, `"Shift+Delete"`, etc.).
- `clone_hotkey`: Key for bulk-cloning selected channels (`"Ctrl+D"`, `"Ctrl+Shift+D"`, etc.).
- `ctrl_cv_clone`: `true` lets `Ctrl + C` followed by `Ctrl + V` (within 15s) clone the selected channel(s).
- `auto_confirm_delete`: `true` automatically confirms FL Studio's `"Delete selected channel(s)?"` dialog.
- `confirm_delay_ms`: Wait time (ms) before checking for the confirmation dialog.
- `start_paused`: `true` starts the tray utility in paused mode.

## License

MIT — see [LICENSE](LICENSE).
