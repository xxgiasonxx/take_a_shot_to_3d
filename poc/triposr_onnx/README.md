# TripoSR FP16 ONNX POC（Linux 桌機）

狀態：2026-12-21。這是 `huggingface.co/jc-builds/triposr-ios` 路線的桌機端可行性 POC：用它的 ONNX encoder ＋ decoder，補上 repo 沒公開的 triplane 取樣、NeRF decoder 查詢與 marching cubes，從單張去背照片產出真正的 3D GLB。

> 這份是桌機 POC；**尚未在任何 Android／iOS 實機上量測**。桌機 CPU 數字不能當手機延遲或手機峰值 RAM 使用。

## 已驗證結果

- FP16 encoder 產出大小：**802.2 MiB**（外部權重版 841,201,635 bytes；單檔版 841,161,736 bytes）。和評估表的「約 800 MB」一致。
- 手機封裝建議用**單檔版**（`convert_fp16.py --single-file`；841,161,736 bytes，<2GB protobuf 上限），避免 Flutter asset 無法載入伴隨的 `.onnx.data`；已用 ORT 載入並跑過（load 1.79 s、run 8.05 s、峰值 4.2 GB）。decoder 單檔僅 221,134 bytes。
- 完整管線可跑：FP16 encoder → triplane 三平面 bilinear 取樣 → decoder ONNX → density grid → marching cubes → 頂點色 → GLB。兩個範例皆為 watertight：
  - 沙灘狗（128³）：11,428 頂點／22,856 面，GLB 458,092 bytes，四視角可辨識出坐姿、頭、垂耳、頸圈、四肢、尾巴。
  - 沙灘狗（256³，高解析度選項）：47,005 頂點／94,010 面，GLB 1,881,176 bytes，watertight；桌機全流程兩次實測 42.9 s／61.5 s、峰值約 4.6 GB。
  - 牛油果（128³）：9,994 頂點／19,984 面，GLB 400,684 bytes。
- **座標方向**：TripoSR 原始輸出的座標系不是 glTF 的 Y-up；匯出前必須套用 upstream `tsr.utils.to_gradio_3d_orientation`（先 `Rx(-90°)` 再 `Ry(+90°)`，即 `(x,y,z) → (-y, z, -x)`），否則在 glTF viewer 會上下顛倒。`run_poc.py` 的 `to_gltf_orientation()` 已實作，所有範例 GLB 與預覽圖已用修正後方向重新產生。
- 互動檢視：`viewer.html` 是離線自包含 WebGL 頁面，內嵌三個 GLB（狗 128³／256³、牛油果），可拖曳旋轉、滾輪縮放；由 `build_viewer.py` 產生。
- FP16 品質幾乎等於 FP32：
  - triplane 相對 RMSE 0.057%，cosine 1.0000
  - 128³ 密度體積佔用 IoU **0.99923**（僅 25 個 voxel 不同）
  - mesh 頂點 11,428 vs 11,434、面 22,856 vs 22,868，兩者都 watertight
- 動態 INT8 量化（額外測試）：模型 **413.7 MiB**、峰值 RSS 較低、桌機 CPU 較快；但 triplane 相對 RMSE 9.43%（cosine 0.9956）、佔用 IoU 0.952，數值差異明顯，外觀在 128³ 預覽仍接近。要採用作手機低記憶體方案前需做 20–30 張品質驗收。

## 量測環境

- Linux，Intel i7-1280P（20 threads），16 GB RAM；GTX 1650 4 GB 未使用（全程 ONNX Runtime CPUExecutionProvider）。
- Python 3.12.13、ONNX Runtime 1.32.0、onnx 1.24.0、onnxconverter-common 1.16.0。
- 前處理在桌機用 `rembg`（bria-rmbg）作為 MagicTouch 的替代品；手機版將換成 MediaPipe MagicTouch v2，`rembg` 不進 App。

## 桌機實測數字

全部使用同一張 512×512 灰底輸入，輸出模型與設定相同（grid 128³、radius 0.87、density threshold 25、decoder chunk 131,072）。

