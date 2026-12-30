# Take a Shot to 3D — 專案架構規劃

> 狀態：主線已改為手機端 TripoSR FP16 ONNX 真 3D；桌機 POC 已完成，手機實機驗證待做。
> 最後更新：2026-12-21
> 工作名稱：Take a Shot to 3D（品牌名稱待定）

---

## 0. 硬性約束與目前已知風險

- **零外部 API**：App 執行期不呼叫任何第三方服務，不需要 API key，沒有任何邊際成本。
- **跨平台**：Android 與 iOS 共用主線；手機端直接生成真正的 3D 網格（TripoSR ONNX），不再以 2.5D 浮雕作為預設。
- **全離線**：所有推論（點選分割、TripoSR encoder/decoder、triplane 取樣、marching cubes）都在手機端完成；模型隨 App 打包，執行期不下載。
- **標準版不宣告網路權限**：Release build 不加入 `INTERNET` 權限；不接分析、崩潰回報、遠端字型或 CDN。
- **模型與記憶體是現實限制，不再宣稱「所有手機都能跑」**：
  - FP16 encoder **802.2 MiB**（單檔 841,161,736 bytes）＋ decoder 約 0.2 MiB ＋ MagicTouch 30.5 MB，App 資產增加約 **833 MB** 起；發佈策略（商店下載限制、是否拆資產包）尚未定案。
  - 桌機 ONNX Runtime CPU 全流程峰值 RSS **約 4.5 GB**（FP16／FP32）／**2.7 GB**（INT8 實驗版）；手機實機峰值尚未量測，6 GB／8 GB RAM 機型有 OOM 風險。第一驗收對象是**旗艦／高階手機**；中低階手機能否跑要等實機數據，再決定 INT8／低解析度／伴侶版等降級。
  - 桌機 POC 全流程約 **11.9 秒**（FP16，20 核 CPU），不是手機數字；「旗艦機 2–5 秒」必須在實機用 CoreML／NNAPI／XNNPACK／NPU 驗證，目前尚未證實。
- **可選伴侶模式（opt-in，獨立 flavor，非主線）**：使用者自己的電腦（同區網）可跑 TripoSR 當高品質備援；不連外網、不呼叫第三方服務，不影響標準版「零網路權限」。
- **Side project 範圍**：視覺與體驗要精緻（攝影感、流暢動效、觸感回饋），但不做過度架構、後端、登入或雲端同步。

---

## 1. 產品核心體驗

一句話：**拍一張照，點一下照片裡的物品，手機直接把它變成一個可以轉的 3D 模型，收進自己的 3D 收藏庫。**

主流程：

```
拍攝 / 相簿匯入 → 點選目標物件（可加點／排除／復原）→ 手機端生成真 3D → 檢視 → 收藏庫
```

生成策略：

1. **主線（手機端 TripoSR FP16 ONNX）**：單張照片 → 去背與灰底前處理 → 512×512 輸入 encoder 得到 triplane `(3,40,64,64)` → 取樣 triplane 並以 decoder 查詢 density／RGB → 128³ density grid → marching cubes → 含頂點色的 GLB（真正 3D，可 360° 旋轉）。
2. **最佳化／備援（待實機數據決定）**：INT8 encoder（414 MiB、桌機速度更快且峰值較低，但數值誤差較大）或較低 mesh 解析度；不影響主線介面。另有可選區網伴侶版（家中電腦跑 TripoSR），列獨立 flavor。

**能力邊界（對使用者誠實）**

- 真實重建：可見面的 3D 幾何、前後深度、頂點色；可 360° 旋轉、封閉（watertight）網格。
- 推測補齊：單圖看不到的背面由模型推測，不是掃描級量測；沒有 PBR 材質、透明材質或精細 UV 貼圖（POC 使用頂點色；UV 烘焙列未來選項）。
- 品質與適用範圍：桌機 POC 已用沙灘狗、牛油果兩張圖驗證；手機端速度、峰值 RAM、發熱、EP 支援都待實機量測。

---

## 2. 技術調查結論

### 2.1 全景盤點：為什麼手機端選 TripoSR ONNX

2026 年主流開源單圖 3D 生成模型一覽（VRAM 指桌面 GPU 推論；手機欄是依目前 POC／實測證據判定）：

| 模型／方案 | 型態與規模 | 推論需求 | 手機可行性 | 授權 | 判定 |
|---|---|---|---|---|---|
| SAM 3D Objects | 生成式重建（幾何＋貼圖） | 未公布；社群 20GB 卡會 OOM，實務需 24GB+ | 手機不可行 | SAM License | 只作為體驗標竿 |
| TRELLIS.2-4B | 4B 生成式（PBR、可含 opacity） | 24GB（官方） | 手機不可行 | MIT | 不採用 |
| TripoSG 1.5B | 1.5B 生成式（SDF） | 8GB+ | 手機不可行 | MIT | 不採用 |
| Hunyuan3D 2.0 / 2.1 | 形狀 DiT＋貼圖模型 | 2.0：形狀約 6GB、完整約 16GB；2.1：10GB～29GB；2mini 社群最低仍約 6GB | 手機不可行 | 騰訊社群授權（有地區限制） | 不採用 |
| Stable Fast 3D | 快速前饋＋UV | 約 6GB | 手機不可行 | Stability Community（營收門檻） | 不採用 |
| SPAR3D | 點雲＋生成式補齊 | 預設約 10.5GB；low-VRAM 約 7GB | 手機不可行 | Stability AI | 不採用 |
| **TripoSR（手機端 FP16 ONNX）** | 419M 參數、triplane NeRF 前饋；encoder 輸出 `(1,3,40,64,64)`＋ tiny decoder | 官方桌面約 6GB；本專案 POC：ONNX Runtime CPU 可跑；FP16 模型 802.2 MiB；128³ grid 全流程峰值約 4.5 GB | **主線**：桌機 POC 已端到端驗證（模型、mesh、GLB）；**Android／iOS 實機尚未驗證**（依賴 CoreML／NNAPI／XNNPACK／CPU EP，旗艦機優先） | MIT | **主線（實機 gate 未通過前不宣稱全手機）** |
| OpenLRM-small | 較小前饋模型；224×224 輸入、約 890 MB | 較低 | 畫質明顯較低（輪廓與細節模糊），與 TripoSR 相比不建議面向一般使用者 | 開源（實際權重/程式碼以官方為準） | 不採用 |
| Apple SHARP | 單圖 3D Gaussian splatting | ONNX 約 2.4GB；桌機推論 | 手機不可行 | 權重研究用途限制 | 不採用 |
| TripoSplat（WebGPU 移植） | 單圖 3DGS 生成 | fp32 約 6.47GB；唯一驗證環境 M3 Max 128GB、數分鐘 | 手機不可行 | MIT（含受限元件） | 不採用 |
| Lite-MCC（2025 論文） | ViT-Tiny＋Geometry Encoder，約 38.7M，輸出點雲 | 論文：Exynos 2200 TensorRT INT8 約 7.9 FPS | 無公開程式碼／權重；TensorRT 偏 Android、非 iOS | 未公開 | 研究觀察，不作 MVP |
| Apple RealityKit Object Capture | 多張照片 → USDZ | iOS 17+、需 LiDAR 機型 | 非 Android、非單圖、非全手機 | Apple 條款 | 淘汰／未來多角度選項 |
| MosaicEarth Capture (Android) | 多張照片本地 SfM／MVS／3DGS | arm64、Android 8.1+（3DGS 需 12+）、最低 6GB RAM | 非單圖／非點選、硬體門檻高 | AGPL-3.0 | 淘汰 |

