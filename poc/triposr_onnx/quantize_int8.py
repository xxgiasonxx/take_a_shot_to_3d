import argparse
import os
import time

from onnxruntime.quantization import QuantType, quantize_dynamic


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("src")
    parser.add_argument("dst")
    parser.add_argument("--per-channel", action="store_true")
    args = parser.parse_args()

    t = time.time()
    quantize_dynamic(
        model_input=args.src,
        model_output=args.dst,
        weight_type=QuantType.QInt8,
        per_channel=args.per_channel,
        use_external_data_format=True,
    )
    elapsed = time.time() - t
    sizes = {}
    for path in (args.dst, args.dst + ".data"):
        if os.path.exists(path):
            sizes[path] = os.path.getsize(path)
    total = sum(sizes.values())
    print(f"quantized in {elapsed:.1f}s")
    for path, size in sizes.items():
        print(f"  {path}: {size:,} bytes")
    print(f"  total: {total:,} bytes ({total / 1024 / 1024:.1f} MiB)")


if __name__ == "__main__":
    main()
