import Accelerate
import AVFoundation
import CoreAudio
import Synchronization

enum MicrophoneActivity {
    static func activeDefaultInput() -> AudioDeviceID? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let input: AudioDeviceID = value(system, kAudioHardwarePropertyDefaultInputDevice, initial: 0),
              input != kAudioObjectUnknown,
              let clients = objects(system, kAudioHardwarePropertyProcessObjectList)
        else { return nil }

        for client in clients {
            guard value(client, kAudioProcessPropertyIsRunningInput, initial: UInt32(0)) == 1,
                  let pid = value(client, kAudioProcessPropertyPID, initial: pid_t(0)),
                  pid > 0, pid != getpid(),
                  objects(client, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput)?.contains(input) == true
            else { continue }
            return input
        }
        return nil
    }

    private static func value<Value: FixedWidthInteger>(_ object: AudioObjectID,
                                                        _ selector: AudioObjectPropertySelector, initial: Value) -> Value? {
        var address = address(for: selector)
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutableBytes(of: &value) { bytes in
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, bytes.baseAddress!)
        }
        return status == noErr && size == MemoryLayout<Value>.size ? value : nil
    }

    private static func objects(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID]? {
        var address = address(for: selector, scope: scope)
        var size: UInt32 = 0
        let stride = MemoryLayout<AudioObjectID>.stride
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr,
              Int(size).isMultiple(of: stride)
        else { return nil }
        if size == 0 { return [] }

        var objects = [AudioObjectID](repeating: kAudioObjectUnknown, count: Int(size) / stride)
        let status = objects.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0.baseAddress!)
        }
        guard status == noErr, Int(size).isMultiple(of: stride), Int(size) / stride <= objects.count else { return nil }
        return Array(objects.prefix(Int(size) / stride))
    }

    private static func address(for selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}

@MainActor
final class MicrophoneActivityMonitor {
    private let task: Task<Void, Never>

    init(onActivity: @escaping @MainActor @Sendable (AudioDeviceID?) -> Void) {
        task = Task.detached(priority: .utility) {
            var previous: AudioDeviceID?
            while !Task.isCancelled {
                let input = MicrophoneActivity.activeDefaultInput()
                if input != nil || input != previous {
                    guard !Task.isCancelled else { return }
                    previous = input
                    await onActivity(input)
                }
                // Idle checks use metadata only. Check more often while capture is open.
                do { try await Task.sleep(for: .milliseconds(input == nil ? 250 : 100)) }
                catch { return }
            }
        }
    }

    deinit { task.cancel() }
}

@MainActor
final class MicrophoneInput {
    private let engine: AVAudioEngine
    private let meter: Meter
    private let configurationObserver: NSObjectProtocol

    init?(device: AudioDeviceID, onConfigurationChange: @escaping @MainActor @Sendable () -> Void) {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        do {
            // Keep the tap on the device that the other app was already using.
            try input.withAUAudioUnit { unit in
                if unit.deviceID != device { try unit.setDeviceID(device) }
            }
        } catch {
            return nil
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate.isFinite, (8_000...384_000).contains(format.sampleRate),
              format.channelCount > 0, format.commonFormat == .pcmFormatFloat32
        else { return nil }

        let meter = Meter()
        do {
            // AVAudioEngine's safe tap API accepts buffers between 100 and 400 ms.
            try input.installAudioTap(onBus: 0, bufferSize: AVAudioFrameCount(ceil(format.sampleRate * 0.10)),
                                      format: nil) { buffer, _ in
                meter.measure(buffer)
            }
        } catch {
            return nil
        }
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            return nil
        }

        self.engine = engine
        self.meter = meter
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak engine] _ in
            Task { @MainActor in
                if engine?.isRunning == false { onConfigurationChange() }
            }
        }
    }

    var level: Double { meter.level }

    func stop() {
        NotificationCenter.default.removeObserver(configurationObserver)
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }

    nonisolated static func strength(forRMS rms: Float) -> Float {
        guard rms.isFinite, rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        let normalized = min(1, max(0, (decibels + 50) / 38))
        return pow(normalized, 0.85)
    }

    private final class Meter: Sendable {
        // Retain one scalar and its timestamp together. Audio buffers stay in the tap.
        private let latest = Atomic<UInt64>(0)

        private var milliseconds: UInt32 {
            UInt32(truncatingIfNeeded: DispatchTime.now().uptimeNanoseconds / 1_000_000)
        }

        func measure(_ buffer: AVReadOnlyAudioPCMBuffer) {
            guard buffer.format.commonFormat == .pcmFormatFloat32, buffer.frameLength > 0 else { return }
            let rms = buffer.withUnsafeAudioBufferList { list in
                var strongest: Float = 0
                for audio in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list)) {
                    guard let data = audio.mData, audio.mNumberChannels > 0 else { continue }
                    let stride = Int(audio.mNumberChannels)
                    let frames = min(buffer.frameLength, Int(audio.mDataByteSize) / (stride * MemoryLayout<Float>.stride))
                    guard frames > 0 else { continue }
                    let samples = data.assumingMemoryBound(to: Float.self)
                    for channel in 0..<stride {
                        var channelRMS: Float = 0
                        vDSP_rmsqv(samples + channel, stride, &channelRMS, vDSP_Length(frames))
                        strongest = max(strongest, channelRMS)
                    }
                }
                return strongest
            }
            let strength = MicrophoneInput.strength(forRMS: rms)
            latest.store(UInt64(milliseconds) << 32 | UInt64(strength.bitPattern), ordering: .relaxed)
        }

        var level: Double {
            let sample = latest.load(ordering: .relaxed)
            guard milliseconds &- UInt32(sample >> 32) <= 350 else { return 0 }
            return Double(Float(bitPattern: UInt32(truncatingIfNeeded: sample)))
        }
    }
}
