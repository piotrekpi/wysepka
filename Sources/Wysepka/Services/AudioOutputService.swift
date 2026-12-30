import AudioToolbox
import CoreAudio
import Foundation
import WysepkaCore

struct AudioOutput: Equatable {
    var name: String
    var kind: AudioDeviceKind
}

/// Volume, mute and choice of the default output device.
@MainActor
final class AudioOutputService {
    var onLevelChange: ((_ level: Double, _ muted: Bool) -> Void)?
    var onDeviceChange: ((AudioOutput) -> Void)?

    private(set) var output: AudioOutput?
    private(set) var level = 0.0
    private(set) var isMuted = false

    private var device = AudioObjectID(kAudioObjectUnknown)

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let defaultDevice = address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let volume = address(
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private static let mute = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)

    /// Called by CoreAudio on one of its own threads.
    private static let listener: AudioObjectPropertyListenerProc = { _, _, _, context in
        guard let context else { return noErr }
        let service = Unmanaged<AudioOutputService>.fromOpaque(context).takeUnretainedValue()
        DispatchQueue.main.async { MainActor.assumeIsolated { service.refresh() } }
        return noErr
    }

    /// The service lives as long as the app, so the listeners never outlive it.
    func start() {
        guard device == kAudioObjectUnknown else { return }
        listen(to: Self.system, Self.defaultDevice)
        attach(to: currentDevice())
    }

    /// False for outputs such as HDMI displays that have no volume of their own.
    var canSetVolume: Bool {
        var address = Self.volume
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr
        else { return false }
        return settable.boolValue
    }

    func setVolume(_ newLevel: Double) {
        write(Float32(min(1, max(0, newLevel))), Self.volume)
        level = newLevel
        if isMuted, newLevel > 0 { setMuted(false) }
    }

    func setMuted(_ muted: Bool) {
        write(UInt32(muted ? 1 : 0), Self.mute)
        isMuted = muted
    }

    // MARK: Changes

    private func refresh() {
        let current = currentDevice()
        if current != device {
            attach(to: current)
            if let output { onDeviceChange?(output) }
            return
        }
        let newLevel = readLevel()
        let newMuted = readMuted()
        guard abs(newLevel - level) > 0.001 || newMuted != isMuted else { return }
        level = newLevel
        isMuted = newMuted
        onLevelChange?(newLevel, newMuted)
    }

    private func attach(to newDevice: AudioObjectID) {
        if device != kAudioObjectUnknown {
            stopListening(to: device, Self.volume)
            stopListening(to: device, Self.mute)
        }
        device = newDevice
        guard device != kAudioObjectUnknown else {
            output = nil
            return
        }
        listen(to: device, Self.volume)
        listen(to: device, Self.mute)
        level = readLevel()
        isMuted = readMuted()
        output = describe(device)
    }

    private func listen(to object: AudioObjectID, _ property: AudioObjectPropertyAddress) {
        var address = property
        AudioObjectAddPropertyListener(
            object, &address, Self.listener, Unmanaged.passUnretained(self).toOpaque())
    }

    private func stopListening(to object: AudioObjectID, _ property: AudioObjectPropertyAddress) {
        var address = property
        AudioObjectRemovePropertyListener(
            object, &address, Self.listener, Unmanaged.passUnretained(self).toOpaque())
    }

    // MARK: Reading

    private func currentDevice() -> AudioObjectID {
        read(Self.system, Self.defaultDevice, AudioObjectID(kAudioObjectUnknown))
            ?? AudioObjectID(kAudioObjectUnknown)
    }

    private func readLevel() -> Double { Double(read(device, Self.volume, Float32(0)) ?? 0) }
    private func readMuted() -> Bool { (read(device, Self.mute, UInt32(0)) ?? 0) != 0 }

    private func describe(_ device: AudioObjectID) -> AudioOutput {
        let transport = read(
            device, Self.address(kAudioDevicePropertyTransportType), UInt32(0)) ?? 0
        let kind: AudioDeviceKind
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            kind = .headphones
        case kAudioDeviceTransportTypeBuiltIn: kind = .speaker
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: kind = .display
        case kAudioDeviceTransportTypeAirPlay: kind = .airplay
        case kAudioDeviceTransportTypeUSB: kind = .usb
        default: kind = .other
        }
        return AudioOutput(name: readName(device), kind: kind)
    }

    private func readName(_ device: AudioObjectID) -> String {
        var address = Self.address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr,
              let name
        else { return "" }
        return name.takeRetainedValue() as String
    }

    private func read<T>(
        _ object: AudioObjectID, _ property: AudioObjectPropertyAddress, _ initial: T
    ) -> T? {
        var address = property
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(object, &address),
              withUnsafeMutablePointer(to: &value, {
                  AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
              }) == noErr
        else { return nil }
        return value
    }

    private func write<T>(_ value: T, _ property: AudioObjectPropertyAddress) {
        var address = property
        guard AudioObjectHasProperty(device, &address) else { return }
        _ = withUnsafePointer(to: value) {
            AudioObjectSetPropertyData(
                device, &address, 0, nil, UInt32(MemoryLayout<T>.size), $0)
        }
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
