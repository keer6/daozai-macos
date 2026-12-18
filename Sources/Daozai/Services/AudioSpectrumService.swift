import Foundation
import CoreAudio
import Accelerate

/// Captures live macOS system output audio via Apple's CoreAudio Process Tap (`macOS 14.2+`)
/// and computes 5 real-time logarithmic frequency-band levels using `Accelerate` (`vDSP` FFT).
///
/// Privacy & power:
/// - Never records or stores audio; samples are discarded immediately after computing 5 band scalars.
/// - Only active while music is playing; automatically tears down when playback stops.
public final class AudioSpectrumService: @unchecked Sendable {
    public static let bandCount = 5

    private let lock = NSLock()
    private let ioQueue = DispatchQueue(label: "com.daozai.audio-spectrum", qos: .userInteractive)

    private var tapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var isRunning: Bool = false

    private var smoothedBands: [Double] = Array(repeating: 0, count: bandCount)
    private var lastNonSilentAt: Date = .distantPast
    private var ringBuffer: [Float] = Array(repeating: 0, count: 512)
    private var ringWriteIndex: Int = 0

    // Preallocated FFT resources (N = 512)
    private let fftSize = 512
    private let log2n = vDSP_Length(9) // 2^9 = 512
    private let fftSetup: FFTSetup?
    private let hannWindow: [Float]

    public init() {
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        var window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        hannWindow = window
    }

    deinit {
        stop()
        if let fftSetup {
            vDSP_destroy_fftsetup(fftSetup)
        }
    }

    /// Returns `(levels, hasRealSignal)` where `levels` are 5 normalized floats in `0...1`.
    public func snapshot() -> ([Double], Bool) {
        lock.lock()
        defer { lock.unlock() }
        let now = Date()
        let live = now.timeIntervalSince(lastNonSilentAt) < 1.5
        // Gentle decay between audio callbacks so bars fall smoothly on silence/pauses
        if now.timeIntervalSince(lastNonSilentAt) > 0.12 {
            for i in 0..<smoothedBands.count {
                smoothedBands[i] *= 0.86
                if smoothedBands[i] < 0.01 { smoothedBands[i] = 0 }
            }
        }
        return (smoothedBands, live)
    }

