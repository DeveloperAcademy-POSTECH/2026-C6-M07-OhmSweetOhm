# Sustained performance research — 2026-11-03

Official commercial-game examples:

- [Kakao Games Ares](https://developer.android.com/stories/games/kakaogames-adaptability) uses Android Adaptability and Unity Adaptive Performance. Its six-step quality reduction changes resolution, textures, shadows and effects as thermal pressure increases. This is an Android implementation example, not an iOS API recommendation.
- [Call of Duty Mobile / Samsung](https://developer.samsung.com/galaxy-gamedev/gamedev-blog/cod.html) describes shadow distance, foliage LOD, bone animation update rate and target frame rate as independent scaling factors. The historical Samsung GameSDK described there is deprecated; the transferable technique is workload scaling.
- [Apple Metal Game Performance Optimization](https://developer.apple.com/videos/play/wwdc2018/612/) recommends responding to ProcessInfo thermal state and low power mode, sustaining 30 FPS if 60 cannot be maintained, lowering render-target resolution, simplifying assets/shadows and removing unnecessary post-processing.
- [Apple Game Performance profiling](https://developer.apple.com/documentation/xcode/analyzing-the-performance-of-your-metal-app/) combines CPU, GPU, thermal and display activity for diagnosis.

## Applied in this revision

- Low geometry profile with full-quality ground: approximately 0.61–0.74 million placed triangles, excluding generated mailbox/water primitives, instead of 1.67–2.09 million in the balanced profile. GardenGround was restored after aggressive reduction produced visible artifacts across its large surface.
- Static garden texture maximum dimension: 1024 instead of 2048. A 2048×2048 map becoming 1024×1024 has one quarter of the texels, though actual memory and GPU savings depend on texture formats, mipmaps and bottlenecks. Character eye texture remains unchanged.
- Garden shading uses color textures plus constant matte roughness/metallic values, without normal/roughness/metallic map sampling, except GardenGround, which retains its original geometry and materials. This intentionally reduces fine surface detail and highlights. The 15 active USDZ files total 38.6 MB, compared with 168.7 MB in the previous balanced profile.
- Garden bone/transform/water updates: at most 30 per second under nominal/fair conditions, 15 with serious thermal pressure or Low Power Mode, paused under critical thermal pressure. Motion speed uses accumulated elapsed time rather than slowing with fewer updates. Hidden/inactive scenes remain paused.

`GardenAnimationBudget` limits application scene updates. It does **not** impose a 30 FPS rendering limit on RealityKit, change display refresh rate, or dynamically scale the rendered image resolution. Camera movement remains responsive independently of the decorative actor's update cadence. No new physics/shadows/post-processing are enabled.

## Next priorities for this app

1. Profile a Release build on a physical device, separating Home, refrigerator, onboarding and AttachedMode. Record thermal state, CPU/GPU frame time, memory and sustained energy over comparable 10–15 minute runs with the same brightness and charging conditions. Simulator temperature cannot establish iPhone thermal results.
2. If GPU rendering remains dominant, use a renderer with explicit frame pacing/resolution controls, targeting sustained 30 FPS for this calm garden. Measure actual presents before claiming an FPS cap; reducing animation updates alone is insufficient.
3. Introduce distance-dependent LOD or baked/2D scenery for distant trees and buildings if needed. The current low profile is fixed geometry, not runtime LOD.
4. Reduce expensive shading only where profiling shows it matters. Keep foreground interaction controls responsive while background decorative motion uses a lower update budget.
5. If AttachedMode is dominant, evaluate camera/Vision and speech inference separately. Home mesh optimization cannot remove that capture/inference workload.

No real-device thermal or energy improvement has been measured in this revision. Mesh/file counts, native asset loading and deterministic update-budget behavior are validated separately.
