# User Preferences & Keyboard Shortcuts Architecture (`docs/USER_PREFERENCES.md`)

This document defines the storage model, lifecycle, serialization format, and user customization system for persistent preferences in **Kadra**, introduced in Phase **P3-04**.

---

## 1. Architectural Principles

1. **Local-First & Offline Storage:**
   All preferences are stored directly on the user's local filesystem in structured JSON format (`~/.config/kadra/preferences.json` on Linux, `~/Library/Application Support/kadra/preferences.json` on macOS, `%APPDATA%\kadra\preferences.json` on Windows).
2. **Atomic Writes & Zero Data Loss:**
   Preferences are serialized to a temporary staging file (`preferences.json.tmp`) and atomically renamed via `File.renameSync()`, preventing half-written or corrupted state if a power outage, crash, or OS kill occurs mid-write.
3. **Resilience & Self-Healing:**
   If the configuration file is corrupted or belongs to an unsupported schema version, the repository safely backs up the offending file with a timestamp suffix (`preferences.json.corrupt.<timestamp>`) and initializes clean factory defaults without crashing the application.
4. **Dynamic, Restart-Free Application:**
   Visual themes, UI densities, and keyboard shortcuts update live across the entire widget hierarchy through Riverpod providers and `AppThemeScope` without requiring an application restart.
5. **No Framework Leaks:**
   Strictly zero Material 3 and zero Cupertino. All setting widgets are built entirely on `package:flutter/widgets.dart` and `package:kadra_design`.

---

## 2. Preferences Data Model

The `UserPreferences` class in `app/lib/src/settings/models/user_preferences.dart` represents the persisted state:

| Field | Type | Default | Description |
|---|---|---|---|
| `formatVersion` | `int` | `1` | Schema version for migrations. |
| `themeMode` | `AppThemeMode` | `system` | Visual theme mode (`system`, `light`, `dark`). |
| `densityMode` | `AppDensity` | `comfortable` | Layout density (`comfortable` = 44 px, `compact` = 32 px). |
| `scratchDiskPath` | `String` | Platform-specific | Directory path for cache files and intermediate render proxies. |
| `customShortcuts` | `Map<AppCommandId, List<ShortcutBinding>>` | `{}` | Map of command overrides from factory defaults. |

### Schema Example (`preferences.json`)

```json
{
  "formatVersion": 1,
  "themeMode": "dark",
  "densityMode": "compact",
  "scratchDiskPath": "/home/user/.cache/kadra/scratch",
  "customShortcuts": {
    "undo": [
      {
        "keyId": 117,
        "keyLabel": "U",
        "control": true,
        "alt": false,
        "shift": false,
        "meta": false
      }
    ]
  }
}
```

---

## 3. Storage Repositories

### `PreferencesRepository` Interface
Defines the abstract storage contract:
- `Future<UserPreferences> load()`: Reads preferences from persistence or returns defaults.
- `Future<void> save(UserPreferences preferences)`: Persists preferences.
- `Future<void> reset()`: Clears customized preferences and restores factory defaults.

### Implementations
1. **`FilePreferencesRepository` (`app/lib/src/settings/repositories/file_preferences_repository.dart`):**
   - Standard desktop/mobile production repository.
   - Handles file path resolution, atomic writes, corrupted JSON backups, and directory creation.
2. **`InMemoryPreferencesRepository` (`app/lib/src/settings/repositories/in_memory_preferences_repository.dart`):**
   - Fast, ephemeral repository for unit/widget tests and Web platforms (where direct filesystem access is constrained).

---

## 4. Theme & Density Dynamic Resolution

- **System Brightness Adaptation:**
  When `themeMode == AppThemeMode.system`, Kadra observes OS brightness changes via `MediaQuery.of(context).platformBrightness`.