**關鍵結論（2026-12-21 更新）**

- 手機端能兼顧「跨平台、真 3D、可接受畫質」的候選，目前只有 **TripoSR ONNX**；它已由 jc-builds 做過 iOS 移植展示，但公開資料沒有手機端延遲／峰值 RAM。
- 本專案已補齊 jc-builds repo 沒公開的部分：FP16 轉檔、單檔封裝、triplane 取樣、decoder 查詢、marching cubes、頂點色與 GLB 輸出；詳見 `poc/triposr_onnx/README.md`。
- 桌機 POC 結果（詳見 2.2 與 §9）：FP16 802.2 MiB、全流程 11.88 s、峰值 4505 MiB；FP16 品質與 FP32 幾乎一致（體積佔用 IoU 0.99923）。
- **必須保留的風險**：手機端峰值 RAM、速度、EP 分區、App 體積都還沒實測；不能把桌機 CPU 數字或 A100 的 `<0.5s` 當成手機實測。
- 先前修正保留：TripoSR 不是「一定要 6GB GPU」；降低 chunk／marching cubes 解析度可在 4GB 桌機跑。MediaPipe Interactive Segmenter（MagicTouch）有官方 Flutter 套件，Apache-2.0。

### 2.2 主線方案：手機端 TripoSR FP16 ONNX 真 3D

```
照片（最長邊 ≤1536px）
 └─▶ MediaPipe Interactive Segmenter（MagicTouch v2，30.5MB int8，768×768）
       使用者點擊／畫筆提示（正選＋排除＋復原）
       └─▶ 遮罩（float → 二值化＋輕量羽化）
             └─▶ 前處理：bbox 裁切、置中、填滿 85–95%、灰底 RGB 0.5、Lanczos 512×512
                   └─▶ triposr_encoder_fp16.onnx（單檔 802.2 MiB）
                         [1,3,512,512] float32 → scene_codes [1,3,40,64,64]
                         └─▶ TriplaneSampler（Dart／原生）
                               三平面順序 (x,y)、(x,z)、(y,z)；bilinear align_corners=False；半徑 0.87
                               → 每個查詢點 120 通道特徵
                               └─▶ triposr_decoder.onnx（分批 [N,120] → [N,4]）
                                      raw density／raw RGB → density=exp(raw-1)、color=sigmoid
                                     └─▶ Marching Cubes（預設 128³、threshold 25）
                                            → 頂點色、法線、封閉網格
                                           └─▶ GlbWriter → GLB → model_viewer_plus
```

**桌機 POC 實測（Linux、i7-1280P 20 threads、16GB RAM、ONNX Runtime 1.32.0 CPUExecutionProvider）**

| Encoder 變體 | 模型總大小 | Encoder run | 全流程 compute | 峰值 RSS（全流程） | 品質 vs FP32 |
|---|---:|---:|---:|---:|---|
| FP32 原版 | 1600.7 MiB | 6.16 s | 10.72 s | 4524 MiB | baseline |
| **FP16（主線）** | **802.2 MiB** | **7.42 s** | **11.88 s** | **4505 MiB** | triplane 相對 RMSE 0.057%、佔用 IoU 0.99923、mesh 頂點差 6 個 |
| INT8 dynamic（實驗） | 413.7 MiB | 3.58 s | 7.63 s | 2672 MiB | triplane RMSE 9.43%、佔用 IoU 0.952、mesh 頂點 +0.8% |

- 全流程 compute＝encoder＋128³ 密度查詢／decoder（約 3.4–3.8 s）＋ marching cubes＋頂點色＋GLB 匯出＋預覽圖；不含 session 載入（約 1.5–3 s）。
- 範例輸出：沙灘狗 128³ 為 11,428 頂點／22,856 面、watertight、GLB 458,092 bytes；256³ 為 47,005 頂點／94,010 面、watertight、GLB 1,881,176 bytes（桌機全流程約 43–62 秒、峰值 4.6 GB）；牛油果 128³ 為 9,994 頂點／19,984 面、watertight、GLB 400,684 bytes。
- 座標方向：GLB 匯出前需套用 TripoSR upstream `to_gradio_3d_orientation`（`(x,y,z) → (-y, z, -x)`），否則 glTF viewer 會上下顛倒；POC 已修正並重新產生預覽與 GLB。
- 互動成果檢視：`poc/triposr_onnx/viewer.html`（離線自包含，內嵌狗 128³／256³ 與牛油果 GLB）。
- 重要：x86 CPU 沒有原生 FP16 kernel，ORT 的 FP16 反而比 FP32 慢，且有 `InstanceNormalization` fallback 警告；FP16 的優勢必須在手機 CoreML／NNAPI／NPU 上實測。
- 詳細重現方式、單檔模型、量測腳本與範例檔：`poc/triposr_onnx/README.md`、`poc/triposr_onnx/samples/`。

**實機驗收門檻（尚未完成）**

1. 在真實 Android／iOS 裝置量測：session 冷啟／暖啟、encoder 延遲、triplane＋decoder＋marching cubes 全流程時間、峰值 RAM、是否被系統終止。
2. 測試並比較 Execution Provider：iOS 的 CoreML／CPU（及 XNNPACK 若可用）、Android 的 NNAPI／XNNPACK／CPU；確認 TripoSR 的 op（Conv、MatMul、LayerNormalization、Erf、InstanceNormalization、Resize、Softmax）是否被支援或被切成多個分區。
3. 用 20–30 張實拍測試集確認外觀品質（日用品、玩偶、食物、複雜背景；對照 FP32 參考）；確認 INT8 是否可作為低記憶體方案。
4. 確認 802 MiB 模型與 App 安裝大小在商店／裝置上的限制與下載策略。

### 2.3 模型與套件選型

#### 點擊分割

| 方案 | 模型體積／速度 | Flutter／平台支援 | 授權 | 角色 |
|---|---|---|---|---|
| **MediaPipe MagicTouch v2（Interactive Segmenter）** | 30.5 MB int8；768×768；Pixel 10 CPU 208.2 ms／次（GPU 反而 580.6 ms）；每次加筆畫只跑 2.3 MB decoder | **Google 官方 `mediapipe_vision` 0.7.0**，Android／iOS／macOS／Linux／web（Windows 無）；正／負畫筆、可復原；非瀏覽器環境用 CPU delegate | Apache-2.0（套件與模型權重皆經官方確認） | **預設** |
| MobileSAM v2 ONNX | encoder fp16 14.1 MB + decoder fp32 16.5 MB；9.8M 參數；encoder 1024×1024 一次、decoder 每次點擊重跑 | `flutter_onnxruntime`；Android／iOS | Apache-2.0 | 品質備援／A-B 對照 |
| EdgeSAM | 9.6M、22.1 GFLOPs；iPhone 14 實測 38.7 FPS（MobileSAM 4.9 FPS）；官方有 ONNX／CoreML | ONNX／CoreML | NTU S-Lab License 1.0（僅非商用） | 非商用實驗；不預設打包 |
| MediaPipe Image Segmenter／ML Kit Subject Segmentation | 自動分類／主體分割 | 官方套件 | Apache／Google 條款 | 不能點擊指定任意物件，排除 |

#### TripoSR ONNX 模型變體