| Encoder 變體 | 模型總大小 | Encoder run（20 threads） | 全流程 compute | 峰值 RSS（全流程） | 品質 vs FP32 |
|---|---:|---:|---:|---:|---|
| FP32 原版 | 1600.7 MiB | 6.16 s | 10.72 s | 4524 MiB | baseline |
| **FP16（主線）** | **802.2 MiB** | **7.42 s** | **11.88 s** | **4505 MiB** | triplane RMSE 0.057%、IoU 0.99923 |
| INT8 dynamic（實驗） | 413.7 MiB | 3.58 s | 7.63 s | 2672 MiB | triplane RMSE 9.43%、IoU 0.952 |

- 「全流程 compute」= 載入後 encoder ＋ 128³ 密度查詢與 decoder（約 3.4–3.8 s）＋ marching cubes ＋ 頂點色 ＋ GLB 匯出 ＋ 預覽圖；不含 session 載入（約 1.5–3 s）。
- FP16 encoder 執行緒擴展（encoder-only，ORT CPU）：20 threads 7.66 s、8 threads 8.03 s、4 threads 9.84 s、2 threads 16.81 s；INT8：3.50 / 3.45 / 4.24 / 7.40 s。
- 峰值 RSS 包含 Python、ONNX Runtime、權重與 activations；encoder-only 新 process 峰值約 4.0–4.2 GB（FP16／FP32）、2.6 GB（INT8）。關閉 arena／graph optimization 對峰值幫助有限（仍約 3.6–3.9 GB）。
- **重要反直覺結果**：在沒有原生 FP16 CPU kernel 的 x86 ONNX Runtime 上，FP16 反而比 FP32 慢，且出現 `InstanceNormalization` 缺 CPU kernel 的 fallback 警告。FP16 的優勢必須在手機的 CoreML／NNAPI／NPU 路徑實測，不能從桌機 CPU 推論。
- 「旗艦機 2–5 秒」在本次 POC 沒有被驗證；repo 的 `<0.5s` 是 A100 數字。手機端延遲、冷啟、峰值 RAM、EP 分割行為全部待實機量測。

## 檔案

- `preprocess.py`：rembg 去背 → bbox 裁切／置中 → 約 85% 填滿 → 灰底 0.5 → 512×512 Lanczos。
- `convert_fp16.py`：用 onnxconverter-common 轉 FP16（keep_io_types=True），輸出外部權重 `.onnx.data`。
- `quantize_int8.py`：動態 INT8 量化（額外實驗）。
- `run_poc.py`：encoder → triplane 取樣 → decoder → density grid → marching cubes → 頂點色 → glTF Y-up 方向修正 → GLB。
- `build_viewer.py`／`viewer.html`：把範例 GLB 內嵌成離線互動 3D 檢視頁。
- `render_utils.py`：PIL 軟體渲染四視角預覽。
- `bench_encoder.py`：encoder-only 延遲與峰值 RSS。
- `samples/`：範例輸入、GLB、預覽圖（模型權重不進版控，放在 `.cache/`）。

## 重現方式

```bash
# 1. 建環境（本機用 uv；Python 3.12）
uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python -r poc/triposr_onnx/requirements.txt

# 2. 下載 jc-builds 的 ONNX（放進 .cache/models）
BASE=https://huggingface.co/jc-builds/triposr-ios/resolve/main
mkdir -p poc/triposr_onnx/.cache/models
curl -L "$BASE/triposr_encoder.onnx"      -o poc/triposr_onnx/.cache/models/triposr_encoder.onnx
curl -L "$BASE/triposr_encoder.onnx.data" -o poc/triposr_onnx/.cache/models/triposr_encoder.onnx.data
curl -L "$BASE/triposr_decoder.onnx"      -o poc/triposr_onnx/.cache/models/triposr_decoder.onnx
curl -L "$BASE/triposr_decoder.onnx.data" -o poc/triposr_onnx/.cache/models/triposr_decoder.onnx.data

# 3. 轉 FP16
.venv/bin/python poc/triposr_onnx/convert_fp16.py \
  poc/triposr_onnx/.cache/models/triposr_encoder.onnx \
  poc/triposr_onnx/.cache/models/triposr_encoder_fp16.onnx

# 4. 前處理（桌機 rembg 替代版）與推論；原始照片 → 512 灰底
.venv/bin/python poc/triposr_onnx/preprocess.py \
  poc/triposr_onnx/samples/beach_dog_original.jpg \
  poc/triposr_onnx/.cache/sample_input_512.png
.venv/bin/python poc/triposr_onnx/run_poc.py \
  --image poc/triposr_onnx/.cache/sample_input_512.png \
  --tag fp16 --grid 128

# 高解析度版（256³）與互動檢視頁
.venv/bin/python poc/triposr_onnx/run_poc.py \
  --image poc/triposr_onnx/.cache/sample_input_512.png \
  --tag fp16_res256 --grid 256
.venv/bin/python poc/triposr_onnx/build_viewer.py \
  --out poc/triposr_onnx/viewer.html
```

