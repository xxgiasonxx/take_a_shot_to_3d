# Take a Shot to 3D — Flutter App（ONNX Runtime 真推論）

依 `struct.md` 規格實作的 Flutter App：單張照片 → TripoSR 真 3D 模型流程，共 6 個畫面（拍攝、選取、生成中、3D 檢視、收藏庫、設定），視覺方向為 Fusion：Editorial 秩序 × Playful 3D 玻璃感 × 高飽和產品色塊（深墨 × 奶油 × 赤陶橘 × lime × 薄荷）。

推論管線已接上真實 ONNX 模型，Android 與 Linux 桌面共用同一份 Dart 程式碼：

```
capture（webcam／相簿）→ U2Netp 前景分割 → picker → generating → viewer → library
```

- **拍照／選圖**：Linux 桌面用 `image_picker` 開相簿選檔、用系統 `ffmpeg` 擷取 `/dev/video0` 做 webcam 預覽與拍照；Android 用 `image_picker` 呼叫系統相機／相簿。選定或拍下的照片會留在記憶體（`photoBytes`），一路送進分割、picker、生成、viewer 與收藏庫。
- **自動去背**：`foreground_segmenter.dart` 用 `flutter_onnxruntime` 跑 `u2netp.onnx`，把任意照片轉成主體遮罩 PNG 與 picker 用的 lime 疊圖；無需 MediaPipe，Linux 與 Android 共用。
- **前處理**：照片＋遮罩去背合成灰底 512×512 RGB，正規化為 `[1,3,512,512]`（`triposr_preprocess.dart`，與 POC `sample_input_512.png` 對照 MSE 0.00039；也支援直接吃 `photoBytes`＋`maskBytes`）。
- **編碼**：`flutter_onnxruntime` 跑 TripoSR encoder（FP16 single 803 MB／INT8）→ `scene_codes [1,3,40,64,64]`。
- **解碼**：Dart 端 zero-padded triplane 雙線性取樣（`triposr_sampler.dart`）＋ decoder 批次查詢，產生密度場與頂點 RGB。
- **抽面**：Marching Tetrahedra（`marching_tetrahedra.dart`，不帶大型 lookup table）產生等值面與頂點色。
- **匯出**：`glb_writer.dart` 輸出 POSITION＋COLOR_0＋indices 的 GLB，套用 TripoSR `(-y, z, -x)` glTF Y-up 方向；生成完自動存檔、加入收藏庫並在 viewer 開啟。

## 模型出處與授權

