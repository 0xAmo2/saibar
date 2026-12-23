import Foundation
import IOKit.ps
import Observation

@MainActor
@Observable
final class BatteryMonitor {
    /// 0–100, or nil on a Mac without a battery.
    private(set) var level: Int?
    private(set) var isPluggedIn = false
    @ObservationIgnored var onPluggedIn: (() -> Void)?
    @ObservationIgnored var onUpdate: (() -> Void)?

    init() {
        refresh()
        // This object lives as long as the app, so an unretained pointer is safe.
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.refresh() }
        }, context)
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source.takeRetainedValue(), .commonModes)
        }
    }

    private func refresh() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            let wasPluggedIn = isPluggedIn
            level = current * 100 / maximum
            isPluggedIn = details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            onUpdate?()
            if isPluggedIn && !wasPluggedIn { onPluggedIn?() }
            return
        }
    }
}
