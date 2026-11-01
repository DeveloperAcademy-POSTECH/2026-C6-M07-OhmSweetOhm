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

The snack store has a simple box collision target, which opens RefrigeratorView. The separate refrigerator button remains available.

Horizontal drags orbit the camera 360 degrees around the island while keeping its elevation and framing distance. A short tap still opens the store. The scene retains the viewing angle across navigation, and VoiceOver adjustable actions rotate it in 22.5-degree steps.

Pinch gestures zoom from 0.85× to 2.5× by adjusting camera distance, preserving orbit angle. Zoom is retained across navigation. VoiceOver actions also provide zoom in, zoom out and reset to 1×.

The source files in Downloads are unchanged. Bundled resources use ASCII names to keep lookup independent of Korean filename normalization.

## Garden caretaker

GardenCaretaker follows obstacle-avoiding grid paths in a shuffled order, stops beside beds, bends and waters them, then advances each bed from empty to sprout to carrot/onion. Growth stays in memory for this app run. These are decorative models and never mutate SeedStore or the daily snack quota. Dense outer beds can be watered from an accessible nearby lane. Walking and watering pause outside Home, while inactive, or with Reduce Motion enabled.

The new empty-bed/carrot/onion models are included in the splash garden preparation and reused by every bed. Scene update subscriptions are replaced on remount so navigation does not multiply animation updates.

Run path validation:

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache OhmSweetOhm/DetachedMode/Features/Home/GardenWalkingPath.swift Support/Tests/GardenWalkingPathChecks.swift -o /tmp/oso-garden-path-checks
/tmp/oso-garden-path-checks
```
