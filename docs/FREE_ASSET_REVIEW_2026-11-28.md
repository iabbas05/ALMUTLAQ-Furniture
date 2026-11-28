# Free-first furniture asset review

Reviewed: 2026-11-28. Scope: London sofa 10_14_3 and chair 6_14_5 for the ALMUTLAQ furniture demo. This is a bounded review of relevant candidates, not a claim to have tested every service on the internet.

## Verified application delivery

Source commit: f73550c5a8a258a1be0c612fc192bad3c4ea4ff4. Latest subsequent changes are documentation only.

All four workflows passed:
- Mobile: https://github.com/iabbas05/ALMUTLAQ-Furniture/actions/runs/45922010528
- AR: https://github.com/iabbas05/ALMUTLAQ-Furniture/actions/runs/45922011225
- Editor callback orchestration: https://github.com/iabbas05/ALMUTLAQ-Furniture/actions/runs/45922010660
- Blender/OpenUSD asset preparation: https://github.com/iabbas05/ALMUTLAQ-Furniture/actions/runs/45922010631

Artifacts from the mobile run: unsigned IPA 15164633253, Android debug APK 15165705355, app screenshots 15164519884, staff previews 15164741017, dimensioned demo models 15165320096.

The app/staff screenshot ZIP hashes matched the artifact digests and their archives passed integrity checks. Seven original PNGs were recovered: room-ar.png, room-en.png, store-ar.png, staff-catalogue-ar.png, staff-room-390-ar.png, staff-room-768-ar.png and staff-room-ar.png. A labelled contact sheet preserves the originals in a separate ZIP. These are automated test screenshots, not physical-phone/headset captures.

The latest IPA artifact digest matched and its ZIP passed integrity checks. It is unsigned and still requires Apple signing. An additional remote copy of the large Android APK hit an I/O error; use its successful GitHub artifact rather than a partial local copy.

## Generation comparison

| Route | Evidence and result | Delivery limits | Decision |
| --- | --- | --- | --- |
| Official TRELLIS.2 Space | Actual session began; preprocessing stopped at ZeroGPU quota. Subsequent sign-in returned 403. | No new sofa/chair GLB obtained. | Blocked. Do not evade quota or repeatedly sign in. |
| Higgsfield / Tripo H3.1 | Actual single-sofa submission rejected for exhausted balance; preflight was 18 credits. | No successful generation or charge claimed. | Await balance only if paid route is chosen. |
| fal / Rodin V2.5 | Actual prepared single-sofa request rejected before submission for exhausted balance. | Account rate shown as USD 0.40 per generation unit, not a fixed final quote. | Retain original key if billing is resolved. Do not retry automatically. |
| 3DAI Studio (3dai.dev) | Opened the live page. Status changed from Connecting to GPU offline. Screenshot captured before workspace access was lost. | No generation attempted while GPU was offline. | Not a working free result in this session. |
| Hy3D (hy3d.dev) | Opened live generator and began normal file-chooser upload. Tool call was interrupted; no accepted job or output confirmed. | Site describes untextured GLB. | Unverified; do not present an output or retry an uncertain job blindly. |
| Pic2Mesh | Current official homepage explicitly says generation and purchases are paused. | Free offer is unavailable while capacity is restored. | Excluded for this attempt. |
| TripoSR | Official hosted Space currently reports a runtime build error. MIT source exists. | Local inference still needs working dependencies and enough memory/compute. Available fallback sandbox has one CPU, about 1 GB RAM, no GPU or Torch. | No viable local generation here. |
| Tripo Studio Free | Current official pricing lists 200 monthly credits and H2.5-only export, with attribution and provider ownership of free-plan output. | This is separate from the exhausted Higgsfield account. Requires a Studio account. No sofa generation tested here. | Most concrete free hosted export candidate found, subject to account availability and visual testing. Not a quality winner. |
| Meshy Free | Official help specifies 100 monthly credits and 10 untextured Meshy 6 Lite downloads. | Downloading textured models requires a paid plan. | Geometry trial only; does not satisfy our free textured-delivery goal. |
| InstantMesh | Official source supports image-to-mesh and optional texture-map export. Hosted Space is on shared ZeroGPU. | Shared quota/access and local CUDA dependencies still apply. No furniture generation tested. | Alternative to evaluate when compute/access exists, not a verified result. |

## Recommendation and acceptance

There is no completed new realistic asset to rank. For a free hosted attempt, evaluate Tripo Studio H2.5 on one official reference before doing the chair or full catalogue. For guaranteed zero per-run vendor cost, use a properly provisioned local open-source pipeline; that still requires suitable hardware and output review. Manual Blender reconstruction remains an alternative but was not performed in this session.

Do not replace the existing measured demo geometry with an unreviewed AI asset. Check the silhouette from front/side/back, cushion count and seams, inferred hidden surfaces, original fabric pattern, all three metre dimensions, embedded textures, triangle/texture memory budgets and performance on PICO 4 Ultra. Use uniform scale and report dimension mismatches instead of stretching the model. Convert an audited GLB with tools/prepare_furniture_asset.py and tools/export_textured_usdz.py, then inspect Quick Look on a real iPhone. Generated shapes must remain draft until visually accepted.

Native Flutter/staff/Unity production texture support, phone Unity integration, actual Unity/PICO compilation, passthrough and physical acceptance remain open. Existing passing mobile workflows do not prove any of these.

## Primary sources

- https://www.tripo3d.ai/product-doc/getting-started/pricing-credits
- https://help.meshy.ai/en/articles/15696428-what-is-included-on-the-free-plan
- https://www.pic2mesh.com/
- https://www.pic2mesh.com/terms
- https://3dai.dev/en
- https://hy3d.dev/
- https://huggingface.co/spaces/stabilityai/TripoSR
- https://github.com/VAST-AI-Research/TripoSR
- https://github.com/TencentARC/InstantMesh
- https://github.com/Tencent-Hunyuan/Hunyuan3D-2/blob/main/LICENSE

Hunyuan has a custom licence; do not label every open-source option unrestricted or automatically commercially approved. Check the exact model and service terms before production. Price and quota statements are current observations, not guarantees.
