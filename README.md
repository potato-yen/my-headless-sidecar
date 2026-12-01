# Headless Sidecar

輕量的 macOS Sidecar 自動連線工具，讓內建螢幕損壞或無頭運行的 MacBook，在使用者登入後自動連接指定 iPad 作為延伸顯示器，並在斷線後自動嘗試重連。

接有實體外接螢幕時，會暫停自動連接 iPad；拔除後恢復偵測與重連。已連上的 iPad 不會被主動中斷。

## 前置條件

- 支援 Sidecar 的 Mac/iPad、已設定好 macOS 原生 Sidecar（相同 Apple Account 等條件）。
- macOS 與 Xcode Command Line Tools（`swiftc`、`swift`）；不會自動安裝工具。
- 使用者已登入 Aqua 桌面。LaunchAgent 無法代替 FileVault 解鎖或登入，不能在登入前建立畫面。
- 有線連線需先完成 USB 信任；無線連線需啟用 Apple Sidecar 所需的 Wi-Fi、Bluetooth、Handoff 等條件。

## 安裝

```sh
./install.sh --no-start
open -e "$HOME/Library/Application Support/HeadlessSidecar/config.sh"
# 設定 IPAD_NAME 後：
./sidecar.sh devices
./sidecar.sh start
./sidecar.sh status
```

`devices` 列出可達裝置（`reachable`）與已連線裝置（`connected`），請將目標裝置名稱完整複製到設定。

安裝位置為 `~/Library/Application Support/HeadlessSidecar`；LaunchAgent 為 `~/Library/LaunchAgents/local.headless-sidecar.plist`。重新安裝會停止既有程序、重編譯並保留設定；一般 `./install.sh` 安裝後啟動，`--no-start` 保持停止。第一次尚未填寫名稱時，一般安裝會回報需設定而不啟動。全程不需 sudo。

編輯設定檔，指定 iPad 名稱及連線模式：

```sh
IPAD_NAME='My iPad'
CONNECTION_MODE=auto
POLL_INTERVAL=5
BACKOFF_MAX=60
```

| 項目 | 行為 |
| --- | --- |
| `IPAD_NAME` | 必填、區分大小寫的完整名稱；同名多台可達時拒絕盲選 |
| `CONNECTION_MODE` | `wired`、`wireless` 或 `auto`，預設 `auto` |
| `POLL_INTERVAL` | 正常輪詢秒數，預設 5；範圍 1–86400，可含小數 |
| `BACKOFF_MAX` | 失敗等待秒數上限，預設 60；範圍 1–86400 |

修改設定後執行 `./sidecar.sh restart`。

## 管理

```sh
./sidecar.sh start     # 已載入時不重複啟動
./sidecar.sh stop
./sidecar.sh restart
./sidecar.sh status    # 查詢背景程序與連線狀態
./sidecar.sh devices   # 即使服務停止也能查詢
./sidecar.sh displays  # 查詢是否偵測到實體外接螢幕
./sidecar.sh logs      # 最近一小時的狀態日誌
./uninstall.sh         # 停止程序並移除 LaunchAgent、執行檔；保留設定
./uninstall.sh --purge # 連設定一併移除
```

`stop` 會卸載當前工作，但 plist 保留，因此下次登入仍會啟動。永久停用請卸載。Unified Log 的既有記錄由 macOS 管理，不會由卸載腳本刪除。

