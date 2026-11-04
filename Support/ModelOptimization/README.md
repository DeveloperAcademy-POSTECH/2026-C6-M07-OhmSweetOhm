# Mobile model optimization

Applied 2026-11-03 to the 15 models currently used by the garden and character views. Resource names, mesh hierarchy, material bindings, transforms, skeleton paths, bind transforms, eye geometry and eye blend shapes are retained. The current low profile uses simpler matte garden materials and smaller textures, except GardenGround, which is restored to the exact original package because the aggressive reduction caused visible ground artifacts. Decorative models not currently placed (grass, weed and straw hat) are unchanged.

## Results

| Metric | Original | Previous balanced | Current low |
| --- | ---: | ---: | ---: |
| Initial garden triangle sum | 6,095,612 | 1,665,889 | 606,051 |
| Fully grown garden triangle sum | 7,788,188 | 2,089,021 | 741,459 |
| Yangpaka triangles | 834,944 | 466,130 | 162,884 |
| Selected 15 USDZ files, decimal MB | 285.9 | 168.7 | 38.6 |

Garden sums include each placed instance and its enabled growth stage; they exclude the generated mailbox/drop primitives. Watering adds 18,964 triangles instead of the original 158,040. These are authored geometry totals, not measured GPU draw counts; visibility culling and renderer internals affect actual work. No measured temperature, frame rate or energy reduction is claimed.

`report.json` records current per-file counts and byte sizes; `report-balanced.json` retains the earlier profile's metrics. Geometry uses Blender collapse decimation: garden models retain 4–12% of original triangles, while only the character's combined body mesh is reduced to 18%. Eyes and eyelid blend-shape geometry remain value-identical. Material face subsets and interpolated, normalized skin weights are rebuilt for the new body topology. UV/color primvars are indexed to avoid duplicate storage. Old tangent primvars are removed and smooth normals rebuilt for the simplified surface. Output uses binary USDC in USDZ packages.

Garden color textures are capped at 1024 pixels on the longest edge, except the ground. Normal, roughness and metallic map connections/nodes are removed in favor of smooth normals, constant roughness 0.85 and metallic 0. Their unused images are omitted from packages. Character textures/materials are unchanged. GardenGround bypasses all geometry, material and texture changes through `FULL_QUALITY_ASSETS`; the checker requires it to remain byte-identical to the original. Restoring it adds 92,731 placed triangles while preserving all other reductions. The low profile intentionally trades close-up detail and smooth silhouettes for lower geometry/material cost; ears, hands and small objects are visibly more angular.

## Originals and recovery

`Originals/` contains the exact pre-optimization bundled USDZ files, copied before any replacement. It is ignored by Git and lives outside the app target, so it does not inflate the app. Preserve this folder separately before cleaning ignored files or moving the checkout. Files supplied in Downloads were never edited. Original tracked resources also remain recoverable through Git history.

To restore a model, copy `Originals/Yangpaka.usdz` to `OhmSweetOhm/Resources/Models/Yangpaka.usdz`, or copy an original `Garden*.usdz` into `OhmSweetOhm/Resources/Models/Garden/`. No source-code changes are needed to restore it.

## Reproduce and validate

Run from the repository root using the installed Blender distribution:

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --threads 4 --python Support/ModelOptimization/optimize_models.py -- --output /tmp/oso-optimized-models
/Applications/Blender.app/Contents/Resources/5.2/python/bin/python3.13 Support/ModelOptimization/check_models.py /tmp/oso-optimized-models
swiftc -parse-as-library -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 Support/Tests/OptimizedModelChecks.swift -o /tmp/oso-optimized-model-checks
/tmp/oso-optimized-model-checks /tmp/oso-optimized-models
/Applications/Blender.app/Contents/MacOS/Blender --background --threads 4 --python Support/ModelOptimization/render_comparison.py -- /tmp/oso-optimized-models Yangpaka GardenHouse GardenPearTree GardenOnion
/Applications/Blender.app/Contents/MacOS/Blender --background --threads 4 --python Support/ModelOptimization/render_comparison.py -- /tmp/oso-optimized-models Yangpaka --pose
```

The optimizer writes candidates, never installs them automatically. Review comparisons and validation before copying candidates into app resources. Repeated runs always use the preserved originals, preventing successive destructive reductions.

Validation passed for all 15 files: topology/primvar lengths, finite coordinates, material face membership, normalized weights, unchanged relationships and skeleton/blend-shape attributes. The checker explicitly permits the intended matte material changes. Largest per-mesh bounds change was 0.167% of original maximum dimension. All models loaded in native RealityKit. The existing held-watering-can checks passed after installation. The iOS simulator Debug app build succeeded.

The current low-profile Yangpaka, house, pear tree, onion bed and watering can were compared at enlarged size. A separate posed character comparison checks body/arm deformation. `Previews/` retains representative images, with original on the left and optimized on the right. Shading differences reflect the intentionally simpler garden materials as well as their positions relative to studio lights. Real-device maximum-zoom appearance and sustained thermal improvement still need device testing.

`ThermalStrategy.md` records commercial-game research, the animation update budget applied in this revision, and the distinction between CPU animation cadence and actual renderer FPS.
