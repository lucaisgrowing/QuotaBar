<p align="center">
  <img src="Assets/AppIcon.png" width="104" height="104" alt="QuotaBar Icon" />
</p>

<h1 align="center">QuotaBar</h1>

<p align="center">
  <strong>原生 macOS 菜单栏多账号 AI 限额与解锁倒计时追踪器</strong><br/>
  在一个 Liquid Glass 浮窗里统一管理 <strong>Antigravity</strong>、<strong>Claude</strong> 与 <strong>OpenAI</strong> 的 5 小时 / 周限额。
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
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="https://github.com/lucaisgrowing/QuotaBar/releases/latest">下载最新版</a>
</p>

<p align="center">
  <img src="Assets/preview-main.png" width="420" alt="QuotaBar macOS 菜单栏界面预览" />
</p>

---

## 核心特性

- **原生 Liquid Glass 菜单栏界面** — 纯 Swift + SwiftUI 打造，内置 Antigravity / Claude / OpenAI 矢量品牌标，支持电池风格的 **剩余 %** 进度条（可切换为已用 %）、悬停查看模型组清单，以及刘海屏友好的双环时钟菜单栏图标。
- **自动扫描本机多 Harness 官方登录** — 自动识别本机已安装的 `agy` CLI、Antigravity ACP、Claude Code、OpenAI Codex、OpenCode、T3 Code 等工具的**官方 OAuth 订阅账号**，自动忽略中转站 / 纯 API Key 配置。
- **切号自动保留旧账号快照** — 为每个自动发现的账号生成独立隔离目录并保存 `0600` 权限凭据快照；在终端或客户端切换新号后，旧号卡片与快照自动保留，直到你手动删除。
- **套餐等级自动识别** — 自动解析 **Claude**（`Pro` / `Max 5x` / `Max 20x` / `Team`）与 **OpenAI**（`Plus` / `Pro` / `Team` / `Free`）官方订阅等级，且绝不覆盖你手动填写的自定义备注（如 `Jio`）。
- **下次解锁横幅 & 到期系统通知** — 顶部自动高亮最快解封的已耗尽限额，5 小时或周限额恢复时自动推送 macOS 通知。
- **本地优先 · 隐私安全** — 所有账号信息与快照仅存于本机 `~/Library/Application Support/QuotaBar/`，零遥测、无任何第三方中转服务器。

---

## 支持的平台与 Harness

| 平台 | 追踪窗口 | 自动扫描的官方登录来源 | 套餐自动识别 | 多账号隔离方式 |
| :--- | :--- | :--- | :--- | :--- |
| **Antigravity** | `5h` · `Weekly`（Gemini + Claude & GPT 池） | `agy` CLI、Antigravity ACP、T3 Code | 保留手动备注 | 独立 `HOME` + 按邮箱隔离快照 |
| **Claude** | `5h` · `Weekly`（全量 / Opus / Sonnet） | Claude Code（`~/.claude`、`~/.config/claude`、Keychain）、OpenCode、T3 Code | `Pro` · `Max 5x` · `Max 20x` · `Team` | 独立 `CLAUDE_CONFIG_DIR` 快照 |
| **OpenAI** | `5h` · `Weekly`（Codex / ChatGPT） | OpenAI Codex（`~/.codex`、`~/.config/codex`）、OpenCode、T3 Code | `Plus` · `Pro` · `Team` · `Free` | 独立 `CODEX_HOME` 快照 |

> **手动与粘贴兜底**：暂未接入 CLI/OAuth 的账号，也可点击卡片上的时钟图标一键设 `+5h` / `+7d` 倒计时，或直接粘贴终端 `/usage`、报错限额文本自动提取解锁时间。

---

## 安装与启动

### 方式一：直接下载预编译包（推荐）

