#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

MODE="${1:-int8}"
MODELS_DIR="poc/triposr_onnx/.cache/models"
PACKAGE="com.takeashot.take_a_shot_to_3d"
REMOTE="/sdcard/Android/data/${PACKAGE}/files/models"
ADB="${ADB:-adb}"

if [ ! -f "${MODELS_DIR}/triposr_decoder_single.onnx" ]; then
  echo "找不到模型：${MODELS_DIR}/triposr_decoder_single.onnx" >&2
  exit 1
fi

if [ ! -f "${MODELS_DIR}/u2netp.onnx" ]; then
  echo "找不到前景分割模型：${MODELS_DIR}/u2netp.onnx" >&2
  echo "請下載：https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx" >&2
  exit 1
fi

"${ADB}" wait-for-device
"${ADB}" shell mkdir -p "${REMOTE}"
"${ADB}" push "${MODELS_DIR}/triposr_decoder_single.onnx" "${REMOTE}/"
"${ADB}" push "${MODELS_DIR}/u2netp.onnx" "${REMOTE}/"

case "${MODE}" in
  fp16)
    "${ADB}" push "${MODELS_DIR}/triposr_encoder_fp16_single.onnx" "${REMOTE}/"
    ;;
  int8)
    if [ -f "${MODELS_DIR}/triposr_encoder_int8_single.onnx" ]; then
      "${ADB}" push "${MODELS_DIR}/triposr_encoder_int8_single.onnx" "${REMOTE}/"
    else
      "${ADB}" push "${MODELS_DIR}/triposr_encoder_int8.onnx" "${REMOTE}/"
      if [ -f "${MODELS_DIR}/triposr_encoder_int8.onnx.data" ]; then
        "${ADB}" push "${MODELS_DIR}/triposr_encoder_int8.onnx.data" "${REMOTE}/"
      fi
    fi
    ;;
  *)
    echo "用法：$0 [fp16|int8]" >&2
    exit 2
    ;;
esac

echo "已推送 ${MODE} 模型到 ${REMOTE}"