| 檔案／變體 | 實際大小 | 角色 | 備註 |
|---|---|---|---|
| `triposr_encoder_fp16_single.onnx` | 841,161,736 bytes（802.2 MiB） | **主線，建議封裝版本** | 單檔，無 external data；input `input_image [batch,3,512,512]` float32；output `scene_codes [1,3,40,64,64]`；已用 ORT 驗證可載入推論 |
| `triposr_encoder_fp16.onnx` + `.onnx.data` | 841,201,635 bytes（802.2 MiB） | 桌機測試版 | 由 `convert_fp16.py` 轉出；品質與 FP32 幾乎一致 |
| `triposr_encoder.onnx` + `.onnx.data` | 1,678,486,072 bytes（1600.7 MiB） | FP32 對照 | 原始 jc-builds 檔；手機不建議直接打包 |
| `triposr_decoder_single.onnx`／external 版 | 221,134 bytes／221,802 bytes（約 0.2 MiB） | 主線 | input `triplane_features [batch,num_points,120]`；output `density_rgb [batch,num_points,4]`；9 層 SiLU MLP＋線性輸出 |
| `triposr_encoder_int8.onnx` + `.onnx.data` | 433,757,937 bytes（413.7 MiB） | 實驗／低記憶體候選 | 動態 INT8 量化；桌機 CPU 3.58 s、峰值 2672 MiB；triplane RMSE 9.43%、佔用 IoU 0.952，需品質 A/B 後才決定是否採用 |
| OpenLRM-small | 約 890 MB（使用者評估資料） | 不採用 | 224×224 輸入、輪廓與細節模糊；品質明顯低於 TripoSR |

- FP16 轉檔：`onnxconverter-common`，`keep_io_types=True`、5 個 Cast 節點、external data 526 個權重全部轉為 FP16；產出內 `InstanceNormalization` 在 ORT CPU 沒有最適 kernel 的警告。
- 單檔版 < 2GB protobuf 上限，封裝進 Flutter asset 較不容易遇到 external data 路徑問題；decoder 亦可單檔。

#### 執行期與檢視

| 用途 | 選擇 | 關鍵數據 | 授權 | 備註 |
|---|---|---|---|---|
| 分割 | `mediapipe_vision` ^0.7.0 | Google 官方套件，要求 Flutter 3.44+（本機 3.50）；build hook 建置期下載 pinned runtime 與模型，執行期離線；Linux 可跑 Interactive Segmenter 便於開發 | Apache-2.0 | 用 `bundle_models` 打包 `interactive_segmentation.task` |
| ONNX 執行期 | `flutter_onnxruntime` ^1.10.0 | 包 ONNX Runtime 1.28.0；Android／iOS／Linux／macOS／Windows／web CPU；EP1 可設定 providers；Android／iOS 標示 FP16 支援；iOS 最低 16.0、macOS 14.0 | MIT | 跑 TripoSR encoder／decoder（與 MobileSAM 備援）；EP 效能依裝置／模型而異，需實測 |
| Triplane 取樣／網格抽取 | 自寫 Dart（可視情況下放原生 C++／Rust） | 3 平面 bilinear 取樣、decoder 分批查詢、marching cubes；128³ 在桌機 Python 佔約 3.4–3.8 s | 無 | 手機端不能依賴 Python skimage；先實作 Dart isolate，太慢再考慮原生加速 |
| GLB 產生 | 自寫 Dart `GlbWriter` | glTF 2.0 binary：POSITION／NORMAL／COLOR_0／indices；可選擇後續加 UV 貼圖 | 無 | 單元測試覆蓋；POC 用 trimesh 驗證 GLB 可讀 |
| 3D 檢視器 | `model_viewer_plus` ^1.10.0 | 嵌入 `<model-viewer>`（WebView）；GLB、`file://`、autoRotate、AR | Apache-2.0 | Android 需 localhost cleartext |
| 3D 檢視器升級路徑 | `thermion_flutter` 0.8.0 | Filament PBR 原生渲染；無 WebView | Apache-2.0 | 主線穩定後再替換 |

### 2.4 手機端實機驗證計畫與可選伴侶版

**已完成（桌機 POC）**

- 下載 `jc-builds/triposr-ios` 的 encoder／decoder ONNX，轉出 FP16（外部權重版與單檔版）與 INT8。
- 依 TripoSR 官方 `tsr/system.py`、`nerf_renderer.py`、`isosurface.py`、`utils.py` 對齊 triplane 取樣、decoder 輸出、密度啟動、marching cubes 與 glTF 方向轉換。
- 兩張範例圖端到端產出 watertight GLB（另驗證 256³ 高解析度版）；FP16 與 FP32 的 triplane、密度體積、mesh 幾何幾乎一致。
- 完整 POC 腳本與結果：`poc/triposr_onnx/`。

**待做（手機端，阻擋上線）**

1. **平台整合**：用 `flutter_onnxruntime` 載入單檔 FP16 encoder／decoder；先確認 asset 載入、session 建立、輸入 tensor 型別（float32）與輸出形狀。
2. **EP 實測**：iOS 測 CoreML vs CPU；Android 測 NNAPI vs XNNPACK vs CPU；記錄 provider 選擇、op 分區、冷啟與暖啟延遲、峰值 RAM。
3. **記憶體閘門**：桌機 ORT CPU 峰值約 4.5 GB（FP16）／2.7 GB（INT8）；手機上若 OOM，優先試 INT8、降低 grid（96／64），或限制同時載入的 session。ORT 的 `useArena`／`useMemoryPattern` 對 iOS／macOS 無效（官方文件），不能假設關掉就省記憶體。
4. **品質閘門**：20–30 張實拍圖；FP16 對照 FP32 與原始 TripoSR 結果；評估 INT8 是否可接受。
5. **發佈體積**：802.2 MiB 模型放 App asset 會讓安裝檔大幅增加；先確認商店／裝置限制，再決定隨包或平台資產包（若需下載，需與「標準版無 INTERNET」約束一起決策）。

**可選伴侶版（opt-in，獨立 flavor，非主線）**

- 定位：使用者自己的電腦（同區網）跑 TripoSR，App 當拍攝、選取與遙控端；零外部 API、零費用。
- 手機端預處理與主線相同：MagicTouch／MobileSAM 遮蔽 → 裁切置中 85–95% → 灰底 RGB 0.5 → 512 正方形 → 送到 PC → 回傳 GLB。
- 只在 `companion` flavor 加入區網權限與配對／傳輸；標準版維持無 `INTERNET`。
- 若實機驗證顯示主線在低階手機不可行，伴侶版仍是讓低階手機取得真 3D 的備援，但**不是預設體驗**。

### 2.5 已評估但不採用／已淘汰的方案

| 方案 | 實際狀況 | 判定 |
|---|---|---|
| 手機端 2.5D 深度浮雕（原方案：MagicTouch＋Depth Anything V2 Small＋Dart MeshBuilder） | 只有正面深度起伏，背面與側面是推測補齊，不是完整 3D；使用者已否決此路線 | **已淘汰，不再作為預設** |
| OpenLRM-small | 224×224 輸入、約 890 MB；輪廓與色彩細節明顯較差 | 不採用（品質不足） |
| Apple RealityKit Object Capture | iOS 17+、免費 on-device、輸出 USDZ；但需多張多角度照片，且僅 LiDAR 機型 | 非 Android、非單圖、非全手機；未來多角度選項 |
| MosaicEarth Capture (Android) | 本地 SfM＋密集匹配＋GLB／3DGS；arm64、Android 8.1+、最低 6GB RAM；需多拍多張 | 非單圖／非點選；AGPL-3.0；不採用 |
| ARCore Depth／ARKit scene mesh | 需要支援深度感測或 ARCore 的特定機型；以場景平面／網格為主 | 非所有手機、非單圖；未來 AR 捕捉模式 |
| Tripo 系列其他模型（TripoSG／TripoSF 等） | 1.5B 級以上、需 8GB+，部分權重未公開 | 手機不可行 |
| TripoSplat WebGPU | 6.47GB fp32、M3 Max 128GB、數分鐘且未完全通過數值閘門 | 手機瀏覽器不可行 |
| Apple SHARP | 2.4GB ONNX、研究權重限制 | 手機不可行 |
| Lite-MCC | 約 38.7M、Exynos 2200 TensorRT INT8 7.9 FPS；僅論文、無公開程式碼與權重 | 研究觀察，不作 MVP |
| 任何 hosted API（fal.ai、Tripo、Meshy、Rodin、Replicate 等） | 外部服務 | 直接違反零外部 API 約束 |

