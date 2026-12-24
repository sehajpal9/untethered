import DeviceActivity
import Foundation

/// iOS wakes this up when the brick's schedule ends (the auto-unlock time),
/// so the block lifts even if Untethered isn't open.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue == Blocker.deviceActivityName,
              var brick = SharedStore.loadBrick(),
              Date() >= brick.autoUnlockAt.addingTimeInterval(-60) else { return }

        Blocker.clear()
        // The app texts friends about the auto-unlock the next time it opens.
        brick.autoUnlockedInBackground = true
        SharedStore.save(brick)
    }
}
