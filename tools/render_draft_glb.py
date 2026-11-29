"""Render the actual triangles of a vertex-coloured draft GLB without a GPU UI."""
import argparse
import json
from pathlib import Path
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont


def render(mesh, eye, size):
    forward = np.asarray(eye, dtype=float)
    forward /= np.linalg.norm(forward)
    right = np.cross([0, 1, 0], forward)
    right /= np.linalg.norm(right)
    up = np.cross(forward, right)
    vertices = mesh.vertices - mesh.bounds.mean(axis=0)
    points = np.column_stack((vertices @ right, -vertices @ up))
    bounds = np.array([points.min(0), points.max(0)])
    scale = min((size[0] - 50) / np.ptp(points[:, 0]), (size[1] - 100) / np.ptp(points[:, 1]))
    points = (points - bounds.mean(0)) * scale + np.array(size) / 2
    visual = mesh.visual.to_color() if mesh.visual.kind == "texture" else mesh.visual
    colours = visual.vertex_colors[:, :3]
    colour = colours[mesh.faces].mean(1)
    light = np.array([-.3, .8, .5]); light /= np.linalg.norm(light)
    shade = .55 + .45 * np.clip(mesh.face_normals @ light, 0, 1)
    colour = np.clip(colour * shade[:, None], 0, 255).astype(np.uint8)
    order = np.argsort((vertices @ forward)[mesh.faces].mean(1))
    image = Image.new("RGB", size, "#e4e4e4")
    draw = ImageDraw.Draw(image)
    for index in order:
        triangle = mesh.faces[index]
        draw.polygon([tuple(p) for p in points[triangle]], fill=tuple(colour[index]))
    return image


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("input", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    mesh = trimesh.load(args.input, force="mesh", process=False)
    if not len(mesh.faces) or not np.isfinite(mesh.vertices).all():
        raise ValueError("Invalid non-finite or empty mesh")
    args.output.mkdir(parents=True, exist_ok=True)
    views = [("front", [0, .25, 2]), ("side", [2, .25, 0]),
             ("back", [0, .25, -2]), ("three-quarter", [2, 1.1, 2])]
    sheet = Image.new("RGB", (1400, 1100), "white")
    font_path = "C:/Windows/Fonts/segoeui.ttf" if Path("C:/Windows/Fonts/segoeui.ttf").exists() else "DejaVuSans.ttf"
    font = ImageFont.truetype(font_path, 20)
    for i, (name, eye) in enumerate(views):
        image = render(mesh, eye, (700, 510))
        ImageDraw.Draw(image).text((15, 12), name + " (Y up)", fill="black", font=font)
        image.save(args.output / (name + ".png"))
        sheet.paste(image, ((i % 2) * 700, (i // 2) * 510))
    d = ImageDraw.Draw(sheet)
    audit_path = args.input.parent / "trial.json"
    audit = json.loads(audit_path.read_text()) if audit_path.exists() else {}
    d.text((15, 1030), "Actual GLB triangle render. Draft. " + ("Embedded diffuse texture." if mesh.visual.kind == "texture" else "Inferred vertex colours."), font=font, fill="black")
    d.text((15, 1060), "Units: " + audit.get("unit", "unverified") + ". Shape, dimensions and hidden surfaces unapproved. Untested on device.", font=font, fill="black")
    sheet.save(args.output / "review.png")
    print(args.output / "review.png")


if __name__ == "__main__":
    main()