1. 前往 [**GitHub Releases**](https://github.com/lucaisgrowing/QuotaBar/releases/latest) 下载最新的 `QuotaBar-vX.X.X-macos-arm64.zip`（支持 Apple Silicon macOS 14+）。
2. 解压后将 `QuotaBar.app` 拖入 `/Applications`（应用程序）。
3. 开源版本未使用付费 Apple 开发者证书公证，首次运行前在终端执行一次去隔离命令：
   ```bash
   xattr -dr com.apple.quarantine /Applications/QuotaBar.app
   open /Applications/QuotaBar.app
   ```
4. 启动后菜单栏右侧会出现双环时钟图标：**左键**打开面板，**右键**可快速刷新或退出（`⌘Q`）。

### 方式二：从源码编译

需要 **macOS 14.0+** 和 **Swift 6.0+**（Xcode Command Line Tools）。

```bash
git clone https://github.com/lucaisgrowing/QuotaBar.git
cd QuotaBar
swift test                 # 运行单元测试
./scripts/build-app.sh     # 打包 dist/QuotaBar.app
open dist/QuotaBar.app
```

---

## 多账号使用指南

### 1. 自动追踪（默认开启，零配置）
平时正常在 T3 Code、Claude Code、Codex、OpenCode 或 `agy` CLI 中登录官方订阅账号，QuotaBar 会自动发现并建卡、保存独立快照；切换到下一个账号时，**旧账号会继续保留在列表里**，方便随时看所有号的解锁时间。

### 2. 手动添加独立隔离账号
如果你想在 QuotaBar 里直接管理多个隔离账号：
1. 点击面板右上角 **`+`**，选择平台并填写备注名。
2. 点击 **「保存并登录」**，QuotaBar 会自动带上该账号专属的隔离环境变量（`HOME` / `CLAUDE_CONFIG_DIR` / `CODEX_HOME`）拉起终端完成 OAuth 登录，多个号彻底隔离、互不顶号。

### 3. 删除与清理
删除某张账号卡片时，QuotaBar 会自动清理该账号的托管快照目录，并记住不再自动重复拉回；如以后想重新导入，前往 **设置 → 立即扫描本机登录** 即可。

---

## 常见问题（FAQ）

<details>
<summary><strong>1. 登录 agy 提示 "not currently available in your location" 怎么办？</strong></summary>

- 前往 **设置 → CLI 代理地址** 填入本地代理（例如 `http://127.0.0.1:7890`），QuotaBar 会自动为登录终端和后台刷新注入 `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY`。
- 如果使用 **Quantumult X / Clash / Surge** 规则分流，请确认将以下域名分流至支持地区（美国 / 日本 / 新加坡，勿走香港或直连）：
  ```ini
  host-suffix, antigravity.google, US
  host-suffix, cloudcode-pa.googleapis.com, US
  host-keyword, antigravity, US
  host-keyword, cloudcode, US
  ```
- 如果账号属于 iOS 内购订阅等 `agy` CLI 拒绝但 ACP / T3 可用的情况，QuotaBar 会自动通过独立快照读取官方汇总接口获取周限额与 5h 限额。

</details>

<details>
<summary><strong>2. 和 T3 Code / 终端同时登录同一个账号会被风控吗？</strong></summary>

- **正常使用不会**：QuotaBar 走的是官方 OAuth 只读配额接口，后台默认每 **15 分钟** 才刷新一次，请求频率极低。
- 建议让 CLI 代理与客户端保持同一地区节点，避免短时间内跨地区 IP 频繁切换。

</details>

<details>
<summary><strong>3. 菜单栏图标被刘海或折叠工具藏起来了怎么办？</strong></summary>

- 按住 **`⌘` 键** 用鼠标将 QuotaBar 双环图标拖到菜单栏更靠右的位置（或折叠工具 `>>` 的右侧），即可常驻显示。
- 也可在 **设置** 中关闭「菜单栏显示计数」，仅保留极简双环图标节省空间。

</details>

---

## 开源协议

MIT License — 欢迎 Star、Fork 与 PR！
