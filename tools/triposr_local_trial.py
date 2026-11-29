"""Run the official TripoSR model locally, with CPU surface extraction on Windows.

Produces a draft GLB with inferred vertex colours or an embedded diffuse atlas.
It does not certify geometry, generate normal/roughness maps, or publish assets.
"""
import argparse
import hashlib
import json
import subprocess
import sys
import time
import types
from pathlib import Path


def pad_texture_gutters(texture):
    """Bleed valid atlas colours into unused texels, preserving every valid texel."""
    import numpy as np
    from PIL import Image
    from scipy.ndimage import distance_transform_edt
    pixels = np.asarray(texture.convert("RGBA")).copy()
    empty = pixels[:, :, 3] == 0
    if empty.all():
        raise ValueError("The baked atlas contains no valid texels")
    if empty.any():
        nearest = distance_transform_edt(empty, return_distances=False, return_indices=True)
        pixels[empty] = pixels[nearest[0][empty], nearest[1][empty]]
    return Image.fromarray(pixels)


def surface_adapter(torch):
    """Match torchmcubes' reversed index convention used by upstream TripoSR."""
    from skimage.measure import marching_cubes

    module = types.ModuleType("torchmcubes")

    def extract(volume, threshold):
        import numpy as np
        vertices, faces, _, _ = marching_cubes(
            volume.detach().cpu().numpy(), level=threshold, gradient_direction="descent"
        )
        # MarchingCubeHelper reverses these axes again before normalizing.
        return (torch.from_numpy(np.ascontiguousarray(vertices[:, [2, 1, 0]])),
                torch.from_numpy(faces.astype(np.int64).copy()))

    module.marching_cubes = extract
    sys.modules["torchmcubes"] = module


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--model", default="stabilityai/TripoSR")
    parser.add_argument("--revision", help="Optional exact model revision; the official model has a tested default pin")
    parser.add_argument("--image", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--resolution", type=int, choices=[128, 192, 256], default=192)
    parser.add_argument("--check-adapter", action="store_true")
    parser.add_argument("--bake-texture", action="store_true")
    parser.add_argument("--yaw", type=float, default=0)
    parser.add_argument("--fit-width", type=float)
    parser.add_argument("--expected-depth", type=float)
    parser.add_argument("--expected-height", type=float)
    args = parser.parse_args()
    import math
    for value in [args.yaw, args.fit_width, args.expected_depth, args.expected_height]:
        if value is not None and not math.isfinite(value):
            parser.error("Geometry parameters must be finite")
    if any(v is not None and v <= 0 for v in [args.fit_width, args.expected_depth, args.expected_height]):
        parser.error("Dimensions must be positive")
    source = args.source.resolve()
    if not (source / "tsr/system.py").is_file():
        parser.error("--source must be a checkout of the official TripoSR source")
    sys.path.insert(0, str(source))
    import numpy as np
    import torch
    surface_adapter(torch)
    from tsr.models.isosurface import MarchingCubeHelper

    # An off-centre ellipsoid catches accidental axis swaps in the CPU adapter.
    helper = MarchingCubeHelper(32)
    centre = torch.tensor([.35, .50, .65])
    radii = torch.tensor([.15, .20, .10])
    field = (((helper.grid_vertices - centre) / radii) ** 2).sum(-1) - 1
    vertices, faces = helper(field)
    assert torch.allclose((vertices.amin(0) + vertices.amax(0)) / 2, centre, atol=.01)
    assert torch.allclose(vertices.amax(0) - vertices.amin(0), radii * 2, atol=.02)
    assert len(faces) > 0
    print("TRIPOSR_CPU_SURFACE_CHECK_PASSED", flush=True)
    if args.check_adapter:
        return
    if not args.image or not args.image.is_file() or not args.output:
        parser.error("--image and --output are required for generation")
    if args.output.exists():
        parser.error("Output already exists; preserve previous drafts and choose a new path")
    if not torch.cuda.is_available():
        parser.error("A working CUDA GPU is required for this local generation trial")
    import rembg
    from PIL import Image
    from tsr.system import TSR
    from tsr.utils import remove_background, resize_foreground
    started = time.monotonic()
    args.output.mkdir(parents=True)
    print("Removing background on CPU", flush=True)
    foreground = remove_background(Image.open(args.image), rembg.new_session(providers=["CPUExecutionProvider"]))
    foreground = resize_foreground(foreground, .85)
    foreground.save(args.output / "input-masked.png")
    rgba = np.asarray(foreground).astype(np.float32) / 255
    conditioning = Image.fromarray((255 * (rgba[:, :, :3] * rgba[:, :, 3:] + .5 * (1 - rgba[:, :, 3:]))).astype(np.uint8))
    conditioning.save(args.output / "input-conditioning.png")
    print("Loading official TripoSR weights on " + torch.cuda.get_device_name(0), flush=True)
    model_directory = Path(args.model)
    model_revision = None
    if not model_directory.is_dir():
        from huggingface_hub import hf_hub_download
        revision = args.revision or ("5b521936b01fbe1890f6f9baed0254ab6351c04a" if args.model == "stabilityai/TripoSR" else None)
        config = Path(hf_hub_download(args.model, "config.yaml", revision=revision))
        checkpoint = Path(hf_hub_download(args.model, "model.ckpt", revision=revision))
        model_directory = config.parent
        model_revision = model_directory.name
        if checkpoint.parent != model_directory:
            raise ValueError("Configuration and weights must come from the same model revision")
    with (model_directory / "model.ckpt").open("rb") as stream:
        weight_hash = hashlib.file_digest(stream, "sha256").hexdigest()
    model = TSR.from_pretrained(str(model_directory), config_name="config.yaml", weight_name="model.ckpt")
    model.renderer.set_chunk_size(8192)
    model = model.to("cuda:0").eval()
    print("Inferring geometry and vertex colours", flush=True)
    with torch.inference_mode():
        codes = model([conditioning], device="cuda:0")
        mesh = model.extract_mesh(codes, True, resolution=args.resolution)[0]
    if len(mesh.faces) == 0 or not np.isfinite(mesh.vertices).all():
        raise ValueError("Generation did not produce finite nonempty geometry")
    if args.bake_texture:
        print("Baking an embedded 2048px diffuse atlas from the inferred colour field", flush=True)
        import trimesh
        from tsr.bake_texture import make_atlas, rasterize_position_atlas
        atlas = make_atlas(mesh, 2048, 8)
        positions = rasterize_position_atlas(mesh, atlas["vmapping"], atlas["indices"], atlas["uvs"], 2048, 8)
        flat = positions.reshape(-1, 4)
        pixels = np.zeros_like(flat)
        active = np.flatnonzero(flat[:, 3] > 0)
        with torch.inference_mode():
            for offset in range(0, len(active), 8192):
                ids = active[offset:offset + 8192]
                points = torch.from_numpy(flat[ids, :3].copy()).to("cuda:0")
                pixels[ids, :3] = model.renderer.query_triplane(model.decoder, points, codes[0])["color"].cpu().numpy()
                pixels[ids, 3] = 1
        texture = Image.fromarray((pixels.reshape(2048, 2048, 4).clip(0, 1) * 255).astype(np.uint8)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        texture = pad_texture_gutters(texture)
        texture.save(args.output / "diffuse-atlas.png")
        material = trimesh.visual.material.PBRMaterial(baseColorTexture=texture, metallicFactor=0, roughnessFactor=1)
        mesh = trimesh.Trimesh(vertices=mesh.vertices[atlas["vmapping"]], faces=atlas["indices"],
                               vertex_normals=mesh.vertex_normals[atlas["vmapping"]], process=False,
                               visual=trimesh.visual.TextureVisuals(uv=atlas["uvs"], material=material))
    # Upstream cameras use Z up. GLB interchange uses Y up.
    mesh.apply_transform(np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1]], dtype=float))
    import trimesh
    mesh.apply_transform(trimesh.transformations.rotation_matrix(math.radians(args.yaw), [0, 1, 0]))
    raw_extents = mesh.extents.copy()
    factor = 1.0
    if args.fit_width:
        factor = args.fit_width / mesh.extents[0]
        mesh.apply_scale(factor)
        mesh.apply_translation([-mesh.bounds[:, 0].mean(), -mesh.bounds[0, 1], -mesh.bounds[:, 2].mean()])
    mesh.fix_normals()
    destination = args.output / "draft.glb"
    mesh.export(destination)
    revision = subprocess.run(["git", "rev-parse", "HEAD"], cwd=source, capture_output=True, text=True, check=True).stdout.strip()
    audit = {
        "status": "draft_requires_visual_dimension_and_device_review", "deviceTested": False,
        "model": args.model, "sourceRevision": revision, "surfaceExtraction": "scikit-image CPU adapter",
        "modelRevision": model_revision, "checkpointSha256": weight_hash,
        "torchVersion": torch.__version__, "cudaDevice": torch.cuda.get_device_name(0),
        "sourceImageSha256": hashlib.sha256(args.image.read_bytes()).hexdigest(),
        "glbSha256": hashlib.sha256(destination.read_bytes()).hexdigest(),
        "triangles": len(mesh.faces), "vertices": len(mesh.vertices),
        "rawExtentsXYZ": raw_extents.tolist(), "actualExtentsXYZ": mesh.extents.tolist(),
        "uniformScale": factor, "yawDegrees": args.yaw,
        "dimensionCheckPassed": bool(args.fit_width and args.expected_depth and args.expected_height and
            abs(mesh.extents[2] - args.expected_depth) <= .005 and abs(mesh.extents[1] - args.expected_height) <= .005),
        "expectedDimensions": {"width": args.fit_width, "depth": args.expected_depth, "height": args.expected_height},
        "unit": "m" if args.fit_width else "unscaled_model_units", "upAxis": "Y",
        "materials": "embedded inferred diffuse atlas; no normal/roughness maps" if args.bake_texture else "inferred vertex colours; no PBR texture atlas",
        "textureGutterBleed": args.bake_texture,
        "elapsedSeconds": round(time.monotonic() - started, 2),
    }
    (args.output / "trial.json").write_text(json.dumps(audit, indent=2), encoding="utf-8")
    print(json.dumps(audit, indent=2), flush=True)


if __name__ == "__main__":
    main()
