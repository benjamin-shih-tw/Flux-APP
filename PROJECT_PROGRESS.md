# Flux 對話決策與進度
更新日期：2026-12-04。此檔是後續對話的專案交接入口。

## 2026-12-04 修正俯拍 200 mL 被估為 499 mL
- 截圖顯示模型可能範圍 190–500 mL，舊版依同瓶歷史水量選近滿分支 499 mL；後端未留存該次的原始影像與量測參數，不能據此驗證輪廓或實拍誤差。
- 移除歷史水量對近似值的選擇影響。候選差距大時不預選，使用者可在原照片明確選擇其中一個可行水位，或直接輸入已知的瓶內剩餘量；兩者皆不新增飲水。接近的候選仍可一次確認近似值。
- 驗證：iPhone 17 Pro 模擬器 56 項 FluxTests 通過。合成模型重現 190／499 mL，確認沒有預選、可選較低分支；不代表原始實拍影像已能單張分出 200 mL。未改建模、側拍辨識或後端。
- 後續部署：修正提交 `f891cb5` 已推送至 `feat/hydration-game`；簽署版 1.0 (7) 已覆蓋安裝到 iPhone，並驗證 App 正在執行。尚未實拍，未重啟後台。

## 2026-12-04 俯拍多解近似值
- 俯拍確認頁在使用者確認水面圈後，若透視幾何有多個合理水位，顯示一個可行的近似量與模型可能範圍；優先參考同瓶同日的非近似基準，沒有則取最接近範圍中點的可行水位。圓框與模型只有小幅偏差時可取最近模型水位；無有效輪廓、偏離太大或不符合拍攝幾何時不強行出值。
- 近似值可直接從同一張照片存到瓶內剩餘水量，不計為飲水、不當作下次飲水差額基準，也不改瓶口校正。瓶身建模、側拍計算與後端嚴格辨識未改動。
- 驗證：iPhone 17 Pro／iOS 26.5 模擬器 55 項 FluxTests 通過（新增 5 項），涵蓋離散多解、連續多解、最近可行點與避免誤記飲水。未驗證截圖場景的真實毫升量，未推送或安裝。
- 後續部署：`841488a`（含側拍與俯拍近似值）已推送至 `feat/hydration-game`，簽署版 1.0 (6) 已覆蓋安裝到 iPhone，並驗證 App 正在執行。未實拍、未改動或重啟既有後台。

## 2026-12-04 側拍水量
- 掃描頁新增獨立側拍入口，明示只支援側面看得見水線的透明／半透明圓形瓶或具足夠寬度的連續水位窗；不透明、遮擋、看不到水線時可改用俯拍或手動記水。
- 使用同一張完整側面照，標瓶底與瓶口後，在手機上尋找橫跨瓶身的水線，使用已儲存剖面換算剩餘水量；有歧義不自動出值，可在看得見的情況下手動點水線。預設只更新本瓶剩餘水量，不會自動記成喝掉。未改建模流程、原有俯拍辨識或後端。
- 驗證：iPhone 17 Pro／iOS 26.5 模擬器 50 項 FluxTests 通過（新增 6 項），涵蓋 200 mL 合成影像、近滿水、反光、局部遮擋、競爭水線、剖面換算及影像方向。實機相機流程與真實毫升精度仍待驗證；未推送或安裝。

## 2026-12-04 飲水紀錄、掃描備援與更正
- 掃描預設只儲存瓶內剩餘水量。起始水量依水瓶分開，只有同一水瓶當天有有效基準，且使用者確認喝掉的差額，才會新增飲水紀錄。
- 連線失敗可重送同一張照片、重拍或離線手動記水；整個備援不改側拍建模、瓶身演算法或 FastAPI。
- 首頁可撤銷最近一筆，飲水歷史可編輯毫升數與時間，或刪除指定一筆。Apple 健康的 Flux 自有紀錄沿用同一同步識別碼及遞增版本；編輯匯入的其他 App 紀錄不改寫其原始健康資料。
- 驗證：iPhone 17 Pro／iOS 26.5 模擬器 44 項 FluxTests 通過（新增 5 項），涵蓋跨日、不同水瓶、手動記水及更正；待實機確認相機、Apple 健康與 Watch 的端到端流程。
- 後續部署：功能提交 `0969ccd` 已同步至 `feat/hydration-game`。簽署 Debug 版 1.0 (5) 已覆蓋安裝到 iPhone 並啟動。Mac 後台從同一分支目錄重啟，本機和區網健康端點均回傳 `ok`；未執行手機端掃描。

## 2026-11-22 首頁捲動、粗體與教學操作
- 首頁有水瓶模型時，3D `SceneView` 原本允許相機控制並接收拖曳，會與外層 `ScrollView` 的上下滑動競爭；首頁瓶子改為純展示、不接收觸控，建瓶確認頁的 3D 互動維持原狀。
- App 主要文字的思源黑體統一使用 Bold，僅保留 Bold 字型資源以縮小安裝包。
- 七頁教學移除底部大尺寸繼續按鈕；由對話框本身點一下顯示全文／繼續，最後一頁顯示「按一下開始使用」，第二頁起保留返回鍵。
- 驗證：iPhone 17 Pro／iOS 26.3 模擬器 Debug 建置成功，`git diff --check` 通過；乾淨模擬器截圖確認粗體與教學底部大按鈕已移除。首頁有水瓶模型時的實際拖曳捲動尚待實機操作確認。
- 後續安裝：iPhone 16 簽署 Debug 建置成功，`devicectl` 安裝並啟動 `benjaminshih.Flux` 成功。首頁捲動手勢仍需在手機上實際確認。

