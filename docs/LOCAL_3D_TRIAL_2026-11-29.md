# Local TripoSR furniture trials, 2026-11-29

## Observed result

Actual local generation succeeded on an RTX 4090 with 24 GB VRAM, Python 3.11.16 and torch 2.6.0+cu124. No paid inference provider was used. Official TripoSR source revision: 107cefdc244c39106fa830359024f6a2f1c78871. Official model checkpoint revision recorded by the downloaded cache: 5b521936b01fbe1890f6f9baed0254ab6351c04a. Model/code licences are MIT.

Two source photos per product were compared. All outputs remain unapproved drafts. The selected sofa used the front reference (10-14-00003-11.jpg); the selected chair used the three-quarter reference (06-14-00005-2.jpg). The front-reference chair had closer dimensions but lost its armrests and introduced visible surface errors, so it was rejected as the preferred visual draft.

| Trial | Triangles | Width m | Depth m | Height m | Assessment |
| --- | ---: | ---: | ---: | ---: | --- |
| Sofa three-quarter, 256 grid | 116014 | 2.100 | 1.584 | 1.043 | Too deep |
| Sofa front, 256 grid | 96620 | 2.100 | 0.876 | 1.086 | Preferred draft, still fails dimensions |
| Chair three-quarter, 192 grid | 46196 | 0.840 | 0.778 | 0.790 | Preferred visual draft, too short/shallow |
| Chair front, 192 grid | 93912 | 0.840 | 0.835 | 0.987 | Rejected as preferred visual draft: armrests missing |

Published target sofa: 2.10 x 1.03 x 1.00 m; chair: 0.84 x 0.95 x 0.94 m (width, depth, height). Width fitting is uniform scale only. No independent depth/height stretching was used. None passed the 5 mm dimension gate. Existing dimensioned demo assets were not replaced.

## Source and validation

- tools/triposr_local_trial.py loads the official model on CUDA. A scikit-image CPU marching-cubes adapter avoids compiling torchmcubes on Windows. The adapter is checked against upstream MarchingCubeHelper with an off-centre ellipsoid having unequal radii; incorrect axis swaps fail the check.
- An optional 2048px diffuse atlas is baked from the inferred 3D colour field using upstream UV packing/rasterization. It is not a projection of the source photograph onto a fake back surface. This is a diffuse texture, not a full normal/roughness material reconstruction.
- Empty atlas texels receive nearest-valid colour padding to prevent dark filtering seams. Every originally valid texel was verified unchanged in the derived padded drafts.
- Rigid Y-up conversion and -90 degree yaw precede uniform width fitting and floor placement. Metadata preserves scale, actual dimensions, source/GLB hashes, draft and device-untested flags.
- Both selected GLBs reopened with embedded textures. USDZ packages created through export_textured_usdz.convert reopened with one embedded image each; metre bounds and floor contact matched the reopened GLB. These checks used Trimesh bounds, explicitly not a Blender audit or product-dimension approval.
- tools/render_draft_glb.py renders actual exported triangles for review without launching a GPU UI. Its four views show inferred geometry and materials, not generated marketing images or on-device captures.
- Local CPU surface check, Python compilation and git diff --check passed. Dedicated CPU-only CI 46245621211 passed on bccce1d5. Asset preparation 46245621171 and AR preview 46245621154 also passed; the latest mobile and Editor callback runs were still running at this update. Local CUDA inference and real GLB/USDZ exports succeeded. A final pinned-checkpoint runner test also completed inference/baking and recorded checkpoint SHA-256 429e2c6b22a0923967459de24d67f05962b235f79cde6b032aa7ed2ffcd970ee. Both delivered USDZ packages preserve the exact source GLB embedded image bytes.

## Repeat on an appropriate Windows machine

Use an isolated Python 3.11 environment, install torch 2.6.0 and torchvision 0.21.0 from the official CUDA 12.4 wheel index, then install tools/requirements-triposr-local.txt. Fetch the official TripoSR source at the revision above. Keep model, rembg and Torch caches under the workspace, outside tracked source.

```powershell
$env:HF_HOME = Join-Path $PWD 'builds/local-3d/model-cache'
$env:HF_HUB_DISABLE_IMPLICIT_TOKEN = '1'
$env:U2NET_HOME = Join-Path $PWD 'builds/local-3d/rembg-cache'
python tools/triposr_local_trial.py --source ../TripoSR-local --check-adapter
python tools/triposr_local_trial.py --source ../TripoSR-local --image INPUT.jpg --output builds/local-3d/NEW-DRAFT --resolution 256 --bake-texture --yaw -90 --fit-width 2.10 --expected-depth 1.03 --expected-height 1.00
python tools/render_draft_glb.py builds/local-3d/NEW-DRAFT/draft.glb builds/local-3d/NEW-DRAFT/preview
```

The script refuses an existing output folder. It does not publish or modify the catalogue. Orientation is source-dependent; -90 degrees is the tested choice for these inputs, not a universal rule. The first run downloads model files and takes longer than a warm-cache run.

## Unity and remaining work

A fresh checkout of the current Codex branch was prepared and the installed Unity 6000.6.8f1 Android toolchain was invoked through Build-Headset.ps1. The log showed repeated LicensingClient IPC connection refusal, initialization timeout and missing com.unity.editor.headless entitlement messages. No fresh test XML or APK was produced. The stalled invocation was cancelled. No licence or security settings were changed. An older local APK and test XML dated 2026-11-11 exist, but are not evidence for this build.

The drafts still require geometry/fabric correction and product approval, plus actual Quick Look/PICO performance and physical-scale validation. Full phone Unity embedding and production texture rendering in Flutter/staff/Unity remain separate open tasks. No main merge, paid generation, signing or physical acceptance is claimed.
