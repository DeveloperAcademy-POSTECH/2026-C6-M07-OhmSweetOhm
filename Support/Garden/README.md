# Home garden scene

`HomeGardenView.swift` composes the original garden reference using bundled USDZ files.
`HomeGardenScene.compose` controls positions, widths and rotations; `fitCamera` fits the island to the viewport.

- The back row contains the house, snack store, board and trees.
- Two groups of six sprout beds leave a central path for Yangpaca.
- The sprout USDZ already contains its bed, so it must not be layered on an empty bed.
- The existing Yangpaka model comes from CharacterAssetStore, retaining the original model eyes.
- Two simple envelope signposts fill the reference's mailbox positions (no mailbox USDZ was supplied).
- The straw hat and other crop/bed alternatives are imported for future use, but not placed over the reference scene.

HomeGardenStore is owned by the App and retains the assembled scene across navigation. SplashView prepares the garden concurrently with GIF playback and character preloading, then waits for all three before continuing. HomeGardenView reuses that scene immediately; its load call is a no-op when preparation has already succeeded. Each unique garden model is decoded once; repeated beds, trees and stones are recursive clones sharing mesh and texture resources. Failed loads can be retried in HomeGardenView, so a loading failure does not trap the user on the splash. The static HomeGarden reference is shown only while loading.

The snack store has a simple box collision target that opens RefrigeratorView; the separate refrigerator button was removed from Home. GardenBoard has its own `garden-snack-history` box target that opens `SnackHistoryView`. History groups only consumed records by their local `consumedAt` day, while cards keep the original harvest date, utterance and emotion artwork. Today shows individual cards; previous-day summaries open that day's cards. Refrigerator inventory/archive both exclude consumed records, with no deletion of the persistent daily award ledger.

One-finger horizontal drags pan the camera at every zoom level. A short tap still opens the store. The pan recognizer accepts exactly one touch; adding a second touch cancels it, keeping two-finger navigation from moving the camera sideways.

Two-finger pinch gestures zoom from 0.85× to 2.5× by adjusting camera distance. Pan and zoom are retained across navigation, and zooming leaves the current pan target unchanged. VoiceOver actions provide horizontal movement, zoom in/out and reset to centered 1×.

Pan bounds depend on the current camera distance and viewport width. The island's center stays within the middle 75% of screen width; wide framing allows only a small nudge, while zoomed framing allows more exploration. Bounds are reapplied during pan, zoom and viewport changes. Both native recognizers clear their baselines on end or cancellation, and no camera rotation or vertical movement is assigned to one-finger drags. `GardenCameraBoundsChecks` verifies extreme drags, resize-equivalent widths and zoom-out correction.

The source files in Downloads are unchanged. Bundled resources use ASCII names to keep lookup independent of Korean filename normalization.

Active models use the low geometry/matte-material profile, with originals and reproducible validation documented in `Support/ModelOptimization/README.md`. The initial garden geometry sum is reduced from approximately 6.10 million to 0.61 million triangles; resource lookup names stay the same. Static color textures are capped at 1024 pixels, and extra normal/roughness/metallic maps are replaced with constant matte shading. GardenGround is the quality exception: its exact original USDZ is preserved and skipped by future optimization runs to avoid visible cracking on the island surface.

## Garden caretaker

GardenCaretaker follows obstacle-avoiding grid paths in a shuffled order, stops beside beds, bends and waters them, then advances each bed from empty to sprout to carrot/onion. Growth stays in memory for this app run. These are decorative models and never mutate SeedStore or the daily snack quota. Dense outer beds can be watered from an accessible nearby lane. Walking and watering pause outside Home, while inactive, or with Reduce Motion enabled.

Garden animation updates are budgeted to at most 30 Hz normally, 15 Hz at serious thermal pressure or Low Power Mode, and paused at critical pressure. Accumulated elapsed time preserves movement speed. This limits scene pose/transform writes, not RealityKit's rendering FPS; see `Support/ModelOptimization/ThermalStrategy.md`.

Between gardening actions Yangpaca occasionally practices stretching its neck: the first stretch is scheduled after 12–18 active seconds, then 18–28 seconds after each stretch finishes. It stops on the existing walking path for 4.2 seconds, lifts its heels onto planted toes, makes two small trembling efforts to look upward, then settles before continuing that same path. Watering finishes before a stretch can start. The head only tilts; it never translates or lengthens the neck. The body rises slightly while the foot joints counter that rise and pivot around their toe tips, keeping contact with the ground. Arms tense outward during the effort; all joints return to their rest transforms afterward. There is no whole-character scaling. No additional timer or render subscription is created, and the existing animation/thermal budget applies. Leaving Home or enabling Reduce Motion cancels the stretch and restores the rest pose.

The new empty-bed/carrot/onion models are included in the splash garden preparation and reused by every bed. Scene update subscriptions are replaced on remount so navigation does not multiply animation updates.

`GardenWateringCan.usdz` is the supplied `default.usdz`. It is prepared with the other garden models during splash. `HeldWateringCan` places its handle at the right palm using the animated arm joint chain, tilts it while pouring, and hides it while walking. Water droplets start at the model's spout and land on the current bed. The onboarding demonstration reuses an independent clone of the attached prop without loading the file again. Grip, model width and spout coordinates are adjusted in `HeldWateringCan.swift`.

The imported arm requires a positive local X rotation to lift the palm forward (+Z); a negative angle moves it behind the body. Prop tilt is authored in character space rather than multiplying by the arm's differently oriented axes, so its spout remains forward and below the grip. The native held-prop check asserts both forward hand movement and spout direction using the actual normalized character.

Run path validation:

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache OhmSweetOhm/DetachedMode/Features/Home/GardenWalkingPath.swift Support/Tests/GardenWalkingPathChecks.swift -o /tmp/oso-garden-path-checks
/tmp/oso-garden-path-checks
```

HomeGardenStore retains the loaded garden and the latest presentation state, but each RealityView creates its own HomeGardenScene copy. Scene roots, cameras, caretaker subscriptions and particle entities are never transferred between renderers. Navigation teardown therefore cannot detach the returning home screen’s assets. The feeding spotlight reads the currently presented scene so its character and camera remain aligned.
