<p align="center">
  <img src="Assets/AppIcon.png" width="128" height="128" alt="QuotaBar Icon" />
</p>

<h1 align="center">QuotaBar</h1>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文使用说明</a> · <a href="https://github.com/lucaisgrowing/QuotaBar/releases">Download Release</a>
</p>

An open-source, native macOS menu bar app (Swift + SwiftUI) to track multi-account AI usage quotas and reset timers across **Antigravity**, **Claude**, and **OpenAI**.

> Local-first & privacy-friendly: all account metadata and quota snapshots stay on your Mac (`~/Library/Application Support/QuotaBar/accounts.json`).

## Features

- **Native macOS Menu Bar UI**: Lightweight SwiftUI `MenuBarExtra` popover showing available account count, 5-hour / weekly progress bars, and live reset countdowns.
- **Smart Account Sorting**: Automatically surfaces available accounts with the lowest usage first so you know which account to switch to immediately.
- **Multi-Account CLI Isolation**:
  - **Antigravity**: Queries `agy usage --json` (supports isolated per-account `HOME` profile directories).
  - **Claude**: Reads local OAuth credentials from `CLAUDE_CONFIG_DIR/.credentials.json` (read-only) to fetch 5-hour and 7-day reset windows.
  - **OpenAI / Codex**: Extensible adapter supporting `CODEX_HOME` profile isolation.
- **Universal Paste Parser (Fallback)**: Paste output from `agy usage`, Claude `/usage`, Codex `/status`, or any rate-limit error message to extract percentages and reset timers instantly.

## Quick Start

### Requirements
- macOS 14.0+
- Swift 6.0+ (Xcode Command Line Tools)

### Run from Source
```bash
git clone https://github.com/lucaisgrowing/QuotaBar.git
cd QuotaBar
swift run QuotaBar
```

### Build `.app` Bundle
```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/QuotaBar.app
```

### Run Tests
```bash
swift test
```

## Multi-Account Setup Tips

To track multiple accounts on the same machine without constantly logging out and back in, give each account an isolated profile directory:

- **Antigravity**:
  ```bash
  mkdir -p ~/.quotabar-profiles/agy-account-1
  HOME=~/.quotabar-profiles/agy-account-1 agy
  ```
  Then set **Isolated Profile Dir** to `~/.quotabar-profiles/agy-account-1` in QuotaBar.

- **Claude Code**:
  ```bash
  mkdir -p ~/.quotabar-profiles/claude-account-1
  CLAUDE_CONFIG_DIR=~/.quotabar-profiles/claude-account-1 claude
  ```
  Then set **Isolated Profile Dir** to `~/.quotabar-profiles/claude-account-1` in QuotaBar.

- **OpenAI Codex**:
  ```bash
  mkdir -p ~/.quotabar-profiles/codex-account-1
  CODEX_HOME=~/.quotabar-profiles/codex-account-1 codex
  ```

## Architecture

```text
Sources/
├── QuotaBarCore/           # Reusable, testable Swift library
│   ├── Models/             # Account, QuotaBucket, ProviderKind, QuotaWindowType
│   ├── Parsing/            # Universal TextQuotaParser (regex + ISO/relative time)
│   ├── Providers/          # QuotaProviderAdapter + Antigravity / Claude / OpenAI adapters
│   └── Storage/            # Atomic JSON AccountStore
└── QuotaBar/               # Native SwiftUI MenuBarExtra app
    ├── QuotaBarApp.swift
    ├── AppState.swift
    └── Views/              # MenuBarPopoverView, AccountFormView, PasteQuotaView
```

## Roadmap

- [x] macOS native `UserNotifications` when a rate-limited account resets
- [x] Launch at login toggle (`SMAppService`)
- [x] macOS Keychain read-only support for default Claude Code credentials
- [ ] Usage pace forecasting (warn before hitting 5h/weekly cap)
- [ ] Optional Chrome extension bridge for ChatGPT/Codex web usage pages

## License

MIT