## 2026-11-22 純圖示分頁與 RPG 漫畫教學
- 底部分頁改為四個圖示，保留首頁／掃描／趨勢／設定的 VoiceOver 名稱與選取狀態。
- 七頁新手教學改為藍色系漫畫模擬畫面，色彩由淺藍逐頁過渡至 Flux 主色；以逐字顯示的 RPG 對話介紹各功能，點一下可顯示全文或繼續，支援系統「減少動態效果」。
- 從 Adobe 官方 Source Han Sans 臺灣子集內建 Regular／Medium／Bold 與授權文件，將 App 主要中文介面字體由 Geist 換為思源黑體，移除舊 Geist 字體資源。
- 驗證：iPhone 17 Pro／iOS 26.3 模擬器 Debug 建置成功，`git diff --check` 通過；模擬器截圖確認教學首頁與純圖示分頁顯示。其餘六頁的逐頁操作、VoiceOver 與實機動畫尚未點驗。
- 後續安裝：2026-11-22 iPhone 16 簽署 Debug 建置成功，`devicectl` 第二次嘗試安裝 `benjaminshih.Flux` 成功；遠端啟動因手機鎖定被系統拒絕，尚未於實機畫面點驗教學與分頁。

## 2026-11-22 發佈前 UI 與新手體驗整理
- 主要四分頁改用一致的深色 Flux 視覺與繁體中文導航；首頁、趨勢、建瓶與水面確認頁更新主要文案、空狀態與操作提示。趨勢月曆改為七欄星期排列，成就數量改為與實際顯示項目一致。
- 新手引導重做為七頁，涵蓋快速記水、側拍建瓶、俯拍自動拍照、水面確認、趨勢提醒，以及 Health／Watch／Siri／Widget；明確說明照片估算的 Mac 區網服務需求與估算限制。教學可在設定重新開啟，完成狀態只在點選略過或最後完成時寫入，並延後定位權限提示至教學結束。
- 設定頁整理為每日習慣、裝置與健康、資料與協助；掃描服務網址、連線測試、Watch 手動同步與診斷開關收進「掃描服務與診斷」。掃描確認頁的焦段、信心、演算法及除錯圖預設隱藏，僅啟用診斷時顯示。移除無實際作用的天氣同步切換。
- 驗證：iPhone 17 Pro／iOS 26.3 模擬器 Debug 建置成功，`git diff --check` 通過；乾淨模擬器首次啟動畫面截圖確認七頁教學的第一頁可顯示且沒有定位權限彈窗。本輪未完成七頁逐頁操作、掃描相機或實機 UI／可及性驗收；照片估算仍需 Mac 區網服務，整體上架條件仍未全部達成。
- 後續交付：設定頁入口明確命名為「重播新手教學」；使用既有全螢幕教學流程，完成或略過後返回 App。iPhone 16 簽署 Debug 建置成功，`devicectl` 安裝 `benjaminshih.Flux` 並啟動成功。尚未由手機畫面逐頁點驗重播互動。

## 2026-11-22 拍後影像過暗修正
- 檢查正式掃描擷取流程：上傳的是 `AVCaptureVideoDataOutput` 的影片影格，焦段到位後原先僅等待約 15 ms 即取像；預設自動曝光未補償偏暗瓶內，可能在曝光未穩時取得暗圖。後端 CLAHE 不能恢復已被壓黑的細節。這是原始碼確認的失效路徑；尚無本輪新實拍亮度數據可量化其占比。
- `CalibratedWaterCameraView.swift` 對瓶內設定 +1 EV 曝光補償；暗場時先等待自動曝光，逐焦段取幀至少等 80 ms 並優先等待曝光穩定。每張從亮度平面取中心區域第 90 百分位，過暗影格不送辨識，取景時提示增加環境光。
- 因 Mac 本輪區網位址已變為 `10.0.0.8`，將 App 後端備援位址更新為此 Mac 可解析的 `tomstonedeMacBook-Air-2.local:8000`，並讓已儲存的舊位址自動遷移；本機與目前區網健康端點回傳 `ok`。
- 驗證：iPhone 17 Pro 模擬器建置成功、更新備援位址後 iPhone 16 簽署裝置建置成功並已安裝 `benjaminshih.Flux`、`git diff --check` 通過；未執行本輪單元測試，亦未完成新實拍的曝光、反光、水線準確率或毫升誤差驗證。