    public func startIfNeeded() {
        lock.lock()
        let already = isRunning
        lock.unlock()
        guard !already else { return }

        guard #available(macOS 14.2, *) else { return }

        let desc = CATapDescription(monoGlobalTapButExcludeProcesses: [])
        desc.name = "DaozaiSpectrumTap"
        desc.isPrivate = true
        desc.muteBehavior = .unmuted

        var createdTap = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(desc, &createdTap)
        guard tapStatus == noErr, createdTap != AudioObjectID(kAudioObjectUnknown) else {
            return
        }

        let aggregateUID = "com.daozai.spectrum.aggregate.\(UUID().uuidString)"
        let aggregateDict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Daozai Spectrum Tap",
            kAudioAggregateDeviceUIDKey: aggregateUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: desc.uuid.uuidString
                ]
            ]
        ]

        var createdAggregate = AudioObjectID(kAudioObjectUnknown)
        let aggStatus = AudioHardwareCreateAggregateDevice(aggregateDict as CFDictionary, &createdAggregate)
        guard aggStatus == noErr, createdAggregate != AudioObjectID(kAudioObjectUnknown) else {
            AudioHardwareDestroyProcessTap(createdTap)
            return
        }

        var procID: AudioDeviceIOProcID?
        let procStatus = AudioDeviceCreateIOProcIDWithBlock(&procID, createdAggregate, ioQueue) { [weak self] _, inInputData, _, _, _ in
            self?.processAudioBufferList(inInputData)
        }
        guard procStatus == noErr, let procID else {
            AudioHardwareDestroyAggregateDevice(createdAggregate)
            AudioHardwareDestroyProcessTap(createdTap)
            return
        }

        let startStatus = AudioDeviceStart(createdAggregate, procID)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(createdAggregate, procID)
            AudioHardwareDestroyAggregateDevice(createdAggregate)
            AudioHardwareDestroyProcessTap(createdTap)
            return
        }

        lock.lock()
        tapID = createdTap
        aggregateDeviceID = createdAggregate
        ioProcID = procID
        isRunning = true
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let agg = aggregateDeviceID
        let proc = ioProcID
        let tap = tapID
        let wasRunning = isRunning
        aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        ioProcID = nil
        tapID = AudioObjectID(kAudioObjectUnknown)
        isRunning = false
        smoothedBands = Array(repeating: 0, count: Self.bandCount)
        lock.unlock()

        guard wasRunning else { return }
        if agg != AudioObjectID(kAudioObjectUnknown), let proc {
            AudioDeviceStop(agg, proc)
            AudioDeviceDestroyIOProcID(agg, proc)
        }
        if agg != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(agg)
        }
        if tap != AudioObjectID(kAudioObjectUnknown), #available(macOS 14.2, *) {
            AudioHardwareDestroyProcessTap(tap)
        }
    }

    private func processAudioBufferList(_ bufferListPtr: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferListPtr))
        guard let first = buffers.first,
              let rawData = first.mData,
              first.mDataByteSize > 0
        else { return }

        let sampleCount = Int(first.mDataByteSize) / MemoryLayout<Float>.size
        guard sampleCount > 0 else { return }
        let samples = rawData.assumingMemoryBound(to: Float.self)

        // Append into 512-sample ring buffer & check RMS energy
        var sumSq: Float = 0
        for i in 0..<sampleCount {
            let s = samples[i]
            sumSq += s * s
            ringBuffer[ringWriteIndex] = s
            ringWriteIndex = (ringWriteIndex + 1) % fftSize
        }
        let rms = sqrt(sumSq / Float(sampleCount))
        guard rms > 0.00015 else { return }

        let bands = compute5BandSpectrum()
        lock.lock()
        lastNonSilentAt = Date()
        for i in 0..<Self.bandCount {
            let next = bands[i]
            // Fast attack, musical release
            let alpha = next > smoothedBands[i] ? 0.58 : 0.24
            smoothedBands[i] = smoothedBands[i] + (next - smoothedBands[i]) * alpha
        }
        lock.unlock()
    }

    private func compute5BandSpectrum() -> [Double] {
        guard let fftSetup else { return Array(repeating: 0, count: Self.bandCount) }

        // Linearize ring buffer & apply Hann window
        var windowed = [Float](repeating: 0, count: fftSize)
        for i in 0..<fftSize {
            windowed[i] = ringBuffer[(ringWriteIndex + i) % fftSize] * hannWindow[i]
        }

        let halfN = fftSize / 2
        var real = [Float](repeating: 0, count: halfN)
        var imag = [Float](repeating: 0, count: halfN)
        var magnitudes = [Float](repeating: 0, count: halfN)

        real.withUnsafeMutableBufferPointer { realBuf in
            imag.withUnsafeMutableBufferPointer { imagBuf in
                var splitComplex = DSPSplitComplex(realp: realBuf.baseAddress!, imagp: imagBuf.baseAddress!)
                windowed.withUnsafeBytes { rawBytes in
                    let complexPtr = rawBytes.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(complexPtr.baseAddress!, 2, &splitComplex, 1, vDSP_Length(halfN))
                }
                vDSP_fft_zrip(fftSetup, &splitComplex, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        // At 48kHz / 512-pt FFT, bin width ≈ 93.75 Hz.
        // Group into 5 musical bands: Bass (1..3), Low-Mid (3..8), Vocals (8..20), Presence (20..52), Air (52..140)
        let ranges: [Range<Int>] = [1..<3, 3..<8, 8..<20, 20..<52, 52..<140]
        var result = [Double](repeating: 0, count: Self.bandCount)
        let normScale = Float(fftSize * fftSize)

        for (idx, range) in ranges.enumerated() {
            var peak: Float = 0
            for bin in range where bin < halfN {
                if magnitudes[bin] > peak { peak = magnitudes[bin] }
            }
            let power = peak / max(1, normScale)
            let db = 10.0 * log10(Double(max(power, 1e-10))) // roughly -100..0 dB
            // Map -62 dB ... -16 dB -> 0.0 ... 1.0
            let normalized = max(0.0, min(1.0, (db + 62.0) / 46.0))
            // Gentle perceptual curve
            result[idx] = pow(normalized, 0.85)
        }
        return result
    }
}
