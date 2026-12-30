import argparse
import resource
import time
from pathlib import Path

import numpy as np
import onnxruntime as ort
import trimesh
from PIL import Image
from skimage import measure

from render_utils import render_contact_sheet

RADIUS = 0.87
THRESHOLD = 25.0


def make_session(path: str, threads: int, optimize: bool = True) -> ort.InferenceSession:
    so = ort.SessionOptions()
    so.intra_op_num_threads = threads
    so.inter_op_num_threads = 1
    if optimize:
        so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    return ort.InferenceSession(path, sess_options=so, providers=["CPUExecutionProvider"])


def sample_plane(plane: np.ndarray, gx: np.ndarray, gy: np.ndarray) -> np.ndarray:
    c, h, w = plane.shape
    px = (np.clip(gx, -1.0, 1.0) + 1.0) * (w / 2.0) - 0.5
    py = (np.clip(gy, -1.0, 1.0) + 1.0) * (h / 2.0) - 0.5
    x0 = np.floor(px).astype(np.int64)
    y0 = np.floor(py).astype(np.int64)
    fx = (px - x0).astype(np.float32)[:, None]
    fy = (py - y0).astype(np.float32)[:, None]
    padded = np.pad(plane.transpose(1, 2, 0), ((1, 1), (1, 1), (0, 0)), mode="constant")
    xa, xb = x0 + 1, x0 + 2
    ya, yb = y0 + 1, y0 + 2
    v00 = padded[ya, xa, :]
    v10 = padded[ya, xb, :]
    v01 = padded[yb, xa, :]
    v11 = padded[yb, xb, :]
    return (1.0 - fx) * (1.0 - fy) * v00 + fx * (1.0 - fy) * v10 + (1.0 - fx) * fy * v01 + fx * fy * v11


def sample_features(triplanes: np.ndarray, x: np.ndarray, y: np.ndarray, z: np.ndarray) -> np.ndarray:
    f0 = sample_plane(triplanes[0], x, y)
    f1 = sample_plane(triplanes[1], x, z)
    f2 = sample_plane(triplanes[2], y, z)
    return np.concatenate([f0, f1, f2], axis=1).astype(np.float32)


def run_decoder(decoder: ort.InferenceSession, feats: np.ndarray) -> np.ndarray:
    return decoder.run(None, {"triplane_features": feats[None, ...]})[0][0]


def sigmoid(x: np.ndarray) -> np.ndarray:
    return 1.0 / (1.0 + np.exp(-np.clip(x, -50.0, 50.0)))