### 2.6 模型檔案與 App 大小

- `interactive_segmentation.task`（MagicTouch v2 int8）：30.5 MB。
- `triposr_encoder_fp16_single.onnx`：841,161,736 bytes（802.2 MiB）。
- `triposr_decoder_single.onnx`：221,134 bytes（約 0.2 MiB）。
- 主線模型合計約 **833 MB**（不含 Flutter 引擎、原生函式庫與其他資產）；若選 INT8 實驗版可把 encoder 降至 413.7 MiB（總模型約 444 MB），但品質未完成 A/B。
- 備援 MobileSAM encoder fp16 + decoder fp32 約 +30 MB（僅在 MagicTouch 品質驗收不過時啟用）。
- 建議以單檔 `.onnx` 封裝，避免 external data 在行動資產路徑中的載入問題；模型放 `assets/models/`，建置期納入並驗 SHA-256，執行期不下載。
- 授權頁列出：TripoSR（MIT）、MediaPipe／MagicTouch（Apache-2.0）、MobileSAM（Apache-2.0）、ONNX Runtime（MIT）、model_viewer_plus（Apache-2.0）、Flutter 套件授權。

---

## 3. 資訊架構與頁面（6 個畫面）

底部導覽 3 個分頁：**拍攝**、**收藏庫**、**設定**；生成流程 3 個頁面：**選取物件**、**生成中**、**3D 檢視**。

```
Bottom Nav
├── 拍攝 Capture ──▶ 選取物件 Picker ──▶ 生成中 Generating ──▶ 3D 檢視 Viewer
├── 收藏庫 Library ───────────────────────────────────────────▶ 3D 檢視 Viewer
└── 設定 Settings
```

### 3.1 拍攝頁（Capture）— 分頁 1

- 全螢幕相機即時預覽（`camera` 套件）；首次開啟才請求權限。
- 控制列：左上閃光燈切換、右上相機翻轉；底部左側相簿匯入（`image_picker`）、中央快門、右側最近生成縮圖。
- 中央快門：按下有縮放與觸感回饋；拍攝後預覽確認（「使用這張」／「重拍」）再進選取頁。
- 相簿匯入直接進選取頁。
- 底部可顯示最近 3 個生成的小縮圖，點擊直接進檢視頁。
- 狀態：權限被拒（引導開啟設定）、相機初始化失敗、無可用相機（桌面／模擬器提供匯入照片入口）。

### 3.2 選取物件頁（Object Picker）— 流程頁

- 深色攝影棚背景，照片以 `BoxFit.contain` 顯示。
- 進入頁面後背景預熱 Interactive Segmenter（顯示「分析中」小標籤；未完成時 tap 先排隊）。
- **互動**（MagicTouch 是「累積筆畫」模式）：
  - 點一下照片 → 送出一個正選 stroke → 顯示遮罩疊圖（柔和色塊＋細描邊）。
  - 工具列切換「加入（正選）／排除（負選）／復原上一步／清除」。
  - 每次變更送出完整 stroke 歷史（stateful task 會用快取 encoder 特徵，只跑 decoder，回傳 float 信心遮罩）。
  - 遮罩即時更新；每次操作有輕觸感回饋；辨識中顯示小型 loading。
- **下方控制卡**：
  - 去背預覽縮圖（透明／灰底）＋「生成 3D」主按鈕。
  - 進階參數（可收合）：網格解析度（64／96／128／160，預設 128）、模型精度（FP16 預設／INT8 實驗，僅在已啟用時顯示）、物件命名（預設「未命名 3D 模型」）。
  - 若伴侶版已配對：顯示「品質模式」切換（手機端 TripoSR／電腦 TripoSR）；標準版不顯示。
- 邊界狀態：未選取任何物件時 CTA 停用；多點後仍找不到遮罩時提示；低記憶體裝置提示可切換 INT8／降低解析度。

### 3.3 生成中頁（Generating）— 流程頁

- 背景是模糊的照片／去背圖。
- 主線步驟：
  1. 影像前處理（裁切、置中、灰底、512×512）
  2. TripoSR encoder（產生 triplane）
  3. Triplane 取樣與 decoder（density／RGB）
  4. Marching Cubes 與 GLB 輸出
- 伴侶模式步驟（若啟用）：預處理 → 傳送到電腦 → TripoSR 生成 → 回傳 GLB。
- 顯示階段進度與動畫，可取消；完成自動進 3D 檢視頁；失敗顯示原因與「重試」。
- 生成期間不阻塞 UI；App 被系統終止時，下次啟動將未完成紀錄標記 `failed`，可重新生成。

### 3.4 3D 檢視頁（Viewer）— 流程頁

- 全螢幕深色展示舞台；`model_viewer_plus` 載入本機 GLB（`file://`）。
- 預設自動緩慢旋轉、可拖曳旋轉與縮放、雙指縮放；提供「重設視角」。
- 上方：返回、名稱（可編輯）、最愛。
- 下方膠囊列：分享（`share_plus` 匯出 `.glb`）、重新編輯（帶原照片與點位回選取頁）、AR 檢視（Beta）、刪除。
- 資訊抽屜：來源照片縮圖、「單張照片 · TripoSR 真 3D（手機端 ONNX）」或「TripoSR · 真 3D（本機伴侶）」標籤、三角面數、檔案大小、建立時間、使用的參數（模型精度／網格解析度）。
- 空狀態／錯誤：GLB 不存在、WebView 載入失敗（顯示重新載入與改用系統分享）。

### 3.5 收藏庫（Library）— 分頁 2

- 2 欄網格：去背縮圖卡片、名稱、相對時間、最愛星號、狀態徽章（生成中／失敗）。
- 操作：點擊開檢視、長按或滑動刪除（含復原 Snackbar）、搜尋名稱、排序（最新／最愛優先）。
- 頂部：模型總數與佔用空間（點擊可管理資料）。
- 空狀態：插圖＋說明＋直接前往「拍攝」按鈕。

### 3.6 設定頁（Settings）— 分頁 3

- **生成預設**：模型精度（FP16 預設／INT8 實驗）、網格解析度（64／96／128／160，預設 128）、伴侶模式（僅 companion flavor 顯示）。
- **伴侶電腦（僅 companion flavor）**：配對／區網位址、測試連線、連線狀態。
- **外觀**：深色（預設）／淺色／跟隨系統。
- **資料**：本機佔用空間、清除所有生成紀錄（二次確認）。
- **關於**：版本、離線模式說明、開源模型與套件授權。
- 無 API key、無帳號、無雲端同步欄位。

---

## 4. 核心流程與邊界

### 4.1 影像前處理與座標系

