import CoreAudio
import Foundation
import WysepkaCore

/// Hears what the Mac is playing, through the system's audio taps, and reports bar heights.
/// Nothing is stored: each piece of sound is analysed and dropped.
///
/// macOS asks for permission when the first tap starts. Without it a tap delivers silence and
/// no error, which is why `onFrame` also says whether any sound has been heard.
@available(macOS 14.4, *)
final class SystemAudioTap: @unchecked Sendable {
    typealias FrameHandler = @Sendable (_ bars: [Double], _ hasHeardSound: Bool) -> Void

    private let barCount: Int
    private let onFrame: FrameHandler
    /// Starting can wait for the permission dialog, so none of this may run on the main thread.
    /// All properties below are used on this queue only.
    private let control = DispatchQueue(label: "wysepka.equalizer.control")
    private let sound = DispatchQueue(label: "wysepka.equalizer.sound", qos: .userInteractive)

    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var reader: AudioDeviceIOProcID?

    init(barCount: Int, onFrame: @escaping FrameHandler) {
        self.barCount = barCount
        self.onFrame = onFrame
    }

    func start() {
        control.async { [self] in
            guard tap == kAudioObjectUnknown else { return }
            if let problem = open() {
                NSLog("Wysepka: equalizer could not start: \(problem)")
                close()
            }
        }
    }

    func stop() { control.async { [self] in close() } }

    /// Returns what went wrong, or nil.
    private func open() -> String? {
        let description = CATapDescription(monoGlobalTapButExcludeProcesses: [])
        description.name = "Wysepka"
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else { return "tap \(status)" }

        guard let format = Self.read(tap, kAudioTapPropertyFormat, AudioStreamBasicDescription()),
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32
        else { return "format" }
        guard let output = Self.read(
                  AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                  AudioObjectID(kAudioObjectUnknown)),
              let outputUID = Self.readUID(of: output)
        else { return "output device" }

        // A tap can only be read as part of a device. The output device provides its clock.
        let device: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Wysepka",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ] as [String: Any]],
        ]
        status = AudioHardwareCreateAggregateDevice(device as CFDictionary, &aggregate)
        guard status == noErr else { return "aggregate device \(status)" }

        let listener = Listener(
            analyzer: SpectrumAnalyzer(barCount: barCount, sampleRate: format.mSampleRate),
            onFrame: onFrame)
        status = AudioDeviceCreateIOProcIDWithBlock(&reader, aggregate, sound) { _, input, _, _, _ in
            listener.hear(input)
        }
        guard status == noErr else { return "reader \(status)" }
        status = AudioDeviceStart(aggregate, reader)
        return status == noErr ? nil : "start \(status)"
    }

    private func close() {
        if aggregate != kAudioObjectUnknown {
            if let reader {
                AudioDeviceStop(aggregate, reader)
                AudioDeviceDestroyIOProcID(aggregate, reader)
            }
            AudioHardwareDestroyAggregateDevice(aggregate)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        reader = nil
        aggregate = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Properties

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T
    ) -> T? {
        var address = Self.address(selector)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }

    private static func readUID(of device: AudioObjectID) -> String? {
        let empty: Unmanaged<CFString>? = nil
        guard let uid = read(device, kAudioDevicePropertyDeviceUID, empty) else { return nil }
        return uid.map { $0.takeRetainedValue() as String }
    }
}

/// Used only on the sound queue.
private final class Listener: @unchecked Sendable {
    private var analyzer: SpectrumAnalyzer
    private let onFrame: @Sendable ([Double], Bool) -> Void

    init(analyzer: SpectrumAnalyzer, onFrame: @escaping @Sendable ([Double], Bool) -> Void) {
        self.analyzer = analyzer
        self.onFrame = onFrame
    }

    func hear(_ input: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        // A headset's microphone would come first in this list, the tap is always last.
        guard let buffer = buffers.last, let data = buffer.mData, buffer.mNumberChannels > 0 else { return }
        let samples = UnsafeBufferPointer(
            start: data.assumingMemoryBound(to: Float.self),
            count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
        // One channel of the mix is enough to draw bars.
        let channels = Int(buffer.mNumberChannels)
        let bars = analyzer.consume(stride(from: 0, to: samples.count, by: channels).lazy.map { samples[$0] })
        if let bars { onFrame(bars, analyzer.hasHeardSound) }
    }
}
