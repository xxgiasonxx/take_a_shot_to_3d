import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


def rgba_from_image(image: Image.Image, use_rembg: bool) -> Image.Image:
    if use_rembg:
        from rembg import remove

        return remove(image.convert("RGB")).convert("RGBA")
    return image.convert("RGBA")


def foreground_to_gray_rgba(image: Image.Image, ratio: float = 0.85, pad_pct: float = 0.03) -> Image.Image:
    rgba = np.asarray(image.convert("RGBA")).copy()
    alpha = rgba[..., 3] > 0
    ys, xs = np.where(alpha)
    if ys.size == 0:
        raise ValueError("empty foreground mask")
    y1, y2, x1, x2 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    fg = rgba[y1:y2, x1:x2]

    side = max(fg.shape[0], fg.shape[1])
    square = np.zeros((side, side, 4), dtype=rgba.dtype)
    y0 = (side - fg.shape[0]) // 2
    x0 = (side - fg.shape[1]) // 2
    square[y0 : y0 + fg.shape[0], x0 : x0 + fg.shape[1]] = fg

    # ratio is the fraction of the output occupied by the tight square; add a bit of padding.
    ratio = min(ratio, 1.0 - 2 * pad_pct)
    new_side = int(round(side / ratio))
    new_side = max(new_side, side + 2)
    padded = np.zeros((new_side, new_side, 4), dtype=rgba.dtype)
    y0 = (new_side - side) // 2
    x0 = (new_side - side) // 2
    padded[y0 : y0 + side, x0 : x0 + side] = square

    a = padded[..., 3:4].astype(np.float32) / 255.0
    rgb = padded[..., :3].astype(np.float32) / 255.0
    gray = np.full_like(rgb, 0.5)
    comp = rgb * a + gray * (1.0 - a)
    out = np.clip(comp * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(out)


def preprocess(image_path: str, out_path: str, use_rembg: bool = True, ratio: float = 0.85) -> None:
    image = Image.open(image_path).convert("RGB")
    if use_rembg:
        image = rgba_from_image(image, use_rembg=True)
    elif image.mode != "RGBA":
        image = image.convert("RGBA")
    comp = foreground_to_gray_rgba(image, ratio=ratio)
    comp = comp.resize((512, 512), Image.Resampling.LANCZOS)
    comp.save(out_path)
    print(f"saved {out_path} ({comp.size})")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("image")
    parser.add_argument("out")
    parser.add_argument("--no-rembg", action="store_true", help="input must be RGBA already")
    parser.add_argument("--ratio", type=float, default=0.85)
    args = parser.parse_args()
    preprocess(args.image, args.out, use_rembg=not args.no_rembg, ratio=args.ratio)