- 來源照片（相機拍攝或相簿匯入）統一存成最長邊 ≤ 1536px 的 JPEG，記錄實際寬高。
- 所有點擊座標存成「來源照片像素座標」。
- 顯示座標換算：
  - 以 `BoxFit.contain` 計算顯示矩形 `s = min(w/imgW, h/imgH)`、`offsetX`、`offsetY`。
  - 點擊 global → 減去 widget 左上 → `(local - offset) / s` → clamp 到圖片範圍。
  - 遮罩與 pin 疊圖用同一公式反向映射。
  - 純函式抽離，附單元測試（不同長寬比、縮放、padding）。
- 模型輸入座標換算在 pipeline 內各自處理，不污染 UI 座標。

### 4.2 生成管線細節

1. **分割**（MediaPipe Interactive Segmenter／MagicTouch v2）
   - `setImage(VisionImage.fromPixels(...))`：每張圖一次，MediaPipe 內部快取 encoder 特徵。
   - 每次使用者加點／筆畫：送出累積的 `Stroke` 歷史（正選／負選／lasso）；回傳 float 信心遮罩 `[0,1]`，尺寸與原圖一致。
   - 二值化（閾值約 0.5）＋輕量羽化；stroke 歷史取代 SAM 的 `mask_input` 迭代概念。
   - 備援介面：若品質驗收不過，改接 MobileSAM v2 ONNX（encoder 每張一次、decoder 每次點擊；正／負點與 mask 迭代），上層介面不變。
2. **TripoSR 前處理**（對齊官方與 jc-builds 建議）
   - 由遮罩取得前景 bbox；裁切後補成正方形、置中。
   - 前景填滿輸出畫面約 **85–95%**（預設 0.85；可依物件形狀微調，加 2–6% padding 避免切邊）。
   - 合成到純灰背景 RGB (0.5, 0.5, 0.5)；去除雜亂背景能顯著改善 TripoSR 結果。
   - Lanczos 縮放到 **512×512**；RGB / 255 → float32 NCHW `[1,3,512,512]`；不再做額外 ImageNet 正規化（以 encoder graph 實測為準）。
3. **TripoSR encoder**（`triposr_encoder_fp16_single.onnx`，802.2 MiB）
   - 輸入 `input_image [batch,3,512,512]` float32（batch 1）；輸出 `scene_codes [1,3,40,64,64]`。
   - Session 建立時可設定 providers（iOS：CoreML／CPU；Android：NNAPI／XNNPACK／CPU）；實機決定順序與 fallback。
   - 單檔封裝避免 external data 路徑問題；session 建立後在選取／生成流程間重用，結束時釋放。
4. **Triplane 取樣與 decoder**（Dart isolate／原生）
   - 參數：半徑 `0.87`；triplane 三平面順序 `(x,y)`、`(x,z)`、`(y,z)`；每平面 40 通道，共 120；bilinear、`align_corners=False`、zero padding（與 PyTorch `F.grid_sample` 對齊）。
   - 網格解析度預設 **128³**（可選 64／96／128／160／256；POC 已驗證 128³ 與 256³）；依網格點分批查詢避免記憶體爆炸；decoder 每批形狀為 `triplane_features [batch_size, num_points, 120]` → `density_rgb [batch_size, num_points, 4]`。
   - 密度：`density_act = exp(raw_density - 1.0)`；顏色：`sigmoid(raw_rgb)`；marching cubes 等值面 `25.0`。
   - 桌機 POC 使用 chunk 131,072 點；手機建議先保守用 8,192–32,768，量測峰值後調整。
5. **Marching Cubes 與 GLB**（Dart `MeshExtractor`／`GlbWriter`）
   - 對 128³ density grid 做 marching cubes；座標範圍 `[-0.87, +0.87]`，spacing = `2*0.87/(N-1)`；修正法線方向與退化面。
   - 匯出前轉成 glTF Y-up：`(x,y,z) → (-y, z, -x)`（對齊 upstream `to_gradio_3d_orientation`，先 `Rx(-90°)` 再 `Ry(+90°)`）。
   - 取頂點色：在網格頂點位置再次做 triplane 查詢＋decoder，RGB → sigmoid；匯出 POSITION／NORMAL／COLOR_0／indices。
   - glTF 2.0 binary：JSON chunk＋BIN chunk（4-byte 對齊）；輸出 `<文件>/generations/<id>/model.glb`。
   - 驗證：Khronos glTF Validator、`model_viewer_plus` 實測；POC 已用 trimesh 讀回確認 ColorVisuals 與 watertight。
6. **伴侶模式（僅 companion flavor）**
   - 手機完成遮罩、裁切、灰底合成 → 透過同區網連線送到配對的使用者電腦（TripoSR）→ 回傳 GLB → 存入同一個 generation 目錄。
   - 電腦端不需外網；不使用任何託管服務；標準版不含此模組與網路權限。
7. **寫入紀錄**
   - 存縮圖 `thumb.png`、`source.jpg`、`model.glb`，更新 DB 狀態為 `completed`。
   - 使用者取消或失敗：目錄清掉、紀錄標記 `failed`（保留來源照片與參數可重試）。

### 4.3 錯誤與邊界處理

| 情境 | 處理 |
|---|---|
| 相機／相簿權限被拒 | 顯示原因＋開啟系統設定按鈕，仍可用相簿匯入 |
| 圖片過大／格式不支援 | 匯入時壓縮到 ≤1536px；解碼失敗給明確訊息 |
| 點擊在空白背景 | 遮罩過小（<0.5% 面積）時提示「再點一次物件本體」 |
| 遮罩貼邊 | clamp 裁切與 bbox，不越界；貼邊時自動補 padding |
| 分割模型載入失敗／記憶體不足 | 顯示可重試錯誤；可切換備援分割模型或降低輸入尺寸 |
| TripoSR encoder／decoder 載入失敗（asset 遺失、格式錯誤、記憶體不足） | 釋放 session、顯示可重試錯誤；嘗試改用 INT8 版本或降低 grid；必要時提示此裝置記憶體不足 |
| 推論中裝置記憶體不足被系統終止 | 啟動時掃描 `processing` 紀錄 → 標記 `failed`；下次改較低 grid／INT8 重試 |
| TripoSR 推論過慢或 EP 分區造成卡頓 | 顯示進度並允許取消；實機量測後調整 providers／grid；不阻塞 UI |
| 生成中被中斷 | 啟動時掃描 `processing` 紀錄 → 標記 `failed`，可重試 |
| 儲存空間不足 | 寫入前檢查可用空間；失敗不留下半成品 |
| 使用者連點／連續筆畫 | 分割請求排隊／取消前一個，只套用最後一次 stroke 歷史 |
| 伴侶電腦離線／逾時 | 明確提示，可改回手機端主線重試；不自動連外網 |
| 舊機效能不足 | 降低 grid、改用 INT8 實驗版或伴侶模式；若仍無法達標，明確告知裝置不支援主線 |

---

## 5. 系統架構

### 5.1 分層

```
┌─────────────────────────────────────────────────────┐
│ Presentation (features/*)                           │
│ Capture / Picker / Generating / Viewer / Library /  │
│ Settings — Widgets + Riverpod Notifiers             │
└───────────────────────┬─────────────────────────────┘
                        │
┌───────────────────────▼─────────────────────────────┐
│ Application / Data                                  │
│ ModelPipeline, GenerationRepository, AppDatabase,   │
│ SettingsStore, FileStore, (CompanionClient*)        │
└───────────────────────┬─────────────────────────────┘
                        │
┌───────────────────────▼─────────────────────────────┐
│ ML / Media (lib/ml)                                 │
│ SegmentationService (MediaPipe; MobileSAM fallback) │
│ TripoSRService (ONNX encoder／decoder + providers)  │
│ TriplaneSampler (3-plane bilinear sampling)         │
│ MeshExtractor (decoder grid + marching cubes)       │
│ GlbWriter, ModelPipeline                            │
│ (*) Companion 模組僅 companion flavor 編譯          │
└─────────────────────────────────────────────────────┘
```