`run_poc.py` 預設從 `poc/triposr_onnx/.cache/models/` 讀模型、輸出到 `poc/triposr_onnx/out/`。若 `TMPDIR` 指向空間不足的 tmpfs（本機 `/tmp` 只有 7.7 GB），下載或量化大檔時請把 `TMPDIR` 指到工作區。

## 與 TripoSR 官方演算法的對齊點

- 輸入：`[1,3,512,512]` float32，RGB / 255，灰底 RGB 0.5；encoder 輸出 `scene_codes (1,3,40,64,64)`，即 3 張 40 通道 64×64 triplane。
- 取樣座標半徑 `0.87`；位置正規化到 `[-1,1]`；三平面順序 `(x,y)`、`(x,z)`、`(y,z)`，bilinear、`align_corners=False`、zero padding，輸出 120 通道餵 decoder。
- decoder 輸入 `triplane_features [batch, num_points, 120]`，輸出 `density_rgb [batch, num_points, 4]`：channel 0 為 raw density、1–3 為 raw RGB。
- 密度 `exp(raw_density - 1.0)`；marching cubes 等值面 `25.0`；頂點色 `sigmoid(raw_rgb)`。
- 匯出 glTF／GLB 前套用 upstream `to_gradio_3d_orientation`：`(x,y,z) → (-y, z, -x)`（`Rx(-90°)` 後 `Ry(+90°)`），把 TripoSR 原始座標轉成 glTF Y-up。
- 官方 `extract_mesh` 的內容來自 `VAST-AI-Research/TripoSR` `tsr/system.py`／`tsr/models/nerf_renderer.py`／`tsr/models/isosurface.py`／`tsr/utils.py`，解碼、網格與方向邏輯已按此對齊。

## 下一步（手機端）

1. 把 encoder session 接進 Flutter（`flutter_onnxruntime` 1.10.0，可設定 providers；Android/iOS 標示支援 FP16），在實際 Android／iOS 裝置量測 CPU／XNNPACK／NNAPI／CoreML 的冷啟、暖啟延遲、峰值 RAM 與分區情況。
2. 把 triplane 取樣、decoder 批次查詢與 marching cubes 移到 Dart isolate／原生 C++（手機端不能依賴 Python skimage；128³ grid 查詢在桌機已佔約 3.4–3.8 秒）。
3. 先做記憶體閘門：桌機 ORT CPU 峰值已約 4.5 GB（FP16）；6 GB／8 GB 手機很可能 OOM。若目標是中階手機，需同時評估 INT8（414 MiB、桌機峰值 2.67 GB）並做外觀 A/B。
4. 模型 802 MiB（FP16）會讓 App 體積暴增；確定用隨包打包或分開下載（標準版不下載的前提下，只能隨包/平台資產包），再決定發佈策略。

## 參考

- [jc-builds/triposr-ios（Hugging Face）](https://huggingface.co/jc-builds/triposr-ios)
- [VAST-AI-Research/TripoSR（MIT）](https://github.com/VAST-AI-Research/TripoSR)
- [flutter_onnxruntime（pub.dev）](https://pub.dev/packages/flutter_onnxruntime)
- [ONNX Runtime — Deploy on mobile](https://onnxruntime.ai/docs/tutorials/mobile/)
- [ONNX Runtime — CoreML Execution Provider](https://onnxruntime.ai/docs/execution-providers/CoreML-ExecutionProvider.html)
- [ONNX Runtime — NNAPI Execution Provider](https://onnxruntime.ai/docs/execution-providers/NNAPI-ExecutionProvider.html)
