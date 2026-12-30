import argparse
import os
import time
import warnings

import onnx
from onnxconverter_common import float16


def convert(src: str, dst: str, keep_io_types: bool, single_file: bool) -> None:
    warnings.filterwarnings("ignore", category=UserWarning)
    print(f"loading {src}", flush=True)
    t = time.time()
    model = onnx.load(src)
    print(f"loaded in {time.time() - t:.2f}s", flush=True)

    t = time.time()
    model_fp16 = float16.convert_float_to_float16(
        model,
        keep_io_types=keep_io_types,
        disable_shape_infer=True,
    )
    print(f"converted in {time.time() - t:.2f}s", flush=True)

    t = time.time()
    if single_file:
        onnx.save_model(model_fp16, dst)
        print(f"saved in {time.time() - t:.2f}s", flush=True)
        total = os.path.getsize(dst)
        print(f"single file: {total:,} bytes ({total / 1024 / 1024:.1f} MiB)")
    else:
        data_name = os.path.basename(dst) + ".data"
        onnx.save_model(
            model_fp16,
            dst,
            save_as_external_data=True,
            all_tensors_to_one_file=True,
            location=data_name,
            size_threshold=1024,
            convert_attribute=False,
        )
        print(f"saved in {time.time() - t:.2f}s", flush=True)
        total = os.path.getsize(dst) + os.path.getsize(dst + ".data")
        print(f"graph: {os.path.getsize(dst):,} bytes")
        print(f"data:  {os.path.getsize(dst + '.data'):,} bytes")
        print(f"total: {total:,} bytes ({total / 1024 / 1024:.1f} MiB)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("src")
    parser.add_argument("dst")
    parser.add_argument("--pure-fp16-io", action="store_true")
    parser.add_argument("--single-file", action="store_true", help="store all weights in the .onnx file (preferred for Flutter assets)")
    args = parser.parse_args()
    convert(args.src, args.dst, keep_io_types=not args.pure_fp16_io, single_file=args.single_file)