- 標準版沒有網路層、沒有 API client、沒有帳號／同步。
- 所有 ML 與建模邏輯不依賴 Widget，可在測試或 Linux desktop 直接驗證（`mediapipe_vision` 與 `flutter_onnxruntime` 都支援 Linux）。

### 5.2 狀態管理與路由

- 狀態：`flutter_riverpod`（Notifier / AsyncNotifier）。
- 路由：`go_router`。
  - `StatefulShellRoute.indexedStack`：`/capture`、`/library`、`/settings`。
  - 流程頁：`/picker`、`/generating/:id`、`/viewer/:id`。
- 導覽：拍攝 → picker → generating → viewer（`pushReplacement` 避免回到生成中）；viewer 返回時回到來源分頁。
- 模型 session（分割與 TripoSR）由 provider 管理生命週期，生成完成或離開流程時可延遲釋放；避免同時保留過多大型 buffer。

### 5.3 資料模型

`GenerationRecord`（`sqflite` 資料表 `generations`）：

| 欄位 | 型別 | 說明 |
|---|---|---|
| id | TEXT PK | UUID v4 |
| createdAt / updatedAt | INTEGER | epoch ms |
| status | TEXT | `draft` / `processing` / `completed` / `failed` |
| name | TEXT | 使用者命名 |
| sourcePath | TEXT | 來源照片（壓縮後 JPEG 路徑） |
| thumbPath | TEXT? | 去背縮圖（PNG） |
| modelPath | TEXT? | 產出的 GLB 路徑 |
| sourceWidth / sourceHeight | INTEGER | 來源像素尺寸（座標換算用） |
| picks | TEXT | JSON：`[{x,y,label}]` 或 stroke 歷史 |
| params | TEXT | JSON：`{engine, modelPrecision, gridResolution, radius, threshold, encoderVersion, companion}` |
| triangleCount | INTEGER? | 網格面數 |
| fileSizeBytes | INTEGER? | GLB 大小 |
| isFavorite | INTEGER | 0 / 1 |
| errorMessage | TEXT? | 失敗原因 |

- 小設定（主題、預設參數、伴侶位址）：`shared_preferences`。
- 檔案結構：

```
<AppDocuments>/generations/<id>/
  source.jpg      # 壓縮後的來源照片
  thumb.png       # 透明去背縮圖（收藏庫用）
  model.glb       # 生成的 3D 模型
```

刪除紀錄 = 刪 DB row + 刪整個 `<id>/` 目錄。

### 5.4 關鍵抽象（確認介面方向用）

```dart
class PromptPoint {
  final double x, y; // 來源照片像素座標
  final int label;   // 1 = 前景, 0 = 背景
}

enum StrokeBrushMode { positive, negative, lasso }

class SelectionStroke {
  final StrokeBrushMode mode;
  final List<PromptPoint> points; // 點擊可只有 1 點；筆畫可多點
}

abstract class SegmentationService {
  Future<void> loadImage(Uint8List rgba, int width, int height);
  Future<MaskResult?> segment(List<SelectionStroke> strokes);
  Future<void> dispose();
}

class SceneCodes {
  final Float32List data; // [1,3,40,64,64]
  final int planes;       // 3
  final int channels;     // 40
  final int planeSize;    // 64
}

class TripoSRService {
  Future<void> load({
    required String modelPath,
    required String decoderPath,
    List<String> providers,
  });
  Future<SceneCodes> encode(Uint8List rgb512); // 512×512 RGB
  Future<Float32List> decode(Float32List features); // [N,120] -> [N,4]
  Future<void> dispose();
}

class TriplaneSampler {
  Float32List sample(SceneCodes scene, Float32List normalizedPositions); // [N,3] -> [N,120]
}

class MeshExtractor {
  MeshData extract({
    required Float32List densityRgb, // [N*N*N,4]
    required int gridSize,
    required double radius,
    required double threshold,
  });
}

class MeshData {
  final Float32List positions;
  final Float32List normals;
  final Float32List colors;
  final Uint32List indices;
}

class GlbWriter {
  Uint8List write(MeshData mesh);
}

class ModelPipeline {
  Stream<PipelineProgress> generate(GenerationInput input, String outputDir);
}
```

- 實作順序上，`TriplaneSampler` 與 `MeshExtractor` 先在 Linux／Dart CLI 以 fixture 對照 Python POC 的 density／mesh 結果，再接進 Flutter；若 Dart 的 128³ decoder 查詢或 marching cubes 太慢，再把熱路徑下放原生 isolate／C++／Rust。
- 對外層 UI 只暴露 `PipelineProgress` 與最終 GLB；model precision／grid resolution 可從設定傳入。

### 5.5 模型資產

```
assets/models/
  interactive_segmentation.task     # 30.5 MB（MagicTouch v2 int8；由 mediapipe bundle_models 取得）
  triposr_encoder_fp16_single.onnx  # 841,161,736 bytes（802.2 MiB；建議單檔）
  triposr_decoder_single.onnx       # 221,134 bytes
  # 實驗／備援（預設不打包）
  triposr_encoder_int8.onnx         # 413.7 MiB（+ .data；品質 A/B 後才決定）
  mobile_sam_encoder_fp16.onnx      # 14.1 MB
  mobile_sam_decoder_fp32.onnx      # 16.5 MB
```

- 於開發期一次下載／轉檔並納入專案（不進 runtime 下載）；模型檔放 `.cache` 或 LFS／建置下載腳本，實際打包由 `assets/models/` 決定。
- MediaPipe 模型以 build hook 的 `bundle_models` 驗 SHA-256 後打包；`ModelStore.allowDownloads` 保持關閉。
- TripoSR encoder／decoder 的 tensor 名稱、輸入 dtype、正規化與輸出順序已由 POC 確認：`input_image` float32 `[1,3,512,512]`、`scene_codes` `[1,3,40,64,64]`、`triplane_features` `[N,120]`、`density_rgb` `[N,4]`。
- 手機封裝前確認單檔模型能通過 `flutter_onnxruntime` asset 路徑載入（POC 已確認單檔可被 ORT 直接載入）。

---

## 6. 技術棧與套件清單

| 套件 | 用途 |
|---|---|
| `flutter_riverpod` | 狀態管理／相依注入 |
| `go_router` | 路由與底部導覽 |
| `camera` | 拍攝頁即時預覽與拍照 |
| `image_picker` | 相簿匯入（含尺寸限制與壓縮） |
| `mediapipe_vision` ^0.7.0 | 手機端 Interactive Segmenter（MagicTouch）；Google 官方，Android/iOS/Linux/macOS |
| `flutter_onnxruntime` ^1.10.0 | 手機端執行 TripoSR encoder／decoder ONNX（與 MobileSAM 備援）；可設定 providers；Android/iOS FP16 支援；Linux 可開發驗證 |
| `image` | isolate 內影像縮放、裁切、平滑、JPEG 編碼 |
| `path_provider` / `path` | 本機檔案目錄 |
| `sqflite` | 生成紀錄資料庫 |
| `shared_preferences` | 小型設定 |
| `uuid` | 紀錄 ID |
| `share_plus` | 分享／匯出 GLB |
| `model_viewer_plus` | 3D GLB 檢視（MVP）；升級路徑 `thermion_flutter` |
| 自寫模組 | `TripoSRService`、`TriplaneSampler`、`MeshExtractor`（marching cubes）、`GlbWriter`、座標換算工具 |
| 選配（熱路徑太慢時） | `ffi`／原生 C++ 或 Rust，用於降載 triplane 取樣／marching cubes |

