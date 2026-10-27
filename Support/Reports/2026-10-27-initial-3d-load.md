# Initial farm 3D asset loading — 2026-10-27

Measured on the iPhone 17 simulator, iOS 27.0, Debug build, arm64. Three fresh app processes; OS/RealityKit caches were not cleared, and the app had already been launched during instrumentation setup. These are not cache-cold or physical-iPhone measurements.

The clock starts at `OSOHomeModelView.makeUIView` entry and ends immediately before `onReady`. It includes ARView/scene setup, main-actor scheduling, sequential RealityKit loading, and installation of house/alpaca/watering-can entities. It excludes app startup before view construction and GPU presentation/first visible frame.

| Stage (seconds) | Run 1 | Run 2 | Run 3 |
| --- | ---: | ---: | ---: |
| view and scene setup | 0.088 | 0.073 | 0.067 |
| home.usdz loaded | 1.013 | 0.643 | 0.616 |
| house installed | 0.002 | 0.001 | 0.001 |
| Yangpaka.usdz loaded | 1.391 | 1.489 | 1.301 |
| alpaca installed | 0.001 | 0.003 | 0.002 |
| WateringCan.usdz loaded | 0.316 | 1.184 | 0.333 |
| scene ready (before onReady) | 0.015 | 0.017 | 0.014 |
| **Total to ready** | **2.826** | **3.409** | **2.334** |

Mean: 2.856s; median: 2.826s; range: 2.334–3.409s.

The Yangpaka asset took 1.301–1.489s in these samples and was the largest loading stage in each run. `onReady` waits for WateringCan loading/installation too; the house and alpaca are attached earlier. HayBale is not loaded by this initial home scene path.

Instrumentation remains DEBUG-only and emits `[Farm3DLoad]` logs. The simulator build succeeded; `git diff --check` passed. The asset sequence and runtime behavior were otherwise unchanged.
