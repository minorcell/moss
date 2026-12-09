# Moss for macOS

Moss is a personal system agent that lives in the macOS menu bar and notch area.  
You describe a goal (for example, “organize today’s meetings”, “open a setting”, or “run a shortcut”), and Moss plans and executes it, asking for approval when needed.

> Project overview: [minorcell.dev/projects/moss](https://minorcell.dev/projects/moss) · Architecture notes: [macOS Computer Use: Accessibility API over Screenshot](https://minorcell.dev/articles/2026/macos-computer-use-accessibility-api-over-screenshot)

## What it can do

- **Goal-driven execution**: Enter a task goal and Moss handles planning and execution.
- **In-app actions**: Read app UI and perform clicks, typing, and keyboard shortcuts.
- **System-level actions**: Run common system commands (clipboard, network, system status, app launching, etc.).
- **Shortcuts integration**: Discover and run Apple Shortcuts installed on your Mac.
- **Approval flow**: Optionally require approval before side-effect actions.
- **Voice output**: Read replies aloud with adjustable speaking rate.
- **Session memory window**: Continue context for a period after collapse, or clear history anytime.
- **Multi-provider setup**: Configure multiple OpenAI-compatible providers and switch the current one.
- **Fast access**: Always available from the menu bar, with Fn/Option/Control hold trigger support.

## Typical use cases

- Quickly handle daily system tasks (open, check, run)
- Drive repetitive workflows with natural language
- Use one entry point for your personal automations via Shortcuts

## Requirements

- macOS 14+
- Swift 6.2+

## Quick start

1. Set your API key (the default provider reads `DEEPSEEK_API_KEY`):

```bash
export DEEPSEEK_API_KEY="your-key"
```

2. Build and run:

```bash
swift build
swift run moss
```

3. Recommended first-run setup:
   - Right-click the menu bar icon and open `Settings…`
   - Configure your provider (name / base URL / API key env var / model ID)
   - If you want Moss to control other apps, grant **Accessibility** permission in System Settings

## Daily usage

- **Left-click the menu bar icon**: expand and focus input
- **Right-click the menu bar icon**: open `Settings…` / `Quit Moss`
- Describe a task in the input field and click **Run**
- Use **Cancel** during execution; retry after failure

## Data and privacy

- Local configuration and session records are stored at: `~/.moss/storage.sqlite3`
- API keys are read from environment variables and are not stored in the repository
- You can refresh, review, and delete session history in `Settings → Sessions`