- 不引入 `google_fonts` 線上抓取；字型直接打包。
- 不引入 HTTP client 到標準版；伴侶版才引入區網連線模組與權限。
- 注意：`mediapipe_vision` 首次建置需下載其 pinned native runtime（建置期網路）；App 執行期完全離線。
- 注意：`flutter_onnxruntime` 建置時會取得 ONNX Runtime 函式庫；Android 需 `proguard-rules.pro` 保留 `ai.onnxruntime.**`，iOS 最低 16.0；實機要檢查實際可用 providers 清單。

---

## 7. 專案目錄結構

```
take_a_shot_to_3d/
├── struct.md
├── pubspec.yaml
├── poc/
│   └── triposr_onnx/              # 桌機 POC 腳本、結果摘要、範例 GLB／預覽
│       ├── README.md
│       ├── run_poc.py
│       ├── preprocess.py
│       ├── convert_fp16.py
│       ├── quantize_int8.py
│       ├── render_utils.py
│       ├── bench_encoder.py
│       └── samples/
├── assets/
│   ├── models/                    # MagicTouch task + TripoSR ONNX
│   ├── fonts/
│   └── images/                    # 空狀態插圖等
├── android/ ios/                  # 平台設定（權限、minSdk、Info.plist）
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── router.dart
│   │   └── theme.dart
│   ├── core/
│   │   ├── constants.dart
│   │   ├── utils/image_geometry.dart   # BoxFit 座標換算（純函式）
│   │   └── utils/image_utils.dart
│   ├── data/
│   │   ├── db/app_database.dart
│   │   ├── models/generation_record.dart
│   │   └── repositories/generation_repository.dart
│   ├── ml/
│   │   ├── segmentation_service.dart
│   │   ├── mediapipe_segmentation_service.dart
│   │   ├── mobilesam_segmentation_service.dart   # 備援
│   │   ├── triposr_service.dart                  # encoder/decoder ONNX + providers
│   │   ├── triplane_sampler.dart                 # 3-plane bilinear sampling
│   │   ├── mesh_extractor.dart                   # decoder grid + marching cubes
│   │   ├── glb_writer.dart
│   │   ├── model_pipeline.dart
│   │   └── companion/                            # 僅 companion flavor
│   ├── features/
│   │   ├── capture/
│   │   ├── picker/
│   │   ├── generating/
│   │   ├── viewer/
│   │   ├── library/
│   │   └── settings/
│   └── shared/widgets/
└── test/
    ├── image_geometry_test.dart
    ├── triplane_sampler_test.dart
    ├── mesh_extractor_test.dart
    ├── glb_writer_test.dart
    └── generation_repository_test.dart
```

---

## 8. 視覺與互動方向

- **風格**：攝影棚感、深色為主；炭黑背景（約 `#0E0E10`）、暖色亮點（琥珀／奶油白）、柔和大圓角；Material 3 元件客製化而非預設樣式。
- **字體**：中文用 Noto Sans TC（打包），數字與英文標題可搭幾何感無襯線字。
- **拍攝頁**：全幅相機、極簡控制、圓形快門帶細微按壓動效、拍攝後照片縮放進場。
- **選取頁**：照片是主角；點擊 pin 有彈性動效與觸感；遮罩以柔和色塊＋細描邊呈現，而非高對比紅色。
- **生成中頁**：模糊底圖＋深色漸層；步驟清單逐步亮起，完成時 Hero 過場到檢視頁。
- **檢視頁**：全幅深色舞台，模型懸浮在柔和陰影上；底部半透明膠囊操作列；資訊用底部抽屜。
- **收藏庫**：2 欄卡片、交錯淡入、去背縮圖放在暖灰／漸層底；狀態徽章小而清楚。
- **動效**：頁面轉場與 Hero、按鈕回饋、pin 彈跳；尊重系統「減少動效」設定。
- **空狀態與錯誤**：都有插圖與下一步 CTA，不用純文字應付。

---

## 9. 平台與效能

- 目標平台：Android 與 iOS（手機為主）。
- 最低版本：iOS 16.0（`flutter_onnxruntime` 要求）、Android minSdk 24（Android 7.0；`model_viewer_plus` 要求）；Flutter 3.44+（`mediapipe_vision` 要求，本機 3.50 已滿足）。實際以 Android 8+／iPhone 8 之後為主力測試範圍。
- **桌機 POC 基準（僅供相對比較，不是手機承諾）**：
  - 環境：Linux、i7-1280P 20 threads、16 GB RAM、ONNX Runtime 1.32.0 CPU EE（GPU 未使用）。
  - FP16：模型 802.2 MiB；encoder 7.42 s；全流程 11.88 s；峰值 4505 MiB。
  - FP32：模型 1600.7 MiB；encoder 6.16 s；全流程 10.72 s；峰值 4524 MiB。
  - INT8 實驗：模型 413.7 MiB；encoder 3.58 s；全流程 7.63 s；峰值 2672 MiB。
  - encoder 執行緒擴展（FP16）：20 threads 7.66 s、8 threads 8.03 s、4 threads 9.84 s、2 threads 16.81 s；INT8：3.50 / 3.45 / 4.24 / 7.40 s。
- **實機須驗證（跨低／中／高階 Android 與舊／新 iPhone，先以旗艦為 gate）**：
  - 模型 session 冷啟／暖啟時間、encoder 延遲、triplane／decoder／marching cubes 分段耗時、峰值 RAM、發熱與重複執行穩定性。
  - providers 差異：iOS CoreML vs CPU；Android NNAPI vs XNNPACK vs CPU；確認 op 分區與 fallback。
  - 分割：encoder 初始化時間、每 stroke 延遲、遮罩品質（MagicTouch 對 MobileSAM）。
  - 網格／GLB：128³ 在手機上的耗時、檔案大小、model-viewer 流暢度；低階機降級策略（96／64 grid、INT8）。
  - App 安裝／下載大小與商店限制（主線資產約 833 MB）。
- 不承諾固定耗時；以上列為實機量測項目與驗收依據。
- 開發機現況：Linux、Flutter 3.50 / Dart 3.14 已就緒；**尚未安裝 Android SDK**、無 Xcode。可在 Linux 跑 Python POC、Flutter desktop ML／mesh／GLB 驗證；相機與行動 UI 需安裝 Android SDK 或 macOS + Xcode，Android／iOS 實機量測需要實體裝置。

---

## 10. 開發里程碑（確認後依序進行）

- **M0 — 腳手架與設計系統**
  - `flutter create`（android、ios）、主題、字型、路由、底部導覽、6 個畫面骨架與空狀態；建立模型資產下載／校驗腳本骨架。
  - 驗收：可在 Linux desktop／裝置啟動導覽，無任何網路權限。
- **M1 — 拍攝、匯入與點擊選取 UI**
  - 相機頁、相簿匯入、影像壓縮、`BoxFit.contain` 座標換算、pin 與遮罩疊圖 UI。
  - 驗收：座標換算單元測試通過；拍／選照片可進入 picker。
