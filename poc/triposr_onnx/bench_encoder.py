import argparse
import resource
import time

import numpy as np
import onnxruntime as ort
from PIL import Image


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", default="poc/triposr_onnx/.cache/models/triposr_encoder_fp16.onnx")
    parser.add_argument("--image", default="poc/triposr_onnx/.cache/sample_input_512.png")
    parser.add_argument("--threads", type=int, default=20)
    parser.add_argument("--runs", type=int, default=2)
    args = parser.parse_args()

    image = Image.open(args.image).convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
    x = (np.asarray(image).astype(np.float32) / 255.0).transpose(2, 0, 1)[None, ...]

    so = ort.SessionOptions()
    so.intra_op_num_threads = args.threads
    so.inter_op_num_threads = 1
    so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL

    t = time.time()
    sess = ort.InferenceSession(args.model, sess_options=so, providers=["CPUExecutionProvider"])
    load_s = time.time() - t

    times = []
    for i in range(args.runs):
        t = time.time()
        out = sess.run(None, {"input_image": x})[0]
        times.append(time.time() - t)
        print(f"run {i + 1}: {times[-1]:.3f}s out={out.shape} finite={np.isfinite(out).all()}", flush=True)

    peak_mb = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0
    print(f"threads={args.threads} load={load_s:.2f}s mean_run={sum(times) / len(times):.2f}s peak_rss={peak_mb:.0f}MiB")


if __name__ == "__main__":
    main()