## 2026-11-22 俯拍水面輪廓與水量計算一致性修正
- 依近幾輪實拍診斷追查正式出值流程：歷史照片曾受瓶內失焦、金屬瓶底環與側拍輪廓末端縮窄干擾；新多特徵模型雖通過 132 張合成基準，但正式自動水量仍由舊灰階偵測器決定，與確認頁候選及焦段選擇不一致。現有歷史實拍沒有完整人工水線與實際毫升真值，不能以本輪測試宣稱實拍精度改善。
- 引導掃描的自動估算改用與確認頁相同的多特徵候選；已選焦段的候選直接共用，單張掃描也只計算一次。當相近分數的可達候選（包括強瓶底環）對應水量差超過 max(20 ml, 5% 容量)，改要求確認／重拍；落在物理可達範圍外的底盤環不阻擋明確水線。
- 水量計算在既有透視解、瓶身剖面積分與容量校正上，以候選圓擬合殘差擴大半徑誤差帶，檢查其對容量的敏感度；確認頁自動結果與建議圈的吻合改同時檢查半徑、圓心與容量。
- 驗證：後端 pytest **52 項通過**（含新增自動估算、雙環與輪廓誤差回歸測試，以及 132 張合成影像基準），`git diff --check` 通過；未執行本輪 iOS 建置、實機水線標註比對或真實毫升誤差量測。實拍精度與拒測率仍待有真值的樣本驗證。
- 後續安裝：2026-11-22 以 iPhone 16 裝置目的地完成簽署 Debug 建置（`BUILD SUCCEEDED`），透過 `devicectl` 安裝 `benjaminshih.Flux` 成功。新版 FastAPI 已在 Mac 的 `0.0.0.0:8000` 啟動，本機與 `192.168.213.21:8000/health` 都回傳 `ok`。遠端啟動 App 被 iPhone 鎖定狀態拒絕，尚未確認手機畫面操作或實拍精度。

## 2026-11-21 Apple Health 與 Apple Watch 整合完善
- **Apple Health（[`HealthKitManager.swift`](Flux/Flux/Managers/HealthKitManager.swift)、[`SettingsView.swift`](Flux/Flux/Views/SettingsView.swift)、[`MainTabView.swift`](Flux/Flux/Views/MainTabView.swift)、[`AnalyticsView.swift`](Flux/Flux/Views/AnalyticsView.swift)、[`SiriIntents.swift`](Flux/Flux/Managers/SiriIntents.swift)）**：
  - 補齊啟動、前景返回與手動刷新時自動讀取當日活動熱量（`activeEnergyBurned`），並統一將動態每日目標（基礎目標＋運動熱量＋高溫加成）同步至首頁、Widget、智慧提醒與 Apple Watch。
  - 啟用同步時將起算時間設為當日 00:00，寫入 `dietaryWater` 並附 `HKMetadataKeySyncIdentifier` 去重；於歷史頁刪除或 Watch 復原紀錄時同步刪除對應 Apple Health 樣本。
  - 新增可選「匯入其他 App 寫入 Apple Health 的當日飲水」開關，嚴格排除 Flux 自身 bundle ID 與既有 UUID，避免雙向迴圈重複寫入；設定頁新增 Apple Health 詳細面板，顯示授權狀態、拒絕權限引導、今日活動熱量、Apple Health 當日總量、已同步筆數與立即同步鍵。
  - Siri 記錄飲水後補上 Apple Health 同步與 Watch context 更新（不覆寫 `WCSession.delegate`）。
- **Apple Watch（[`WatchConnectivityManager.swift`](Flux/Flux/Managers/WatchConnectivityManager.swift)、[`FluxApp.swift`](Flux/Flux/FluxApp.swift)、[`ARScannerView.swift`](Flux/Flux/Views/ARScannerView.swift)、[`FluxWatch/WatchConnectivityBridge.swift`](Flux/FluxWatch/WatchConnectivityBridge.swift)、[`FluxWatch/WatchContentView.swift`](Flux/FluxWatch/WatchContentView.swift)）**：
  - `FluxApp` 改為建立單一共用 `ModelContainer` 注入 `WatchConnectivityManager`，手錶新增／復原飲水直接寫入同一個 SwiftData store，iPhone 畫面、Apple Health、Widget 與提醒即時連動更新；修復 `ARScannerView` 傳給 Watch 時硬編碼 `goalML: 2000` 的問題。
  - 補齊 `didReceiveMessage(..., replyHandler:)` 即時同步（可連線時秒回權威快照，離線自動回退 `transferUserInfo` 排隊），事件改帶原始 `timestamp`，並新增 `water_deleted`（復原上一筆）雙向刪除支援。
  - Watch App 重做為雙頁原生 watchOS 深色介面：主頁含環形進度、連續天數、連線／排隊狀態、`+100/+250/+500` 與 Digital Crown 自訂水量（50–1000 ml）及觸覺回饋；第二頁顯示當日紀錄、一鍵復原上一筆、運動加量與手動同步，並持久化本機狀態與自動跨日重置。
  - 設定頁新增 Apple Watch 詳細面板，明確區分配對狀態、Watch App 是否已安裝（`isWatchAppInstalled`）、即時連線、待傳輸佇列與手動推送鍵。
- 驗證結果：iPhone 17 Pro 模擬器 25 項 `FluxTests` 全數通過（含 Health 寫入／匯入去重過濾、Watch 雙向事件與快照編解碼、動態目標上限測試）、`FluxWatch` watchOS 模擬器建置成功、簽署 iOS＋嵌入式 `FluxWatch.app`＋`FluxWidget.appex` 裝置建置成功並已安裝至 iPhone 16、`git diff --check` 通過；實機 Apple Health 權限讀寫與配對 Apple Watch 即時／離線傳輸仍待實機驗收。尚未提交或推送 GitHub。

