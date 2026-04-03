# Moss for macOS

Moss is a notch-native AI assistant for macOS with a compact, always-available UI.

## Highlights

- Dynamic Notch interaction (compact and expanded states)
- Left-click status bar icon to open Moss quickly
- Right-click status bar icon for `Settings…`
- Multiple provider profiles with one selectable `current_provider`
- Configurable provider settings saved in `~/.moss/config.toml`
- Session logs saved as JSONL in `~/.moss/sessions/<yyyy-mm-dd>.jsonl`
- System prompt loaded from `prompt.md`

## Requirements

- macOS 14+
- Swift 6.2+

## Quick Start

1. Export your API key environment variable (default provider uses `LINKINGAI_API_KEY`):

```bash
export LINKINGAI_API_KEY="your-key"
```

2. Build:

```bash
swift build
```

3. Run:

```bash
swift run moss
```

## Status Bar and Settings

- A Moss icon is always visible in the macOS status bar.
- Left click: open/focus the notch UI.
- Right click: open context menu with:
  - `Settings…`
  - `Quit Moss`

The settings window includes:

- Provider management (multiple providers, current provider selection, name/base URL/env API key/model id)
- Session file management (refresh, reveal in Finder, delete single file, delete all)

## Prompt Configuration

Moss loads its system prompt from:

- `prompt.md` in the current working directory

If `prompt.md` is missing or empty, Moss falls back to a built-in default prompt.
