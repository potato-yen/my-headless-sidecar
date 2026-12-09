# My Headless Sidecar

[English](README.md) · 繁體中文

登入 Mac 後，自動連接指定 iPad 作為延伸顯示器。適合內建螢幕損壞的 MacBook：在家使用實體外接螢幕，外出改用 iPad。

接有實體外接螢幕時，會暫停自動連接 iPad；拔除後恢復。已建立的 Sidecar 連線會保留。

## 為什麼以 CLI 為核心？

用來恢復顯示功能的工具，不應依賴正常運作的螢幕。

即使 Mac 沒有可用的螢幕，Sidecar 仍能操作。你可以直接透過終端機、不看螢幕的鍵盤操作，或透過 SSH 遠端控制背景服務。

不需要 GUI、虛擬顯示器或第三方顯示器管理軟體。只提供自動 Sidecar 連線，並在需要時讓你手動控制。

## 使用條件

- 支援 Apple Sidecar 的 Mac 與 iPad，且可透過 macOS 原生介面正常連線。
- 首次從原始碼編譯時需有 Xcode Command Line Tools。
- 已登入並解鎖 macOS 桌面，且螢幕處於喚醒狀態；本工具無法代替 FileVault 解鎖或使用者登入。
- 沒有實體外接螢幕時，請讓 MacBook 保持開蓋。闔蓋時拔掉最後一台外接螢幕，可能讓 Mac 進入休眠。
- 無線使用需具備 Apple Sidecar 所需的 Wi-Fi、藍牙、Handoff 與帳號設定；有線使用需先在 iPad 信任 Mac。

## 安裝與啟用

```sh
brew install potato-yen/tap/sidecar
sidecar setup
```

互動流程會偵測可達的 iPad，讓你選擇裝置與連線模式並儲存。只有一台時按 Enter 即可選取；多台時輸入編號。找不到裝置可輸入 `r` 重新偵測，輸入 `q` 可取消。

確認儲存後，服務會立即啟動，並在之後登入時自動啟動。接有實體外接螢幕時，服務會等待，不發起 iPad 連線。要測試外出使用情境，先開蓋解鎖 iPad、讓 MacBook 保持開蓋，再拔除外接螢幕。

之後要更換目標或模式，再執行 `sidecar setup` 即可。套件更新會保留設定。

## 指令

```sh
sidecar --help        # 列出支援的指令
sidecar --version     # 顯示版本
sidecar setup         # 選擇 iPad 與模式，啟用或重啟服務
sidecar start         # 立即啟動，並在登入時自動啟動
sidecar stop          # 停止到下次登入為止
sidecar restart       # 套用設定變更或新版程式
sidecar status        # 查詢服務、自動連線、顯示器與 iPad 狀態
sidecar devices       # 列出可達與已連線的 iPad
sidecar displays      # 查詢實體外接螢幕與顯示器配置
sidecar logs          # 查詢近期服務日誌
```

設定儲存在 `~/Library/Application Support/HeadlessSidecar/config.sh`。進階使用者可調整 `POLL_INTERVAL`（預設 5 秒）及 `BACKOFF_MAX`（預設 60 秒），修改後執行 `sidecar restart`。

## 自動重連與恢復

接有實體外接螢幕、MacBook 闔蓋、Mac 鎖定或睡眠、螢幕休眠時，會暫停新的連線請求。無法確認 Mac 使用狀態時也會暫停。判斷依據是 macOS 的邏輯顯示狀態，因此內建面板損壞但邏輯上仍處於喚醒狀態時，仍可允許連線。既有 Sidecar 工作階段會保留，不更動電源設定或顯示器排列。

啟動或恢復符合連線條件後，服務會先等待 5 秒。一輪最多允許 3 次失敗或未確認的嘗試，等待間隔逐次增加，最多為 `BACKOFF_MAX`。遇到 Sidecar `-501` 虛擬顯示器錯誤時，會立即暫停後續嘗試。因條件改變而跳過的請求不計入次數。連線 callback 本身不算確認成功：服務還會檢查 API 工作階段與線上的 Sidecar 顯示器，持續一致 30 秒後才清除嘗試次數。這些觀察無法驗證 iPad 是否正在接收即時畫面。

讓 MacBook 開蓋並喚醒／解鎖 Mac，可允許新一輪嘗試；也可明確執行 `sidecar restart`。拔除實體外接螢幕後，若 Mac 符合連線條件，也會允許新一輪。單純 iPad 可達狀態改變不會重設上限。即使設定 Mac 插電不睡眠，持續失敗後也會保持暫停，不無限重試。

使用 `sidecar status` 查看暫停原因、嘗試次數與最後錯誤。`sidecar logs` 查詢過去一小時的狀態轉換紀錄，是歷史查詢；閒置輪詢不會新增日誌。狀態與錯誤碼可直接閱讀；系統錯誤的自由文字在系統日誌中保留隱私遮罩，仍保留的錯誤細節可透過 `status` 查看。`session-retained` 表示 API 回報已連線，但沒有線上的 Sidecar 顯示器；`session-inconsistent` 表示已有線上的 Sidecar 顯示器，但沒有目標的 API 工作階段。這兩種狀況都會等待，不發出新請求，以免干擾既有工作階段或建立重複顯示器。偵測會保守地檢查所有具有 Sidecar Apple/iPad 識別資料的線上顯示器；只殘留在 WindowServer 內部的離線顯示器可能無法列出，因此仍另外保留 `-501` 暫停保護。

若工作階段持續不一致，先用 `sidecar stop` 停止自動請求，再於有可用螢幕時，透過 macOS 原生控制檢查／中斷殘留的 Sidecar 工作階段。清除後執行 `sidecar start`。`restart` 只重啟本工具的背景服務，不會重設 Apple Sidecar 元件，也不強制斷開重連。若原生 Sidecar 也卡住，先儲存工作，再重新啟動有問題的 Mac／iPad。

`sidecar displays` 會列出顯示器 ID、vendor／product／serial、主顯示器、睡眠及鏡像關係，供診斷使用。本工具不會替你選擇主要顯示器。自動連線狀態保存在本機的 `~/Library/Application Support/HeadlessSidecar/state.json`；若紀錄屬於另一個服務程序（核對 PID 與程序啟動時間），或觀察已過期，會顯示狀態無法取得。

## 更新

```sh
brew update
brew upgrade sidecar
sidecar restart
```

## 卸載

先移除使用者服務，再移除 Homebrew 套件：

```sh
sidecar uninstall
brew uninstall sidecar
```

若要連設定一併清除，請在移除套件前改用 `sidecar uninstall --purge`。移除服務不會主動中斷既有的 Sidecar 連線。

發布維護者請參閱[發布指南](docs/releasing.md)，了解 tag 自動發布與手動備援流程。
