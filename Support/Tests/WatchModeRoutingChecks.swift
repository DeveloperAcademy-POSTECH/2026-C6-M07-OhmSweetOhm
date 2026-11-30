import Foundation

@main
struct WatchModeRoutingChecks {
    static func main() {
        for entry in [EyeDisplayMode.sensorTriggered, .manualPreview, .interaction, .watchControl] {
            var mode = entry
            for enabled in [false, true, false, true, false] {
                mode = mode.watchDestination(interactionEnabled: enabled)!
                assert(mode == (enabled ? .interaction : .watchControl))
            }
        }
        assert(EyeDisplayMode.normal.watchDestination(interactionEnabled: true) == nil)
        assert(EyeDisplayMode.normal.watchDestination(interactionEnabled: false) == nil)
        print("Watch mode routes passed: every attached entry, repeated round trips, home isolation")
    }
}
