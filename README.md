<p align="center">
  <img src="Assets/AppIcon.png" width="104" height="104" alt="QuotaBar Icon" />
</p>

<h1 align="center">QuotaBar</h1>

<p align="center">
  <strong>Native macOS menu bar tracker for multi-account AI quotas &amp; reset timers</strong><br/>
  Track 5-hour &amp; weekly limits across <strong>Antigravity</strong>, <strong>Claude</strong>, and <strong>OpenAI</strong> in one Liquid Glass popover.
</p>

<p align="center">
  <a href="https://github.com/lucaisgrowing/QuotaBar/releases/latest">
    <img src="https://img.shields.io/github/v/release/lucaisgrowing/QuotaBar?style=flat-square&color=34d399&label=Release" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Apple%20Silicon-0ea5e9?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20%2F%20SwiftUI-f97316?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/License-MIT-64748b?style=flat-square" alt="MIT License" />
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/lucaisgrowing/QuotaBar/releases/latest">Download App</a>
</p>

<p align="center">
  <img src="Assets/preview-main.png" width="420" alt="QuotaBar macOS Menu Bar UI Preview" />
</p>

---

## Highlights

- **Liquid Glass Menu Bar UI** — Lightweight native SwiftUI popover with custom vector logos for Antigravity, Claude, and OpenAI, battery-style **Remaining %** bars (switchable to Used %), hover model lists, and a notch-friendly dual-ring menu bar icon.
- **Universal Local Harness Auto-Discovery** — Automatically detects official OAuth subscription logins from installed local CLIs & harnesses (`agy` CLI, Antigravity ACP, Claude Code, OpenAI Codex, OpenCode, and T3 Code) while ignoring API-key / third-party relay configs.
- **Preserve Accounts Across Switches** — Snapshots each discovered account's credential JSON into QuotaBar's own isolated profile directory (`0600` permissions). Switching accounts in your CLI or harness keeps previously tracked accounts intact until you manually delete them.
- **Automatic Plan Detection** — Automatically detects **Claude** (`Pro` / `Max 5x` / `Max 20x` / `Team`) and **OpenAI** (`Plus` / `Pro` / `Team` / `Free`) tiers from local OAuth metadata without overwriting your custom plan notes.
- **Next-Unlock Banner & macOS Notifications** — Surfaces the soonest exhausted limit at the top and sends a native macOS notification the moment your 5-hour or weekly quota resets.
- **Local-First & Privacy-Safe** — All account metadata and snapshots live strictly on your Mac (`~/Library/Application Support/QuotaBar/`). Zero telemetry, zero third-party servers.

---

## Supported Providers & Local Harnesses

| Provider | Quota Windows | Auto-Discovered Official Logins | Auto Plan Detection | Multi-Account Isolation |
| :--- | :--- | :--- | :--- | :--- |
| **Antigravity** | `5h` · `Weekly` (Gemini + Claude & GPT pools) | `agy` CLI, Antigravity ACP, T3 Code | Manual / Preserved | Isolated `HOME` + per-email token snapshot |
| **Claude** | `5h` · `Weekly` (All / Opus / Sonnet) | Claude Code (`~/.claude`, `~/.config/claude`, Keychain), OpenCode, T3 Code | `Pro` · `Max 5x` · `Max 20x` · `Team` | Isolated `CLAUDE_CONFIG_DIR` snapshot |
| **OpenAI** | `5h` · `Weekly` (Codex / ChatGPT) | OpenAI Codex (`~/.codex`, `~/.config/codex`), OpenCode, T3 Code | `Plus` · `Pro` · `Team` · `Free` | Isolated `CODEX_HOME` snapshot |

> **Fallback anytime**: For any account without CLI/OAuth access, click the clock icon to set a quick `+5h` / `+7d` unlock timer, or paste any CLI `/usage` or rate-limit message to parse reset times automatically.

---

## Installation

### Option 1: Download Prebuilt App (Recommended)

1. Download the latest `QuotaBar-vX.X.X-macos-arm64.zip` from [**GitHub Releases**](https://github.com/lucaisgrowing/QuotaBar/releases/latest).
2. Unzip and drag `QuotaBar.app` into `/Applications`.
3. Because this open-source build is ad-hoc signed, clear macOS quarantine once before first launch:
   ```bash
   xattr -dr com.apple.quarantine /Applications/QuotaBar.app
   open /Applications/QuotaBar.app
   ```

### Option 2: Build from Source

Requires **macOS 14.0+** and **Swift 6.0+** (Xcode Command Line Tools).

```bash
git clone https://github.com/lucaisgrowing/QuotaBar.git
cd QuotaBar
swift test                 # Run unit tests
./scripts/build-app.sh     # Build dist/QuotaBar.app
open dist/QuotaBar.app
```

---

## Multi-Account Workflow

1. **Zero-Config Auto-Discovery (Default)**
   Just sign in to your official Antigravity, Claude, or Codex account in any supported CLI or harness. QuotaBar automatically creates a card, snapshots its OAuth JSON into an isolated folder, and keeps tracking it even after you switch to another account.
2. **Add Extra Isolated Accounts Directly**
   Click **`+`** in the top-right corner, choose a provider, give it a label, and click **Save & Sign In** — QuotaBar opens Terminal with an isolated profile directory so multiple accounts never overwrite each other.
3. **Clean Removal**
   Deleting an account card automatically deletes its managed credential snapshot folder and prevents it from re-appearing on background scans (you can always re-import via **Settings → Scan Local Logins**).

---

## FAQ

<details>
<summary><strong>Antigravity CLI says "not currently available in your location"</strong></summary>

- Configure a local proxy (e.g. `http://127.0.0.1:7890`) under **Settings → CLI Proxy**, which QuotaBar injects as `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY`.
- If you use rule-based proxies (Quantumult X / Clash / Surge), route `antigravity.google` and `cloudcode-pa.googleapis.com` through a supported region (US / JP / SG).
- If an account works in ACP/T3 (e.g., iOS App Store subscriptions) but is rejected by `agy` CLI eligibility checks, QuotaBar automatically tracks it via its isolated ACP/OAuth token snapshot.

</details>

<details>
<summary><strong>Where are credentials stored? Is it safe?</strong></summary>

- QuotaBar only reads official OAuth tokens on your local machine and stores isolated snapshots under `~/Library/Application Support/QuotaBar/profiles/` with `0600` (owner read/write only) permissions.
- It only makes low-frequency read-only quota queries (default every 15 minutes) directly to official provider endpoints.

</details>

---

## License

MIT License — feel free to fork, customize, and share!