- **`AppThemeScope` Integration:**
  `KadraApp` resolves the active `Brightness` and current `AppDensity`, constructing an `AppThemeData` via `AppThemeData.forBrightness(brightness, density: density)`. All child widgets dynamically adapt padding, touch targets, and typography immediately.

---

## 5. Scratch Disk & Cache Management

The scratch disk stores temporary waveform caches, render proxies, and video export buffers (Phases P5 & P6).

### Validation & Diagnostic Probing (`ScratchDiskService`)
Before accepting any path change, `ScratchDiskService` executes a non-destructive probe:
1. Validates string non-emptiness.
2. Expands user directory shortcuts (`~`).
3. Confirms filesystem existence.
4. Writes a non-destructive temporary file (`.kadra_probe_<micros>.tmp`), flushes buffers, and deletes it.
5. Returns diagnostic statuses: `valid`, `notFound`, `readOnly`, or `unsupportedOnPlatform`.

### Platform Constraints
- **Desktop (Linux, macOS, Windows):** Custom directory browsing supported via `file_selector.getDirectoryPath()`.
- **Web:** Browsing is disabled; storage operates inside the browser Origin Private File System (OPFS).
- **Mobile (Android, iOS):** Storage is securely isolated within the OS application sandbox.

---

## 6. Keyboard Shortcuts System

### Command Registry (`AppShortcutRegistry`)
All application actions are declared in `app/lib/src/commands/app_commands.dart`:
- `newProject`: New Project (`Ctrl+N` / `⌘N`)
- `openProject`: Open Project (`Ctrl+O` / `⌘O`)
- `saveProject`: Save Project (`Ctrl+S` / `⌘S`)
- `undo`: Undo (`Ctrl+Z` / `⌘Z`)
- `redo`: Redo (`Ctrl+Y` / `Ctrl+Shift+Z` / `⌘Shift+Z`)
- `deleteSelection`: Delete Selection (`Delete` / `Backspace`)
- `toggleTheme`: Toggle Theme (`Ctrl+Shift+T` / `⌘Shift+T`)
- `openSettings`: Open Settings (`Ctrl+,` / `⌘,`)

### Conflict Prevention & Safety Rules
1. **Modifier Protection:** Single alphanumeric or symbol keys (such as `Z`, `S`, `A`) cannot be assigned without a modifier (`Ctrl`, `Meta`, `Alt`) to avoid interfering with text inputs (`AppTextField`). Single navigation/editing keys (`Delete`, `Escape`, `Backspace`, `F1-F12`) are permitted.
2. **Duplicate Conflict Detection:** Attempting to assign a key combination already in use by another command is detected in real time, displaying an error banner and disabling the Save button in `ShortcutCaptureDialog`.
3. **Platform Formatting:** Displays `⌘`, `⇧`, `⌥` on macOS and `Ctrl+`, `Shift+`, `Alt+` on Linux/Windows.
4. **Granular & Global Reset:** Users can reset individual commands back to factory defaults or use "Reset All Shortcuts" with confirmation.

---

## 7. Platform Capability Matrix

| Feature | Linux | macOS | Windows | Web | Android | iOS |
|---|---|---|---|---|---|---|
| Preferences JSON Persistence | ✅ Local file | ✅ Local file | ✅ Local file | ✅ OPFS / In-Memory | ✅ App sandbox | ✅ App sandbox |
| Atomic File Write (`.tmp` rename) | ✅ | ✅ | ✅ | ⚠️ Simulated | ✅ | ✅ |
| Corrupt File Backup (`.corrupt.<ts>`) | ✅ | ✅ | ✅ | ⚠️ N/A | ✅ | ✅ |
| Dynamic Theme Switch | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Dynamic UI Density Switch | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Custom Scratch Disk Directory | ✅ | ✅ | ✅ | ❌ OPFS only | ❌ Sandbox only | ❌ Sandbox only |
| Interactive Shortcut Customization | ✅ | ✅ | ✅ | ✅ | ⚠️ On hardware keyboard | ⚠️ On hardware keyboard |
