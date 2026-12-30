import Foundation
import IOKit.ps
import WysepkaCore

@MainActor
final class BatteryService {
    var onChange: ((BatteryStatus, BatteryEvent?) -> Void)?
    private(set) var status: BatteryStatus?
    private var source: CFRunLoopSource?

    func start() {
        guard source == nil else { return }
        status = Self.read()
        if let status { onChange?(status, nil) }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let service = Unmanaged<BatteryService>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { service.refresh() }
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.source = source
    }

    private func refresh() {
        guard let new = Self.read(), new != status else { return }
        let event = status.flatMap { new.event(since: $0) }
        status = new
        onChange?(new, event)
    }

    /// Nil on Macs without a battery.
    private static func read() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard
                let item = IOPSGetPowerSourceDescription(info, source)?
                    .takeUnretainedValue() as? [String: Any],
                item[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let current = item[kIOPSCurrentCapacityKey] as? Int
            else { continue }
            let maximum = max(1, item[kIOPSMaxCapacityKey] as? Int ?? 100)
            return BatteryStatus(
                percent: Int((Double(current) / Double(maximum) * 100).rounded()),
                isPluggedIn: item[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                isCharging: item[kIOPSIsChargingKey] as? Bool ?? false
            )
        }
        return nil
    }
}
