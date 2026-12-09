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

連線持續失敗時，會暫停自動嘗試，避免反覆彈窗。可用 `sidecar status` 或 `sidecar logs` 查看狀態與日誌，準備重試時再執行 `sidecar restart`。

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