## 2026-11-21 Add Bottle 還原為免強制印刷容量版本
- 依使用者指示，將新增水瓶（Add Bottle）還原回 `f8027a8` 流程，不再強制側拍照片必須包含可辨識的印刷容量標示；其他水量掃描、硬體 6 段對焦、多特徵水面模型與確認微調頁功能均維持不動。
- 變更檔案：[`BottleProfileScannerView.swift`](Flux/Flux/Views/BottleProfileScannerView.swift) 還原為「側拍輪廓 → AR 高度量測 → 手動輸入／建議選擇容量與確認」、[`BottleProfileExtraction.swift`](Flux/Flux/Models/BottleProfileExtraction.swift) 還原前景分割失敗回退輪廓偵測、[`OnboardingView.swift`](Flux/Flux/Views/OnboardingView.swift) 同步更新建瓶引導說明。
- 驗證結果：iPhone 17 Pro 模擬器 21 項 `FluxTests` 通過、簽署 iOS 建置成功並已安裝至 iPhone 16、`git diff --check` 通過；實機 Add Bottle 互動與 AR 高度量測待實機確認。尚未提交或推送 GitHub。

## 2026-11-21 實拍失焦與重影根因修復＋多特徵水面輪廓模型（132 張基準驗證）
- 從 iPhone 16 實拍快取（`9f61a7aa`、`f8f701c4`）找到兩項關鍵硬體根因：
  1. `ARSession` 會覆寫／忽略 `configurableCaptureDeviceForPrimaryCamera.setFocusModeLocked(lensPosition:)`，並以平滑自動對焦把 `lensPosition` 一路拉回近處瓶口（`0.41 -> 0.23`、`0.14 -> 0.08`），造成水面仍糊掉；僅在 `9f61a7aa` 首張剛好路過 `lp=0.41` 時水面清晰可見。
  2. 俯拍金屬瓶時 ARKit 視覺里程計在 0.5 秒內飄移高達 `55 px`，導致舊版多張全焦混疊合成出現明顯「兩層重影糊掉」。
- iOS [`CalibratedWaterCameraView.swift`](Flux/Flux/Views/CalibratedWaterCameraView.swift) 改由純 `AVCaptureSession`（`.photo` 全視角 4:3 + 逐幀硬體 `CameraIntrinsicMatrix`）搭配 `CMMotionManager` 重力水平偵測：關閉 `isSmoothAutoFocusEnabled`，預覽階段直接鎖在瓶內焦段 `0.46`，鎖框後掃描 6 段真實硬體 `lensPosition`（`0.18, 0.32, 0.46, 0.60, 0.73, 0.85`）並逐段驗證馬達確實到位才擷取，每張直接於亮度平面重配瓶口。
- 後端新增 [`water_contour_model.py`](Flux/quick-oppenheimer/water_contour_model.py) 並接入 [`main.py`](Flux/quick-oppenheimer/main.py)：
  - 取消手持多張疊圖融合，改以 [`select_sharpest_focus_frame`](Flux/quick-oppenheimer/water_contour_model.py) 在每張直接像素精修瓶口並挑選單張最銳利未混疊實拍影格，徹底消除兩層重影，並回傳 `selected_focus_index`、`selected_lens_position` 與對應焦距。
  - [`detect_water_candidates_multicue`](Flux/quick-oppenheimer/water_contour_model.py) 採用 CIELAB 多通道＋方向性 Scharr 梯度＋±8% 傾角視差偏移網格＋Huber-IRLS 次像素圓擬合＋彎月面脊線與透水瓶底抑制規則。
- 驗證結果：
  - 132 張多元真實失真情境地面真值基準（[`benchmark_120_images.py`](Flux/quick-oppenheimer/tests/benchmark_120_images.py)，10 大類含傾角視差、金屬瓶底競爭、部分遮擋、強反光、低對比彎月面、錐形瓶、低光水漬、多焦段掃描與 0.75R 內瓶頸縫干擾）：舊版 Top-1 為 **73/132（55.3%）**，新版 Top-1 為 **132/132（100.0%）**、Top-3 召回 **132/132（100.0%）**、平均半徑誤差 **1.58 px**、平均容量誤差 **17.3 ml**（屬合成地面真值基準，非實物秤重精度證明）。
  - 24 張歷史實拍重播：其中唯一瓶內清楚的 `9f61a7aa`（`lp=0.41`）準確鎖定偏心 `25 px` 的真實黑色彎月面環（`r=206 px`）為 #1；其餘 23 張舊版失焦實拍均提供排序候選環供同頁確認切換。
  - 後端 48 項 pytest 全數通過（含 132 張基準測試）；iPhone 17 Pro 模擬器 21 項 `FluxTests` 通過；簽署 iOS 建置成功並安裝至 iPhone 16；本機 FastAPI 後端已重啟且 `/health` 正常。實機 `AVCaptureSession` 6 段硬體焦段實際到位與真實水量毫升誤差待實拍驗收。

