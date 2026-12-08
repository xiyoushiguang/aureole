# Aureole

**把 AI 寫程式的額度和 Agent 會話，放進 MacBook 的瀏海裡。**

[English](README.md) · [简体中文](README.zh-CN.md)

Aureole 是一個原生 macOS 小工具：Claude 和 Codex 訂閱還剩多少額度、每個 Claude Code 會話正在做什麼，
都顯示在你本來就會看的地方。收合時，瀏海下緣是兩道光弧，一家一道，額度用掉多少就縮短多少；
滑鼠移上去，面板展開：

![Aureole：收合的瀏海、天色下的面板、在面板裡批准一則權限請求、一個任務完成時劃過流星（範例資料）](docs/demo.zh.gif)

> 介面語言目前是 English 和簡體中文。本頁提到的選項名稱，是照介面上的簡體字轉成繁體寫的。

**怎麼看。** 時間沿著一顆星球的地平線從左往右走，白色的太陽就是**現在**。

- **天色先告訴你大概。** 額度夠用是深藍，會在重置前用完是暮色，用到 95% 以上是暗紅，數字過期了是灰色。
  三分之一的星星在閃，星球邊緣的光緩慢呼吸，任務完成時劃過一顆流星、留下一顆星。
  設定裡的「環境動效」可以把動效關掉。

- **上面的弧講額度。** 從地平線升起的橙色曲線是目前時段已經用了多少；虛線是照現在的速度會走到哪；
  淡色的線是「等速用完」，也就是正好在重置時用到 100%。如果預測會提早用完，標題變成琥珀色
  （**21:35 用完**，*比 00:20 重置早 2 小時 45 分*），沒有額度的那一段會被塗上顏色。
- **下面每一條橫道是一個會話**，和弧共用同一條時間軸。「現在」直線左邊：過去兩小時裡它什麼時候在工作（橙）、
  什麼時候在等你（琥珀）；直線上：它的狀態光點，外圈小環是上下文佔用；直線右邊：名字、正在做什麼或在問你什麼、
  開了多久、上下文多大。
- **等你處理的會話排在最前面**，醒目顯示，並寫明已經等了多久。點任一條就跳到它所在的終端機標籤頁。
  會話多了可以上下捲動。

## 能看到什麼

- Claude（Claude Code 登入）和 Codex（Codex CLI 登入）的 **5 小時時段和每週時段**，方案有各模型的每週額度時也會顯示。
- **Antigravity 的額度**（Google 的 AI 程式開發工具）：每個模型還剩多少、什麼時候重置，在 Antigravity 執行時從它本身讀取，顯示在右上角 Codex 下面。
- **會話。** 所有 Claude Code 會話（等你處理、完成未查看、工作中、閒置）一個畫面看完（見下文）。
- **會主動叫你。** 有會話等你或做完時，收合的瀏海下緣會顯示「● 等你 2 · ✓ 完成 1」；等你超過幾分鐘、任務做完，都會透過你設定的管道推播。
- **每週額度預測**，按本週平均速度：「Claude 本週 40% · 週四 15:00 用完」。
- **也有樸素樣式。** 設定 → 面板樣式 → 列表：換成進度列加任務清單，面板更窄。
- **克制的更新頻率。** 數字在變時每分鐘一次，不變時放慢到每五分鐘；沒有 agent 在工作時放慢到十五分鐘，螢幕也鎖著時每三十分鐘一次。解鎖、打開面板、有 agent 開工、或到了重置時間，會立刻再讀一次。伺服器端要求暫停（`Retry-After`）時照做，期間顯示最後一次的數字。
- **舊數字看得出是舊的。** 某一家連續十分鐘讀不到，瀏海下它的光弧變灰，選單列數字後面加問號；過了重置時間的時段顯示為空。token 只是到期（Claude Code 和 Codex 只在執行時才換新 token）時安靜等待，不會當成「需要重新登入」來提醒。
- **重置時間**同時給倒數和鐘點：`4小時37分 · 00:00`。
- **消耗速度和預測。** 取樣幾分鐘後：`≈12%/小時 · 14:12 用完，早於重置`。
- **誰用的。** 用量曲線下方按會話分成彩色色帶，寬度取決於曲線上升時各會話花掉了多少。每條橫道寫著它的佔比（`佔額度 18%`）。
  這是估算：廠商不會告訴你哪個會話用了多少，找不到對應 token 的上升記為「其他」。