- **原始模型**：TripoSR（*TripoSR: Fast 3D Object Reconstruction from a Single Image*，arXiv:2403.02151），由 Stability AI × Tripo AI 的 [VAST-AI-Research/TripoSR](https://github.com/VAST-AI-Research/TripoSR) 發表，授權為 **MIT**。
- **本專案使用的 ONNX encoder／decoder**：取自 Hugging Face [jc-builds/triposr-ios](https://huggingface.co/jc-builds/triposr-ios)（模型卡標示 License: **MIT**，基於 TripoSR 的 ONNX 轉換）：
  - 原始檔：`triposr_encoder.onnx` ＋ `triposr_encoder.onnx.data`、`triposr_decoder.onnx` ＋ `triposr_decoder.onnx.data`
  - 下載方式與原始 URL 見 [`poc/triposr_onnx/README.md`](poc/triposr_onnx/README.md)
- **本專案產生的衍生權重**（皆不進版控，於本機轉檔）：
  - `triposr_encoder_fp16_single.onnx`：encoder 轉 FP16 並封裝成單檔
  - `triposr_encoder_int8_single.onnx`：encoder 動態 INT8 量化後封裝成單檔（Android 預設）
  - `triposr_decoder_single.onnx`：decoder 單檔封裝
- **前景分割模型**：使用 **U²-Net（U-2-Net）** 的輕量版 **U2Netp**（*U²-Net: Going Deeper with Nested U-Structure for Salient Object Detection*，Xuebin Qin 等，[xuebinqin/U-2-Net](https://github.com/xuebinqin/U-2-Net)，授權 **Apache-2.0**）。本專案直接採用 [rembg](https://github.com/danielgatis/rembg) release 提供的 `u2netp.onnx`（約 4.4 MB）：<https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx>，用來把使用者拍攝／選取的照片自動轉成前景遮罩。
- **演算法對齊與參考**：triplane 取樣、decoder 密度／顏色輸出、密度啟動、等值面抽取與 glTF Y-up 方向轉換，對齊上游 `tsr/system.py`、`tsr/models/nerf_renderer.py`、`tsr/models/isosurface.py`、`tsr/utils.py`；本 App 改用 marching tetrahedra 取代上游的 marching cubes。
- 模型權重檔案（TripoSR：803 MB／414 MiB，加上分割模型 4.4 MB）未包含在版控或 APK 中；對外散布前仍請確認模型卡與授權條款。

## 我們做了什麼

- **Flutter App（Fusion 視覺）**：完成拍攝、選取、生成中、3D 檢視、收藏庫、設定六個畫面；自製 GLB 解析與 `Canvas.drawVertices` 3D 舞台、拖曳旋轉／縮放、模型資訊抽屜、當次工作階段的收藏庫。
- **桌面 POC（Python）**：建立 `poc/triposr_onnx/` 參考管線：下載 `jc-builds/triposr-ios` ONNX 模型、FP16 轉檔（外部權重＋單檔）、動態 INT8 量化、triplane 取樣、decoder 批次查詢、128³／256³ 密度場、marching cubes、頂點色、GLB 匯出、四視角預覽圖與離線 `viewer.html`。
- **Dart 端真推論管線**：用 `flutter_onnxruntime` 跑 encoder；以純 Dart 實作前處理（照片＋遮罩 → 512×512 灰底 RGB）、zero-padding triplane 雙線性取樣、decoder 批次密度／RGB 查詢、密度 `exp(raw-1)`、marching tetrahedra 抽面、頂點著色、glTF Y-up 方向轉換與 GLB 寫出。
- **接回 App 流程**：`generating_page.dart` 改用真實推論進度與結果，生成完成後存檔、加入收藏庫並在 viewer 開啟；加入模型目錄搜尋順序、`tool/push_android_models.sh` 推送工具、Android 預設 INT8／桌面預設 FP16。
- **真實拍照／選圖與動態去背**：接上 `image_picker`（Linux 相簿、Android 相機／相簿）與 Linux webcam（`ffmpeg` 抓 `/dev/video0`）；以 U2Netp ONNX 對任意照片產生遮罩，picker 顯示使用者照片與分割疊圖，生成吃 `photoBytes`＋`maskBytes`，viewer／收藏庫來源縮圖也顯示同一張照片。
- **驗證與量測**：單元／widget 測試涵蓋 triplane 取樣、marching tetrahedra 水密性、GLB round-trip、前處理與 UI 流程；Linux 整合測試對照 POC 的 `scene_codes_fp16.npy`、`density_fp16_res128.npy`、量測 FP16／INT8 的耗時、峰值記憶體與輸出網格差異，並驗證「照片 bytes → U2Netp 遮罩 → TripoSR 生成」全線（數字見下方「驗證」與「INT8 與 FP16 取捨」）。
- **已知限制**：Android 實機與 APK 尚未建置驗證（本機無 Android SDK）；模型首次下載與 Play Asset Delivery 尚未實作；選取頁 pin 仍是視覺示意，尚未接入 MediaPipe Interactive Segmenter；收藏庫尚未跨重啟持久化。以上皆列在下方「原型限制」。

## 畫面

| 畫面 | 進入方式 | 說明 |
| --- | --- | --- |
| 拍攝 | `?screen=capture` | Linux webcam 即時取景（`ffmpeg` 抓 `/dev/video0`）＋相簿選檔；Android 系統相機／相簿；四角取景框、快門確認 sheet、最近生成；選定後自動跑 U2Netp 前景分割 |
| 選取物件 | `?screen=picker` | 原圖＋分割遮罩疊圖、加入／排除 pin（視覺示意）、可收合進階設定；以拍攝／相簿流程進來時使用動態照片與 U2Netp 遮罩 |
| 生成中 | `?screen=generating&freeze=1` | 模糊底圖、進度光環、四段管線步驟（前處理／編碼／解碼／封裝）；非 freeze 會真的執行推論，完成後自動進檢視 |
| 3D 檢視 | `?screen=viewer&auto=0` | 真實 GLB 解析＋ `Canvas.drawVertices` 自製 3D 舞台，拖曳旋轉、滾輪／雙指縮放、重設、最愛、分享、重新編輯、AR（Beta）、刪除、模型資訊抽屜；支援載入生成出來的 GLB 檔案 |
| 收藏庫 | `?screen=library` | 最新模型深墨主角卡＋單列目錄、搜尋、排序、長按刪除＋復原、本機空間；生成完成的新模型會插到最前面 |
| 設定 | `?screen=settings` | FP16／INT8、64³–160³ 解析度、主題預覽卡、本機佔用空間、清除紀錄二次確認、離線模式、開源授權 |

額外深層連結參數：

- `?screen=viewer&item=avocado`：直接開啟牛油果 GLB
- `?screen=viewer&drawer=1&auto=0`：開啟模型資訊抽屜
- `?screen=generating`（不帶 `freeze=1`）：完整跑一次生成流程

桌面除錯可用編譯期 dart-define 直接開指定畫面：`--dart-define=SCREEN=picker`、`--dart-define=FREEZE=true`。

## 模型權重

App 不把 414–803 MB 權重放進 assets。模型資料夾需包含：

- `u2netp.onnx`（約 4.4 MB，拍照／選圖流程的自動前景分割必要；下載 URL 見「模型出處與授權」）
- `triposr_decoder_single.onnx`（約 216 KB，必要）
- **Android 預設 INT8**：`triposr_encoder_int8_single.onnx`（約 414 MiB／434 MB；若只有外部權重版，也接受 `triposr_encoder_int8.onnx` ＋ `.onnx.data`）
- **桌面預設 FP16**：`triposr_encoder_fp16_single.onnx`（約 803 MB）

尋找順序：

1. 環境變數 `TAKE_A_SHOT_MODELS_DIR`
2. App support／documents 目錄下的 `models/`
3. Android app 外部目錄 `<external files>/models/`（可用 `tool/push_android_models.sh` 推送）
4. 從目前工作目錄往上找 `poc/triposr_onnx/.cache/models`

### Linux 桌面

本機已有 `poc/triposr_onnx/.cache/models/`（含 `u2netp.onnx`），直接執行即可：

```bash
flutter pub get
flutter run -d linux --dart-define=SCREEN=capture

# 或建置後直接跑，並把生成的 GLB 另存到指定資料夾
flutter build linux --debug --dart-define=SCREEN=capture
TAKE_A_SHOT_OUTPUT_DIR="$PWD/poc/generated" \
  ./build/linux/x64/debug/bundle/take_a_shot_to_3d
```

- Linux 桌面視窗預設為 **430×932** 手機比例並以 dialog 類型浮動顯示（避免平鋪式 WM 把視窗拉成桌面比例）；不喜歡可自行調整視窗大小。
- 拍照使用 `ffmpeg` 抓 `/dev/video0`（Arch：`sudo pacman -S ffmpeg`；本機已安裝並測通）。每次擷取約 0.6 秒，因此 webcam 預覽是約 1 fps 的近即時更新而非連續影片；按快門使用最新 frame。
- 相簿按鈕透過 `image_picker` 開 GTK 檔案選擇器，選任意圖片後自動跑 U2Netp 分割再進 picker。
- 若只想測固定沙灘狗選取頁，仍可用 `--dart-define=SCREEN=picker`；完整真實輸入流程請用 `SCREEN=capture`。
- 生成時終端會印出模型路徑、各階段耗時、密度場統計、網格數與 GLB 儲存路徑。

### Android

Android 與桌面走同一份 Dart 推論程式碼；需先安裝 Android SDK、連接裝置：

```bash
# 先安裝 app（讓 Android/data/<package> 目錄建立）
flutter run -d <device> --dart-define=SCREEN=picker
# 或 flutter build apk --debug && adb install -r build/app/outputs/flutter-apk/app-debug.apk

# 推送模型（Android 預設 INT8 single，約 414 MiB；另會推 u2netp.onnx 約 4.4 MB）
tool/push_android_models.sh
# 高畫質 FP16 single，約 803 MB
tool/push_android_models.sh fp16

# 確認檔案
adb shell ls -lh /sdcard/Android/data/com.takeashot.take_a_shot_to_3d/files/models/
```

注意：FP16 編碼器在桌面上峰值記憶體約 4.46 GB（POC 約 4.5 GB），手機很吃緊；INT8 在 POC 峰值約 2.67 GB，因此 **Android 預設精度改為 INT8**（設定頁仍可手動切回 FP16）。INT8 使用單檔 `triposr_encoder_int8_single.onnx`，腳本若找不到單檔才會退回推送外部權重 `.onnx` ＋ `.onnx.data`。

### 模型配送現況

目前 repo **沒有預建置好的 APK**，模型也**沒有打包進 APK**；release manifest 也尚未加入 `INTERNET` 權限，因此「使用者首次啟動自動下載模型」與 Play Asset Delivery 都還沒實作。現階段 Android 只能照上面步驟手動推送模型（開發／QA 用）。

正式給使用者的方案建議首次啟動時從 HTTPS 下載 INT8 模型（約 414 MiB）與前景分割模型 `u2netp.onnx`（約 4.4 MB）到 App support 目錄的 `models/`（App 已會搜尋此路徑），下載完即可離線使用；若上 Google Play，則改用 Play Asset Delivery。兩者都尚未接入。

### GitHub Actions 自動建置 APK

`.github/workflows/build-apk.yml` 會在 push 到 `main`／`master`、`v*` tag、pull request，或手動 `workflow_dispatch` 時自動建置 Android release APK：

- 安裝 Flutter 3.50.0、Temurin JDK 17、Android SDK（`platforms;android-36`、CMake 3.22.1、NDK 28.2.13676358），並快取 Gradle。
- 執行 `flutter pub get`、`flutter analyze`、`flutter test`。
- 執行 `flutter build apk --release`，將 `build/app/outputs/flutter-apk/app-release.apk` 上傳為 artifact `take-a-shot-to-3d-apk`，並在 job summary 記錄 SHA-256。
- APK 目前使用 `android/app/build.gradle.kts` 內建的 debug signing，只適合測試／sideload，不是 Play 商店正式簽章；且 APK 不含模型權重，安裝後仍需手動推送模型或等待首次下載功能實作。

## 驗證

單元測試：

```bash
flutter analyze
flutter test
```

涵蓋 triplane padding／雙線性取樣、marching tetrahedra 水密性與法線朝外、GLB round-trip、前處理與 POC `dog_cutout.png` 的 MSE 對照。

Linux 桌面真模型整合驗證（需本機模型與 POC `.npy` 輸出）：

```bash
flutter test integration_test/verify_triposr_test.dart -d linux
```

最近一次結果：

- encoder 輸出 vs POC `scene_codes_fp16.npy`：cosine `0.99999997`、meanAbs `0.049`（數值範圍約 ±4000）
- triplane 取樣＋decoder vs POC `density_fp16_res128.npy`：meanAbs `0.0000218`、maxAbs `0.027`、threshold 25 佔用體素 `0/32650` 不一致
- 完整 `TripoSRPipeline`（128³ FP16）：約 14.6–16.6 秒（encoder 8.3–10.3 s、density 4.4–4.7 s、mesh 0.22 s、vertex colors 0.17 s），產生 36,434 頂點／72,864 三角面／1.46 MB GLB，並由 app 的 GLB parser 成功載入
- INT8 encoder 對 POC FP16 `scene_codes_fp16.npy`：相對 RMSE `9.51%`、cosine `0.9955`（POC 先前量到 9.43%／0.9956）
- 完整 `TripoSRPipeline`（128³ INT8）：約 10.6–13.2 秒（encoder 3.75–3.89 s、density 4.15–6.06 s、mesh 0.18–0.22 s），產生 37,006 頂點／74,008 三角面／1.48 MB GLB；POC 量到 128³ 佔用 IoU 0.952、峰值 RSS 約 2.67 GB
- 動態照片路徑（`photo bytes segmentation feeds real TripoSR pipeline`）：`dog_beach.jpg` 經 Dart U2Netp 分割約 1.0 秒、前景 19.48%（與 Python 測試 19.54% 一致），直接以 `photoBytes`＋`maskPng` 跑 128³ INT8 約 12.4 秒，產生 36,730 頂點／73,456 三角面／1.47 MB GLB
- Linux 手動 UI 測試：webcam 預覽／快門確認與相簿選檔皆可進入 picker 並顯示動態分割疊圖；以相簿選入的照片實際生成 FP16 128³ 3D 模型（約 19.8 秒、30,624 頂點／61,248 面／1.23 MB GLB），viewer 與模型資訊縮圖顯示同一張來源照片

### INT8 與 FP16 取捨

- INT8 讓權重從 803 MB 降到 414 MiB、encoder 約快 2 倍、POC 峰值記憶體由約 4.5 GB 降到 2.67 GB，對 Android 記憶體較友善，因此設為 Android 預設。
- 代價是 triplane 數值差異約 9.5% RMSE、佔用 IoU 0.952（約 5% voxel 不同），外觀大致可辨識，但細節可能較粗；桌面／高畫質模式仍保留 FP16。正式上線前建議用 20–30 張不同照片做外觀驗收。

### 與 POC 的差異

- POC 用 scikit-image marching cubes；本 App 依先前決策使用 marching tetrahedra，因此同解析度下三角面約 3 倍、表面有較多三角化細節，但密度場與形狀一致。
- 前處理以 `dog_beach.jpg`＋`dog_mask.png` 重做 POC 流程，與 `dog_cutout.png`（＝`sample_input_512.png`）的 MSE 為 0.00039，並非逐像素相同；若直接餵入 POC 的 512 輸入，encoder 數值差異在浮點誤差內。

## 原型限制

- 選取頁的 pin 目前仍是視覺示意，不會改變 U2Netp 自動遮罩；目前用 U2Netp 自動選取主體，尚未接入 MediaPipe Interactive Segmenter。直接以 `?screen=picker` 進入時仍使用固定沙灘狗照片與既有 `dog_mask.png`；從拍攝／相簿進入才是動態照片＋U2Netp 遮罩。
- Linux webcam 以 `ffmpeg` 逐張擷取 `/dev/video0`（每次約 0.6 秒，約 1 fps 預覽），不是連續影片串流；閃光、翻轉相機仍為示意。Android 的相機／相簿走 `image_picker` 呼叫系統原生介面，尚未實機驗證。
- 生成中頁 `freeze=1` 為視覺定格；非 freeze 模式已改為真實推論進度。
- 生成出的模型存到 app support 的 `generated/` 並在本次工作階段加入收藏庫，但收藏庫尚未做重啟後持久化。
- 分享、AR、重新排入生成佇列等為原型示意，介面其餘資料為示意。
- 3D 模型是單張照片推測結果，背面為模型補全、非掃描精度。
- 本機環境未安裝 Android SDK，因此尚未建置 APK，Android 實機執行也未在此環境完成；桌面 Linux 端已用同一份 Dart 管線實跑驗證。
- 模型配送尚未完成：目前 APK 不含模型，release manifest 沒有 `INTERNET` 權限；使用者首次下載模型與 Play Asset Delivery 都尚未實作，Android 現階段需手動執行 `tool/push_android_models.sh`（會推送 decoder、`u2netp.onnx` 與所選 encoder）。

## 3D 與素材

- `assets/models/dog.glb`：POC 沙灘狗 128³，11,428 頂點／22,856 面／458 KB。
- `assets/models/avocado.glb`：POC 牛油果 128³，9,994 頂點／19,984 面／401 KB。
- GLB 只含 `POSITION`、`COLOR_0`、`indices`，坐標已依原版 TripoSR `to_gradio_3d_orientation` 轉為 glTF Y-up；App 內自行計算法線並以頂點色打光繪製。
- 3D 舞台與 POC 相機慣例對齊：初始 yaw `-0.65`、pitch `0.16–0.18`。
- 字型：Noto Sans TC Regular／Medium／Bold 以實際 UI 字元與符號（555 字元）subset，三個字重合計約 860 KB。

## 截圖

`screenshots/` 內為 headless Chromium（430×932 @2x，實際輸出 860×1864）實際執行截圖（Fusion 視覺版；生成管線改為真推論後尚未重拍）。

## 執行與建置（Web）

```bash
flutter pub get
flutter run -d chrome

# 與截圖相同版本
flutter build web --release --no-wasm-dry-run
```

Web 版可瀏覽 UI 與 POC 範例模型，但推論管線在 Web 會提示改用 Android／Linux 桌面。Flutter web 需透過 HTTP 伺服，不能直接開 `build/web/index.html`：

```bash
python3 -m http.server 8765 --directory build/web
# http://127.0.0.1:8765/?screen=picker
```

- Flutter 3.50 / Dart 3.14，專案內一律使用 package import（`package:take_a_shot_to_3d/...`），Material 元件改用新的 `package:material_ui/material_ui.dart`。