## 2026-11-21 瓶內多段對焦合成與水面確認微調頁
- 檢視全部 22 張歷史實拍（`guided-images` 7 張、`rim2-images` 6 張、iPhone 16 最新快取 9 張）：拍攝距離集中在 11.5–12.5 cm，ARKit 預設自動對焦鎖在金屬瓶口（Laplacian 清晰度 76–250），瓶內景深不足使水面區域模糊（清晰度僅 4–56，低 5–20 倍），造成弱邊緣漏判或誤抓金屬瓶底。
- iOS [`CalibratedWaterCameraView.swift`](Flux/Flux/Views/CalibratedWaterCameraView.swift) 保留精準綠框鎖定，在鎖框穩定 0.45 秒後透過 `ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera` 向瓶內掃描 5 段較遠 `lensPosition`，並以 `ARFrame` 姿態與內參將鎖定外框重投影至各影格以補償呼吸效應與微小手震。
- 後端新增 [`focus_stack.py`](Flux/quick-oppenheimer/focus_stack.py) 將對焦影格對齊並合成全焦影像；[`circle_detector.py`](Flux/quick-oppenheimer/circle_detector.py) 與 [`main.py`](Flux/quick-oppenheimer/main.py) 新增 `return_candidates=true` 與 `reconcile_lip=true`，回傳無疊字全焦圖、鎖定瓶口與排序後候選水面（將疑似瓶底排後），並保持預設嚴格自動模式向下相容。
- iOS [`ARScannerView.swift`](Flux/Flux/Views/ARScannerView.swift) 新增 `WaterSurfaceReviewSheet`：以正向放大視角呈現全焦影像、固定綠框與模型建議橘框，可一鍵切換模型候選層、直接點選或拖曳照片水面邊緣／滑桿微調半徑與圓心，即時以相同透視公式預覽剩餘水量後確認記錄。
- 驗證結果：後端 47 項 pytest 通過（新增全焦恢復、雙環候選排序與手動確認端點校正測試）；22 張歷史實拍以 `return_candidates=true` 重播皆可進入 `ok`/`review`；iPhone 17 Pro 模擬器 21 項 `FluxTests` 通過；簽署 iOS 建置成功並安裝至 iPhone 16；本機 FastAPI 後端已啟動且 `/health` 正常。實機多段對焦實際清晰度倍率、互動耗時與真實毫升精度待實拍驗證。

## 2026-11-21 綠框貼合與水面候選穩定度
- 從手機快取還原最近 6 組不同實拍和上傳參數。舊版重跑 3/6 出值。即時綠框改在導引圈附近搜尋中心與半徑，評估圓周各方向的亮暗及瓶唇邊緣，顯示實際選中的位置；候選跳動時重新計算穩定時間。拒測後保持對位可原地自動補拍一次。
- 後端固定瓶口，以附近九個中心檢查水面候選的一致性，僅顯示部分輪廓中確有支持的弧段。用 JPEG 灰階近似相機亮度重播新對位程式與後端，同 6 張有 2 張出值、4 張拒測；無真實水量或人工邊界標註，未證實誤框率或精度改善。
- 後端 44 項測試、iOS 模擬器 FluxTests、簽署 iOS 建置成功。Mac 後端已更新；iPhone 16 恢復連線後，已成功安裝並啟動新版 Flux。

## 2026-11-21 對框版實拍重播與重拍流程
- 手機快取取得 7 組附 guided_rim_json 的不同實拍與原請求，原版重播 5 張無可用水面、2 張幾何多解。後兩張模型最後一點半徑從 3.41 突降為 1.65 cm，與請求使用的 3.43 cm 瓶口半徑矛盾。
- 僅在導引掃描、末端孤立縮窄且三個相鄰瓶頸樣點均吻合模型開口時，以模型開口接回端點；未更動水面反光／瓶底門檻。同批重播取得 412.5 與 869.6 ml，其餘 5 張拒測。無真值，無法確認出值正確，尤其金屬底部圓環仍可能干擾。
- 對框穩定時間縮為 0.45 秒。運算與一般拒測期間延用相機，提示留在取景畫面；重新對框或移動手機後才再取像，避免靜置連送。
- 後端 43 項測試、模擬器 FluxTests 通過，簽署建置並安裝到 iPhone 16，區網服務已重啟且 health 正常。新版互動待實機操作確認。

## 2026-11-21 掃描頁即時對位
- 掃描頁內嵌 AR 相機預覽，用同一影格的顯示轉換把圓框映回原始像素。瓶口內緣對框、手機水平且穩定約 0.7 秒後自動拍照；新版後端沿用對位基準搜尋水面。
- iOS 模擬器 FluxTests 通過，包含圓框尺寸與偏心檢查；後端 42 項測試通過。已完成簽署建置、透過區域網路安裝到 iPhone 16 並更新執行中的後端。真實瓶口下的觸發率與毫升精度仍待實拍。

## 2026-11-21 iPhone 16 實拍診斷
- 從 Flux 網路快取還原 11 張不同的上傳 JPEG 與各自的請求參數，逐張重跑後端。8 張偵測到圈但幾何無唯一可用水位，2 張無可用水面候選，1 張回傳 107.7 ml；沒有真實水量可核對。
- 疊圖顯示瓶口定位在相似構圖間切換到瓶內圓環或藍色外緣，水面候選也可能落在瓶口或金屬底部。需先釐清物理瓶口和水面接觸線，再驗證容量。快取並非完整拍攝紀錄。

## 2026-11-21 局部水面弧線誤拒
- 自動偵測的候選搜尋原先約需 30% 的角度有邊緣，後續驗證卻允許 27%。已統一門檻，合成 100° 弧線由漏判改為半徑誤差在 4 像素內。保留連續弧長、反光、瓶底及多解檢查；純照片拒測時優先顯示實際視覺失敗原因。
- 後端 41 項測試通過；未取得原始失敗照片，真實瓶款的拒測率待實機驗證。

