# Aureole

**把 AI 编程额度和 Agent 会话，放进 MacBook 的刘海里。**

[English](README.md) · [繁體中文](README.zh-TW.md)

Aureole 是一个原生 macOS 小工具：Claude 和 Codex 订阅还剩多少额度、每个 Claude Code 会话正在干什么，
都显示在你本来就会看的地方。收起时，刘海下沿是两道光弧，一家一道，额度用掉多少就缩短多少；
鼠标移上去，面板展开：

![Aureole：收起的刘海、天色下的面板、在面板里批准一条权限请求、一个任务完成时划过流星（示例数据）](docs/demo.zh.gif)

**怎么看。** 时间沿着一颗星球的地平线从左往右走，白色的太阳就是**现在**。

- **天色先告诉你大概。** 额度够用是深蓝，会在重置前用完是暮色，用到 95% 以上是暗红，数字过期了是灰色。
  三分之一的星星在闪，星球边缘的光缓慢呼吸，任务完成时划过一颗流星、留下一颗星。
  设置里的「环境动效」可以把动效关掉。

- **上面的弧讲额度。** 从地平线升起的橙色曲线是当前窗口已经用了多少；虚线是按现在的速度会走到哪；
  淡色的线是「匀速用完」——正好在重置时用到 100%。如果预测会提前用完，标题变成琥珀色
  （**21:35 用完**，*比 00:20 重置早 2 小时 45 分*），没有额度的那一段会被涂上颜色。
- **下面每一条横道是一个会话**，和弧共用同一根时间轴。「现在」竖线左边：过去两小时里它什么时候在干活（橙）、
  什么时候在等你（琥珀）；竖线上：它的状态光点，外圈小环是上下文占用；竖线右边：名字、正在做什么或在问你什么、
  开了多久、上下文多大。
- **等你处理的会话排在最前面**，高亮显示，并写明已经等了多久。点任意一条就跳到它所在的终端标签页。
  会话多了可以上下滑动。

## 能看到什么

- Claude（Claude Code 登录）和 Codex（Codex CLI 登录）的 **5 小时窗口和每周窗口**，套餐有分模型周额度时也会显示。
- **Antigravity 的额度**（谷歌的 AI 编程工具）：每个模型还剩多少、什么时候重置，在 Antigravity 运行时从它本身读取，显示在右上角 Codex 下面。
- **会话。** 所有 Claude Code 会话——等你处理 / 完成·未查看 / 干活中 / 空闲——一屏看完（见下文）。
- **会主动叫你。** 有会话等你或干完活时，收起的刘海下沿会显示「● 等你 2 · ✓ 完成 1」；等你超过几分钟、任务干完，都会通过你配置的渠道推送。
- **周额度预测**，按本周平均速度：「Claude 本周 40% · 周四 15:00 用完」。
- **也有朴素样式。** 设置 → 面板样式 → 列表：换成进度条加任务列表，面板更窄。
- **克制的刷新。** 数字在变时每分钟一次，不变时放慢到每五分钟；没有 agent 在干活时放慢到十五分钟，屏幕也锁着时每三十分钟一次。解锁、打开面板、有 agent 开工、或到了重置时间，会立刻再读一次。服务端要求暂停（`Retry-After`）时照做，期间显示最后一次的数字。
- **旧数字看得出是旧的。** 某一家连续十分钟读不到，刘海下它的光弧变灰，菜单栏数字后面加问号；过了重置时间的窗口显示为空。令牌只是到期（Claude Code 和 Codex 只在运行时才换新令牌）时安静等待，不会当成「需要重新登录」来提醒。
- **重置时间**同时给倒计时和钟点：`4小时37分 · 00:00`。
- **消耗速度和预测。** 采样几分钟后：`≈12%/小时 · 14:12 用完，早于重置`。
- **谁用的。** 用量曲线下方按会话分成彩色色带，宽度取决于曲线上升时各会话花掉了多少。每条横道写着它的占比（`占额度 18%`）。
  这是估算：厂商不会告诉你哪个会话用了多少，找不到对应 token 的上升记为「其他」。