- **按 API 價值多少錢。** 每個會話的 token（含子代理）、快取命中率，以及按廠商公開 API 價折算的金額：橫道上 `≈$3.2`，
  時段標題旁 `按 API 價 ≈$21`。訂閱使用者並沒有付這筆錢，這是這些工作按 API 計費的價值。資料讀自 Claude Code、Codex、
  Gemini CLI 在本機保存的對話紀錄（opencode 經 Aureole 的外掛記錄），不向任何廠商發請求。
- **花費歷史。** 設定 → 花費：按天（30 天、90 天、1 年）和按月、分 agent 看這個金額，保留 400 天。
- **Gemini CLI 和 opencode 的會話**也有橫道，帶 token 和金額（沒有額度：兩家都沒有 Aureole 能讀的額度 API）。
- **給自己的腳本加橫道。** 夜間任務、長時間編譯也能出現在時間軸上（見[給自己的腳本加橫道](#給自己的腳本加橫道)）。
- **一鍵隱藏。** 分享螢幕時按 ⌃⌥⌘A（或用選單列圖示）把面板藏起來。
- **分流提示。** 一家快用完、另一家還很空時，面板會提醒你把新任務交給另一家。
- **在你在的地方提醒。** macOS 通知，以及 Discord、Slack、Telegram、飛書、釘釘、企業微信、ntfy、Bark、
  Server 醬（微信）、自訂 JSON webhook 或 shell 腳本。事件：警告／嚴重門檻、時段重置、「重置前會用完」預測、登入失效。
- **純黑或 Liquid Glass** 面板背景（macOS 26 上是 Liquid Glass，更早的系統是霧面材質）；貼著瀏海的那一條始終是黑色。
- **English 和簡體中文**，設定裡可切換（預設跟隨系統；系統語言是繁體中文時，目前顯示簡體中文介面）。
- 沒有瀏海也能用：外接顯示器上會在螢幕頂端畫一個膠囊，選單列裡也始終有圖示。

## 安裝

需要 macOS 14 或更新版本、Apple 晶片。`UNIVERSAL=1 scripts/build-app.sh` 能編出 Intel 通用版，但沒在 Intel 機器上測過。

### 從原始碼建置

```bash
git clone https://github.com/xiyoushiguang/aureole.git
cd aureole
scripts/build-app.sh          # → build/Aureole.app
open build/Aureole.app
```

自己編譯的 app 不帶隔離標記，可以直接打開。

### 下載發行版

從 Releases 頁面下載 `Aureole-<版本>.dmg`，把 Aureole 拖進「應用程式」。

從 0.4.0 起，發行版使用 Developer ID 簽署並經過 Apple 公證，下載後像一般 app 一樣直接打開。
（0.3.0 及更早的版本未經公證：macOS 15 上需要去 **系統設定 → 隱私權與安全性** 按一次 **強制打開**。）

### Homebrew

```bash
brew install --cask xiyoushiguang/tap/aureole
```

### 更新

有新版本時，面板底部會出現 **更新到 x.y.z ›**。點一下，Aureole 會從 GitHub 下載磁碟映像檔，檢查它和目前版本出自同一開發者、
能通過 Gatekeeper，然後把舊版移到垃圾桶、換上新版並重新打開。任何一步檢查不過，都不會替換，改為打開發布頁。

### 解除安裝

用 **設定 → 通用 → 卸載 Aureole…**：它會從 `~/.claude/settings.json`、`~/.codex/hooks.json`、`~/.gemini/settings.json` 裡移除 Aureole 的 hooks，
刪掉它的 opencode 外掛，恢復你原來的狀態列，關閉登入時啟動，並把 Aureole 的資料、日誌和 app 本身移到垃圾桶。你自己的其他 hooks 原樣保留。

如果已經直接刪掉了 app，可以手動清理：在 `~/.claude/settings.json`、`~/.codex/hooks.json`、`~/.gemini/settings.json` 裡刪掉指令中含 `aureole-hook`
的 hook 項目，刪除 `~/.config/opencode/plugins/aureole.js`；如果 `statusLine` 指向 `aureole-hook --statusline`，用 `~/Library/Application Support/Aureole/statusline-chain.json`
裡的原設定換回去（或直接刪掉）；最後刪除 `~/Library/Application Support/Aureole` 和 `~/Library/Logs/Aureole`。
Aureole 改動過的每個檔案旁邊都有一份一次性備份（`*.bak-aureole`）。

## 額度是怎麼讀到的

Aureole 沿用你已經有的登入狀態。它從不索取密碼，也從不刷新或寫入 token：刷新會讓 Claude Code 或 Codex
手上的那份失效，逼你重新登入。

| 服務 | token 來自哪裡 | 呼叫什麼 |
|---|---|---|
| Claude | `claude login` 寫入鑰匙圈的 `Claude Code-credentials` | `api.anthropic.com/api/oauth/usage` |
| Codex | `codex login` 寫入的 `~/.codex/auth.json` | `chatgpt.com/backend-api/wham/usage` |
| Antigravity | 不用 token：Antigravity 寫在 `~/.gemini/antigravity/daemon/` 裡給本機其他應用程式用的位址和本機金鑰 | Antigravity 自己在 `127.0.0.1` 上開的服務（資料不出本機） |

Antigravity 只在它執行時讀取；關著的時候保留最後一次的數字，到了重置時間照樣清空。從不讀取你的 Google 登入。

**可選、更輕的方式：** 設定 → 會話 → *從狀態欄讀取額度*。Claude Code 會把 5 小時、本週額度（Pro、Max 方案）
和每個會話的準確上下文佔用交給狀態列指令。開啟後 Aureole 直接從那裡取數，額度 API 只每十分鐘查一次，用來補狀態列不提供的各模型額度。
你原有的狀態列照常顯示：Aureole 會保存它的設定、照常執行並顯示它的輸出，移除時原樣放回。

預設透過 Apple 自己簽署的 `/usr/bin/security` 讀取 Claude token，所以你在鑰匙圈對話框裡按過一次「永遠允許」，
重新編譯 Aureole 後依然有效。也可以在 設定 → 服務商 裡改成直接呼叫鑰匙圈 API。

這些是官方 CLI 自己在用的非公開 API。廠商一旦改動，Aureole 會顯示錯誤而不是數字，直到更新適配。

## 會話

會話橫道需要一次性設定：**設定 → 會話 → 安裝 hooks**。它會在 `~/.claude/settings.json` 裡為 8 個 hook 事件
登記一個小程式（`aureole-hook`），你原有的 hooks 原樣保留。會話名用 Claude Code 或 Codex 給對話取的標題；
還沒有標題時，用你第一則提示詞的第一行；兩個會話名字相同時，後開的那個加「· 2」。

**Gemini CLI 和 opencode。** 同一頁裡，**Gemini CLI hooks → 安裝** 會把小程式寫進 `~/.gemini/settings.json`
（Gemini CLI 只在你信任過的資料夾裡執行 hooks）；**opencode 插件 → 安裝** 會寫一個小外掛
`~/.config/opencode/plugins/aureole.js`，把會話事件轉給小程式，並記下每次回覆的 token 給帳本用；裝好後重啟 opencode。
這兩家只觀察不代答：在面板裡批准只支援 Claude Code 和 Codex 的協定。

**背景任務**（`claude -p`、`codex exec`、`gemini -p`、`opencode run`，或者既沒有終端機、也不在任何 app 裡啟動的，例如排程腳本）排在最下面，標著「後台」，從不推播通知。

**不重複提醒你已經看到的事：** 如果那個會話所在的終端機或 app 正在最前面，而且你一分鐘內動過電腦，就不推播。
滑鼠移到會話上點 **靜音**，這個會話以後都不提醒；**設定 → 通用 → 免打擾時段** 讓你選的時間段裡所有推播（系統通知和各管道）都暫停。
面板始終顯示全部內容。

會話和晨昏線面板從 v0.2.0 開始提供。

每個會話在 `~/Library/Application Support/Aureole/sessions/` 下對應一個小檔案（權限 0600），記錄目錄、狀態、
目前工具、終端機識別碼，以及可選的 80 字提示詞摘錄（可在設定裡關掉）。標題和上下文大小從該會話自己的對話紀錄末尾讀取，
只放在記憶體裡。這個小程式不輸出任何東西、總是以 0 結束，所以絕不會卡住或改變會話。跳到 Terminal 或 iTerm2
標籤頁用的是 Apple Events，macOS 會問一次（等你回答期間面板照常可用）。

### 點擊跳到哪裡

| 會話執行在 | 點擊後跳到 |
|---|---|
| Terminal、iTerm2 | 精確到那個標籤頁（Apple Events，macOS 會問一次） |
| tmux（在上述任一終端機裡） | 精確到那個窗格 |
| WezTerm | 精確到那個窗格（`wezterm cli activate-pane`） |
| kitty | 精確到那個視窗，前提是 kitty.conf 裡開了 `allow_remote_control` 和 `listen_on` |
| Ghostty 1.3+ | 工作目錄相同的那個標籤頁（AppleScript） |
| VS Code、Cursor | 打開了該資料夾的那個視窗（內建終端機的具體標籤頁無法從外部選中） |
| Warp、Alacritty、Codex 桌面版 | 把 app 帶到最前面 |

目前只有 Terminal 和 iTerm2 在實機上測過，其他終端機歡迎回報。

### 在面板裡批准（可選）

設定 → 會話 → *在面板裡批准請求*。會話請求權限時，把滑鼠移到它上面：詳情卡會顯示完整請求（整條指令，或者要改的檔案和內容），
以及 **允許這一次** 和 **拒絕**。如果 Claude Code 自己給出了一條長期規則（它對話框裡的「以後不再詢問」），卡片上還會多一個 **以後都允許**，按鈕上寫著規則原文，
例如 `Bash(npm test:*)`，原樣交回給 Claude Code。沒有你的點擊絕不會放行。Aureole 等待期間（15、30 或 60 秒，可選）終端機裡的
確認提示會暫緩出現；你沒回應，它就照常跳出。Claude Code 和 Codex 都支援。

Claude 向你提問（多選題那種）時，同一張卡片會列出選項：點一個（允許多選時可以點幾個），再點 **發送回答**。僅支援 Claude Code。

### 給自己的腳本加橫道

任何腳本都可以用 Aureole 裝好的輔助程式回報一條橫道：

```bash
H=~/Library/Application\ Support/Aureole/aureole-hook
$H --lane nightly --name "夜間任務" --state working --detail "第 2 步，共 5 步" --progress 40%
$H --lane nightly --state done      # 打勾顯示，像做完的任務一樣提醒一次
$H --lane nightly --state end       # 移除這條橫道
```

狀態：`working` 工作中、`waiting` 等你（琥珀色，等久了會提醒）、`done` 完成、`idle` 閒置、`end` 移除。
`--open <路徑或網址>` 讓點擊橫道時打開它。橫道跟隨呼叫它的腳本，腳本結束就消失（也可以用 `--pid` 指定行程）。

## 隱私

- 沒有帳號，沒有遙測，沒有統計。
- **設定 → 通用 → 複製診斷信息** 會把版本、安裝狀態和最近的錯誤複製到剪貼板，方便回報 bug；不含 token、提示詞、會話名和目錄。
- 每天向 GitHub 公開 API 查詢一次最新版本（可在 設定 → 通用 裡關閉）。
- 通知管道設定（webhook 網址、機器人 token）存放在 `~/Library/Application Support/Aureole/channels.json`，權限 `0600`。
- 用於預測消耗速度的取樣存在旁邊的 `history.json`，保留七天（最近六小時每次讀數都留，更早的每十分鐘留一個）。它和帳本每五分鐘保存一次，結束時再存一次。
- 日誌 `~/Library/Logs/Aureole/aureole.log` 超過 1 MB 會挪到 `aureole.log.1`。
- 按會話、模型、分鐘統計的 token 數存在 `ledger.json`（保留八天），連同每個紀錄檔讀到了哪裡。會附帶標題和目錄名，
  提示詞和回覆內容從不保存。
- `defaults write app.aureole.Aureole debugDump -bool true` 會把原始額度回傳存到 `Application Support/Aureole/debug/`
  方便回報 bug。裡面有用量數字，Codex 的還有帳號 id 和電子郵件，但從不包含 token。預設關閉。

## 開發

```bash
swift build            # 函式庫 + app
swift test             # AureoleCore 單元測試
scripts/run.sh         # debug 建置並重啟
scripts/dev-cmd.sh open|close|refresh   # 遙控正在執行的 app，方便截圖
scripts/demo.sh        # 用範例資料打開 app（不用裝 agent、不用登入）
scripts/snapshot.sh    # 用範例資料把面板繪製成 build/snapshots/*.png
scripts/readme-gif.sh  # 用範例資料重新產生本頁頂部的動圖（docs/demo.zh.gif）
```

目錄：

- `Sources/AureoleCore`：模型、各家額度讀取、解碼、消耗預測、事件偵測、通知管道。純 Foundation，有單元測試，CLI 也能重複使用。
- `Sources/AureoleCore/Horizon.swift`：晨昏線的幾何與時間對應，單獨測試。
- `Sources/Aureole`：AppKit/SwiftUI app，包含瀏海幾何、浮動面板、視圖、設定。

新增一家服務只需要一個遵循 `UsageProvider` 的型別，加上 `ProviderID` 裡的一個 case。

## 更新紀錄

見 [CHANGELOG.md](CHANGELOG.md)。

## 授權

MIT。Aureole 與 Anthropic、OpenAI 均無關聯。
