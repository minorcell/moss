# Moss for macOS

Moss is an intelligent AI assistant that resides permanently in the macOS Dynamic Island (灵动岛), providing instant AI capabilities with a native, integrated experience.

## Highlights

- **Permanent Dynamic Island residence** - Moss lives in the Dynamic Island (灵动岛), always available
- Intelligent AI assistance with system prompt customization
- Seamless compact and expanded interaction states
- Left-click status bar icon for instant access
- Right-click status bar icon for `Settings…`
- Multiple provider profiles with one selectable `current_provider`
- Real-time system status display (Clock, Battery, CPU, Memory)
- Appearance controls for compact notch (side width slider, show/hide left logo, show/hide status icon)
- Configurable provider settings saved in `~/.moss/config.toml`
- Session logs saved as JSONL in `~/.moss/sessions/<yyyy-mm-dd>.jsonl`
- Customizable system prompt loaded from `prompt.md`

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

## Dynamic Island Integration

Moss is designed to be a permanent resident in your macOS Dynamic Island (灵动岛):

- **Compact State**: Shows Moss logo and basic status indicators
- **Expanded State**: Full AI conversation interface
- **Smart Interaction**: Automatically expands when you need assistance
- **System Awareness**: Displays real-time system information
- **Always Available**: No need to launch apps - Moss is always there

## Status Bar and Settings

In addition to the Dynamic Island, Moss provides traditional status bar access:

- A Moss icon is always visible in the macOS status bar.
- Left click: open/focus the Dynamic Island UI.
- Right click: open context menu with:
  - `Settings…`
  - `Quit Moss`

The settings window includes:

- Provider management (multiple providers, current provider selection, name/base URL/env API key/model id)
- Appearance section (compact width slider, compact right status selector, minimal icon toggles)
- Session file management (refresh, reveal in Finder, delete single file, delete all)

## Config File

`~/.moss/config.toml` supports multiple providers and one compact status selector:

```toml
current_provider = "linkingai"
compact_status = "clock" # clock | battery | network_speed | cpu_load | memory
compact_side_width = 74
compact_show_leading_logo = true
compact_show_status_icon = false

[providers.linkingai]
name = "LinkingAI"
base_url = "https://openai.qnlinking.com/v1"
env_api_key = "LINKINGAI_API_KEY"
model_id = "gpt-5.4-mini"
```

## System Prompt Configuration

Moss loads its system prompt from `prompt.md`, which defines Moss as:

> **Moss**, a refined assistant designed for quick interactions on macOS

The system prompt emphasizes:

- Calm, concise, and natural tone
- Focus on immediate user intent
- Clear next actions over vague advice
- Privacy and safety considerations
- Simple, readable formatting

You can customize `prompt.md` to modify Moss's personality and behavior to suit your needs.

## About Moss

Moss is not just another AI assistant - it's a **permanent, intelligent companion** that lives in your Dynamic Island. Unlike traditional chat apps that you need to launch, Moss is always there when you need it, providing:

- **Instant Access**: No app launching required - Moss is already running in your Dynamic Island
- **Contextual Awareness**: Real-time system information and intelligent responses
- **Seamless Integration**: Native macOS experience that feels like part of the OS
- **Thoughtful Design**: Built specifically for quick, high-signal interactions

Moss represents the future of AI assistants - not as separate applications, but as integrated, always-available companions that enhance your workflow without interrupting it.