def to_gltf_orientation(vertices: np.ndarray) -> np.ndarray:
    # Matches upstream tsr.utils.to_gradio_3d_orientation: Rx(-90 deg) then Ry(+90 deg)
    return np.stack([-vertices[:, 1], vertices[:, 2], -vertices[:, 0]], axis=1).astype(np.float32)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--models", default="poc/triposr_onnx/.cache/models")
    parser.add_argument("--encoder", default="triposr_encoder_fp16.onnx")
    parser.add_argument("--decoder", default="triposr_decoder.onnx")
    parser.add_argument("--image", default="poc/triposr_onnx/.cache/sample_input_512.png")
    parser.add_argument("--out", default="poc/triposr_onnx/out")
    parser.add_argument("--tag", default="fp16")
    parser.add_argument("--grid", type=int, default=128)
    parser.add_argument("--chunk", type=int, default=131072)
    parser.add_argument("--threads", type=int, default=20)
    parser.add_argument("--threshold", type=float, default=THRESHOLD)
    args = parser.parse_args()

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    models = Path(args.models)

    timings = {}

    image = Image.open(args.image).convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
    input_array = (np.asarray(image).astype(np.float32) / 255.0).transpose(2, 0, 1)[None, ...]

    t = time.time()
    encoder = make_session(str(models / args.encoder), args.threads)
    timings["load_encoder"] = time.time() - t
    t = time.time()
    scene_codes = encoder.run(None, {"input_image": input_array})[0]
    timings["run_encoder"] = time.time() - t
    scene_codes = scene_codes.astype(np.float32)
    triplanes = scene_codes[0]
    print(f"encoder output {scene_codes.shape} min={scene_codes.min():.4f} max={scene_codes.max():.4f}")
    np.save(out_dir / f"scene_codes_{args.tag}.npy", scene_codes)

    decoder = make_session(str(models / args.decoder), args.threads)
    n = args.grid
    coords = np.linspace(-1.0, 1.0, n, dtype=np.float32)
    total = n * n * n
    volume = np.empty((n, n, n), dtype=np.float32)

    t = time.time()
    for start in range(0, total, args.chunk):
        flat = np.arange(start, min(start + args.chunk, total), dtype=np.int64)
        ix = flat // (n * n)
        rem = flat % (n * n)
        iy = rem // n
        iz = rem % n
        feats = sample_features(triplanes, coords[ix], coords[iy], coords[iz])
        raw = run_decoder(decoder, feats)
        volume[ix, iy, iz] = np.exp(np.clip(raw[:, 0] - 1.0, -50.0, 50.0))
        print(f"density {min(start + args.chunk, total)}/{total}", flush=True)
    timings["density_grid"] = time.time() - t
    print(f"density min={volume.min():.4f} max={volume.max():.4f} >threshold={(volume > args.threshold).mean():.6f}")
    np.save(out_dir / f"density_{args.tag}_res{n}.npy", volume)

    t = time.time()
    if volume.max() < args.threshold:
        raise RuntimeError(f"density max {volume.max()} below threshold {args.threshold}")
    spacing = 2.0 * RADIUS / (n - 1)
    verts_idx, faces, normals, values = measure.marching_cubes(volume, level=args.threshold, spacing=(spacing,) * 3)
    vertices = (verts_idx - RADIUS).astype(np.float32)
    faces = faces.astype(np.int64)
    timings["marching_cubes"] = time.time() - t
    print(f"mesh vertices={len(vertices)} faces={len(faces)}")

    t = time.time()
    normalized = vertices / RADIUS
    colors_raw = np.empty((len(vertices), 3), dtype=np.float32)
    for start in range(0, len(vertices), args.chunk):
        end = min(start + args.chunk, len(vertices))
        feats = sample_features(triplanes, normalized[start:end, 0], normalized[start:end, 1], normalized[start:end, 2])
        raw = run_decoder(decoder, feats)
        colors_raw[start:end] = raw[:, 1:4]
    colors = sigmoid(colors_raw)
    timings["vertex_colors"] = time.time() - t

    t = time.time()
    gltf_vertices = to_gltf_orientation(vertices)
    mesh = trimesh.Trimesh(vertices=gltf_vertices, faces=faces, process=False)
    trimesh.repair.fix_normals(mesh)
    rgba = np.concatenate([np.clip(colors * 255.0, 0, 255).astype(np.uint8), np.full((len(colors), 1), 255, dtype=np.uint8)], axis=1)
    mesh.visual.vertex_colors = rgba
    glb_path = out_dir / f"mesh_{args.tag}_res{n}.glb"
    mesh.export(glb_path)
    timings["export"] = time.time() - t
    print(f"mesh watertight={mesh.is_watertight} winding={mesh.is_winding_consistent} bounds={mesh.bounds.tolist()} glb={glb_path} ({glb_path.stat().st_size:,} bytes)")

    t = time.time()
    render_contact_sheet(gltf_vertices, faces, colors, str(out_dir / f"preview_{args.tag}_res{n}.png"))
    timings["render_preview"] = time.time() - t

    print("timings:")
    for k, v in timings.items():
        print(f"  {k}: {v:.2f}s")
    total_time = sum(v for k, v in timings.items() if k != "load_encoder")
    print(f"compute_total: {total_time:.2f}s")
    print(f"peak_rss: {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0:.0f} MiB")


if __name__ == "__main__":
    main()
