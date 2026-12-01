# Headless Sidecar

輕量的 macOS Sidecar 自動連線工具，讓內建螢幕損壞或無頭運行的 MacBook，在使用者登入後自動連接指定 iPad 作為延伸顯示器，並在斷線後自動嘗試重連。

接有實體外接螢幕時，會暫停自動連接 iPad；拔除後恢復偵測與重連。已連上的 iPad 不會被主動中斷。

## 前置條件

- 支援 Sidecar 的 Mac/iPad、已設定好 macOS 原生 Sidecar（相同 Apple Account 等條件）。
- macOS 與 Xcode Command Line Tools（`swiftc`、`swift`）；不會自動安裝工具。
- 使用者已登入 Aqua 桌面。LaunchAgent 無法代替 FileVault 解鎖或登入，不能在登入前建立畫面。
- 有線連線需先完成 USB 信任；無線連線需啟用 Apple Sidecar 所需的 Wi-Fi、Bluetooth、Handoff 等條件。

## 安裝

在 Terminal 進入專案目錄後執行：

```sh
./install.sh
```

首次安裝會引導你完成：

1. 偵測可達的 iPad，輸入編號選擇目標。只有一台時，按 Enter 即可選取。
2. 選擇自動、無線或有線模式。
3. 確認並儲存，啟動背景服務；之後登入會自動啟動。

找不到裝置時，請開蓋解鎖 iPad，確認 Wi-Fi、藍牙等連線條件，再輸入 `r` 重新偵測。輸入 `q` 或取消最後確認，可保留原設定。同名裝置需先重新命名才能選取。

重新安裝會保留既有有效設定並啟動服務，不重問。只安裝、不啟動可執行 `./install.sh --no-start`，稍後再執行設定流程。

## 重新設定

```sh
./sidecar.sh setup
```

選擇新的 iPad 或連線模式，確認儲存後會自動重新啟動背景服務。模式選單預選目前設定；取消不會重新啟動服務。

預設每 5 秒輪詢，失敗退避上限為 60 秒。進階設定仍保留於 `~/Library/Application Support/HeadlessSidecar/config.sh`；手動修改後需執行 `./sidecar.sh restart`。安裝不需 sudo。

## 管理

```sh
./sidecar.sh setup     # 互動選擇 iPad 與連線模式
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