- **按 API 价值多少钱。** 每个会话的 token（含子代理）、缓存命中率，以及按厂商公开 API 价折算的金额：横道上 `≈$3.2`，
  窗口标题旁 `按 API 价 ≈$21`。订阅用户并没有付这笔钱，这是这些活按 API 计费的价值。数据读自 Claude Code、Codex、
  Gemini CLI 本机保存的对话记录（opencode 经 Aureole 的插件记录），不向任何厂商发请求。
- **花费历史。** 设置 → 花费：按天（30 天、90 天、1 年）和按月、分 agent 看这个金额，保留 400 天。
- **Gemini CLI 和 opencode 的会话**也有横道，带 token 和金额（没有额度：两家都没有 Aureole 能读的额度接口）。
- **给自己的脚本加横道。** 夜间任务、长时间编译也能出现在时间轴上（见[给自己的脚本加横道](#给自己的脚本加横道)）。
- **一键隐藏。** 共享屏幕时按 ⌃⌥⌘A（或用菜单栏图标）把面板藏起来。
- **分流提示。** 一家快用完、另一家还很空时，面板会提醒你把新任务交给另一家。
- **在你在的地方提醒。** macOS 通知，以及 Discord、Slack、Telegram、飞书、钉钉、企业微信、ntfy、Bark、
  Server 酱（微信）、自定义 JSON webhook 或 shell 脚本。事件：警告 / 严重阈值、窗口重置、「重置前会用完」预测、登录失效。
- **纯黑或 Liquid Glass** 面板背景（macOS 26 上是 Liquid Glass，更早的系统是磨砂材质）；贴着刘海的那一条始终是黑色。
- **English 和简体中文**，设置里可切换（默认跟随系统）。
- 没有刘海也能用：外接显示器上会在屏幕顶部画一个胶囊，菜单栏里也始终有图标。

## 安装

需要 macOS 14 或更新版本、Apple 芯片。`UNIVERSAL=1 scripts/build-app.sh` 能编出 Intel 通用版，但没在 Intel 机器上测过。

### 从源码构建

```bash
git clone https://github.com/xiyoushiguang/aureole.git
cd aureole
scripts/build-app.sh          # → build/Aureole.app
open build/Aureole.app
```

自己编译的 app 不带隔离标记，可以直接打开。

### 下载发行版

从 Releases 页面下载 `Aureole-<版本>.dmg`，把 Aureole 拖进「应用程序」。

从 0.4.0 起，发行版使用 Developer ID 签名并经过苹果公证，下载后像普通 app 一样直接打开。
（0.3.0 及更早的版本未经公证：macOS 15 上需要去 **系统设置 → 隐私与安全性** 点一次 **仍要打开**。）

### Homebrew

```bash
brew install --cask xiyoushiguang/tap/aureole
```

### 更新

有新版本时，面板底部会出现 **更新到 x.y.z ›**。点一下，Aureole 会从 GitHub 下载磁盘映像，校验它和当前版本出自同一开发者、
能通过 Gatekeeper，然后把旧版移到废纸篓、换上新版并重新打开。任何一步校验不过，都不会替换，改为打开发布页。

### 卸载

用 **设置 → 通用 → 卸载 Aureole…**：它会从 `~/.claude/settings.json`、`~/.codex/hooks.json`、`~/.gemini/settings.json` 里移除 Aureole 的 hooks，
删掉它的 opencode 插件，恢复你原来的状态栏，关闭登录时启动，并把 Aureole 的数据、日志和 app 本身移到废纸篓。你自己的其他 hooks 原样保留。

如果已经直接删掉了 app，可以手动清理：在 `~/.claude/settings.json`、`~/.codex/hooks.json`、`~/.gemini/settings.json` 里删掉命令中含 `aureole-hook`
的 hook 条目，删除 `~/.config/opencode/plugins/aureole.js`；如果 `statusLine` 指向 `aureole-hook --statusline`，用 `~/Library/Application Support/Aureole/statusline-chain.json`
里的原设置替换回去（或直接删掉）；最后删除 `~/Library/Application Support/Aureole` 和 `~/Library/Logs/Aureole`。
Aureole 改动过的每个文件旁边都有一份一次性备份（`*.bak-aureole`）。

## 额度是怎么读到的

Aureole 复用你已经有的登录状态。它从不索要密码，也从不刷新或写入 token：刷新会让 Claude Code 或 Codex
手里的那份失效，逼你重新登录。

| 服务 | token 来自哪里 | 调用什么 |
|---|---|---|
| Claude | `claude login` 写入钥匙串的 `Claude Code-credentials` | `api.anthropic.com/api/oauth/usage` |
| Codex | `codex login` 写入的 `~/.codex/auth.json` | `chatgpt.com/backend-api/wham/usage` |
| Antigravity | 不用 token：Antigravity 写在 `~/.gemini/antigravity/daemon/` 里给本机其他应用用的地址和本地密钥 | Antigravity 自己在 `127.0.0.1` 上开的服务（数据不出本机） |

Antigravity 只在它运行时读取；关着的时候保留最后一次的数字，到了重置时间照样清空。从不读取你的 Google 登录。

**可选、更轻的方式：** 设置 → 会话 → *从状态栏读取额度*。Claude Code 会把 5 小时、本周额度（Pro、Max 套餐）
和每个会话的准确上下文占用交给状态栏命令。开启后 Aureole 直接从那里取数，额度接口只每十分钟查一次，用来补状态栏不提供的分模型额度。
你原有的状态栏照常显示：Aureole 会保存它的设置、照常运行并显示它的输出，移除时原样放回。

默认通过 Apple 自己签名的 `/usr/bin/security` 读取 Claude token，所以你在钥匙串弹窗里点过一次「始终允许」，
重新编译 Aureole 后依然有效。也可以在 设置 → 服务商 里改成直接调用钥匙串 API。

这些是官方 CLI 自己在用的非公开接口。厂商一旦改动，Aureole 会显示错误而不是数字，直到更新适配。

## 会话

会话横道需要一次性设置：**设置 → 会话 → 安装 hooks**。它会在 `~/.claude/settings.json` 里为 8 个 hook 事件
登记一个小程序（`aureole-hook`），你原有的 hooks 原样保留。会话名用 Claude Code 或 Codex 给对话起的标题；
还没有标题时，用你第一条提示词的第一行；两个会话名字相同时，后开的那个加「· 2」。

**Gemini CLI 和 opencode。** 同一页里，**Gemini CLI hooks → 安装** 会把小程序写进 `~/.gemini/settings.json`
（Gemini CLI 只在你信任过的文件夹里运行 hooks）；**opencode 插件 → 安装** 会写一个小插件
`~/.config/opencode/plugins/aureole.js`，把会话事件转给小程序，并记下每次回复的 token 给账本用；装好后重启 opencode。
这两家只观察不代答：在面板里批准只支持 Claude Code 和 Codex 的协议。

**后台任务**（`claude -p`、`codex exec`、`gemini -p`、`opencode run`，或者既没有终端、也不在任何 app 里启动的，比如定时脚本）排在最下面，标着「后台」，从不推送通知。

**不重复提醒你已经看到的事：** 如果那个会话所在的终端或 app 正在最前面，而且你一分钟内动过电脑，就不推送。
鼠标移到会话上点 **静音**，这个会话以后都不提醒；**设置 → 通用 → 免打扰时段** 让你选的时间段里所有推送（系统通知和各渠道）都暂停。
面板始终显示全部内容。

会话和晨昏线面板从 v0.2.0 开始提供。

每个会话在 `~/Library/Application Support/Aureole/sessions/` 下对应一个小文件（权限 0600），记录目录、状态、
当前工具、终端标识，以及可选的 80 字提示词摘录（可在设置里关掉）。标题和上下文大小从该会话自己的对话记录末尾读取，
只放在内存里。这个小程序不输出任何东西、总是以 0 退出，所以绝不会卡住或改变会话。跳到 Terminal 或 iTerm2
标签页用的是 Apple Events，macOS 会问一次（等你回答期间面板照常可用）。

### 点击跳转到哪里

| 会话运行在 | 点击后跳到 |
|---|---|
| Terminal、iTerm2 | 精确到那个标签页（Apple Events，macOS 会问一次） |
| tmux（在上述任意终端里） | 精确到那个窗格 |
| WezTerm | 精确到那个窗格（`wezterm cli activate-pane`） |
| kitty | 精确到那个窗口，前提是 kitty.conf 里开了 `allow_remote_control` 和 `listen_on` |
| Ghostty 1.3+ | 工作目录相同的那个标签页（AppleScript） |
| VS Code、Cursor | 打开了该文件夹的那个窗口（内置终端的具体标签页无法从外部选中） |
| Warp、Alacritty、Codex 桌面版 | 把 app 调到前面 |

目前只有 Terminal 和 iTerm2 在真机上测过，其他终端欢迎反馈。

### 在面板里批准（可选）

设置 → 会话 → *在面板里批准请求*。会话请求权限时，把鼠标移到它上面：详情卡会显示完整请求（整条命令，或者要改的文件和内容），
以及 **允许这一次** 和 **拒绝**。如果 Claude Code 自己给出了一条长期规则（它弹窗里的「以后不再询问」），卡片上还会多一个 **以后都允许**，按钮上写着规则原文，
比如 `Bash(npm test:*)`，原样交回给 Claude Code。没有你的点击绝不会放行。Aureole 等待期间（15、30 或 60 秒，可选）终端里的
确认框会暂缓出现；你没回应，它就照常弹出。Claude Code 和 Codex 都支持。

Claude 向你提问（多选题那种）时，同一张卡片会列出选项：点一个（允许多选时可以点几个），再点 **发送回答**。仅支持 Claude Code。

### 给自己的脚本加横道

任何脚本都可以用 Aureole 装好的辅助程序报告一条横道：

```bash
H=~/Library/Application\ Support/Aureole/aureole-hook
$H --lane nightly --name "夜间任务" --state working --detail "第 2 步，共 5 步" --progress 40%
$H --lane nightly --state done      # 打勾显示，像做完的任务一样提醒一次
$H --lane nightly --state end       # 移除这条横道
```

状态：`working` 在干活、`waiting` 等你（琥珀色，等久了会提醒）、`done` 完成、`idle` 空闲、`end` 移除。
`--open <路径或网址>` 让点击横道时打开它。横道跟随调用它的脚本，脚本退出就消失（也可以用 `--pid` 指定进程）。

## 隐私

- 没有账号，没有遥测，没有统计。
- **设置 → 通用 → 复制诊断信息** 会把版本、安装状态和最近的错误复制到剪贴板，方便报 bug；不含 token、提示词、会话名和目录。
- 每天向 GitHub 公开接口查询一次最新版本（可在 设置 → 通用 里关闭）。
- 通知渠道设置（webhook 地址、机器人 token）存放在 `~/Library/Application Support/Aureole/channels.json`，权限 `0600`。
- 用于预测消耗速度的采样存在旁边的 `history.json`，保留七天（最近六小时每次读数都留，更早的每十分钟留一个）。它和账本每五分钟保存一次，退出时再存一次。
- 日志 `~/Library/Logs/Aureole/aureole.log` 超过 1 MB 会挪到 `aureole.log.1`。
- 按会话、模型、分钟统计的 token 数存在 `ledger.json`（保留八天），连同每个记录文件读到了哪里。会附带标题和目录名，
  提示词和回复内容从不保存。
- `defaults write app.aureole.Aureole debugDump -bool true` 会把原始额度返回存到 `Application Support/Aureole/debug/`
  便于报 bug。里面有用量数字，Codex 的还有账号 id 和邮箱，但从不包含 token。默认关闭。

## 开发

```bash
swift build            # 库 + app
swift test             # AureoleCore 单元测试
scripts/run.sh         # debug 构建并重启
scripts/dev-cmd.sh open|close|refresh   # 遥控正在运行的 app，方便截图
scripts/demo.sh        # 用示例数据打开 app（不用装 agent、不用登录）
scripts/snapshot.sh    # 用示例数据把面板渲染成 build/snapshots/*.png
scripts/readme-gif.sh  # 用示例数据重新生成本页顶部的动图（docs/demo.zh.gif）
```

目录：

- `Sources/AureoleCore` —— 模型、各家额度读取、解码、消耗预测、事件检测、通知渠道。纯 Foundation，有单元测试，CLI 也能复用。
- `Sources/AureoleCore/Horizon.swift` —— 晨昏线的几何与时间映射，单独测试。
- `Sources/Aureole` —— AppKit/SwiftUI app：刘海几何、浮动面板、视图、设置。

新增一家服务只需要一个遵循 `UsageProvider` 的类型，加上 `ProviderID` 里的一个 case。

## 更新日志

见 [CHANGELOG.md](CHANGELOG.md)。

## 许可

MIT。Aureole 与 Anthropic、OpenAI 均无关联。