## 2026-11-21 自動建瓶與單張水量掃描
- 已移除 iOS 手動圈選與 AR 高度校正入口。新瓶以 Vision 前景分割與同張側照的容量 OCR 擬合旋轉對稱外輪廓；讀不到 100–5000 ml 標示無法新建。模型尺寸為估值，既有瓶資料可繼續使用。
- 俯拍直接送後端自動辨識，保留多解拒測，新增一個偵測工作像素的水面半徑擾動檢查，候選容量跨度超過 max(10 ml, 5% 容量) 時拒測。此門檻只檢查幾何敏感度，尚未以真實瓶校準。
- iPhone 17 Pro 模擬器建置與 FluxTests 通過，後端 40 項測試通過；實機相機、OCR 成功率、毫升誤差與拒測率待驗證。

## 2026-11-21 單張照片量測研究
- 依本輪限制，日常量測只拍一張，不要求畫圈、移動手機、錄影或使用額外工具。若首次也只拍一張，不能假設使用者會先掃描空瓶。
- 核對正式呼叫與後端：拍後仍需選圈，已會拒絕多解，但外輪廓按總容量縮放無法校正未知內膽。候選原型為已知內部尺寸與容量曲線的寬口瓶，自動辨識瓶口和水面接觸線、檢查遮擋，依所有合理水位的容量範圍決定是否出值。
- [COQE](https://rse-lab.cs.washington.edu/papers/liquids_iccv2017.pdf) 評估粗略水量分類，[TransProteus](https://doi.org/10.1039/D1DD00014D) 使用透明容器資料。兩者均未驗證此不透明瓶俯拍流程。僅完成文獻與原始碼核對，未做實機量測；下一步按瓶型、水位回報毫升誤差與拒測率。

## 2026-11-21 儲存庫同步內容
- 本次工作樹整理包含四頁深色 UI、Geist 字體、水瓶視覺與圖表、提醒／Widget／Watch／Health 整合，以及量測拒測條件、相機資料與後端幾何研究原型；研究原型不等於正式量測功能。
- 已在本機驗證 iOS Simulator、未簽署 iOS 裝置目標與 watchOS Simulator 建置，FluxTests 通過；後端以 `Flux/quick-oppenheimer/.venv/bin/python -m pytest -q` 執行，39 項通過。實機簽署、權限、Watch 傳輸與量測精度尚未驗證。

## 2026-11-21 提醒與 Apple 整合
- 提醒改為每日 09:00–21:00 的本機排程，依設定的 1–4 小時間隔安排；新增飲水後延後當日下一則提醒，當日達標後取消剩餘提醒。每次啟動／返回 App 與紀錄變更會刷新未來四天的排程；須開啟通知權限。這是依當日紀錄調整的提醒，尚未依個人作息學習最佳時間。
- 新增 iPhone 主畫面小工具，顯示今日飲水、目標與進度；透過 App Group 共享摘要，在紀錄或目標變更時要求 WidgetKit 更新。Siri 記錄也會更新摘要；小工具實際刷新時間由 iOS 決定。
- iPhone 安裝包嵌入 FluxWatch；Watch 飲水事件以可排隊傳輸送回 iPhone，使用事件 ID 在 SwiftData 去重，並在收到後刷新 Widget、提醒及 Health 同步；iPhone 的今日總量／目標以最新狀態送至 Watch。離線排隊與配對裝置的實際傳輸仍待實機驗證。
- Apple Health 開關改為持久設定；啟用且授權寫入後，將啟用時間之後新增的飲水紀錄寫為 dietaryWater，並用紀錄 ID 標記同步，避免正常重試重複寫入。已加入 HealthKit 與 App Group entitlements、HealthKit 用途說明；實際授權與健康資料顯示仍待實機驗證。啟用前的舊紀錄不回填。
- 驗證：Flux iOS Simulator 與 iOS generic device（停用簽署）build 成功、FluxWatch watchOS Simulator build 成功、FluxTests 測試成功，iPhone 17 Pro 模擬器安裝並啟動成功；檢查安裝包確含 FluxWatch.app 與 FluxWidget.appex，Widget 擴充宣告存在；`git diff --check` 通過。尚未進行簽署 provisioning、實機權限、Widget 更新時效、Watch 傳輸或 HealthKit 寫入驗收，亦未做量測精度驗證。

## 2026-11-21 商業發佈建議（尚未實作）
- 優先解決掃描依賴同網路 Mac 後端、支援瓶型與真實毫升誤差未驗證；對低品質量測提供拒測、重拍與手動修正。不得把信心分數當成精度證據。Apple 對健康量測準確性聲稱要求可支持的資料與方法：<https://developer.apple.com/app-store/review/guidelines/>。
- 發佈前補齊完整紀錄修正／刪除、跨瓶基準與補水／倒水等事件區分、離線紀錄、資料匯出與隱私說明；完成繁體中文、App Icon、實機驗收、TestFlight 及 App Store 素材。App Store Connect 要求隱私政策與資料處理揭露：<https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/>。
- 收費建議先測試免費基礎記錄＋買斷 Pro（多水瓶、長期分析、進階提醒等）；只有持續提供雲端同步或雲端掃描等服務時才考慮訂閱。Apple 的自動續訂訂閱規則要求持續價值，App 內數位功能解鎖須依商店規則使用 IAP：<https://developer.apple.com/app-store/review/guidelines/>。實際價格與付費邊界仍待使用者決定與市場驗證。

## 2026-11-21 UI 更新
- 依 `/Users/benjamin/.gemini/antigravity/brain/490b1ace-ee92-438a-9d61-ef5979967d44/flux-iphone-ui.html` 將四頁視覺結構套入現有 SwiftUI：共用深色玻璃卡片與藍色重點色、浮動四分頁導覽、首頁水量卡／水瓶卡／森林卡、掃描取景框與拍照控制、Streak 週折線圖與月份方格、Settings 三組主要項目。沿用原有 SwiftData、掃描、提醒、Apple Health／Watch 等行為，附加設定收在次級區塊。此輪 iOS Simulator `xcodebuild` 建置成功、`git diff --check` 通過；2026-11-21 在 iPhone 17 Pro 模擬器以臨時 UI 測試切換並擷取四頁，測試通過，臨時測試檔已復原。目視發現並修正 Scan 示意水瓶溢出取景框、拍照控制被底部導覽遮住的問題，重拍四頁後再次通過測試。實體 iPhone 尚未驗收。
- Figma 設計檔已建立：<https://www.figma.com/design/cqB5zr42KRCeGpFzeDI5fI>。已寫入 Home、Scan Bottle、Streak、Settings 四個可編輯畫面與共用按鈕／導覽項目；2026-11-21 透過已登入的 Chrome 編輯器檢查圖層清單與四頁畫布。Streak、Settings 由 Figma Agent 補齊，目前仍是參考圖的近似稿：Streak 使用柱狀圖，參考圖是折線圖；Settings 分組也未完全一致。Figma Starter MCP 顯示呼叫額度用完，Figma Agent 顯示當日 AI 點數用完，尚未完成像素級對齊。
- 後續 UI 精簡已先讓首頁森林卡在今日尚無飲水紀錄時隱藏；此單一變更通過 iOS Simulator build。其他精簡項目尚未修改。
- 已將另一份本機副本中完成的深色介面、Geist 字體、首頁卡片、水壺模型、森林卡片、七日折線圖與月曆式進度圖帶入本儲存庫。
- 依四頁參考圖調整掃描頁的標題、水瓶選擇卡、對位取景區與拍照控制；設定頁將每日目標、提醒、Apple Health、Apple Watch 集中呈現，較少使用的設定移至下方。
- 保留此工作樹原有的水量演算法、後端與量測流程修改；本輪沒有測量精度實驗，也沒有推送 GitHub。
- `xcodebuild` 的 iOS Simulator 目標編譯成功；已在 iPhone 17 Pro 模擬器安裝並目視檢查首頁。2026-11-21 又以一次性的 UI 測試切換並擷取 Home、Scan、Streak、Settings 四頁，測試通過；臨時測試檔已移出儲存庫。實體 iPhone 尚未驗收。
- 模擬器首頁無飲水或水瓶資料，故顯示 0 ml 與預覽水瓶；與參考圖中的 1,250 ml 和已建立水瓶不會完全相同。模擬器也無法驗證實際相機／AR 畫面。

## 證據與使用方式
本次依使用者提供的有界歷史聊天，以及實際讀取的 AGENTS.md、PROJECT_CONTEXT.md、README.md、RESEARCH_MODELING.md 整理。不是完整逐字逐工具紀錄；省略的附件、工具輸出與遠端逐字稿無法還原。
歷史助手說過「已完成」不等於本次重新驗證。既有文件是版本快照，修改程式前仍須檢查 Git 與相關實作。
本次只整理文件，沒有修改功能、執行測試、Xcode 建置或實機精度實驗。

## 使用者已確認的方向與硬限制
- Flux-APP 是本工作區的重點專案，根目錄 /Users/benjamin/Documents/CODE/Flux。
- 目標包含較快完成 App、可送 App Store、有人持續使用並能獲利；尚無上架、用戶或營收驗證。
- 目前優先深入研究建模與「看內壁」測水量，需清楚整理方法原理、優缺點與誤差。
- 正式使用者流程只能需要「手機＋水瓶＋水」。不要求電子秤、量杯、尺、貼紙、標記板、治具或其他外部校準設備。
- 先前要求使用者注水秤重、量高度、貼標記或使用治具的方案已撤回，不能再當成預設方案。
- 必須兼顧便利性；不能用增加校準負擔來換取宣稱精度。
- 不得先承諾任意瓶型都極度精準。精度不足應限縮支援瓶型、提示重拍或提供手動記錄。
- 使用繁體中文，區分研究提案、程式實作、測試、建置與實機精度。

## 聊天脈絡
1. 使用者指定 GitHub benjamin-shih-tw/Flux-APP 為重點專案。既有 PROJECT_CONTEXT.md 記錄 b5bd2b8 時的閱讀背景。
2. 已討論現行流程：側拍外輪廓、AR 高度、容量確認；俯拍手動畫瓶口／水面圓，上傳 FastAPI；確認後以差量記飲水。正式流程不使用聲學。
3. 歷史程式審查列出約 50 項使用問題，重點見下節；此交接不宣稱重新逐項審查。
4. 為快速上架，助手曾建議離線手動記錄＋個人水瓶＋森林；照片估算後續加入、買斷 Pro、約 6–8 週。這些是建議與估算，未被確認為最終規格或實際時程。
5. 使用者轉而要求深入研究準確建模與內壁量測。既有 RESEARCH_MODELING.md 提出外觀／容積／影像觀測三模型，以及秤重容量曲線。
6. 使用者多次強調禁止額外輔助工具；最新方案已改為純手機流程。此限制優先於舊研究的操作建議。
7. 本次使用者要求將整段聊天記憶化，讓專案內後續對話能接續進度；已採專案文件持久化，不代表所有對話平台會自動共享隱藏記憶。

## 現行版本問題清單摘要（歷史審查，待依目前程式重查）
### 估算
- 預設手動圓、可能跳過自動水面驗證；固定高基礎信心不等於準確率。
- 水面與反光、瓶底、瓶口遮擋可能混淆；窄口、空瓶、近滿瓶、非圓形與傾斜影像處理不足。
- 手機水平不等於相機對瓶軸；姿態未鎖定快門時刻；推算焦距與距離回退算法有風險。
- 缺實測毫升誤差範圍。
### 建模
- 外形不等於內部容積；旋轉對稱假設、內底、壁厚、保溫夾層與瓶肩影響結果。
- 瓶口尺寸由頂部輪廓推算、遮罩和 AR 端點誤差、缺輪廓和資料編輯入口。
- 前後端高度限制不一致；儲存失敗時預設瓶狀態可能未恢復。
### 紀錄
- 掃描基準依容量而非瓶 ID，可能跨瓶誤算；僅一份基準。
- 喝水、倒水、漏水、分享、補水無法只憑差量分類。
- 小誤差也可能記飲水；手動與掃描重複；跨天、首次掃描與大變化確認有缺口。
- 缺結果修正、完整測量歷史與可追溯資料。
### 操作與發佈
- 流程步驟多；無即時對齊預覽、照片放大與直接重調圓；錯誤太籠統。
- 請求期間切瓶、首頁沿用其他瓶狀態、容量比例直接當水位高度。
- Watch 目標一致性、中英混用、後端區網依賴、連線預檢、離線重送與權限引導待處理。
- 合成測試與啟動 UI 範本不能證明實際日常精度。

## 最新建模與量測候選方案（尚未實作／驗證）
### 建模
- 建瓶時輸入瓶身標示容量；容量是總量約束，不是各高度容量正確的證明。
- 外部短影片生成外觀；外觀模型與真正內部模型分開。
- 空瓶時由瓶口上方小幅移動拍攝，嘗試觀察內口、內壁與內底，檢查可見性。
- 對旋轉對稱且可觀察瓶型，以圓柱、圓台、平滑半徑曲線等受約束模型估計內部形狀；總容量約束尺度／積分。
- 被遮住的瓶肩與內底不能當成已量到；多個內部形狀可有相同總容量。
### 量測
- 瓶子直立、水面穩定，手機對瓶口短暫多幀拍攝。
- 固定／記錄鏡頭、相機資料與同步姿態，估計相機與瓶子相對位置。
- 辨識真正水面—內壁接觸線，以多幀幾何、遮蔽與一致性擬合水位，再經 V(h) 換算容量。
- 不再僅由兩個圓大小給結果；低資訊、多解、反光或遮擋時拒測。
- 先限定寬口、內壁可見、形狀簡單瓶。透明側拍另有折射問題；窄口或不透明瓶不可承諾全支援。
### 未解問題
- 不用標記與外部量具時，尺度、姿態與內壁的可辨識性是否足夠？
- 光滑／反光／無紋理瓶內如何穩定重建？空瓶掃描負擔是否可接受？
- 支援哪些手機、瓶型、水位、光線？是否可完全在手機離線運行？
- 建模品質門檻、拍攝時間、毫升誤差與拒測率都尚無實測。
- 舊研究 max(10 mL, 2% 容量) 的 95% 接受量測目標只是待驗證目標，不能套用成無工具方案的已達精度。
- 開發者獨立精度驗證與使用者日常流程是兩回事；使用者尚未另行批准具體實驗設備與程序。

## 後續建議順序（未開始）
1. 依無外部工具限制重新審視可辨識性，研究純手機內壁建模與相機尺度／姿態方法，列出瓶型限制與原理優缺點。
2. 先做一種寬口簡單瓶的最小原型，驗證空瓶多幀資料能否穩定估計內壁；再決定是否接入正式流程。
3. 分開驗證建模誤差、水位誤差、容積誤差、拒測率與操作時間；無資料前不作精度宣稱。
4. 實作前重查相關模組與呼叫端；修瓶 ID、事件分類、重複記錄與拍攝資料同步等問題。
5. 上架產品範圍、收費與時間表待使用者決定，不把先前商業建議當已授權實作。

## 後續每次工作的同步規則
- 開始先讀 AGENTS.md、此檔、PROJECT_CONTEXT.md、README.md；需要方法細節時再讀 RESEARCH_MODELING.md。
- 使用者最新明示決策優先；保留已撤回方案的歷史，但標清楚已撤回。
- 完成有意義的研究／實作／測試後，更新此檔的日期、已完成、驗證證據、阻擋與下一步。
- 只記錄實際執行與工具結果，不將計劃或歷史助手敘述升格為完成。
- 維持當前任務脈絡；多步工作另存 mac_task_plan checkpoint。
- 文件保存在本工作目錄，尚未代表已 commit、push 或跨裝置雲端同步。
