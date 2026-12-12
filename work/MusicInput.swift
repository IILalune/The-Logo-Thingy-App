import Accelerate
import AVFoundation
import CoreAudio
import Foundation
import Synchronization

enum MusicResponse {
    static func brightness(for level: Double) -> Double {
        pow(min(1, max(0, level)), 1.35)
    }

    static func reference(previous: Double, target: Double, elapsed: TimeInterval) -> Double {
        max(target, 0.28, previous * exp(-max(0, elapsed) / 12.0))
    }

    static func rhythm(kick: Double, snare: Double, bassAttack: Double) -> Double {
        max(kick, snare * 0.85, bassAttack * 0.8)
    }
}

struct MusicSilenceTimer {
    private var lastSoundTime: TimeInterval
    private let duration: TimeInterval

    init(startedAt: TimeInterval, duration: TimeInterval) {
        lastSoundTime = startedAt
        self.duration = duration
    }

    mutating func expired(at time: TimeInterval, hasSound: Bool) -> Bool {
        if hasSound { lastSoundTime = time }
        return time - lastSoundTime >= duration
    }
}

// Detect short bass rises relative to recent activity, without retaining audio.
struct BassRhythmDetector {
    private var previous = 0.0
    private var background = 0.0
    private var envelope = 0.0
    private var sinceAttack = 1.0

    mutating func update(level: Double, elapsed: TimeInterval) -> Double {
        let value = min(1, max(0, level.isFinite ? level : 0))
        let dt = min(0.25, max(0, elapsed.isFinite ? elapsed : 0))
        sinceAttack += dt
        envelope *= exp(-dt / 0.15)
        let rise = max(0, value - previous)
        let threshold = max(0.025, background * 0.07)
        if sinceAttack >= 0.14 && rise > threshold {
            envelope = max(envelope, min(1, (rise - threshold) * 5.0))
            sinceAttack = 0
        }
        previous = value
        background += (value - background) * (1 - exp(-dt / 0.6))
        return envelope
    }
}

struct MusicFrame {
    let energy: Double
    let kick: Double
    let snare: Double
    let lead: Double
    let drop: Double
    var bass: Double = 0

    static let silent = MusicFrame(energy: 0, kick: 0, snare: 0, lead: 0, drop: 0)
}

// A private, unmuted Core Audio process tap hears the Mac's playback without
// opening the microphone or retaining audio samples.
final class MusicInput {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var ioProc: AudioDeviceIOProcID?
    private let meter = Meter()

