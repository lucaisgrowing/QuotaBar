<p align="center">
  <img src="Assets/AppIcon.png" width="128" height="128" alt="QuotaBar Icon" />
</p>

<h1 align="center">QuotaBar</h1>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="https://github.com/lucaisgrowing/QuotaBar/releases">下载 Release</a>
</p>

开源的原生 macOS 菜单栏应用（Swift + SwiftUI），用于统一追踪 **Antigravity**、**Claude** 和 **OpenAI** 多账号的 **5 小时限额 / 周限额** 与 **精确解锁时间**，并在限额恢复时发送系统通知。

> 本地优先 & 隐私安全：所有账号配置和限额快照仅保存在本机 `~/Library/Application Support/QuotaBar/`，不经过任何第三方服务器。

---

## 一、安装与首次启动

1. 前往 [Releases 页面](https://github.com/lucaisgrowing/QuotaBar/releases) 下载最新的 `QuotaBar-vX.X.X-macos-arm64.zip`（支持 Apple Silicon macOS 14+）。
2. 解压后将 `QuotaBar.app` 拖入 `/Applications`（应用程序）文件夹。
3. 由于开源版本未使用付费 Apple 开发者证书公证，首次打开如提示「无法验证开发者」或「已损坏」，在终端执行一次解除隔离命令即可：
   ```bash
   xattr -dr com.apple.quarantine /Applications/QuotaBar.app
   ```
4. 打开后菜单栏右侧会出现 **双环进度图标**，**左键**打开面板，**右键**可快速刷新或退出（`⌘Q`）。

---

## 二、多账号添加与登录指南（核心）

QuotaBar 通过**为每个账号分配独立的配置目录**实现多账号同时在线、互不串号：

### 1. 添加第 1 个主账号（最快）
如果你本机终端里已经登录过 `agy` 或 `claude`：
1. 点击面板右上角 `+` 添加账号，选择平台并填写备注名。
2. **关闭**「为此账号使用独立登录目录」。
3. 点击 **仅保存**，回到主界面点卡片上的刷新按钮（`↻`）即可直接拉取当前系统默认账号的限额。

### 2. 添加第 2、3、N 个隔离账号
1. 点击面板右上角 `+` 添加账号，保持 **开启**「为此账号使用独立登录目录」（QuotaBar 会自动生成隔离路径，无需手动填写）。
2. 点击左下角 **「保存并打开终端登录」**（若已经保存，也可直接点卡片上的 **人像钥匙图标**）。
3. QuotaBar 会自动打开系统终端：
   - 如果本机未安装对应 CLI（如 `agy`），会自动先执行官方安装脚本；
   - 接着自动带上该账号专属的隔离环境变量（`HOME` / `CLAUDE_CONFIG_DIR` / `CODEX_HOME`）启动登录；
   - 在弹出的浏览器页面完成该账号的 OAuth 登录即可。
4. 登录完成后回到 QuotaBar，点击该卡片上的 **刷新**（`↻`）即可自动拉取 5 小时与周限额。

> **重要提示**：隔离账号请务必通过 QuotaBar 卡片上的 **人像钥匙图标** 打开终端登录，不要自己新开一个普通终端直接运行 `agy`（否则会登录到系统默认目录，导致隔离目录里依然提示 `Please sign in`）。

### 3. 手动定时 & 粘贴兜底
即使某个账号暂时不方便 CLI 登录，也可以：
- 点卡片上的 **时钟图标**，一键设置 `+5 小时` / `+7 天` 或自定义解锁时间，到期自动推送 macOS 通知；
- 点卡片右上角 `•••` → **粘贴 CLI / 报错文本解析**，直接粘贴终端输出或限额提示即可提取解锁时间。

---

## 三、代理与地区问题排查

如果登录 `agy` 时终端提示 `Your current account is not eligible for Antigravity, because it is not currently available in your location`：

1. **在 QuotaBar 内配置代理（推荐）**：
   - 点击右上角齿轮进入 **设置 → CLI 代理地址**，填入本地代理地址（如 `http://127.0.0.1:7890`）。
   - QuotaBar 会自动在「打开终端登录」和后台定时刷新时注入 `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY`。
2. **Quantumult X / Clash / Surge 规则用户**：
   - 确保以下域名分流到 **美国 / 日本 / 新加坡** 等支持地区节点（不要落到香港或直连）：
     ```ini
     host-suffix, antigravity.google, US
     host-suffix, cloudcode-pa.googleapis.com, US
     host-keyword, antigravity, US
     host-keyword, cloudcode, US
     ```

---

## 四、常见问题（FAQ）

### Q1：在 QuotaBar 登录 + 在 T3 Code / Antigravity App 同时登录同一个账号，会被 Google 风控吗？
* **正常使用不会**。`agy` CLI 与 T3 Code / Antigravity App 均使用 Google 官方 OAuth 授权，属于官方支持的多端登录；QuotaBar 后台默认每 **15 分钟** 仅执行一次只读配额查询，非常克制。
* **建议注意两点**：
  1. 尽量让终端 `agy` 与 T3 Code / 浏览器走**同一地区的代理节点**（避免短时间内跨洲 IP 频繁跳动）；
  2. 不要短时间内连续高频狂点刷新按钮。

### Q2：为什么刷新提示 `Error: Please sign in to view account usage`？
* 该账号勾选了「独立登录目录」，但你之前是在普通终端里登录到了系统默认目录。
* 解决：点卡片 `•••` → **编辑账号**，关闭独立目录开关即可直接复用默认账号；或者点卡片上的 **人像钥匙图标** 重新在隔离目录中登录一次。

### Q3：菜单栏图标被 MacBook 刘海挡住了怎么办？
* 进入 QuotaBar **设置**，关闭「菜单栏显示计数」，让状态栏只显示紧凑的双环图标；
* 也可以随时从 `/Applications` 或程序坞再次点击 `QuotaBar`，面板会自动停靠在屏幕右上角弹出。

---

## 五、从源码构建

```bash
git clone https://github.com/lucaisgrowing/QuotaBar.git
cd QuotaBar
swift test
./scripts/build-app.sh
open dist/QuotaBar.app
```

## License

MIT