- **M2 — On-device 分割（MagicTouch 預設）與 TripoSR 前處理**
  - 導入 `mediapipe_vision`，打包 `interactive_segmentation.task`；stateful stroke 歷史、正／負筆畫、復原、遮罩疊圖；金標測試集 A/B MagicTouch vs MobileSAM。
  - 實作遮罩 → bbox 裁切置中 → 灰底 0.5 → 512×512 Lanczos；用 fixture 對照 POC `preprocess.py` 輸出。
  - 驗收：Android／iOS 中階機每 stroke 可互動更新；512 前處理像素／幾何測試通過；不連外網。
- **M3 — TripoSR ONNX 接入與實機效能 gate**
  - 打包單檔 `triposr_encoder_fp16_single.onnx` 與 `triposr_decoder_single.onnx`；用 `flutter_onnxruntime` 建立 session、設定 providers、跑 encoder 與小批次 decoder；先在 Linux 對照 POC 的 `scene_codes`。
  - 在真實 Android／iOS 裝置量測冷／暖啟、encoder 延遲、峰值 RAM；確認 CoreML／NNAPI／XNNPACK／CPU fallback。
  - 驗收（Go／No-Go）：至少一款旗艦 Android 與一款 iPhone 可穩定完成 encoder 且記憶體不 OOM；記錄實測數字；若 FP16 不達標，測試 INT8／grid 降級後再決策。
- **M4 — Triplane 取樣、Decoder、Marching Cubes 與 GLB**
  - Dart/native `TriplaneSampler`、分批 `TriplaneDecoder`、`MeshExtractor`（128³ marching cubes、法線、頂點色）、`GlbWriter`；與 Python POC 的 density／mesh fixture 比對。
  - 生成中頁接上進度與取消；輸出 GLB 至 generation 目錄。
  - 驗收：GLB 通過 glTF Validator 並在 model-viewer 正常顯示；mesh／GLB 單元測試通過；20–30 張實拍品質報告（FP16 對照 FP32／INT8）。
- **M5 — 檢視、收藏庫、設定與收尾**
  - `model_viewer_plus` 檢視頁、分享／刪除／編輯；收藏庫搜尋／最愛／排序；設定與資料管理；錯誤處理；動效與視覺打磨；發佈體積／資產包策略落地。
  - 驗收：飛航模式全流程可用；Release manifest 無 `INTERNET` 權限；中斷重啟狀態正確；主線 App 體積與下載策略確認。
- **M6 — 選配擴充（不阻塞 M0–M5）**
  1. **INT8 encoder 品質 A/B／低記憶體模式**：若實機 FP16 記憶體壓力過大，完成 20–30 張比較後決定是否提供 Android 低階方案。
  2. **TripoSR 伴侶 POC**：區網傳輸、配對、回傳 GLB（companion flavor）。
  3. **UV 貼圖烘焙／PBR 材質**：在頂點色 GLB 穩定後再評估。
  4. **原生加速**：若 Dart isolate 的 triplane 取樣／marching cubes 在手機太慢，改 C++／Rust FFI。
  5. `thermion_flutter` 原生檢視器。

---

## 11. 待確認事項（動工前）

1. **手機端目標範圍**：目前以「旗艦／高階 Android + iOS」為第一驗收對象；若必須涵蓋所有手機，請確認是否接受 INT8／較低 grid 作為低階 fallback，或接受伴侶版。實機記憶體數據尚未取得，不能先承諾全手機。
2. **800 MB 資產怎麼發佈**：隨 App 打包（安裝檔約 833 MB+，可能受商店下載限制影響）還是平台資產包／首次下載（需要網路，會與「標準版無 INTERNET」衝突，需另開 flavor）？
3. **目標平台順序與實機**：Android 優先或 iOS 優先？本機 Linux 沒有 Android SDK／Xcode，實機量測需要你提供裝置或安裝工具鏈。
4. **App 名稱與視覺主題**：是否採用「深色攝影棚 + 暖色亮點」方向？工作名稱先用 Take a Shot to 3D，正式名稱可再定。

---

## 12. 參考資料

- 本專案桌機 POC 與重現方式：`poc/triposr_onnx/README.md`
- [jc-builds/triposr-ios（Hugging Face）](https://huggingface.co/jc-builds/triposr-ios)
- [VAST-AI-Research/TripoSR（MIT）](https://github.com/VAST-AI-Research/TripoSR)
- [TripoSR — GTX 1650 / 4GB VRAM 社群設定與 mcubes CPU fallback](https://github.com/pvenil/AI-3d-gen-pipeline)
- [MediaPipe Interactive Segmenter 官方文件](https://developers.google.com/edge/mediapipe/solutions/vision/interactive_segmenter)
- [MediaPipe MagicTouch v2 模型卡（30.5MB int8）](https://huggingface.co/litert-community/MediaPipe-InteractiveSegmenter-MagicTouch)
- [MagicTouch v2 權重 Apache-2.0 官方確認 (issue #6400)](https://github.com/google-ai-edge/mediapipe/issues/6400)
- [mediapipe_vision — pub.dev（Google 官方 Flutter 套件 0.7.0）](https://pub.dev/packages/mediapipe_vision)
- [MobileSAM — GitHub（Apache-2.0）](https://github.com/ChaoningZhang/MobileSAM)
- [MobileSAM-ONNX — Hugging Face](https://huggingface.co/moonbox-dev/MobileSAM-ONNX)
- [EdgeSAM — GitHub（iPhone 14 38.7 FPS、S-Lab 非商用授權）](https://github.com/chongzhou96/EdgeSAM)
- [flutter_onnxruntime — pub.dev](https://pub.dev/packages/flutter_onnxruntime)
- [flutter_onnxruntime API Usage Guide](https://github.com/masicai/flutter_onnxruntime/blob/main/doc/api_usage.md)
- [ONNX Runtime — Deploy on mobile](https://onnxruntime.ai/docs/tutorials/mobile/)
- [ONNX Runtime — CoreML Execution Provider](https://onnxruntime.ai/docs/execution-providers/CoreML-ExecutionProvider.html)
- [ONNX Runtime — NNAPI Execution Provider](https://onnxruntime.ai/docs/execution-providers/NNAPI-ExecutionProvider.html)
- [model_viewer_plus — pub.dev](https://pub.dev/packages/model_viewer_plus)
- [thermion_flutter — pub.dev](https://pub.dev/packages/thermion_flutter)
- [SAM 3D Objects — GitHub (facebookresearch)](https://github.com/facebookresearch/sam-3d-objects)
- [SPAR3D — GitHub（low-VRAM 約 7GB）](https://github.com/Stability-AI/stable-point-aware-3d)
- [Apple SHARP — GitHub（2.4GB ONNX 生態、權重限制）](https://github.com/apple-aiml-research/ml-sharp)
- [TripoSplat WebGPU — 模型 6.47GB、M3 Max 驗證](https://github.com/ai3d-dev/TripoSplatWebGPU)
- [Lite-MCC：A Lightweight Model for Mobile-Based Single-Image 3D Reconstruction（2025）](https://koreascience.kr/article/JAKO202531457626755.page)
- [RealityKit Object Capture（iOS 17+、具 LiDAR 的 select 機型、多張照片）](https://developer.apple.com/documentation/realitykit/creating-3d-objects-from-photographs/)
- [MosaicEarth Capture Android（本地 SfM／MVS／3DGS，AGPL-3.0）](https://github.com/nsicart/MosaicEarth-Capture-Android)
- [MosaicEarth 裝置相容性（arm64、Android 8.1+/12+、最低 6GB RAM）](https://github.com/nsicart/MosaicEarth-Capture-Android/blob/main/docs/DEVICE_COMPATIBILITY.md)