    init?() {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "The Logo Thingy Music"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        guard AudioHardwareCreateProcessTap(description, &tap) == noErr,
              tap != kAudioObjectUnknown else { return nil }
        var ready = false
        defer { if !ready { stop() } }

        var uidAddress = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var uidSize = UInt32(MemoryLayout<CFString>.stride)
        var tapUID: CFString = "" as CFString
        guard withUnsafeMutablePointer(to: &tapUID, { pointer in
            AudioObjectGetPropertyData(tap, &uidAddress, 0, nil, &uidSize, pointer)
        }) == noErr else { return nil }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "The Logo Thingy Music",
            kAudioAggregateDeviceUIDKey: "local.lalunedoree.music.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: tapUID]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device) == noErr,
              device != kAudioObjectUnknown else { return nil }

        var formatAddress = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(tap, &formatAddress, 0, nil, &formatSize, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32,
              format.mSampleRate.isFinite, format.mSampleRate > 0 else { return nil }

        meter.configure(sampleRate: format.mSampleRate)
        guard AudioDeviceCreateIOProcIDWithBlock(&ioProc, device, nil, { [meter] _, input, _, _, _ in
            meter.measure(input)
        }) == noErr, let ioProc else { return nil }
        guard AudioDeviceStart(device, ioProc) == noErr else { return nil }
        ready = true
    }

    var frame: MusicFrame { meter.frame }

    func stop() {
        if let ioProc {
            _ = AudioDeviceStop(device, ioProc)
            _ = AudioDeviceDestroyIOProcID(device, ioProc)
            self.ioProc = nil
        }
        if device != kAudioObjectUnknown {
            _ = AudioHardwareDestroyAggregateDevice(device)
            device = kAudioObjectUnknown
        }
        if tap != kAudioObjectUnknown {
            _ = AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
    }

    deinit { stop() }

    private final class Meter: @unchecked Sendable {
        private let latest = Atomic<UInt64>(0)
        private let latestBass = Atomic<UInt64>(0)
        private var bass = Float(0)
        private var mid = Float(0)
        private var presence = Float(0)
        private var previousKick = Float(0)
        private var previousSnare = Float(0)
        private var kickEnvelope = Float(0)
        private var snareEnvelope = Float(0)
        private var dropEnvelope = Float(0)
        private var kickBackground = Float(0)
        private var snareBackground = Float(0)
        private var dropBackground = Float(0)
        private var previousEnergy = Float(0)
        private var sinceKick = 1.0
        private var sinceSnare = 1.0
        private var sinceDrop = 1.0
        private var sampleRate = 48_000.0
        private var bassAlpha = Float(0)
        private var midAlpha = Float(0)
        private var presenceAlpha = Float(0)

        func configure(sampleRate: Double) {
            self.sampleRate = sampleRate
            bassAlpha = Float(1 - exp(-2 * Double.pi * 150 / sampleRate))
            midAlpha = Float(1 - exp(-2 * Double.pi * 3_000 / sampleRate))
            presenceAlpha = Float(1 - exp(-2 * Double.pi * 1_600 / sampleRate))
        }

        func measure(_ input: UnsafePointer<AudioBufferList>?) {
            guard let input else { return }
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let audio = buffers.first, let data = audio.mData,
                  audio.mNumberChannels > 0 else { return }
            let channels = Int(audio.mNumberChannels)
            let frames = Int(audio.mDataByteSize) / (channels * MemoryLayout<Float>.stride)
            guard frames > 0 else { return }
            let samples = data.assumingMemoryBound(to: Float.self)
            var total = Float(0)
            var lowTotal = Float(0)
            var snareTotal = Float(0)
            var leadTotal = Float(0)
            for index in 0..<frames {
                let sample = samples[index * channels]
                bass += bassAlpha * (sample - bass)
                mid += midAlpha * (sample - mid)
                presence += presenceAlpha * (sample - presence)
                let snare = mid - bass
                // Favor the midrange where voices and many melodies sit,
                // rather than the bright cymbal-heavy band above 1.6 kHz.
                let lead = presence - bass
                total += sample * sample
                lowTotal += bass * bass
                snareTotal += snare * snare
                leadTotal += lead * lead
            }
            let energy = Self.strength(sqrt(total / Float(frames)))
            let kick = Self.strength(sqrt(lowTotal / Float(frames)))
            let snare = Self.strength(sqrt(snareTotal / Float(frames)))
            let lead = Self.strength(sqrt(leadTotal / Float(frames)))
            // Compare each transient with its recent band level. A minimum
            // separation keeps a sustained instrument from retriggering rapidly.
            let elapsed = Double(frames) / sampleRate
            sinceKick += elapsed
            sinceSnare += elapsed
            sinceDrop += elapsed
            let kickRise = max(0, kick - previousKick)
            let snareRise = max(0, snare - previousSnare)
            let energyRise = max(0, energy - previousEnergy)
            let kickThreshold = max(0.035, kickBackground * 0.12)
            let snareThreshold = max(0.060, snareBackground * 0.20)
            let kickAttack = sinceKick >= 0.09 && kickRise > kickThreshold
                ? min(1, (kickRise - kickThreshold) * 5.0) : 0
            let snareAttack = sinceSnare >= 0.12 && snareRise > snareThreshold
                ? min(1, (snareRise - snareThreshold) * 5.0) : 0
            if kickAttack > 0 { sinceKick = 0 }
            if snareAttack > 0 { sinceSnare = 0 }
            let dropExcess = kick - max(0.40, dropBackground * 1.55)
            let dropAttack = sinceDrop >= 0.8 && kickAttack > 0.08 && energyRise > 0.035
                ? min(1, max(0, dropExcess) * 3.5) : 0
            if dropAttack > 0 { sinceDrop = 0 }
            previousKick = kick
            previousSnare = snare
            previousEnergy = energy
            let backgroundMix = Float(1 - exp(-elapsed / 0.45))
            kickBackground += (kick - kickBackground) * backgroundMix
            snareBackground += (snare - snareBackground) * backgroundMix
            dropBackground += (kick - dropBackground) * Float(1 - exp(-elapsed / 1.5))
            kickEnvelope = max(kickAttack, kickEnvelope * Float(exp(-elapsed / 0.13)))
            snareEnvelope = max(snareAttack, snareEnvelope * Float(exp(-elapsed / 0.11)))
            dropEnvelope = max(dropAttack, dropEnvelope * Float(exp(-elapsed / 0.18)))
            let milliseconds = UInt16(truncatingIfNeeded: DispatchTime.now().uptimeNanoseconds / 1_000_000)
            latestBass.store(UInt64(milliseconds) << 9 | UInt64(Self.quantize(kick)), ordering: .relaxed)
            let sample = UInt64(milliseconds) << 45
                | UInt64(Self.quantize(energy)) << 36
                | UInt64(Self.quantize(kickEnvelope)) << 27
                | UInt64(Self.quantize(snareEnvelope)) << 18
                | UInt64(Self.quantize(lead)) << 9
                | UInt64(Self.quantize(dropEnvelope))
            latest.store(sample, ordering: .relaxed)
        }

        var frame: MusicFrame {
            let sample = latest.load(ordering: .relaxed)
            let now = UInt16(truncatingIfNeeded: DispatchTime.now().uptimeNanoseconds / 1_000_000)
            guard now &- UInt16(truncatingIfNeeded: sample >> 45) < 300 else { return .silent }
            let bassSample = latestBass.load(ordering: .relaxed)
            let bassFresh = now &- UInt16(truncatingIfNeeded: bassSample >> 9) < 300
            return MusicFrame(
                energy: Double((sample >> 36) & 0x1ff) / 511,
                kick: Double((sample >> 27) & 0x1ff) / 511,
                snare: Double((sample >> 18) & 0x1ff) / 511,
                lead: Double((sample >> 9) & 0x1ff) / 511,
                drop: Double(sample & 0x1ff) / 511,
                bass: bassFresh ? Double(bassSample & 0x1ff) / 511 : 0)
        }

        private static func quantize(_ value: Float) -> UInt16 {
            UInt16((max(0, min(1, value)) * 511).rounded())
        }

        private static func strength(_ rms: Float) -> Float {
            guard rms.isFinite, rms > 0 else { return 0 }
            return pow(min(1, max(0, (20 * log10(rms) + 55) / 43)), 0.85)
        }
    }
}
