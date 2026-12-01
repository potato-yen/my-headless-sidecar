# 開發與驗證

目前尚未完成真機驗收。已通過編譯、純策略測試與隔離安裝測試；尚未驗證真實 LaunchAgent 登入啟動或任何 Mac/iPad 連線組合。請在具備其他操作方式的環境先完成手動驗收。

## 連線與私有 API 限制

已閱讀 [SidecarLauncher 原始碼](https://github.com/Ocasio-J/SidecarLauncher/blob/4b7a9df950a64239b2a073428f0390fc16934a9e/SidecarLauncher/main.swift) 與 [headless-sidecar daemon](https://github.com/Ghost96-26/headless-sidecar/blob/9e5feded4a49426475df0cc081956043c5b57d4a/src/daemon.sh)。採用前者的 runtime API 呼叫方式，保留 [MIT 授權](vendor/SidecarLauncher/LICENSE) 及 [修改說明](vendor/SidecarLauncher/NOTICE.md)。本案不採用後者的 USB gating 或 BetterDisplay 狀態判斷。

- `devices` 是 Sidecar 可達裝置查詢，不以 USB 是否插入作為前提，因此可嘗試發現無線裝置；可達性仍由 macOS 決定。
- `connectedDevices` 用於判斷目標是否已連線。這個 selector 與其回傳型別是假設，未經真機驗證；缺失或回傳無法辨識時會失敗並退避。這也不是顯示器實際有畫面的保證。
- `wired` 使用上游的實驗性 transport `2`，不回退無線。
- `wireless` 使用推定的 transport `1`，此值未經上游程式或真機證實。必須實測以確認它會強制使用無線，不能僅依成功回傳就認定使用 Wi-Fi。
- `auto` 使用上游預設的 `connectToDevice:completion:`，由 macOS 選擇傳輸方式，無保證的有線優先策略。
- 每次連線前再次查詢已連裝置；完成 callback 後再查詢狀態，不把 callback 當成連線成功的唯一證據。
- callback 等待最多 20 秒；所有 API 操作在子程序內執行，父程序約 25 秒後終止卡住的 worker。`snapshot` 診斷也使用相同 watchdog。
- 失敗或不可達時依序等待 5、10、20、40、60 秒（預設），持續以 60 秒重試。成功後重設。等待時間不包含 API 操作耗時，最大退避可以小於輪詢間隔。
- 只在狀態文字變更時寫入 macOS Unified Log，不建立持續增長的日誌檔；詳細 worker 錯誤可手動執行 `devices` 查看。

私有 Objective-C API 的 ABI 變更可能造成 worker 崩潰，selector 檢查不能排除所有風險。尚未驗證最低 macOS 版本或各版本相容性。

## 開發驗證

```sh
./tests/run.sh
./scripts/build.sh
bash -n install.sh uninstall.sh sidecar.sh scripts/*.sh tests/*.sh
./tests/install.sh
```

純 Swift 測試涵蓋設定、數值限制、退避封頂與重設、已連線優先、目標不存在及同名歧義。安裝測試使用臨時 HOME 與假的 launchctl，驗證含特殊字元的路徑、合法 plist、重複安裝保留設定、卸載及 purge。它不證明真實 launchd 啟停或實際 Sidecar 連線可用。

## 真機手動驗收（尚未執行）

1. 先確認 macOS 原生 Sidecar 能手動連到目標，然後中斷。執行 `devices`，預期名稱出現在 `reachable`，`connected` 為空；原生連上後再查，預期在 `connected` 出現同一名稱。若不一致，停止驗收並保存錯誤與系統版本。
2. 不接 USB，設定 `wireless` 並啟動。預期目標可被偵測、iPad 實際顯示桌面，狀態變為 connected。再接 USB 驗證無線模式的傳輸行為；不能只用 API 回傳值判斷。
3. 設定 `wired` 並重新啟動：拔線時不應建立無線連線；接線且信任後應建立有線畫面。測試 `auto` 有線、無線兩種情況。
4. 已連線時觀察至少數個 poll，預期不重新發起連線、不閃屏；以原生介面先手動連線再啟動 daemon，預期保持原連線。
5. 關閉 iPad 或使其離開可達範圍，預期自動退避、無大量重複日誌、Activity Monitor 中 CPU 接近閒置。恢復可達後預期在退避上限加操作耗時內重新嘗試，實際恢復畫面。
6. 登出再登入，預期 `status` 顯示 launchd 有 PID 且連線恢復。使用錯誤名稱測試不可達，再改正並 restart 測試恢復。
7. 執行卸載，預期 `launchctl print gui/$(id -u)/local.headless-sidecar` 失敗、plist 已移除、Activity Monitor 無 daemon/worker。再次登入不應自動重啟。卸載不主動斷開既有 Sidecar 工作階段。

## 外接螢幕暫停策略

使用 CoreGraphics online display list（包含睡眠中的顯示器）排除 builtin，再以 vendor/product 對照 IOKit 實體 framebuffer 的顯示器資訊。Apple Silicon 使用 IOMobileFramebuffer DisplayAttributes，Intel 使用 IODisplayConnect。Sidecar 等虛擬顯示器沒有相符的實體硬體條目，不會單獨觸發暫停。只讀查詢，不調整解析度、排列或既有連線。

這些 IOKit 屬性屬於系統實作細節，跨版本與 DisplayLink 等轉接方案尚未驗證；無法辨識的螢幕可能不會觸發暫停。vendor/product 比對也不能區分具有相同識別值的虛擬裝置。查詢報錯時不發起連線，採用既有退避。

實體螢幕存在時每個 POLL_INTERVAL 查詢一次，重設重試退避且不呼叫 Sidecar API；拔除後下一次輪詢恢復正常連線策略。真正發出連線請求前再檢查一次，降低熱插拔競態；查詢與請求之間仍可能有極短的競態。已有 Sidecar 工作階段時不主動中斷。

手動驗收：接著家中螢幕執行 `sidecar.sh displays` 應得到 true，服務日誌應出現 paused 且不再觸發連線失敗彈窗。保持至少一分鐘驗證。開蓋、解鎖 iPad，再拔除實體外接螢幕，預期 displays 為 false 並恢復連線；Sidecar 連上後仍應為 false。再次接回實體螢幕，既有 Sidecar 不應被中斷。拔線及 Sidecar 同時存在的情境需真機驗收，勿以純策略測試取代。

## 互動設定

`Setup.swift` 使用注入的裝置偵測及輸入輸出進行測試，不呼叫連線 API。第一次安裝若設定無效且 stdin 為 terminal，執行互動流程；非互動安裝回傳非零並提示使用 setup。`--no-start` 不讀取輸入。獨立 setup 在確認儲存後才重啟服務，取消或 EOF 不改設定、不重啟。

自動測試涵蓋單台預選、多台編號、無裝置後重新偵測、無效輸入、同名裝置、取消與 EOF、保留輪詢設定，以及含 apostrophe 與 shell substitution 字元的名稱能安全載入。設定以原子寫入替換，權限 0600；設定目標以名稱識別，並非 Apple 帳號配對或固定硬體 ID。

手動驗收：首次無設定時執行 install，確認能依序選擇裝置、模式、確認後啟動。執行 setup 選擇 q，確認設定及服務不變；重新執行並儲存後確認服務重啟。這些互動不會主動連線，但完成後啟動的 daemon 會依現有策略嘗試連線。
