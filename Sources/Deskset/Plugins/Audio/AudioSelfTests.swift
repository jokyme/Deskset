import AppKit
import CoreAudio
import Foundation
import DesksetCore

/// "App: Audio …" suites of `Deskset --self-test`. No real capture, device change or key event: the engine runs with
/// fake backends, Win7Audio with fake controllers, the DSP with synthetic signals (MediaKey is tested with MediaUI).
enum AudioSelfTests {
    static func run(_ t: AppTestRunner) {
        optionTests(t)
        levelTests(t)
        spectrumTests(t)
        bandTests(t)
        ringTests(t)
        engineTests(t)
        standbyTests(t)
        measureTests(t)
        captureScopeTests(t)
        win7AudioTests(t)
        outputControlTests(t)
        tapAggregateTests(t)
        appVolumeTests(t)
        registrationTests(t)
        deviceTests(t)
        testSkinTests(t)
        stationeryTests(t)
        stripComeUpTests(t)
    }

    // MARK: Signals

    static let rate = 48_000.0

    /// Interleaved sine on every channel (or only `channel`).
    static func sine(_ frequency: Double, amplitude: Double, seconds: Double, channels: Int = 2,
                     channel: Int? = nil, sampleRate: Double = rate) -> [Float] {
        let frames = Int(seconds * sampleRate)
        var out = [Float](repeating: 0, count: frames * channels)
        for f in 0..<frames {
            let v = Float(amplitude * sin(2 * .pi * frequency * Double(f) / sampleRate))
            for c in 0..<channels where channel == nil || channel == c { out[f * channels + c] = v }
        }
        return out
    }

    /// Deterministic white noise, uniform in ±amplitude.
    static func noise(amplitude: Double, seconds: Double, channels: Int = 2, seed: UInt64 = 42) -> [Float] {
        var state = seed
        let count = Int(seconds * rate) * channels
        return (0..<count).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let u = Double(state >> 11) / Double(1 << 53)
            return Float((u * 2 - 1) * amplitude)
        }
    }

    static func feed(_ a: AudioAnalyzer, _ samples: [Float], channels: Int = 2, sampleRate: Double = rate) {
        samples.withUnsafeBufferPointer { p in
            a.process(p.baseAddress!, stride: channels, frames: samples.count / channels, channels: channels,
                      sampleRate: sampleRate)
        }
    }

    /// Feeds in 16 ms slices, as the engine's analysis timer does (one transform per slice at most).
    static func feedLikeEngine(_ a: AudioAnalyzer, _ samples: [Float], channels: Int = 2) {
        let slice = Int(rate * AudioCaptureEngine.analysisInterval) * channels
        var start = 0
        while start < samples.count {
            let end = min(start + slice, samples.count)
            feed(a, Array(samples[start..<end]), channels: channels)
            start = end
        }
    }

    // MARK: Options

    static func optionTests(_ t: AppTestRunner) {
        t.suite("App: Audio options") {
            t.equal(AudioChannel.parse("L"), .index(0))
            t.equal(AudioChannel.parse("fl"), .index(0))
            t.equal(AudioChannel.parse("1"), .index(1))
            t.equal(AudioChannel.parse("C"), .index(2))
            t.equal(AudioChannel.parse("sub"), .index(3))
            t.equal(AudioChannel.parse("LFE"), .index(3))
            t.equal(AudioChannel.parse("BL"), .index(4))
            t.equal(AudioChannel.parse("br"), .index(5))
            t.equal(AudioChannel.parse("SL"), .index(6))
            t.equal(AudioChannel.parse(" SR "), .index(7))
            t.equal(AudioChannel.parse("Avg"), .sum)
            t.equal(AudioChannel.parse(""), .sum)
            t.equal(AudioChannel.parse("Left"), nil)
            // Rows: mono answers L, R and C; stereo has no centre; Sum is the extra row.
            t.equal(AudioChannel.index(1).row(channels: 1), 0)
            t.equal(AudioChannel.index(3).row(channels: 1), nil)
            t.equal(AudioChannel.index(2).row(channels: 2), nil)
            t.equal(AudioChannel.sum.row(channels: 2), 2)
            t.equal(AudioChannel.index(5).row(channels: 6), 5)
            t.equal(AudioChannel.sum.row(channels: 0), nil)

            t.equal(AudioLevelType.parse("rms"), .rms)
            t.equal(AudioLevelType.parse("BandFreq"), .bandFreq)
            t.equal(AudioLevelType.parse("DEVICELIST"), .deviceList)
            t.equal(AudioLevelType.parse("Level"), nil)
            t.check(AudioLevelType.deviceName.isString && !AudioLevelType.deviceStatus.isString)

            let defaults = AudioLevelParentOptions.read { _ in nil }
            t.equal(defaults.port, .output)
            t.equal(defaults.deviceID, nil)
            t.equal(defaults.analysis, AudioAnalysisSettings())
            let values: [String: String] = [
                "port": "INPUT", "id": " BuiltInMicrophoneDevice ", "rmsattack": "100", "rmsdecay": "(150*2)",
                "rmsgain": "2.5", "peakattack": "0", "peakdecay": "1000", "peakgain": "3", "fftsize": "1023",
                "fftoverlap": "4096", "fftattack": "15", "fftdecay": "250", "bands": "10", "freqmin": "16500",
                "freqmax": "100", "sensitivity": "0",
            ]
            let o = AudioLevelParentOptions.read { values[$0.lowercased()] }
            t.equal(o.port, .input)
            t.equal(o.deviceID, "BuiltInMicrophoneDevice")
            t.equal(o.analysis.rmsAttack, 100)
            t.equal(o.analysis.rmsDecay, 300, "formulas are evaluated")
            t.equal(o.analysis.rmsGain, 2.5)
            t.equal(o.analysis.peakAttack, 0)
            t.equal(o.analysis.peakGain, 3)
            t.equal(o.analysis.fftSize, 1024, "odd sizes round up to even")
            t.equal(o.analysis.fftOverlap, 1023, "overlap stays below the size")
            t.equal(o.analysis.bands, 10)
            t.equal(o.analysis.freqMin, 100, "FreqMin/FreqMax given the wrong way round are swapped")
            t.equal(o.analysis.freqMax, 16500)
            t.equal(o.analysis.sensitivity, 1, "Sensitivity is at least 1 dB")
            let bad = AudioLevelParentOptions.read { ["port": "Loopback", "fftsize": "-5", "bands": "99999",
                                                       "rmsattack": "-3"][$0.lowercased()] }
            t.equal(bad.port, .output)
            t.equal(bad.invalidPort, "Loopback")
            t.equal(bad.analysis.fftSize, 0)
            t.equal(bad.analysis.bands, AudioAnalysisSettings.maxBands)
            t.equal(bad.analysis.rmsAttack, 0)
            var huge = AudioAnalysisSettings()
            huge.fftSize = 10_000_000
            t.equal(huge.normalized().fftSize, AudioAnalysisSettings.maxFFTSize)

            let child = AudioLevelChildOptions.read {
                ["type": "Band", "channel": "R", "bandidx": "3", "fftidx": "(2+2)"][$0.lowercased()]
            }
            t.equal(child.type, .band)
            t.equal(child.channel, .index(1))
            t.equal(child.bandIndex, 3)
            t.equal(child.fftIndex, 4)
            let badChild = AudioLevelChildOptions.read { ["type": "Volume", "channel": "Middle"][$0.lowercased()] }
            t.equal(badChild.type, nil)
            t.equal(badChild.invalidType, "Volume")
            t.equal(badChild.channel, .sum)
            t.equal(badChild.invalidChannel, "Middle")
        }
    }

    // MARK: RMS / Peak

    static func levelTests(_ t: AppTestRunner) {
        t.suite("App: Audio RMS and peak") {
            var s = AudioAnalysisSettings()
            s.rmsAttack = 0
            s.rmsDecay = 0
            s.peakAttack = 0
            s.peakDecay = 0
            let a = AudioAnalyzer(settings: s)
            t.equal(a.rms(.sum), 0, "silent before any audio")
            feed(a, sine(1000, amplitude: 0.5, seconds: 0.1))
            t.close(a.rms(.index(0)), 0.5 / 2.0.squareRoot(), accuracy: 0.01, "RMS of a sine is A/√2")
            t.close(a.rms(.sum), 0.5 / 2.0.squareRoot(), accuracy: 0.01)
            t.close(a.peak(.index(1)), 0.5, accuracy: 0.01)
            t.equal(a.rms(.index(2)), 0, "a stereo stream has no centre channel")
            t.equal(a.format.channels, 2)
            t.equal(a.format.sampleRate, rate)

            // Only the left channel plays: L is loud, R silent, Sum is the average of the mean squares.
            let left = AudioAnalyzer(settings: s)
            feed(left, sine(440, amplitude: 0.8, seconds: 0.1, channel: 0))
            t.close(left.rms(.index(0)), 0.8 / 2.0.squareRoot(), accuracy: 0.01)
            t.close(left.rms(.index(1)), 0, accuracy: 1e-6)
            t.close(left.rms(.sum), (0.32 / 2).squareRoot(), accuracy: 0.01)
            t.close(left.peak(.sum), 0.4, accuracy: 0.01, "Sum peak averages the channels")

            // Gain multiplies, the value is clipped at 1.
            var g = s
            g.rmsGain = 10
            g.peakGain = 0.5
            let gained = AudioAnalyzer(settings: g)
            feed(gained, sine(1000, amplitude: 0.5, seconds: 0.05))
            t.equal(gained.rms(.sum), 1)
            t.close(gained.peak(.sum), 0.25, accuracy: 0.01)

            // Attack: after one time constant the mean square reached 1 − 1/e of the target.
            var slow = AudioAnalysisSettings()
            slow.rmsAttack = 300
            slow.rmsDecay = 300
            let rising = AudioAnalyzer(settings: slow)
            feed(rising, sine(1000, amplitude: 1, seconds: 0.3))
            t.close(rising.rms(.sum), (0.5 * (1 - exp(-1))).squareRoot(), accuracy: 0.02)
            // Decay: silence for one decay time constant keeps 1/e of the mean square.
            feed(rising, sine(1000, amplitude: 1, seconds: 3))
            let before = rising.rms(.sum)
            feed(rising, [Float](repeating: 0, count: Int(0.3 * rate) * 2))
            t.close(rising.rms(.sum), before * exp(-0.5), accuracy: 0.02)

            // Peak default: 50 ms attack, 2.5 s decay.
            let peak = AudioAnalyzer(settings: AudioAnalysisSettings())
            feed(peak, sine(1000, amplitude: 1, seconds: 0.5))
            t.close(peak.peak(.sum), 1, accuracy: 0.02)
            feed(peak, [Float](repeating: 0, count: Int(2.5 * rate) * 2))
            t.close(peak.peak(.sum), exp(-1), accuracy: 0.03, "falls to 1/e in PeakDecay")

            // No audio at all (device stopped): values decay instead of freezing.
            let frozen = AudioAnalyzer(settings: s)
            feed(frozen, sine(1000, amplitude: 1, seconds: 0.05))
            frozen.decay(seconds: 0.5)
            t.equal(frozen.rms(.sum), 0, "zero decay time drops at once")
            let fading = AudioAnalyzer(settings: slow)
            feed(fading, sine(1000, amplitude: 1, seconds: 3))
            let loud = fading.rms(.sum)
            fading.decay(seconds: 0.3)
            t.close(fading.rms(.sum), loud * exp(-0.5), accuracy: 0.02)
            fading.reset()
            t.equal(fading.rms(.sum), 0)
            t.equal(fading.format.channels, 0)

            // Mono (microphones): L, R and C read the only channel.
            let mono = AudioAnalyzer(settings: s)
            feed(mono, sine(200, amplitude: 0.5, seconds: 0.1, channels: 1), channels: 1)
            t.close(mono.rms(.index(1)), 0.5 / 2.0.squareRoot(), accuracy: 0.01)
            t.close(mono.rms(.index(2)), 0.5 / 2.0.squareRoot(), accuracy: 0.01)
            t.equal(mono.rms(.index(3)), 0)

            // Hostile input: NaN / infinite samples do not poison the values.
            let hostile = AudioAnalyzer(settings: s)
            feed(hostile, [Float.nan, .infinity, 0.5, -0.5])
            t.check(hostile.rms(.sum).isFinite && hostile.peak(.sum).isFinite)
            hostile.process([Float](repeating: 0, count: 4), stride: 2, frames: 2, channels: 2, sampleRate: 0)
            hostile.process([Float](repeating: 0, count: 40), stride: 20, frames: 2, channels: 20, sampleRate: rate)
            t.equal(hostile.format.channels, AudioAnalyzer.maxChannels, "at most 8 channels")
        }
    }

    // MARK: FFT

    static func spectrumTests(_ t: AppTestRunner) {
        t.suite("App: Audio FFT") {
            var s = AudioAnalysisSettings()
            s.fftSize = 1024
            s.fftOverlap = 512
            s.fftAttack = 0
            s.fftDecay = 0
            let a = AudioAnalyzer(settings: s)
            a.requestBinValues()
            let binHz = rate / 1024
            // Full-scale sine centred on bin 40: its bin reads 1, the neighbours (Hann leakage, −6 dB) nearly as
            // much, far bins nothing.
            feed(a, sine(binHz * 40, amplitude: 1, seconds: 0.2))
            t.close(a.fft(.sum, index: 40), 1, accuracy: 1e-3)
            t.check(a.fft(.sum, index: 41) > 0.7, "Hann leakage into the next bin: \(a.fft(.sum, index: 41))")
            t.close(a.fft(.sum, index: 200), 0, accuracy: 1e-3)
            t.equal(a.fft(.sum, index: 513), 0, "FFTIdx beyond FFTSize/2")
            t.equal(a.fft(.sum, index: -1), 0)
            t.close(a.fftFrequency(index: 40, sampleRate: 1), binHz * 40, accuracy: 1e-9)
            t.equal(a.fftFrequency(index: 512, sampleRate: 1), rate / 2)
            t.equal(a.fftFrequency(index: 513, sampleRate: 1), 0)

            // dB mapping: amplitude 0.1 is −20 dB; +10 reference, Sensitivity 35 → 1 − 10/35.
            let quiet = AudioAnalyzer(settings: s)
            quiet.requestBinValues()
            feed(quiet, sine(binHz * 40, amplitude: 0.1, seconds: 0.2))
            t.close(quiet.fft(.sum, index: 40), 1 - 10.0 / 35, accuracy: 0.01)
            var sensitive = s
            sensitive.sensitivity = 70
            let wide = AudioAnalyzer(settings: sensitive)
            wide.requestBinValues()
            feed(wide, sine(binHz * 40, amplitude: 0.1, seconds: 0.2))
            t.close(wide.fft(.sum, index: 40), 1 - 10.0 / 70, accuracy: 0.01, "higher Sensitivity shows quieter sound")

            // One channel only: its row and the Sum row (half the power, −3 dB).
            let left = AudioAnalyzer(settings: s)
            left.requestBinValues()
            feed(left, sine(binHz * 40, amplitude: 0.1, seconds: 0.2, channel: 0))
            t.close(left.fft(.index(0), index: 40), 1 - 10.0 / 35, accuracy: 0.01)
            t.close(left.fft(.index(1), index: 40), 0, accuracy: 1e-3)
            t.close(left.fft(.sum, index: 40), 1 - (10.0 + 3.01) / 35, accuracy: 0.01)

            // Smoothing: FFTDecay lets the bin fall with its time constant after the sound stops.
            var smooth = s
            smooth.fftDecay = 500
            let falling = AudioAnalyzer(settings: smooth)
            falling.requestBinValues()
            feed(falling, sine(binHz * 40, amplitude: 1, seconds: 0.2))
            t.close(falling.fft(.sum, index: 40), 1, accuracy: 1e-3)
            feed(falling, [Float](repeating: 0, count: Int(0.5 * rate) * 2))
            // The window empties after 1024 samples (≈21 ms), so the value falls for ≈ 0.48 s of the 0.5 s.
            let after = falling.fft(.sum, index: 40)
            t.check(after > 0.3 && after < 0.45, "FFTDecay 500 ms: \(after)")
            var attack = s
            attack.fftAttack = 1000
            let rising = AudioAnalyzer(settings: attack)
            rising.requestBinValues()
            feed(rising, sine(binHz * 40, amplitude: 1, seconds: 0.1))
            let early = rising.fft(.sum, index: 40)
            t.check(early > 0.03 && early < 0.15, "FFTAttack 1 s: \(early) after 0.1 s")

            // A size vDSP cannot transform directly (1000): zero-padded, then read on the 1000-point grid.
            var odd = s
            odd.fftSize = 1000
            let padded = AudioAnalyzer(settings: odd)
            padded.requestBinValues()
            feed(padded, sine(rate / 1000 * 50, amplitude: 1, seconds: 0.2))
            t.close(padded.fft(.sum, index: 50), 1, accuracy: 0.05)
            t.close(padded.fft(.sum, index: 150), 0, accuracy: 0.05)
            t.close(padded.fftFrequency(index: 50, sampleRate: 1), 2400, accuracy: 1e-9)
            t.equal(AudioMath.supportedDFTSize(atLeast: 1000), 1024)
            t.equal(AudioMath.supportedDFTSize(atLeast: 1500), 1536)
            t.equal(AudioMath.supportedDFTSize(atLeast: 2), 16)

            // Per-bin values are only computed once something reads Type=FFT (bands do not need them).
            let lazy = AudioAnalyzer(settings: s)
            feed(lazy, sine(binHz * 40, amplitude: 1, seconds: 0.05))
            t.equal(lazy.fft(.sum, index: 40), 0, "not computed before the first FFT read")
            feed(lazy, sine(binHz * 40, amplitude: 1, seconds: 0.05))
            t.close(lazy.fft(.sum, index: 40), 1, accuracy: 1e-3, "computed from the next transform on")

            // FFTSize 0: no spectrum, FFT reads 0.
            let off = AudioAnalyzer(settings: AudioAnalysisSettings())
            feed(off, sine(1000, amplitude: 1, seconds: 0.1))
            t.equal(off.fft(.sum, index: 0), 0)
            t.equal(off.band(.sum, index: 0), 0)
            t.equal(off.fftFrequency(index: 1, sampleRate: rate), 0)

            // Overlap: FFTSize 4096 without overlap transforms every 85 ms; with 3/4 overlap every 21 ms.
            var noOverlap = s
            noOverlap.fftSize = 4096
            noOverlap.fftOverlap = 0
            let late = AudioAnalyzer(settings: noOverlap)
            late.requestBinValues()
            feed(late, sine(rate / 4096 * 100, amplitude: 1, seconds: 0.05))
            t.equal(late.fft(.sum, index: 100), 0, "no transform before one hop")
            var overlapped = noOverlap
            overlapped.fftOverlap = 3072
            let soon = AudioAnalyzer(settings: overlapped)
            soon.requestBinValues()
            feed(soon, sine(rate / 4096 * 100, amplitude: 1, seconds: 0.05))
            t.check(soon.fft(.sum, index: 100) > 0, "a hop of 1024 samples already transformed")
        }
    }

    // MARK: Bands

    static func bandTests(_ t: AppTestRunner) {
        t.suite("App: Audio bands") {
            let edges = AudioBandLayout.edges(bands: 10, freqMin: 20, freqMax: 20000)
            t.equal(edges.count, 11)
            t.close(edges[0], 20, accuracy: 1e-9)
            t.close(edges[10], 20000, accuracy: 1e-6)
            t.close(edges[1] / edges[0], edges[7] / edges[6], accuracy: 1e-9, "log spacing")
            t.close(edges[1], 20 * pow(1000, 0.1), accuracy: 1e-9)

            var s = AudioAnalysisSettings()
            s.fftSize = 4096
            s.fftOverlap = 2048
            s.fftAttack = 0
            s.fftDecay = 0
            s.bands = 10
            let a = AudioAnalyzer(settings: s)
            t.close(a.bandFrequency(index: 0), (edges[0] * edges[1]).squareRoot(), accuracy: 1e-9, "geometric centre")
            t.equal(a.bandFrequency(index: 10), 0)
            t.equal(a.bandFrequency(index: -1), 0)

            // A 1 kHz sine lights the band that contains 1 kHz; the others stay (nearly) dark.
            feed(a, sine(1000, amplitude: 0.5, seconds: 0.3))
            let values = (0..<10).map { a.band(.sum, index: $0) }
            let lit = edges.indices.dropLast().first { edges[$0] <= 1000 && 1000 < edges[$0 + 1] } ?? -1
            t.equal(values.firstIndex(of: values.max() ?? 0), lit, "\(values)")
            t.check(values[lit] > 0.9, "sine band \(values[lit])")
            t.check(values[0] < 0.05 && values[9] < 0.05, "far bands \(values)")
            t.equal(a.band(.sum, index: 10), 0, "BandIdx beyond Bands-1")

            // White noise: the power per octave doubles every octave → +3 dB per 1-octave band.
            // (Smoothed over many transforms: a single noise spectrum scatters by about ±1 dB per band.)
            var w = s
            w.freqMin = 250
            w.freqMax = 16000
            w.bands = 6
            w.fftAttack = 1000
            w.fftDecay = 1000
            let white = AudioAnalyzer(settings: w)
            let whiteNoise = noise(amplitude: 0.3, seconds: 6)
            feedLikeEngine(white, whiteNoise)
            let steps = (1..<6).map { white.band(.sum, index: $0) - white.band(.sum, index: $0 - 1) }
            for d in steps { t.close(d, 3.01 / 35, accuracy: 0.02, "white noise slope \(steps)") }
            // The value of a band does not depend on how many bands split the range (per-octave density).
            var fine = w
            fine.bands = 24
            let split = AudioAnalyzer(settings: fine)
            feedLikeEngine(split, whiteNoise)
            let quarterAverage = (8..<12).map { split.band(.sum, index: $0) }.reduce(0, +) / 4
            t.close(quarterAverage, white.band(.sum, index: 2), accuracy: 0.03,
                    "24 bands vs 6 bands over the same octave")

            // Calibration: white noise at about −12 dBFS RMS gives mid-range values, not 0 and not 1.
            let mid = white.band(.sum, index: 3)
            t.check(mid > 0.3 && mid < 0.9, "noise at −12 dBFS maps to \(mid)")

            // Narrow bands below the bin spacing still read (interpolated), without holes.
            var narrow = s
            narrow.fftSize = 1024
            narrow.bands = 81
            narrow.freqMin = 100
            narrow.freqMax = 16500
            let many = AudioAnalyzer(settings: narrow)
            feed(many, noise(amplitude: 0.3, seconds: 0.5))
            let low = (0..<10).map { many.band(.sum, index: $0) }
            t.check(low.allSatisfy { $0 > 0 }, "low narrow bands \(low)")

            // Layout weights: a band covering whole bins weighs them 1 (after normalisation).
            let layout = AudioBandLayout(bands: 1, freqMin: 1000, freqMax: 2000, fftSize: 48, sampleRate: 48000, enbw: 1)
            t.equal(layout.count, 1)
            let total = layout.weights[0].values.reduce(0, +)
            t.close(Double(total), 1000 / 1000 / log2(2.0), accuracy: 1e-5, "∫ over 1 kHz of 1 kHz bins = 1 bin")
            t.equal(AudioBandLayout(bands: 0, freqMin: 20, freqMax: 200, fftSize: 64, sampleRate: 48000, enbw: 1).count, 0)
            // FreqMax=1e300: the upper of two bands starts near 4.5e150 Hz, above every bin, so it weighs none (converted
            // to Int as written, its first bin trapped), and it reads 0 while sound plays.
            let far = AudioBandLayout(bands: 2, freqMin: 20, freqMax: 1e300, fftSize: 1024, sampleRate: 48000, enbw: 1.5)
            t.check(!far.weights[0].values.isEmpty && far.weights[1].values.isEmpty, "only the lower band has bins")
            var wide = s
            wide.bands = 2
            wide.freqMax = 1e300
            let above = AudioAnalyzer(settings: wide)
            feed(above, sine(1000, amplitude: 0.5, seconds: 0.3))
            t.equal(above.band(.sum, index: 1), 0, "the band above every bin")
        }
    }

    // MARK: Ring buffer

    static func ringTests(_ t: AppTestRunner) {
        t.suite("App: Audio ring buffer") {
            let ring = AudioRingBuffer(capacity: 1024)
            t.equal(ring.capacity, 1024)
            let out = UnsafeMutablePointer<Float>.allocate(capacity: 4096 * AudioRingBuffer.stride)
            defer { out.deallocate() }
            var r = ring.read(into: out, maxFrames: 4096)
            t.equal(r.frames, 0)

            // Interleaved list: 1 buffer × 2 channels.
            var interleaved: [Float] = [1, -1, 2, -2, 3, -3]
            interleaved.withUnsafeMutableBytes { bytes in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
                    mNumberChannels: 2, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
                ring.write(&list)
            }
            r = ring.read(into: out, maxFrames: 4096)
            t.equal(r.frames, 3)
            t.equal(r.channels, 2)
            t.equal([out[0], out[1], out[8], out[9], out[16], out[17]], [1, -1, 2, -2, 3, -3])

            // Non-interleaved: 2 buffers × 1 channel; `lastBuffers` keeps the tap's buffers only.
            let listPointer = AudioBufferList.allocate(maximumBuffers: 3)
            defer { free(listPointer.unsafeMutablePointer) }
            var mic: [Float] = [9, 9]
            var l: [Float] = [0.1, 0.2]
            var rr: [Float] = [-0.1, -0.2]
            mic.withUnsafeMutableBytes { m in
                l.withUnsafeMutableBytes { lb in
                    rr.withUnsafeMutableBytes { rb in
                        listPointer[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 8, mData: m.baseAddress)
                        listPointer[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 8, mData: lb.baseAddress)
                        listPointer[2] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 8, mData: rb.baseAddress)
                        ring.write(listPointer.unsafePointer, lastBuffers: 2)
                    }
                }
            }
            r = ring.read(into: out, maxFrames: 4096)
            t.equal(r.frames, 2)
            t.equal(r.channels, 2)
            t.equal([out[0], out[1], out[8], out[9]], [0.1, -0.1, 0.2, -0.2])

            // Overflow keeps the newest frames; maxFrames keeps the newest too.
            let many: [Float] = (0..<3000).flatMap { [Float($0), Float(0)] }
            many.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!, frames: 3000, channels: 2) }
            r = ring.read(into: out, maxFrames: 4096)
            t.equal(r.frames, 1024)
            t.equal(out[0], 1976)
            t.equal(out[1023 * AudioRingBuffer.stride], 2999)
            many.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!, frames: 100, channels: 2) }
            r = ring.read(into: out, maxFrames: 10)
            t.equal(r.frames, 10)
            t.equal(out[0], 90)
            // More than 8 channels: the first 8 are kept.
            let wide = [Float](repeating: 1, count: 12 * 4)
            wide.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!, frames: 4, channels: 12) }
            t.equal(ring.read(into: out, maxFrames: 100).channels, 8)
            // Empty / malformed lists are ignored.
            var empty = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: 0,
                                                                                   mData: nil))
            ring.write(&empty)
            t.equal(ring.read(into: out, maxFrames: 100).frames, 0)
            t.equal(ring.droppedSlices, 0)
            // Output silencing.
            var loud: [Float] = [1, 1, 1, 1]
            loud.withUnsafeMutableBytes { bytes in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
                    mNumberChannels: 2, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
                ring.zeroOutput(&list)
            }
            t.equal(loud, [0, 0, 0, 0])
        }
    }

    // MARK: Engine

    final class FakeBackend: AudioCaptureBackend {
        var deviceID: AudioObjectID? = 7
        var running = true
        var deliversSilenceWhenRefused = false
        private(set) var starts = 0
        private(set) var stops = 0
        private(set) var ring: AudioRingBuffer?
        private(set) var events: AudioBackendEvents?

        func start(ring: AudioRingBuffer, events: AudioBackendEvents) -> AudioSourceStatus {
            starts += 1
            self.ring = ring
            self.events = events
            return AudioSourceStatus(running: running, deviceName: "Fake Speakers", deviceUID: "FakeUID",
                                     format: AudioHAL.describe(sampleRate: 48000, bitsPerChannel: 32, isFloat: true,
                                                               channels: 2),
                                     sampleRate: 48000, channels: 2, message: running ? nil : "denied")
        }

        func stop() { stops += 1 }
    }

    static func makeEngine(_ backends: @escaping (AudioSourceKey) -> FakeBackend?) -> AudioCaptureEngine {
        let engine = AudioCaptureEngine()
        engine.isCaptureAllowed = true
        engine.stopDelay = 0
        engine.makeBackend = { backends($0) }
        return engine
    }

    /// Polls (the analysis timer runs on its own queue) until `condition` holds or `timeout` passed. It returns as
    /// soon as the condition holds; the long default only gives a busy CI runner's queues time (restart debounce,
    /// retries on the HAL queue).
    @discardableResult
    static func wait(timeout: TimeInterval = 20, until condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > end { return false }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return true
    }

    static func engineTests(_ t: AppTestRunner) {
        t.suite("App: Audio analysis rests while nobody reads it or it is silent") {
            var backend: FakeBackend?
            let lock = NSLock()
            let engine = makeEngine { _ in
                let b = FakeBackend()
                lock.lock(); backend = b; lock.unlock()
                return b
            }
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            engine.subscribe(a, to: key)
            engine.drain()
            lock.lock(); let ring = backend?.ring; lock.unlock()
            guard let ring else { return t.check(false, "backend started") }
            let signal = sine(440, amplitude: 0.5, seconds: 0.02)
            func play() {
                signal.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!, frames: signal.count / 2,
                                                            channels: 2) }
            }
            let full = AudioCaptureEngine.analysisInterval, rest = AudioCaptureEngine.restInterval
            t.check(wait { play(); _ = a.rms(.sum); return engine.pace(for: key) == full }, "read and sounding: full pace")
            t.check(wait { play(); return engine.pace(for: key) == rest }, "nobody reads: a quarter second")
            t.check(a.rms(.sum) > 0.2, "the levels still follow the sound: \(a.rms(.sum))")
            t.check(wait { play(); _ = a.rms(.sum); return engine.pace(for: key) == full }, "read again: full pace")
            t.check(wait { _ = a.rms(.sum); return engine.pace(for: key) == rest }, "digital silence: a quarter second")
            engine.unsubscribe(a)
            engine.drain()
        }
        t.suite("App: Audio spectrum is transformed only while it is read") {
            var s = AudioAnalysisSettings()
            s.fftSize = 1024
            s.fftAttack = 0
            s.fftDecay = 0
            s.rmsAttack = 0
            s.bands = 8
            let a = AudioAnalyzer(settings: s)
            let tone = sine(1000, amplitude: 0.5, seconds: 0.1)
            tone.withUnsafeBufferPointer {
                a.process($0.baseAddress!, stride: 2, frames: tone.count / 2, channels: 2, sampleRate: rate,
                          analyzesSpectrum: false)
            }
            t.equal((0..<8).map { a.band(.sum, index: $0) }.max(), 0, "not transformed")
            t.check(a.rms(.sum) > 0.2, "the levels are")
            feed(a, sine(1000, amplitude: 0.5, seconds: 0.03))
            t.check(((0..<8).map { a.band(.sum, index: $0) }.max() ?? 0) > 0.5, "transformed once asked for again")
            t.check(a.readTimes.spectrum > 0 && a.readTimes.any >= a.readTimes.spectrum, "reads are noted")
        }
        t.suite("App: Audio capture engine") {
            var created: [AudioSourceKey: FakeBackend] = [:]
            let lock = NSLock()
            let engine = makeEngine { key in
                let b = FakeBackend()
                lock.lock(); created[key] = b; lock.unlock()
                return b
            }
            var s = AudioAnalysisSettings()
            s.rmsAttack = 0
            s.rmsDecay = 0
            let a = AudioAnalyzer(settings: s)
            let b = AudioAnalyzer(settings: s)
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            engine.subscribe(a, to: key)
            engine.subscribe(b, to: key)
            engine.drain()
            t.equal(created.count, 1, "one capture for every analyzer of a stream")
            guard let backend = created[key], let ring = backend.ring else {
                t.check(false, "backend started")
                return
            }
            t.equal(backend.starts, 1)
            t.equal(engine.status(for: key).deviceName, "Fake Speakers")
            t.check(engine.status(for: key).running)

            // Audio written by the "real-time thread" reaches both analyzers through the analysis timer. It keeps
            // arriving while the test waits: with zero decay one late look (a busy main thread) could otherwise land
            // after the silence timeout had already put the values back to 0.
            let signal = sine(1000, amplitude: 0.5, seconds: 0.05)
            t.check(wait {
                signal.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!, frames: signal.count / 2,
                                                            channels: 2) }
                return a.rms(.sum) > 0.3 && b.rms(.sum) > 0.3
            }, "analyzers fed: \(a.rms(.sum))")
            // Silence timeout: no frames → the analyzers decay (to 0 with zero decay time).
            t.check(wait { a.rms(.sum) == 0 }, "decays without audio")

            // A second stream (input) gets its own capture.
            let micKey = AudioSourceKey(kind: .input, deviceID: "Mic")
            let c = AudioAnalyzer(settings: s)
            engine.subscribe(c, to: micKey)
            engine.drain()
            t.equal(created.count, 2)

            // Restart request (device change): stop, then a fresh backend after the debounce.
            func current() -> FakeBackend? {
                lock.lock(); defer { lock.unlock() }
                return created[key]
            }
            backend.events?.restart()
            t.check(wait { backend.stops == 1 && current() !== backend }, "restarted")
            guard let second = current() else { return }
            t.equal(second.starts, 1)
            second.events?.restart()
            second.events?.restart()
            t.check(wait { second.stops == 1 }, "a burst of restart requests restarts once")
            engine.drain()
            guard let third = current() else { return }
            t.check(third !== second)
            // A stale backend's late status is ignored.
            second.events?.status(AudioSourceStatus(running: true, deviceName: "Old"))
            engine.drain()
            t.equal(engine.status(for: key).deviceName, "Fake Speakers")

            // Last subscriber gone: the source stops (stopDelay 0 in tests) and forgets its status.
            engine.unsubscribe(a)
            engine.drain()
            t.equal(third.stops, 0, "still one subscriber")
            engine.unsubscribe(b)
            engine.drain()
            engine.drain()
            t.equal(third.stops, 1)
            t.equal(engine.status(for: key).running, false)
            t.equal(engine.activeSourceKeys(), [micKey])
            engine.unsubscribe(c)
            engine.drain()
            engine.drain()
            t.equal(engine.activeSourceKeys().count, 0)

            // Capture not allowed (command-line modes): no backend, a status message.
            let off = makeEngine { _ in FakeBackend() }
            off.isCaptureAllowed = false
            off.subscribe(AudioAnalyzer(settings: s), to: key)
            off.drain()
            t.equal(off.status(for: key).running, false)
            t.check(off.status(for: key).message?.contains("command-line") == true)
            t.check(!AudioCaptureEngine.captureAllowed, "--self-test never captures")

            // A backend that cannot run (permission denied) reports it; no analysis timer runs. The next subscriber
            // (a skin loading or refreshing) retries — here the "permission" has been granted meanwhile.
            var allow = false
            var attempts = 0
            let denied = makeEngine { _ in
                let f = FakeBackend()
                lock.lock(); f.running = allow; attempts += 1; lock.unlock()
                return f
            }
            let d = AudioAnalyzer(settings: s)
            denied.subscribe(d, to: key)
            denied.drain()
            t.equal(denied.status(for: key).message, "denied")
            t.equal(denied.status(for: key).running, false)
            lock.lock(); allow = true; lock.unlock()
            let retry = AudioAnalyzer(settings: s)
            denied.subscribe(retry, to: key)
            t.check(wait { denied.status(for: key).running }, "retried after the refusal")
            t.equal(attempts, 2)
            denied.unsubscribe(d)
            denied.unsubscribe(retry)
            denied.drain()
        }
    }

    // MARK: Capture only while another app plays (E27)

    /// Another app playing sound or not, as the test says (`AudioOutputActivity`). Setting `playing` tells the engine
    /// on the HAL queue, as Core Audio's listeners do.
    final class FakeActivity: AudioOutputActivity {
        private let lock = NSLock()
        private var _playing = false
        /// HAL queue only.
        private var handler: (() -> Void)?
        private(set) var observing = false
        private(set) var reads = 0
        private(set) var observations = 0

        var playing: Bool {
            get { lock.lock(); defer { lock.unlock() }; return _playing }
            set { setPlaying(newValue) }
        }

        /// A missing Core Audio notification changes the property without calling its listener.
        func setPlaying(_ value: Bool, notify: Bool = true) {
            lock.lock(); _playing = value; lock.unlock()
            if notify { AudioHAL.queue.async { self.handler?() } }
        }

        var isObserved: Bool { AudioHAL.queue.sync { observing } }
        var counts: (reads: Int, observations: Int) { AudioHAL.queue.sync { (reads, observations) } }

        func othersPlay() -> Bool { reads += 1; return playing }
        func observe(_ handler: @escaping () -> Void) {
            self.handler = handler
            observing = true
            observations += 1
        }
        func stopObserving() {
            handler = nil
            observing = false
        }
    }

    static func standbyTests(_ t: AppTestRunner) {
        t.suite("App: Audio output activity refreshes process objects and retries failed listeners") {
            guard #available(macOS 14.2, *) else { return }
            let activity = CoreAudioOutputActivity()
            var objects: [AudioObjectID] = [101]
            var playing: Set<AudioObjectID> = []
            var lookedAt: Set<AudioObjectID> = []
            var attempts: [AudioObjectID: Int] = [:]
            activity.processes = { objects }
            activity.othersRunOutput = { current in
                lookedAt = Set(current)
                return !playing.isDisjoint(with: current)
            }
            activity.listen = { object, _, _ in
                attempts[object, default: 0] += 1
                return nil
            }
            AudioHAL.queue.sync {
                activity.observe {}
                t.check(!activity.othersPlay(), "the original player is silent")
                let initialAttempts = attempts
                // A player was quit and reopened with a new Core Audio process object; its list-change
                // notification never arrived. The next reconciliation must inspect the new object anyway.
                objects = [202]
                playing = [202]
                t.check(activity.othersPlay(), "a relaunched player is discovered without a notification")
                t.equal(lookedAt, [202], "the stale process object is no longer queried")
                t.equal(attempts[101], initialAttempts[101], "the old object's listener is no longer retried")
                t.equal(attempts[202], 1, "the new object gets a listener attempt")
                t.check(activity.othersPlay())
                t.equal(attempts[202], 2, "a failed process listener is retried on the next check")
                let system = AudioObjectID(kAudioObjectSystemObject)
                t.equal(attempts[system], (initialAttempts[system] ?? 0) + 2,
                        "a failed process-list listener is retried too")
                activity.stopObserving()
                let stoppedAttempts = attempts
                t.check(activity.othersPlay(), "a one-off read still sees current processes")
                t.equal(attempts, stoppedAttempts, "a one-off read does not reinstall listeners")
            }
        }

        t.suite("App: Audio output activity recovers missed notifications and sleep changes") {
            let activity = FakeActivity()
            let engine = makeEngine { _ in FakeBackend() }
            engine.outputActivity = activity
            engine.standbyDelay = 0.05
            let output = AudioSourceKey(kind: .output, deviceID: nil)
            let input = AudioSourceKey(kind: .input, deviceID: nil)
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            let mic = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(mic, to: input)
            engine.drain()
            t.check(!activity.isObserved, "an input alone does not watch output activity")
            engine.subscribe(a, to: output)
            engine.drain()
            t.check(engine.isWaitingForSound(output))

            activity.setPlaying(true, notify: false)
            let began = ProcessInfo.processInfo.systemUptime
            let recovered = wait(timeout: 3) { engine.status(for: output).running }
            t.check(recovered, "a missed play notification recovers within one activity check")
            if recovered {
                print("    missed play notification recovered in \(String(format: "%.3f", ProcessInfo.processInfo.systemUptime - began)) s")
            }
            activity.setPlaying(false, notify: false)
            t.check(wait(timeout: 3) { engine.isWaitingForSound(output) },
                    "a missed stop notification also returns the capture to standby")

            engine.setSuspended(true)
            engine.drain()
            t.check(!activity.isObserved, "sleep removes the activity listeners")
            let asleep = activity.counts
            activity.setPlaying(true, notify: false)
            Thread.sleep(forTimeInterval: 1.2)
            t.equal(activity.counts.reads, asleep.reads, "sleep has no reconciliation wake-ups")
            t.check(!engine.status(for: output).running, "a change during sleep does not capture")
            engine.setSuspended(false)
            engine.drain()
            t.check(engine.status(for: output).running, "resume reads the changed playing state immediately")
            t.equal(activity.counts.observations, asleep.observations + 1, "resume rebuilds activity listeners")

            // A refresh may resubscribe during the capture's grace period. Stop activity checks as soon as the
            // last output subscriber leaves, then start them again even if that capture is still alive.
            engine.stopDelay = 2
            engine.unsubscribe(a)
            engine.drain()
            t.check(!activity.isObserved, "the remaining input subscriber does not keep activity checks alive")
            let unused = activity.counts.reads
            Thread.sleep(forTimeInterval: 1.2)
            t.equal(activity.counts.reads, unused, "no activity reads without output subscribers")
            engine.subscribe(a, to: output)
            engine.drain()
            t.check(activity.isObserved, "a subscriber returning during the grace period restores observation")
            activity.setPlaying(false, notify: false)
            t.check(wait(timeout: 3) { engine.isWaitingForSound(output) }, "reconciliation was restored too")
            engine.stopDelay = 0
            engine.unsubscribe(a)
            engine.unsubscribe(mic)
            engine.drain()
            engine.drain()
            t.check(engine.activeSourceKeys().isEmpty, "all test captures released")
        }

        t.suite("App: Audio system audio is captured only while another app plays") {
            let activity = FakeActivity()
            var created: [AudioSourceKey: [FakeBackend]] = [:]
            let lock = NSLock()
            let engine = makeEngine { key in
                let b = FakeBackend()
                lock.lock(); created[key, default: []].append(b); lock.unlock()
                return b
            }
            engine.outputActivity = activity
            engine.standbyDelay = 0.05
            func backends(_ key: AudioSourceKey) -> [FakeBackend] {
                lock.lock(); defer { lock.unlock() }
                return created[key] ?? []
            }
            let output = AudioSourceKey(kind: .output, deviceID: nil)
            let input = AudioSourceKey(kind: .input, deviceID: nil)
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            let mic = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(a, to: output)
            engine.subscribe(mic, to: input)
            engine.drain()
            t.equal(backends(output).count, 0, "nothing plays: no tap, so no recording indicator")
            t.check(engine.isWaitingForSound(output))
            let waiting = engine.status(for: output)
            t.check(!waiting.running && waiting.standby)
            t.equal(waiting.deviceStatus, 1, "the device is there: DeviceStatus 1")
            t.equal(backends(input).count, 1, "an input device is read at once")
            t.check(activity.isObserved)

            activity.playing = true
            t.check(wait { backends(output).count == 1 && engine.status(for: output).running },
                    "captures once another app plays")
            t.check(!engine.isWaitingForSound(output))
            t.equal(engine.status(for: output).deviceStatus, 1)
            t.equal(engine.status(for: output).deviceName, "Fake Speakers")
            // Another subscriber (a second visualizer) shares the capture.
            let b = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(b, to: output)
            engine.drain()
            t.equal(backends(output).count, 1)

            activity.playing = false
            t.check(wait { backends(output).first?.stops == 1 && engine.isWaitingForSound(output) },
                    "stops standbyDelay after the last app stopped")
            t.check(!engine.status(for: output).running)
            t.equal(engine.status(for: output).deviceStatus, 1)
            t.equal(backends(input).first?.stops, 0, "the input device goes on")

            activity.playing = true
            t.check(wait { backends(output).count == 2 && engine.status(for: output).running }, "captures again")
            // A gap shorter than standbyDelay (between two tracks) keeps the capture.
            engine.standbyDelay = 0.3
            activity.playing = false
            activity.playing = true
            Thread.sleep(forTimeInterval: 0.5)
            engine.drain()
            t.equal(backends(output).last?.stops, 0, "a short gap keeps the capture")
            t.check(engine.status(for: output).running)

            // Suspended (the Mac asleep) and resumed while nothing plays: it waits again.
            activity.playing = false
            engine.setSuspended(true)
            engine.drain()
            t.equal(backends(output).last?.stops, 1)
            engine.setSuspended(false)
            engine.drain()
            t.check(engine.isWaitingForSound(output), "resumed while nothing plays: waits")
            t.equal(backends(output).count, 2)

            engine.unsubscribe(a)
            engine.unsubscribe(b)
            engine.drain()
            engine.drain()
            t.check(!engine.activeSourceKeys().contains(output), "last subscriber gone: the source goes")
            t.check(!activity.isObserved, "and nobody watches the other apps any more")
            engine.unsubscribe(mic)
            engine.drain()

            // Without an activity source (macOS before 14.2, the demo signal) system audio is captured at once.
            let always = makeEngine { _ in FakeBackend() }
            let c = AudioAnalyzer(settings: AudioAnalysisSettings())
            always.subscribe(c, to: output)
            always.drain()
            t.check(always.status(for: output).running)
            always.unsubscribe(c)
            always.drain()
        }

        t.suite("App: Audio a permission retry preserves a pending device restart") {
            var created: [FakeBackend] = []
            let engine = makeEngine { _ in
                let backend = FakeBackend()
                backend.deliversSilenceWhenRefused = true
                created.append(backend)
                return backend
            }
            engine.silenceCheckInterval = 0
            engine.permissionRetapMinAge = 0.2
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(a, to: key)
            engine.drain()
            guard let first = AudioHAL.queue.sync(execute: { created.first }), let ring = first.ring else {
                return t.check(false, "the first capture started")
            }
            first.events?.restart()
            engine.drain()
            AudioHAL.queue.sync { engine.permissionMayHaveChanged() }
            // The old device begins delivering sound before the scheduled reconnect. A permission-only retry
            // should now be skipped, but it must not have replaced the required device/format restart.
            let samples = [Float](repeating: 0.25, count: 1024)
            t.check(wait(timeout: 1) {
                samples.withUnsafeBufferPointer {
                    ring.write(interleaved: $0.baseAddress!, frames: samples.count / 2, channels: 2)
                }
                return a.rms(.sum) > 0.05
            }, "the old tap starts carrying sound")
            t.equal(AudioHAL.queue.sync { first.stops }, 0, "sound arrived before the pending restart")
            t.check(wait(timeout: 2) { AudioHAL.queue.sync { created.count == 2 } },
                    "the required device restart still runs despite recovered sound")
            t.equal(AudioHAL.queue.sync { first.stops }, 1)
            engine.unsubscribe(a)
            engine.drain()
            engine.drain()
            t.check(engine.activeSourceKeys().isEmpty)
        }

        t.suite("App: Audio the first permission prompt can recover before the silence verdict") {
            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.permissionRetapMinAge = 0.2
            // Keep the real first-look interval: this test must recover well before the ten-second watchdog.
            let output = AudioSourceKey(kind: .output, deviceID: nil)
            let input = AudioSourceKey(kind: .input, deviceID: nil)
            var created: [AudioSourceKey: [AppSelfTest.SilenceBackend]] = [:]
            var permissionChanged: (() -> Void)?
            var observations = 0
            engine.watchPermissionChanges = { changed in
                observations += 1
                permissionChanged = changed
            }
            engine.makeBackend = { key in
                let backend = AppSelfTest.SilenceBackend()
                created[key, default: []].append(backend)
                return backend
            }
            func count(_ key: AudioSourceKey) -> Int { AudioHAL.queue.sync { created[key]?.count ?? 0 } }
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            let mic = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(mic, to: input)
            engine.drain()
            t.equal(AudioHAL.queue.sync { observations }, 0, "an input never watches System Audio Recording")
            engine.subscribe(a, to: output)
            engine.drain()
            t.equal(AudioHAL.queue.sync { observations }, 1, "permission changes are watched at the first tap")
            t.equal(engine.status(for: output).macPermission.number, 0, "silence is not an early refusal verdict")
            let began = ProcessInfo.processInfo.systemUptime
            AudioHAL.queue.sync { permissionChanged?() }
            t.check(wait(timeout: 2) { count(output) == 2 }, "closing the first prompt takes a fresh tap promptly")
            let elapsed = ProcessInfo.processInfo.systemUptime - began
            t.check(elapsed >= engine.permissionRetapMinAge, "the minimum tap age still limits retries")
            t.equal(count(input), 1, "the permission event leaves input capture alone")
            t.equal(engine.status(for: output).macPermission.number, 0, "no refusal is invented during recovery")

            // Another prompt/focus event arrives while the new tap is young. If sound arrives before its delayed
            // retry, keep the recovered tap instead of interrupting it at the end of the minimum-age delay.
            AudioHAL.queue.sync { permissionChanged?() }
            engine.drain()
            let backend = AudioHAL.queue.sync { created[output]?.last }
            t.check(wait(timeout: 1) {
                backend?.feed(0.25)
                return a.rms(.sum) > 0.05
            }, "the current tap starts carrying sound")
            Thread.sleep(forTimeInterval: 0.7)
            t.equal(count(output), 2, "sound arriving during the retry delay cancels that retry")
            AudioHAL.queue.sync { permissionChanged?() }
            engine.drain()
            Thread.sleep(forTimeInterval: 0.4)
            t.equal(count(output), 2, "later focus changes do not retap audio already heard")
            t.equal(count(input), 1)
            engine.unsubscribe(a)
            engine.unsubscribe(mic)
            engine.drain()
            engine.drain()
            t.check(engine.activeSourceKeys().isEmpty)
        }

        t.suite("App: Audio MacPermission 1 is the silence watchdog's verdict") {
            let activity = FakeActivity()
            activity.playing = true
            // The apps playing at each look (by the pid of the app they work for).
            let appsLock = NSLock()
            var apps: Set<pid_t>?
            var turn: pid_t = 600
            func setApps(_ value: Set<pid_t>) { appsLock.lock(); apps = value; appsLock.unlock() }
            var latest: AppSelfTest.SilenceBackend?
            var made = 0
            let lock = NSLock()
            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.silenceCheckInterval = 0.05
            engine.standbyDelay = 0.05
            engine.outputActivity = activity
            engine.appsPlayingAudio = {
                appsLock.lock()
                defer { appsLock.unlock() }
                if let fixed = apps { return fixed }
                turn += 1
                return [turn]
            }
            // No new tap in the first part: the delays and the quick window come later.
            engine.retapDelays = [3600]
            engine.quickRetapWindow = 0
            engine.permissionRetapMinAge = 0
            var watching = 0
            engine.watchPermissionChanges = { _ in watching += 1 }
            engine.makeBackend = { _ in
                let b = AppSelfTest.SilenceBackend()
                lock.lock(); latest = b; made += 1; lock.unlock()
                return b
            }
            func backend() -> AppSelfTest.SilenceBackend? { lock.lock(); defer { lock.unlock() }; return latest }
            func starts() -> Int { lock.lock(); defer { lock.unlock() }; return made }
            let key = AudioSourceKey(kind: .output, deviceID: nil)

            // Measures: a parent, its DeviceStatus child and its MacPermission child.
            let skin = try makeSkin(t, "[Rainmeter]\nUpdate=1000\n[Audio]\nMeasure=Plugin\nPlugin=AudioLevel\n"
                                    + "[Status]\nMeasure=Plugin\nPlugin=AudioLevel\nParent=Audio\nType=DeviceStatus\n"
                                    + "[Access]\nMeasure=Plugin\nPlugin=AudioLevel\nParent=Audio\nType=MacPermission\n",
                                    config: "AudioVerdict")
            guard let parentSection = skin.document.section(named: "Audio"),
                  let statusSection = skin.document.section(named: "Status"),
                  let accessSection = skin.document.section(named: "Access") else { return }
            let parent = AudioLevelMeasure(name: "Audio", section: parentSection, skin: skin, type: "audiolevel")
            let status = AudioLevelMeasure(name: "Status", section: statusSection, skin: skin, type: "audiolevel")
            let access = AudioLevelMeasure(name: "Access", section: accessSection, skin: skin, type: "audiolevel")
            for m in [parent, status, access] {
                m.engine = engine
                m.system = { fakeSnapshot() }
                m.prepareSystem = {}
                m.mayCapture = { _ in true }
                m.parentLookup = { $0 == "Audio" ? parent : nil }
                m.readOptions()
            }
            func read(_ m: AudioLevelMeasure) -> String { "\(Int(m.computeValue())) \(m.pluginString ?? "nil")" }
            t.equal(access.automaticMaxValue, 2)
            _ = parent.computeValue()   // the first update subscribes
            engine.drain()
            t.check(engine.status(for: key).running)
            t.equal(status.computeValue(), 1, "capturing")
            t.equal(read(access), "0 ", "nothing is missing")

            // Silence while a different app plays at each look is no verdict: the same app must play at both.
            t.check(!wait(timeout: 0.6) {
                engine.status(for: key).refusalSuspected
            }, "a different app at every look")
            setApps([501])
            t.check(wait { engine.status(for: key).refusalSuspected }, "silence at two looks while the same app plays")
            t.equal(read(access), "1 System Audio Recording")
            t.equal(status.computeValue(), 1, "DeviceStatus stays Rainmeter's 0 or 1: the device is there")
            t.equal(engine.status(for: key).permissionNote, AudioCaptureEngine.silenceNote)
            _ = parent.computeValue()
            t.check(skin.issues.contains(AudioCaptureEngine.silenceNote), "a compatibility note too")
            t.check(wait { watching == 1 }, "the verdict watches for a permission given in System Settings")

            // The verdict keeps the tap between looks (no new tap until the first delay is over).
            let kept = starts()
            Thread.sleep(forTimeInterval: 0.3)
            t.equal(starts(), kept, "the tap is kept")

            // The verdict outlasts the capture: waiting for sound, and in the next capture.
            activity.playing = false
            t.check(wait { engine.isWaitingForSound(key) }, "nothing plays: waits")
            t.equal(read(access), "1 System Audio Recording", "still refused while it waits")
            t.equal(status.computeValue(), 1)
            let waiting = starts()
            activity.playing = true
            t.check(wait { starts() > waiting && engine.status(for: key).running }, "captures again")
            t.equal(read(access), "1 System Audio Recording", "and the verdict stands from the start")

            // Leaving System Settings takes a new tap at once.
            let beforeSettings = starts()
            AudioHAL.queue.sync { engine.permissionMayHaveChanged() }
            t.check(wait { starts() > beforeSettings && engine.status(for: key).running }, "a new tap after System Settings")

            // Sound: the permission is there.
            t.check(wait {
                backend()?.feed(0.25)
                return !engine.status(for: key).refusalSuspected
            }, "sound clears the verdict")
            t.check(engine.status(for: key).permissionNote == nil)
            t.equal(read(access), "0 ")
            t.equal(status.computeValue(), 1)
            _ = parent.computeValue()
            t.check(!skin.issues.contains(AudioCaptureEngine.silenceNote), "the note is taken back")

            // Once sound was heard, silence while other apps run their output is only silence.
            activity.playing = false
            t.check(wait { engine.isWaitingForSound(key) })
            let heard = starts()
            activity.playing = true
            t.check(wait { starts() > heard && engine.status(for: key).running })
            Thread.sleep(forTimeInterval: 0.4)
            t.equal(read(access), "0 ", "no verdict after sound was heard")
            t.equal(starts(), heard + 1, "and no new taps")
            withExtendedLifetime((parent, status, access)) {}
        }

        t.suite("App: Audio new taps while the verdict stands come further and further apart, then stop") {
            let appsLock = NSLock()
            var apps: Set<pid_t> = [501]
            func setApps(_ value: Set<pid_t>) { appsLock.lock(); apps = value; appsLock.unlock() }
            var made = 0
            let lock = NSLock()
            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.silenceCheckInterval = 0.05
            engine.appsPlayingAudio = { appsLock.lock(); defer { appsLock.unlock() }; return apps }
            engine.retapDelays = [0.2, 0.6]
            // The delays alone (the quick window has a test of its own).
            engine.quickRetapWindow = 0
            engine.makeBackend = { _ in
                lock.lock(); made += 1; lock.unlock()
                return AppSelfTest.SilenceBackend()
            }
            func starts() -> Int { lock.lock(); defer { lock.unlock() }; return made }
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(a, to: key)
            engine.drain()
            t.check(wait { engine.status(for: key).refusalSuspected }, "the verdict")
            let verdict = Date()
            let first = starts()
            t.check(wait { starts() == first + 1 }, "a first new tap")
            let firstGap = Date().timeIntervalSince(verdict)
            t.check(firstGap >= 0.12, "after the first delay: \(firstGap)")
            let second = Date()
            t.check(wait { starts() == first + 2 }, "a second one")
            let secondGap = Date().timeIntervalSince(second)
            t.check(secondGap >= 0.45, "after the longer delay: \(secondGap)")
            // The delays are used up: no more new taps while the same app plays.
            Thread.sleep(forTimeInterval: 1.0)
            t.equal(starts(), first + 2, "no more new taps")
            t.check(engine.status(for: key).refusalSuspected, "the verdict stands")
            // Another app starts playing: the delays start again.
            setApps([501, 502])
            t.check(wait { starts() == first + 3 }, "another app plays: a new tap")
            engine.unsubscribe(a)
            engine.drain()
            engine.drain()
        }

        t.suite("App: Audio while the verdict stands, every look takes a new tap for a while, then the delays go on") {
            // The uptimes at which taps were taken.
            var taken: [TimeInterval] = []
            let lock = NSLock()
            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.silenceCheckInterval = 0.05
            engine.appsPlayingAudio = { [501] }
            // Every look for 2.5 s after the verdict (a look 0.05 s after each tap, the tap 0.3 s after the look); the
            // first delay falls in that window, the second one ends 6 s after the look that used the first. The window
            // holds several looks even when a busy Mac coalesces the 0.05 s timers into about a second per look and
            // tap, and the second delay ends well after the window's last tap.
            engine.quickRetapWindow = 2.5
            engine.retapDelays = [0.2, 6]
            engine.makeBackend = { _ in
                lock.lock(); taken.append(ProcessInfo.processInfo.systemUptime); lock.unlock()
                return AppSelfTest.SilenceBackend()
            }
            func taps() -> [TimeInterval] { lock.lock(); defer { lock.unlock() }; return taken }
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(a, to: key)
            engine.drain()
            t.check(wait { engine.status(for: key).refusalSuspected }, "the verdict")
            let verdict = ProcessInfo.processInfo.systemUptime
            let before = taps().count
            // Taps up to 4.5 s after the verdict belong to the window (2.5 s, plus a slow look and tap); the delayed one
            // comes at least 6 s after the look that used the first delay, which came after the verdict.
            t.check(wait { taps().count >= before + 2 }, "new taps, one look after another")
            t.check(wait { (taps().last ?? 0) > verdict + 4.5 }, "and one more after the window, when the delay is over")
            let after = Array(taps().dropFirst(before))
            let quick = after.filter { $0 <= verdict + 4.5 }
            let late = after.filter { $0 > verdict + 4.5 }
            t.check(quick.count >= 2, "at every look in the window: \(quick.map { $0 - verdict })")
            t.check((late.first ?? 0) - verdict >= 5.5, "then the next delay: \(late.map { $0 - verdict })")
            // The delays are used up.
            Thread.sleep(forTimeInterval: 1.0)
            t.equal(taps().count, before + after.count, "no more new taps")
            t.check(engine.status(for: key).refusalSuspected, "the verdict stands")
            engine.unsubscribe(a)
            engine.drain()
            engine.drain()
        }

        t.suite("App: Audio a permission that may have changed takes a new tap at once, once the tap is old enough") {
            var taken: [TimeInterval] = []
            let lock = NSLock()
            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.silenceCheckInterval = 0.05
            engine.appsPlayingAudio = { [501] }
            // No new taps of the watchdog's own: only the permission changes take them.
            engine.quickRetapWindow = 0
            engine.retapDelays = [3600]
            engine.permissionRetapMinAge = 1.5
            engine.makeBackend = { _ in
                lock.lock(); taken.append(ProcessInfo.processInfo.systemUptime); lock.unlock()
                return AppSelfTest.SilenceBackend()
            }
            func taps() -> [TimeInterval] { lock.lock(); defer { lock.unlock() }; return taken }
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            let a = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(a, to: key)
            engine.drain()
            t.check(wait { engine.status(for: key).refusalSuspected }, "the verdict")
            let count = taps().count
            // The tap is older than permissionRetapMinAge: the new one comes at once.
            let oldEnough = (taps().last ?? 0) + 1.6
            let now = ProcessInfo.processInfo.systemUptime
            if oldEnough > now { Thread.sleep(forTimeInterval: oldEnough - now) }
            let asked = ProcessInfo.processInfo.systemUptime
            AudioHAL.queue.sync { engine.permissionMayHaveChanged() }
            t.check(wait { taps().count == count + 1 }, "a new tap")
            t.check((taps().last ?? 0) - asked < 1.2, "at once: \((taps().last ?? 0) - asked)")
            // Again straight away (taking the tap may have brought macOS's prompt up, and the prompt went away): the
            // next one waits until this one is permissionRetapMinAge old.
            let young = taps().last ?? 0
            AudioHAL.queue.sync { engine.permissionMayHaveChanged() }
            t.check(wait { taps().count == count + 2 }, "then another")
            t.check((taps().last ?? 0) - young >= 1.4, "once the tap is old enough: \((taps().last ?? 0) - young)")
            engine.unsubscribe(a)
            engine.drain()
            engine.drain()
        }

        t.suite("App: Audio a permission may have changed when System Settings or the prompt goes, or Deskset turns active or inactive") {
            t.check(AudioPermissions.isPermissionApp("com.apple.systempreferences"), "System Settings")
            t.check(AudioPermissions.isPermissionApp("com.apple.UserNotificationCenter"), "macOS's permission prompts")
            t.check(!AudioPermissions.isPermissionApp("com.apple.Safari"))
            t.check(!AudioPermissions.isPermissionApp(nil))
            // Stand-ins for NSWorkspace's and the app's notification centers.
            let workspace = NotificationCenter()
            let app = NotificationCenter()
            var calls = 0
            AudioPermissions.watchPermissionChanges(workspace: workspace, app: app) { calls += 1 }
            // The next main-queue block runs after observer registration, even on a busy runner.
            var registered = false
            DispatchQueue.main.async { registered = true }
            guard AppSelfTest.spin(until: { registered }) else {
                return t.check(false, "permission observers registered")
            }
            app.post(name: NSApplication.didBecomeActiveNotification, object: nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            t.equal(calls, 1, "Deskset became active")
            app.post(name: NSApplication.didResignActiveNotification, object: nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            t.equal(calls, 2, "and inactive")
            // Another app, or none named, going away changes nothing.
            workspace.post(name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
            workspace.post(name: NSWorkspace.didTerminateApplicationNotification, object: nil,
                           userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current])
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            t.equal(calls, 2, "not for other apps")
        }

        t.suite("App: Audio !DisableMeasure releases the capture") {
            let ini = """
            [Rainmeter]
            Update=1000
            [MeasureAudio]
            Measure=Plugin
            Plugin=AudioLevel
            RMSAttack=0
            RMSDecay=3600000
            [MeasureRMS]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=RMS
            """
            let skin = try makeSkin(t, ini, config: "AudioDisable")
            var created: [FakeBackend] = []
            let lock = NSLock()
            let engine = makeEngine { _ in
                let b = FakeBackend()
                lock.lock(); created.append(b); lock.unlock()
                return b
            }
            func backends() -> [FakeBackend] { lock.lock(); defer { lock.unlock() }; return created }
            guard let parent = skin.measure(named: "MeasureAudio") as? AudioLevelMeasure,
                  let child = skin.measure(named: "MeasureRMS") as? AudioLevelMeasure else {
                return t.check(false, "the skin's measures are AudioLevel measures")
            }
            for m in [parent, child] {
                m.engine = engine
                m.system = { fakeSnapshot() }
                m.prepareSystem = {}
                m.mayCapture = { _ in true }
            }
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            skin.update()
            engine.drain()
            t.check(parent.subscribed)
            t.equal(backends().count, 1)
            guard let ring = backends().first?.ring else { return t.check(false, "the capture started") }
            let signal = sine(1000, amplitude: 0.5, seconds: 0.05)
            t.check(wait {
                signal.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!, frames: signal.count / 2,
                                                            channels: 2) }
                skin.update()
                return child.value > 0.3
            }, "the child reads the sound: \(child.value)")

            skin.execute("[!DisableMeasure MeasureAudio]", from: nil)
            engine.drain()
            engine.drain()
            t.check(!parent.subscribed, "the parent lets its analyzer go")
            t.equal(backends().first?.stops, 1, "the capture stops (stopDelay 0 here)")
            t.check(!engine.activeSourceKeys().contains(key))
            t.check(wait { skin.update(); return child.value == 0 }, "its children read 0")

            skin.execute("[!EnableMeasure MeasureAudio]", from: nil)
            skin.update()
            engine.drain()
            t.check(parent.subscribed, "enabled: subscribed again at its next update")
            t.equal(backends().count, 2)
            t.check(engine.status(for: key).running)
            skin.close()
            engine.drain()
            engine.drain()
        }
    }

    /// A system-audio capture that runs, carries silence and says what the silence watchdog says of a refused
    /// permission (as `DESKSET_AUDIO_DEMO=refused` does).
    final class RefusedBackend: AudioCaptureBackend {
        let deviceID: AudioObjectID? = 7
        func start(ring: AudioRingBuffer, events: AudioBackendEvents) -> AudioSourceStatus {
            var s = AudioSourceStatus(running: true, deviceName: "Fake", deviceUID: "Fake", format: "", sampleRate: 48000,
                                      channels: 2)
            s.refusalSuspected = true
            s.permissionNote = AudioCaptureEngine.silenceNote
            return s
        }
        func stop() {}
    }

    /// System audio on macOS 13 – 14.1 with Screen Recording refused: nothing runs, and the status says which
    /// permission is missing.
    final class ScreenRefusedBackend: AudioCaptureBackend {
        let deviceID: AudioObjectID? = 7
        func start(ring: AudioRingBuffer, events: AudioBackendEvents) -> AudioSourceStatus {
            var s = AudioSourceStatus(message: "Screen Recording is off", permissionNote: AudioPermissions.screenRecordingNote)
            s.missingPermission = .screenRecording
            return s
        }
        func stop() {}
    }

    static func stationeryTests(_ t: AppTestRunner) {
        t.suite("App: Audio Stationery visualizers say System Audio Recording is refused") {
            guard let defaults = Paths.repositoryFolder("DefaultSkins") else {
                print("    (skipped: DefaultSkins not found; run from the repository)")
                return
            }
            // A copy: the widgets write their own files.
            let root = t.temporaryDirectory("stationery-audio")
            try FileManager.default.copyItem(at: defaults.appendingPathComponent("Stationery"),
                                             to: root.appendingPathComponent("Stationery"))
            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.makeBackend = { _ in RefusedBackend() }
            func file(_ config: String, _ name: String = "Medium.ini") -> URL {
                root.appendingPathComponent("Stationery/\(config)/\(name)")
            }
            func load(_ config: String, _ name: String = "Medium.ini") throws -> Skin {
                // The last widget's source goes first (stopDelay 0), so this one starts its own capture.
                engine.drain()
                engine.drain()
                let skin = Skin(config: "Stationery\\\(config)", fileURL: file(config, name), skinsDirectory: root,
                                system: SystemMonitor.shared, host: host)
                try skin.load()
                for case let m as AudioLevelMeasure in skin.measures {
                    m.engine = engine
                    m.mayCapture = { _ in true }
                    m.system = { fakeSnapshot() }
                    m.prepareSystem = {}
                }
                skin.update()   // the parent subscribes
                engine.drain()
                // MacPermission is read every 15 updates while the widgets move (every 30 for Studio VU's row), and
                // Studio VU's grace for a capture that does not start takes 4 of its lamp steps.
                for _ in 0..<80 { skin.update() }
                return skin
            }
            func variable(_ config: String, _ key: String, _ name: String = "Medium.ini") -> String? {
                let text = (try? String(contentsOf: file(config, name), encoding: .utf8)) ?? ""
                guard let line = text.components(separatedBy: "\n").first(where: { $0.hasPrefix(key + "=") }) else {
                    return nil
                }
                return String(line.dropFirst(key.count + 1))
            }

            let spectrum = try load("Spectrum")
            t.equal(spectrum.meter(named: "MeterNoticeTitle")?.hidden, false, "Spectrum shows its Notice")
            t.equal((spectrum.meter(named: "MeterNoticeTitle") as? StringMeter)?.text, "Allow System Audio Recording")
            t.equal(spectrum.meter(named: "MeterBar0")?.hidden, true, "the bars rest")
            t.check(spectrum.issues.contains(AudioCaptureEngine.silenceNote), "and a compatibility note")
            // (The render host leaves the refresh out; the file shows the tempo the widget chose.)
            t.equal(variable("Spectrum", "Tempo"), "Rest", "a Notice runs at the Rest tempo")
            spectrum.close()

            // The Strip has no card, but shows the Notice too, in place of its bars and its row of dots.
            let strip = try load("Spectrum", "Strip.ini")
            for meter in ["MeterNoticeSymbol", "MeterNoticeTitle", "MeterNoticeBody", "MeterNoticeAction"] {
                t.equal(strip.meter(named: meter)?.hidden, false, "the Strip shows its Notice: \(meter)")
            }
            t.equal((strip.meter(named: "MeterNoticeTitle") as? StringMeter)?.text, "Allow System Audio Recording")
            t.equal((strip.meter(named: "MeterNoticeBody") as? StringMeter)?.text,
                    "Spectrum needs it to draw the sound your Mac plays. Nothing is recorded or saved.")
            t.equal((strip.meter(named: "MeterNoticeAction") as? StringMeter)?.text, "Open Privacy Settings")
            t.equal(strip.meter(named: "MeterRestDots")?.hidden, true, "not the dots")
            t.equal(strip.meter(named: "MeterBar0")?.hidden, true, "nor the bars")
            t.check(strip.meter(named: "MeterHitArea")?.toolTipText.contains("System Audio Recording") == true,
                    "its tooltip says what to allow")
            t.equal(variable("Spectrum", "Tempo", "Strip.ini"), "Rest", "the Strip's Notice runs at the Rest tempo")
            strip.close()

            let studio = try load("StudioVU")
            t.equal((studio.meter(named: "MeterTitle") as? StringMeter)?.text, "Allow System Audio Recording",
                    "Studio VU says so in its row")
            t.equal((studio.meter(named: "MeterArtist") as? StringMeter)?.text, "Open Privacy Settings")
            t.equal(studio.meter(named: "MeterTime")?.hidden, true)
            t.check(studio.meter(named: "MeterTitle")?.toolTipText.contains("System Audio Recording") == true,
                    "its tooltip says where: \(studio.meter(named: "MeterTitle")?.toolTipText ?? "")")
            t.equal(variable("StudioVU", "StudioFast"), "0", "the needles can't move: the slow tempo")
            t.equal(variable("StudioVU", "StudioLive"), "1", "the lamps stay as they are")
            studio.close()

            // macOS 13 – 14.1 (the OS check made to match): Screen Recording refused.
            engine.makeBackend = { _ in ScreenRefusedBackend() }
            for url in [file("Spectrum"), file("StudioVU"), file("Spectrum", "Strip.ini")] {
                var text = try String(contentsOf: url, encoding: .utf8)
                text = text.replacingOccurrences(of: "\nTempo=Rest\n", with: "\nTempo=Live\n")
                    .replacingOccurrences(of: "\nTempoLive=0\n", with: "\nTempoLive=1\n")
                    .replacingOccurrences(of: "\nStudioFast=0\n", with: "\nStudioFast=1\n")
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
            let audioInc = root.appendingPathComponent("Stationery/@Resources/Spectrum/Audio.inc")
            for url in [audioInc, file("StudioVU")] {
                let text = try String(contentsOf: url, encoding: .utf8)
                t.check(text.contains("IfMatch=^macOS (13|14\\.[01])(\\.|$)"), "\(url.lastPathComponent): the OS check")
                try text.replacingOccurrences(of: "IfMatch=^macOS (13|14\\.[01])(\\.|$)", with: "IfMatch=^macOS")
                    .write(to: url, atomically: true, encoding: .utf8)
            }
            let oldSpectrum = try load("Spectrum")
            t.equal((oldSpectrum.meter(named: "MeterNoticeTitle") as? StringMeter)?.text, "Allow Screen Recording")
            t.equal(oldSpectrum.meter(named: "MeterNoticeTitle")?.hidden, false)
            oldSpectrum.close()
            let oldStrip = try load("Spectrum", "Strip.ini")
            t.equal((oldStrip.meter(named: "MeterNoticeTitle") as? StringMeter)?.text, "Allow Screen Recording",
                    "the Strip on macOS 13 – 14.1")
            t.equal((oldStrip.meter(named: "MeterNoticeBody") as? StringMeter)?.text,
                    "Spectrum hears system audio through Screen Recording. Allow Deskset, then quit and reopen it.")
            t.equal(oldStrip.meter(named: "MeterNoticeTitle")?.hidden, false)
            t.equal(oldStrip.meter(named: "MeterRestDots")?.hidden, true)
            oldStrip.close()
            let oldStudio = try load("StudioVU")
            t.equal((oldStudio.meter(named: "MeterTitle") as? StringMeter)?.text, "Allow Screen Recording",
                    "Studio VU on macOS 13 – 14.1")
            t.equal((oldStudio.meter(named: "MeterArtist") as? StringMeter)?.text, "Open Privacy Settings")
            t.check(oldStudio.meter(named: "MeterTitle")?.toolTipText.contains("Screen Recording") == true,
                    "\(oldStudio.meter(named: "MeterTitle")?.toolTipText ?? "")")
            oldStudio.close()

            // A capture that does not start, with nothing said about why (macOS 13 – 14.1): after a few seconds the
            // row asks for Screen Recording too.
            engine.makeBackend = { _ in
                let f = FakeBackend()
                f.running = false
                return f
            }
            let silentStudio = try load("StudioVU")
            t.equal((silentStudio.meter(named: "MeterTitle") as? StringMeter)?.text, "Allow Screen Recording",
                    "no capture a few seconds after load")
            silentStudio.close()
            engine.drain()
            engine.drain()
        }
    }

    static func stripComeUpTests(_ t: AppTestRunner) {
        t.suite("App: Audio Stationery Spectrum strip comes up in view at rest for a Notice or a refused player") {
            guard let defaults = Paths.repositoryFolder("DefaultSkins") else {
                print("    (skipped: DefaultSkins not found; run from the repository)")
                return
            }
            let root = t.temporaryDirectory("stationery-strip")
            try FileManager.default.copyItem(at: defaults.appendingPathComponent("Stationery"),
                                             to: root.appendingPathComponent("Stationery"))
            // At rest (the tempo a Notice and the quiet write into the strip), with Hide When Idle on.
            func edit(_ path: String, _ pairs: [(String, String)]) throws {
                let url = root.appendingPathComponent("Stationery/" + path)
                var text = try String(contentsOf: url, encoding: .utf8)
                for (old, new) in pairs {
                    t.check(text.contains(old), "\(path): \(old)")
                    text = text.replacingOccurrences(of: old, with: new)
                }
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
            try edit("Spectrum/Strip.ini", [("\nTempo=Live\n", "\nTempo=Rest\n"), ("\nTempoLive=1\n", "\nTempoLive=0\n")])
            try edit("@Resources/Variables.inc", [("\nHideSpectrumWhenIdle=0", "\nHideSpectrumWhenIdle=1")])

            let engine = AudioCaptureEngine()
            engine.isCaptureAllowed = true
            engine.stopDelay = 0
            engine.makeBackend = { _ in FakeBackend() }
            let key = AudioSourceKey(kind: .output, deviceID: nil)
            let backend = PermissionBackendHolder()
            let center = NowPlayingCenter(backend: backend.backend)
            center.forceLive = true
            center.interval = 3600
            center.log = { _ in }
            /// The strip's first update, as after a refresh: returns whether it would come up hidden.
            func firstUpdate() throws -> (hide: Double?, comeUp: Double?, mode: Double?) {
                let skin = Skin(config: "Stationery\\Spectrum", fileURL: root.appendingPathComponent("Stationery/Spectrum/Strip.ini"),
                                skinsDirectory: root, system: SystemMonitor.shared, host: host)
                try skin.load()
                for case let m as AudioLevelMeasure in skin.measures {
                    m.engine = engine
                    m.mayCapture = { _ in true }
                    m.system = { fakeSnapshot() }
                    m.prepareSystem = {}
                }
                for case let m as NowPlayingClientMeasure in skin.measures { m.center = center }
                var result: (Double?, Double?, Double?) = (nil, nil, nil)
                MediaUITests.inline([center.worker]) {
                    skin.update()
                    result = (skin.measure(named: "MeasureStripHide")?.value,
                              skin.measure(named: "MeasureStripComeUp")?.value, skin.measure(named: "MeasureMode")?.value)
                }
                skin.close()
                engine.drain()
                engine.drain()
                return result
            }

            // Nothing refused (no player runs): it rests hidden, so it comes up hidden.
            backend.backend.running = []
            let plain = try firstUpdate()
            t.equal(plain.mode, 1, "at rest")
            t.equal(plain.hide, 1, "rests hidden")
            t.equal(plain.comeUp, 1, "comes up hidden")

            // The verdict kept by the capture across the refresh: the Notice, in view.
            // The first skin is released on return from firstUpdate(), after its drains. Wait for its capture to
            // stop too: otherwise the next subscription can keep the previous backend alive instead of making this one.
            t.check(wait { engine.activeSourceKeys().isEmpty }, "the previous capture stopped")
            engine.makeBackend = { _ in RefusedBackend() }
            let kept = AudioAnalyzer(settings: AudioAnalysisSettings())
            engine.subscribe(kept, to: key)
            t.check(wait { engine.status(for: key).macPermission.number == 1 }, "the capture has a refusal to keep")
            let notice = try firstUpdate()
            t.equal(notice.mode, 2, "the Notice")
            t.equal(notice.hide, 0)
            t.equal(notice.comeUp, 0, "a Notice comes up in view")
            engine.unsubscribe(kept)
            t.check(wait { engine.activeSourceKeys().isEmpty }, "the refused capture stopped")

            // Music refused Automation (at rest): in view, so its tooltip can say where to allow it.
            engine.makeBackend = { _ in FakeBackend() }
            backend.backend.running = [.music]
            MediaUITests.inline([center.worker]) {
                let subscription = center.subscribe(live: true)
                center.poll()
                withExtendedLifetime(subscription) {}
            }
            let refused = try firstUpdate()
            t.equal(refused.mode, 1, "at rest")
            t.equal(refused.hide, 0, "a refused player keeps the strip in view")
            t.equal(refused.comeUp, 0)
        }
    }

    /// Music running, with Automation refused (for widgets that read NowPlaying).
    final class PermissionBackendHolder {
        let backend = MediaUIReviewTests.PermissionBackend()
        init() {
            backend.running = [.music]
            backend.peeked[.music] = .refused
            backend.answers[.music] = .denied
        }
    }

    // MARK: AudioLevel measure

    /// A loaded skin from `ini` (in a temporary Skins folder) with a render host.
    static func makeSkin(_ t: AppTestRunner, _ ini: String, config: String = "AudioTest") throws -> Skin {
        let root = t.temporaryDirectory("audio")
        let dir = root.appendingPathComponent(config, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("Test.ini")
        try ini.write(to: file, atomically: true, encoding: .utf8)
        let skin = Skin(config: config, fileURL: file, skinsDirectory: root, system: SystemMonitor.shared,
                        host: host)
        try skin.load()
        return skin
    }

    static let host = RenderHost()

    static func fakeSnapshot() -> AudioSystemSnapshot {
        var s = AudioSystemSnapshot()
        s.loaded = true
        s.devices = [
            AudioDeviceInfo(id: 10, uid: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers", inputChannels: 0,
                            outputChannels: 2, sampleRate: 48000, canBeDefaultOutput: true, canBeDefaultInput: false),
            AudioDeviceInfo(id: 11, uid: "BuiltInMicrophoneDevice", name: "MacBook Pro Microphone", inputChannels: 1,
                            outputChannels: 0, sampleRate: 48000, canBeDefaultOutput: false, canBeDefaultInput: true),
            AudioDeviceInfo(id: 12, uid: "USB-DAC-1", name: "USB DAC", inputChannels: 0, outputChannels: 2,
                            sampleRate: 44100, canBeDefaultOutput: true, canBeDefaultInput: false),
            AudioDeviceInfo(id: 13, uid: "Hidden-Agg", name: "Aggregate", inputChannels: 2, outputChannels: 2,
                            sampleRate: 48000, canBeDefaultOutput: false, canBeDefaultInput: false),
        ]
        s.defaultOutput = 10
        s.defaultInput = 11
        s.output = AudioOutputState(deviceID: 10, name: "MacBook Pro Speakers", volume: 0.5, muted: false,
                                    canSetVolume: true, canMute: true)
        return s
    }

    static func measureTests(_ t: AppTestRunner) {
        t.suite("App: Audio AudioLevel measure") {
            let ini = """
            [Rainmeter]
            Update=25

            [Variables]
            ChildType=RMS

            [MeasureAudio]
            Measure=Plugin
            Plugin=AudioLevel
            Port=Output
            RMSAttack=0
            RMSDecay=3600000
            PeakAttack=0
            PeakDecay=3600000
            FFTSize=1024
            FFTOverlap=512
            FFTAttack=0
            FFTDecay=3600000
            Bands=8
            FreqMin=50
            FreqMax=12800

            [MeasureLeft]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Channel=L
            Type=#ChildType#
            DynamicVariables=1

            [MeasureBand]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=Band
            BandIdx=4

            [MeasureBandFreq]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=BandFreq
            BandIdx=0

            [MeasureFFTFreq]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=FFTFreq
            FFTIdx=512

            [MeasureName]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=DeviceName

            [MeasureID]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=DeviceID

            [MeasureList]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=DeviceList

            [MeasureStatus]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=DeviceStatus

            [MeasureFormat]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureAudio
            Type=Format

            [MeasureOrphan]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=NoSuchMeasure
            Type=RMS

            [MeasureGrandchild]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureLeft
            Type=RMS

            [MeasureMic]
            Measure=Plugin
            Plugin=AudioLevel
            Port=Input
            ID=MacBook Pro Microphone
            Type=DeviceName

            [MeasureMicList]
            Measure=Plugin
            Plugin=AudioLevel
            Parent=MeasureMic
            Type=DeviceList

            [MeterText]
            Meter=String
            MeasureName=MeasureLeft
            """
            let skin = try makeSkin(t, ini)
            withExtendedLifetime(skin) {
                var backends: [AudioSourceKey: FakeBackend] = [:]
                let lock = NSLock()
                let engine = makeEngine { key in
                    let b = FakeBackend()
                    lock.lock(); backends[key] = b; lock.unlock()
                    return b
                }
                var measures: [String: AudioLevelMeasure] = [:]
                let names = ["MeasureAudio", "MeasureLeft", "MeasureBand", "MeasureBandFreq", "MeasureFFTFreq",
                             "MeasureName", "MeasureID", "MeasureList", "MeasureStatus", "MeasureFormat",
                             "MeasureOrphan", "MeasureGrandchild", "MeasureMic", "MeasureMicList"]
                for n in names {
                    guard let section = skin.document.section(named: n) else { continue }
                    let m = AudioLevelMeasure(name: n, section: section, skin: skin, type: "audiolevel")
                    m.engine = engine
                    m.system = { fakeSnapshot() }
                    m.prepareSystem = {}
                    m.mayCapture = { _ in true }
                    m.parentLookup = { measures[$0.lowercased()] }
                    measures[n.lowercased()] = m
                }
                for n in names { measures[n.lowercased()]?.readOptions() }
                engine.drain()
                func m(_ n: String) -> AudioLevelMeasure { measures[n.lowercased()]! }

                t.equal(backends.count, 0, "reading the options captures nothing")
                // The parents' first update subscribes them.
                _ = m("MeasureAudio").computeValue()
                _ = m("MeasureMic").computeValue()
                engine.drain()
                t.equal(backends.count, 2, "two parents (output and input) → two captures")
                t.equal(m("MeasureAudio").parentOptions?.analysis.bands, 8)
                t.check(m("MeasureLeft").parentOptions == nil, "a child has no parent options")
                t.equal(m("MeasureAudio").computeValue(), 0, "a parent without Type reads 0")

                // Audio arrives through the parent's capture (left channel loud), so only the analysis thread touches
                // its analyzer. The longest decay time (with attack 0) holds the values through the silence that
                // follows, however late the checks below run.
                t.check(m("MeasureAudio").analyzer != nil, "parent has an analyzer")
                lock.lock()
                let ring = m("MeasureAudio").parentOptions.flatMap { backends[$0.sourceKey]?.ring }
                lock.unlock()
                guard let ring else {
                    t.check(false, "the parent's capture started")
                    return
                }
                let signal = sine(1000, amplitude: 0.5, seconds: 0.2, channel: 0)
                var dropped = -1
                t.check(wait {
                    // A write that meets the analysis thread's read is dropped (the real-time writer never waits).
                    if ring.droppedSlices != dropped {
                        dropped = ring.droppedSlices
                        signal.withUnsafeBufferPointer { ring.write(interleaved: $0.baseAddress!,
                                                                    frames: signal.count / 2, channels: 2) }
                    }
                    return abs(m("MeasureLeft").computeValue() - 0.5 / 2.0.squareRoot()) < 0.01
                }, "fed: \(m("MeasureLeft").computeValue())")
                // Type follows a variable (DynamicVariables=1): Peak now.
                skin.setVariable("ChildType", "Peak")
                m("MeasureLeft").readOptions()
                t.equal(m("MeasureLeft").child.type, .peak)
                t.close(m("MeasureLeft").computeValue(), 0.5, accuracy: 0.01)
                // Bands: 8 octave bands 50…12800 Hz; 1 kHz lies in band 4 (800–1600 Hz).
                t.check(m("MeasureBand").computeValue() > 0.5, "band 4 lit")
                t.close(m("MeasureBandFreq").computeValue(), (50 * 100).squareRoot(), accuracy: 1e-6)
                t.close(m("MeasureFFTFreq").computeValue(), 24000, accuracy: 1e-6, "Nyquist of the stream")
                t.close(m("MeasureFFTFreq").automaticMaxValue, 24000, accuracy: 1e-6)

                // Device strings: from the capture status (fake backend) when it runs.
                t.equal(m("MeasureName").computeValue(), 0)
                t.equal(m("MeasureName").pluginString, "Fake Speakers")
                _ = m("MeasureID").computeValue()
                t.equal(m("MeasureID").pluginString, "FakeUID")
                t.equal(m("MeasureStatus").computeValue(), 1)
                _ = m("MeasureFormat").computeValue()
                t.equal(m("MeasureFormat").pluginString, "48000 Hz, 32-bit float, 2 channels")
                _ = m("MeasureList").computeValue()
                t.equal(m("MeasureList").pluginString,
                        "BuiltInSpeakerDevice: MacBook Pro Speakers\nUSB-DAC-1: USB DAC",
                        "output devices only, UID: Name per line")
                _ = m("MeasureMicList").computeValue()
                t.equal(m("MeasureMicList").pluginString, "BuiltInMicrophoneDevice: MacBook Pro Microphone")
                t.equal(m("MeasureMic").parentOptions?.port, .input)
                t.equal(m("MeasureMic").parentOptions?.deviceID, "MacBook Pro Microphone")
                _ = m("MeasureMic").computeValue()
                t.equal(m("MeasureMic").pluginString, "Fake Speakers", "a parent with Type answers itself")

                // Broken wiring reads 0 and does not crash.
                t.equal(m("MeasureOrphan").computeValue(), 0)
                t.equal(m("MeasureGrandchild").computeValue(), 0)

                // Without a running capture the device facts come from the device list.
                let offline = AudioLevelMeasure(name: "MeasureName", section: skin.document.section(named: "MeasureName")!,
                                                skin: skin, type: "audiolevel")
                offline.system = { fakeSnapshot() }
                offline.parentLookup = { n in
                    n.caseInsensitiveCompare("MeasureAudio") == .orderedSame ? measures["measureaudio"] : nil
                }
                let silentEngine = makeEngine { _ in nil }
                m("MeasureAudio").engine = silentEngine
                offline.engine = silentEngine
                offline.readOptions()
                _ = offline.computeValue()
                t.equal(offline.pluginString, "MacBook Pro Speakers")
                m("MeasureAudio").engine = engine

                // Releasing the measures unsubscribes: the captures stop.
                measures = [:]
                engine.drain()
                engine.drain()
                t.equal(backends.values.map(\.stops).reduce(0, +), 2)

                // Device matching for ID=.
                let snap = fakeSnapshot()
                t.equal(AudioLevelMeasure.device(for: AudioSourceKey(kind: .output, deviceID: "USB-DAC-1"), in: snap)?.id, 12)
                t.equal(AudioLevelMeasure.device(for: AudioSourceKey(kind: .output, deviceID: "usb dac"), in: snap)?.id, 12)
                t.equal(AudioLevelMeasure.device(
                    for: AudioSourceKey(kind: .output, deviceID: "{0.0.0.00000000}.{5c106e65-26b4-4d05-a9bf-b207a71e9eaa}"),
                    in: snap)?.id, 10, "a Windows ID falls back to the default output")
                t.equal(AudioLevelMeasure.device(for: AudioSourceKey(kind: .input, deviceID: nil), in: snap)?.id, 11)
                t.equal(AudioLevelMeasure.deviceList([]), "")
                t.equal(AudioHAL.describe(sampleRate: 44100, bitsPerChannel: 24, isFloat: false, channels: 1),
                        "44100 Hz, 24-bit integer, 1 channel")
                t.equal(AudioHAL.describe(sampleRate: 0, bitsPerChannel: 32, isFloat: true, channels: 2), "")
                // A whole rate past Int's range (only a misbehaving driver would report one) trapped when converted.
                t.equal(AudioHAL.describe(sampleRate: 1e20, bitsPerChannel: 32, isFloat: true, channels: 2),
                        "100000000000000000000.0 Hz, 32-bit float, 2 channels")
            }
        }
    }

    // MARK: Which skins capture

    static func captureScopeTests(_ t: AppTestRunner) {
        t.suite("App: Audio captures only in skin windows") {
            // Every skin here listens to a microphone of its own that nobody else uses, so the suite can see whether
            // that skin subscribed the shared engine (which never starts a backend in --self-test: `captureAllowed`).
            func microphone() -> (id: String, key: AudioSourceKey) {
                let id = "DesksetTestMic-\(UUID().uuidString)"
                return (id, AudioSourceKey(kind: .input, deviceID: id))
            }
            func subscribed(_ key: AudioSourceKey) -> Bool {
                AudioCaptureEngine.shared.activeSourceKeys().contains(key)
            }
            func write(_ id: String, config: String, in skins: URL) throws -> URL {
                let dir = skins.appendingPathComponent(config, isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let file = dir.appendingPathComponent("Meter.ini")
                let ini = "[Rainmeter]\nUpdate=1000\n[MeasureAudio]\nMeasure=Plugin\nPlugin=AudioLevel\nPort=Input\n"
                    + "ID=\(id)\n[MeasureLevel]\nMeasure=Plugin\nPlugin=AudioLevel\nParent=MeasureAudio\nType=RMS\n"
                    + "[MeterLevel]\nMeter=Bar\nMeasureName=MeasureLevel\nW=10\nH=40\n"
                try ini.write(to: file, atomically: true, encoding: .utf8)
                return file
            }
            let root = t.temporaryDirectory("audio-scope")

            // The Manage window lists the compatibility notes of a skin that is not loaded: reading it records nothing.
            let checked = microphone()
            let checkedFile = try write(checked.id, config: "Checked", in: root)
            t.equal(ManageModel.dryRunIssues(config: "Checked", fileURL: checkedFile, skinsDirectory: root), [])
            t.check(!subscribed(checked.key), "the Manage window's check starts no capture")

            // A render has no skin window: its updates subscribe only to the demo signal.
            let rendered = microphone()
            let renderedFile = try write(rendered.id, config: "Rendered", in: root)
            let host = RenderHost()
            let render = Skin(config: "Rendered", fileURL: renderedFile, skinsDirectory: root,
                              system: SystemMonitor.shared, host: host)
            try render.load()
            render.update()
            render.update()
            t.equal(subscribed(rendered.key), AudioCaptureEngine.demoSignal, "a render captures only the demo signal")
            if !AudioCaptureEngine.demoSignal {
                t.check(host.logs.contains { $0.contains("no capture outside a skin window") }, "\(host.logs)")
            }
            t.check(!AudioPlugins.mayCapture(for: render, demo: false), "no skin window")
            t.check(AudioPlugins.mayCapture(for: render, demo: true), "the demo signal records nothing")

            // A skin window: loading reads the parent's options and captures nothing; the first update subscribes.
            guard let app = try AppSelfTest.makeApp(t) else { return }
            let shown = microphone()
            _ = try write(shown.id, config: "Shown", in: app.skinsDirectory)
            let c = try AppSelfTest.loadedWindow(app, config: "Shown", file: "Meter.ini")
            guard let parent = c.skin.measure(named: "MeasureAudio") as? AudioLevelMeasure else {
                t.check(false, "AudioLevel parent")
                return
            }
            t.check(AudioPlugins.mayCapture(for: c.skin, demo: false), "a skin window may capture")
            t.check(parent.parentOptions != nil, "the options are read when the skin loads")
            t.check(!parent.subscribed && !subscribed(shown.key), "loading a skin window starts no capture")
            // A fake engine from here on (the shared one would really capture with DESKSET_AUDIO_CAPTURE=1).
            var backends: [AudioSourceKey: FakeBackend] = [:]
            let lock = NSLock()
            let engine = makeEngine { key in
                let b = FakeBackend()
                lock.lock(); backends[key] = b; lock.unlock()
                return b
            }
            parent.engine = engine
            parent.prepareSystem = {}
            c.start(fadeIn: false)
            engine.drain()
            t.check(parent.subscribed, "the first update of a skin window subscribes")
            t.equal(backends[shown.key]?.starts, 1, "and the capture starts")
            c.skin.update()
            engine.drain()
            t.equal(backends.count, 1, "once")
            c.stop()

            // AppVolume taps an app for its peak only in a skin window too.
            let peakSkin = try makeSkin(t, "[Apps]\nMeasure=Plugin\nPlugin=AppVolume\n[Peak]\nMeasure=Plugin\n"
                                        + "Plugin=AppVolume\nParent=Apps\nAppName=Spotify\nNumberType=Peak\n")
            guard let appsSection = peakSkin.document.section(named: "Apps"),
                  let peakSection = peakSkin.document.section(named: "Peak") else { return }
            let apps = AppVolumeMeasure(name: "Apps", section: appsSection, skin: peakSkin, type: "appvolume")
            let peak = AppVolumeMeasure(name: "Peak", section: peakSection, skin: peakSkin, type: "appvolume")
            let spotify = AudioApp(pid: 4242, fileName: "Spotify", filePath: "", bundleID: "com.spotify.client",
                                   isRegularApp: true, isPlaying: true)
            peak.parentLookup = { [weak apps] _ in apps }
            for m in [apps, peak] {
                m.catalog = { [spotify] }
                m.engine = engine
                m.readOptions()
            }
            let tap = AudioSourceKey(kind: .process(4242), deviceID: nil)
            t.equal(peak.computeValue(), 0)
            engine.drain()
            t.check(backends[tap] == nil, "no tap outside a skin window")
            peak.mayCapture = { _ in true }
            _ = peak.computeValue()
            engine.drain()
            t.equal(backends[tap]?.starts, 1, "a skin window taps the app")
            withExtendedLifetime(apps) {}
        }
    }

    // MARK: Win7Audio

    final class FakeOutput: AudioOutputControlling {
        var state = fakeSnapshot()
        var calls: [String] = []

        func snapshot() -> AudioSystemSnapshot { state }
        func setOutputVolume(_ volume: Double) {
            calls.append("volume \(volume)")
            state.output.volume = volume
            state.output.muted = false
        }
        func setOutputMuted(_ muted: Bool) {
            calls.append("mute \(muted)")
            state.output.muted = muted
        }
        func setDefaultOutput(_ device: AudioObjectID) {
            calls.append("device \(device)")
            state.defaultOutput = device
            state.output.deviceID = device
            state.output.name = state.device(device)?.name ?? ""
        }
    }

    static func win7AudioTests(_ t: AppTestRunner) {
        t.suite("App: Audio Win7Audio") {
            t.equal(Win7AudioCommand.parse("ToggleNext"), .toggleNext)
            t.equal(Win7AudioCommand.parse("  togglePREVIOUS "), .togglePrevious)
            t.equal(Win7AudioCommand.parse("SetOutputIndex 2"), .setOutputIndex(2))
            t.equal(Win7AudioCommand.parse("ToggleMute"), .toggleMute)
            t.equal(Win7AudioCommand.parse("Mute"), .mute)
            t.equal(Win7AudioCommand.parse("Unmute"), .unmute)
            t.equal(Win7AudioCommand.parse("SetVolume 50"), .setVolume(50))
            t.equal(Win7AudioCommand.parse("ChangeVolume +5"), .changeVolume(5))
            t.equal(Win7AudioCommand.parse("ChangeVolume -10"), .changeVolume(-10))
            t.equal(Win7AudioCommand.parse("ChangeVolume (2*5)"), .changeVolume(10))
            t.equal(Win7AudioCommand.parse("SetVolume"), nil, "a number is required")
            t.equal(Win7AudioCommand.parse("SetVolume loud"), nil)
            t.equal(Win7AudioCommand.parse("Louder"), nil)
            t.equal(Win7AudioCommand.parse(""), nil)

            var s = fakeSnapshot()
            t.equal(Win7AudioMeasure.values(s).number, 50)
            t.equal(Win7AudioMeasure.values(s).text, "MacBook Pro Speakers")
            s.output.volume = 0.4375
            t.equal(Win7AudioMeasure.values(s).number, 44, "whole percent")
            s.output.muted = true
            t.equal(Win7AudioMeasure.values(s).number, -1, "muted reads -1 (skins test < 0)")
            s.output.muted = false
            s.output.volume = nil
            t.equal(Win7AudioMeasure.values(s).number, 100, "no volume control: full level")
            s.output = AudioOutputState()
            t.equal(Win7AudioMeasure.values(s).text, "ERROR - Getting Default Device")
            t.equal(Win7AudioMeasure.values(AudioSystemSnapshot()).text, "", "not read yet")

            let fake = FakeOutput()
            func run(_ command: String) -> String? { Win7AudioCommand.parse(command)?.apply(to: fake) }
            t.equal(run("SetVolume 80"), nil)
            t.close(fake.state.output.volume ?? -1, 0.8)
            t.equal(run("ChangeVolume +10"), nil)
            t.close(fake.state.output.volume ?? -1, 0.9)
            _ = run("ChangeVolume 50")
            t.close(fake.state.output.volume ?? -1, 1, accuracy: 1e-9, "clamped at 100")
            _ = run("ChangeVolume -250")
            t.close(fake.state.output.volume ?? -1, 0, accuracy: 1e-9, "clamped at 0")
            _ = run("SetVolume 150")
            t.close(fake.state.output.volume ?? -1, 1, accuracy: 1e-9)
            _ = run("ToggleMute")
            t.check(fake.state.output.muted)
            _ = run("ChangeVolume -10")
            t.check(!fake.state.output.muted, "ChangeVolume unmutes (through setOutputVolume)")
            _ = run("Mute")
            _ = run("Mute")
            t.check(fake.state.output.muted)
            _ = run("Unmute")
            t.check(!fake.state.output.muted)

            // Devices: outputs are 10 (default) and 12; ToggleNext / TogglePrevious wrap.
            _ = run("ToggleNext")
            t.equal(fake.state.defaultOutput, 12)
            _ = run("ToggleNext")
            t.equal(fake.state.defaultOutput, 10, "wraps to the first")
            _ = run("TogglePrevious")
            t.equal(fake.state.defaultOutput, 12, "wraps to the last")
            _ = run("SetOutputIndex 1")
            t.equal(fake.state.defaultOutput, 10)
            _ = run("SetOutputIndex +1")
            t.equal(fake.state.defaultOutput, 12, "signed +1 steps to next output device")
            _ = run("SetOutputIndex +1")
            t.equal(fake.state.defaultOutput, 10, "signed +1 wraps to first output device")
            _ = run("SetOutputIndex -1")
            t.equal(fake.state.defaultOutput, 12, "signed -1 wraps to last output device")
            _ = run("SetOutputIndex 1")
            t.equal(fake.state.defaultOutput, 10)
            t.check(run("SetOutputIndex 3")?.contains("2 output devices") == true, "out of range is refused")
            t.check(run("SetOutputIndex 0") != nil)
            t.equal(fake.state.defaultOutput, 10)

            // Namespaced !Audio:SetVolume keeps current mute state and supports signed relative deltas.
            _ = run("Mute")
            t.check(fake.state.output.muted)
            t.equal(run("NamespacedSetVolume 40"), nil)
            t.close(fake.state.output.volume ?? -1, 0.4)
            t.check(fake.state.output.muted, "namespaced SetVolume keeps mute")
            t.equal(run("NamespacedSetVolume +15"), nil)
            t.close(fake.state.output.volume ?? -1, 0.55)
            t.check(fake.state.output.muted, "namespaced relative SetVolume keeps mute")
            t.equal(run("NamespacedSetVolume -25"), nil)
            t.close(fake.state.output.volume ?? -1, 0.30)
            t.check(fake.state.output.muted)
            _ = run("Unmute")

            // A device without volume control refuses volume commands but reads 100.
            fake.state.output.canSetVolume = false
            fake.state.output.canMute = false
            fake.state.output.volume = nil
            t.check(run("SetVolume 20") != nil)
            t.check(run("ToggleMute") != nil)
            fake.state.output.deviceID = nil
            t.check(run("Mute") != nil)
            fake.state.devices = []
            t.check(run("ToggleNext") != nil)

            // The measure: number, string (via pluginString) and commands.
            let skin = try makeSkin(t, "[W]\nMeasure=Plugin\nPlugin=Win7AudioPlugin\n")
            withExtendedLifetime(skin) {
                let w = Win7AudioMeasure(name: "W", section: skin.document.section(named: "W")!, skin: skin,
                                         type: "win7audioplugin")
                let controller = FakeOutput()
                w.system = controller
                w.readOptions()
                t.equal(w.computeValue(), 50)
                t.equal(w.pluginString, "MacBook Pro Speakers")
                t.equal(w.automaticMaxValue, 100)
                w.execute(command: "ChangeVolume -20")
                t.equal(w.computeValue(), 30)
                w.execute(command: "ToggleMute")
                t.equal(w.computeValue(), -1)
                w.execute(command: "Nonsense 3")
                t.equal(controller.calls, ["volume 0.3", "mute true"], "unknown commands do nothing")
            }
        }
    }

    // MARK: AudioSystem (fake HAL)

    /// A HAL with two outputs — speakers (10) with volume and mute controls, a USB DAC (12) with a volume control
    /// only — and a microphone (11). Written from the HAL queue, read from the test thread.
    final class FakeSystemHAL: AudioSystemHAL {
        private let lock = NSLock()
        private var _defaultOutput: AudioObjectID? = 10
        private var volumes: [AudioObjectID: Double] = [10: 0.4, 12: 0.7]
        private var mutes: [AudioObjectID: Bool] = [10: false]
        private var _writes: [String] = []
        /// Emulates the time the real first read of the devices takes.
        var readDelay: TimeInterval = 0

        private func locked<T>(_ body: () -> T) -> T {
            lock.lock(); defer { lock.unlock() }
            return body()
        }

        var defaultOutput: AudioObjectID? { locked { _defaultOutput } }
        var writes: [String] { locked { _writes } }
        func volumeValue(_ d: AudioObjectID) -> Double? { locked { volumes[d] } }
        func mutedValue(_ d: AudioObjectID) -> Bool? { locked { mutes[d] } }
        func setHardwareMute(_ d: AudioObjectID, _ m: Bool) { locked { mutes[d] = m } }

        func devices() -> [AudioDeviceInfo] {
            if readDelay > 0 { Thread.sleep(forTimeInterval: readDelay) }
            return fakeSnapshot().devices
        }
        func defaultDevice(input: Bool) -> AudioObjectID? { input ? 11 : defaultOutput }
        func name(of device: AudioObjectID) -> String? { fakeSnapshot().device(device)?.name }
        func volume(of device: AudioObjectID) -> Double? { volumeValue(device) }
        func isMuted(_ device: AudioObjectID) -> Bool? { mutedValue(device) }
        func hasSettableVolume(_ device: AudioObjectID) -> Bool { volumeValue(device) != nil }
        func hasSettableMute(_ device: AudioObjectID) -> Bool { mutedValue(device) != nil }
        func setVolume(_ device: AudioObjectID, _ value: Double) {
            locked {
                volumes[device] = value
                _writes.append("volume \(device) \(value)")
            }
        }
        func setMute(_ device: AudioObjectID, _ muted: Bool) {
            locked {
                mutes[device] = muted
                _writes.append("mute \(device) \(muted)")
            }
        }
        func setDefaultOutputDevice(_ device: AudioObjectID) -> OSStatus {
            locked {
                _defaultOutput = device
                _writes.append("device \(device)")
            }
            return noErr
        }
        func listenToSystem(_ handler: @escaping () -> Void) -> [AudioListenerToken] { [] }
        func listenToOutput(_ device: AudioObjectID, _ handler: @escaping () -> Void) -> [AudioListenerToken] { [] }
    }

    /// Waits for the HAL queue twice: commands issued from HAL-queue work are carried out too.
    static func drainHAL() {
        AudioHAL.queue.sync {}
        AudioHAL.queue.sync {}
    }

    static func outputControlTests(_ t: AppTestRunner) {
        t.suite("App: Audio output control") {
            // The first reader waits for the first read of the devices (about 60 ms on a real Mac), so a volume
            // skin's first update already shows the device and its volume. The app waits at most 0.2 s; this system
            // up to 10 s, so a busy CI runner's late HAL queue still makes it (a reader that did not wait would find
            // nothing loaded).
            t.equal(AudioSystem.firstReadWait, 0.2)
            drainHAL()
            let slowHAL = FakeSystemHAL()
            slowHAL.readDelay = 0.06
            let slow = AudioSystem(hal: slowHAL, firstReadWait: 10)
            let first = Win7AudioMeasure.values(slow.snapshot())
            t.equal(first.number, 40, "first read waited for")
            t.equal(first.text, "MacBook Pro Speakers")
            drainHAL()

            let hal = FakeSystemHAL()
            let system = AudioSystem(hal: hal)
            system.activateIfNeeded(wait: 5)
            t.close(system.snapshot().output.volume ?? -1, 0.4)

            // A re-read of the device (volume listener, the once-a-second refresh) that was queued before a command's
            // write must not put the old volume back: a second scroll step in that moment would be computed from it.
            let gate = DispatchSemaphore(value: 0)
            AudioHAL.queue.async { gate.wait() }
            system.scheduleOutputRefresh()
            var seen: Double?
            AudioHAL.queue.async {
                seen = system.snapshot().output.volume
                _ = Win7AudioCommand.changeVolume(5).apply(to: system)
            }
            _ = Win7AudioCommand.changeVolume(5).apply(to: system)
            gate.signal()
            drainHAL()
            t.close(seen ?? -1, 0.45, accuracy: 1e-9, "the cache keeps the command's value while its write is queued")
            t.close(hal.volumeValue(10) ?? -1, 0.5, accuracy: 1e-9, "both steps reach the device")
            t.close(system.snapshot().output.volume ?? -1, 0.5, accuracy: 1e-9)

            // The same for switching the output device (ToggleNext twice quickly must not stay on one device).
            AudioHAL.queue.async { gate.wait() }
            system.scheduleOutputRefresh()
            var seenDevice: AudioObjectID?
            AudioHAL.queue.async { seenDevice = system.snapshot().defaultOutput }
            _ = Win7AudioCommand.toggleNext.apply(to: system)
            gate.signal()
            drainHAL()
            t.equal(seenDevice, 12)
            t.equal(hal.defaultOutput, 12)
            t.equal(system.snapshot().output.name, "USB DAC")
            t.close(system.snapshot().output.volume ?? -1, 0.7, accuracy: 1e-9, "the new device's own volume")

            // A device without a mute control (the DAC) is muted by volume: the device goes to 0, skins read -1 and
            // still see the volume to come back to.
            _ = Win7AudioCommand.mute.apply(to: system)
            drainHAL()
            t.equal(hal.volumeValue(12), 0)
            t.check(system.snapshot().output.muted)
            t.close(system.snapshot().output.volume ?? -1, 0.7, accuracy: 1e-9)
            t.equal(Win7AudioMeasure.values(system.snapshot()).number, -1)
            // ChangeVolume "disables mute" and counts from the volume before the mute.
            _ = Win7AudioCommand.changeVolume(-10).apply(to: system)
            drainHAL()
            t.close(hal.volumeValue(12) ?? -1, 0.6, accuracy: 1e-9)
            t.check(!system.snapshot().output.muted)
            _ = Win7AudioCommand.toggleMute.apply(to: system)
            drainHAL()
            _ = Win7AudioCommand.toggleMute.apply(to: system)
            drainHAL()
            t.close(hal.volumeValue(12) ?? -1, 0.6, accuracy: 1e-9, "unmute restores the volume")
            // Muted by volume, then the output changes: the DAC gets its volume back.
            _ = Win7AudioCommand.mute.apply(to: system)
            drainHAL()
            _ = Win7AudioCommand.toggleNext.apply(to: system)
            drainHAL()
            t.equal(hal.defaultOutput, 10)
            t.close(hal.volumeValue(12) ?? -1, 0.6, accuracy: 1e-9, "left device restored")
            t.check(!system.snapshot().output.muted)

            // Hardware mute (the speakers): SetVolume "disables mute".
            hal.setHardwareMute(10, true)
            system.scheduleOutputRefresh()
            drainHAL()
            t.equal(Win7AudioMeasure.values(system.snapshot()).number, -1)
            _ = Win7AudioCommand.setVolume(30).apply(to: system)
            t.equal(Win7AudioMeasure.values(system.snapshot()).number, 30, "the cache shows the command at once")
            drainHAL()
            t.equal(hal.mutedValue(10), false)
            t.close(hal.volumeValue(10) ?? -1, 0.3, accuracy: 1e-9)
            t.equal(Win7AudioMeasure.values(system.snapshot()).number, 30)
        }
    }

    static func tapAggregateTests(_ t: AppTestRunner) {
        t.suite("App: Audio tap aggregate device") {
            guard #available(macOS 14.2, *) else {
                print("    (skipped: process taps need macOS 14.2)")
                return
            }
            // An output-only device clocks the aggregate as its main sub-device.
            let usual = ProcessTapBackend.aggregateDescription(outputUID: "BuiltInSpeakerDevice", tapUUID: "TAP",
                                                               includeOutputDevice: true)
            t.equal(usual[kAudioAggregateDeviceMainSubDeviceKey] as? String, "BuiltInSpeakerDevice")
            t.equal((usual[kAudioAggregateDeviceSubDeviceListKey] as? [[String: Any]])?.first?[kAudioSubDeviceUIDKey]
                        as? String, "BuiltInSpeakerDevice")
            // A device with inputs (USB interface, headset, BlackHole) stays out: the aggregate holds only the tap.
            let tapOnly = ProcessTapBackend.aggregateDescription(outputUID: "BlackHole2ch_UID", tapUUID: "TAP",
                                                                 includeOutputDevice: false)
            t.check(tapOnly[kAudioAggregateDeviceMainSubDeviceKey] == nil)
            t.check(tapOnly[kAudioAggregateDeviceSubDeviceListKey] == nil)
            for d in [usual, tapOnly] {
                t.equal((d[kAudioAggregateDeviceTapListKey] as? [[String: Any]])?.first?[kAudioSubTapUIDKey] as? String,
                        "TAP")
                t.equal(d[kAudioAggregateDeviceIsPrivateKey] as? Bool, true)
                t.check((d[kAudioAggregateDeviceUIDKey] as? String)?.hasPrefix(AudioHAL.ownDevicePrefix) == true,
                        "Deskset's own device (hidden from device lists)")
            }
        }
    }

    // MARK: AppVolume

    static func appVolumeTests(_ t: AppTestRunner) {
        t.suite("App: Audio AppVolume") {
            let apps = [
                AudioApp(pid: 100, fileName: "Spotify", filePath: "/Applications/Spotify.app/Contents/MacOS/Spotify",
                         bundleID: "com.spotify.client", isRegularApp: true, isPlaying: true),
                AudioApp(pid: 101, fileName: "systemsoundserverd", filePath: "/usr/libexec/systemsoundserverd",
                         bundleID: "", isRegularApp: false, isPlaying: true),
                AudioApp(pid: 102, fileName: "Safari", filePath: "/Applications/Safari.app/Contents/MacOS/Safari",
                         bundleID: "com.apple.Safari", isRegularApp: true, isPlaying: false),
                AudioApp(pid: 103, fileName: "coreaudiod-helper", filePath: "", bundleID: "", isRegularApp: false,
                         isPlaying: false),
            ]
            t.equal(AppVolumeMeasure.filter(apps, ignoreSystemSound: true, excluded: []).map(\.pid), [100, 102])
            t.equal(AppVolumeMeasure.filter(apps, ignoreSystemSound: false, excluded: []).map(\.pid), [100, 101, 102])
            t.equal(AppVolumeMeasure.filter(apps, ignoreSystemSound: true, excluded: ["spotify.exe", "x"]).map(\.pid),
                    [102])
            t.check(apps[0].matches("Spotify.exe") && apps[0].matches("SPOTIFY") && apps[0].matches("com.spotify.client"))
            t.check(!apps[0].matches("") && !apps[0].matches("Spot"))
            t.check(AppVolumeMeasure.parseCall("GetVolumeFromIndex(2)")! == ("GetVolumeFromIndex", "2"))
            t.check(AppVolumeMeasure.parseCall("GetPeakFromAppName( 'spotify.exe' )")! == ("GetPeakFromAppName", "spotify.exe"))
            t.check(AppVolumeMeasure.parseCall("Nope") == nil)
            // Peaks: whole numbers without decimals, negative zero as "0"; a whole number past Int's range trapped.
            t.equal([1, 0.25, -0.0, 1e20].map(AppVolumeMeasure.plain),
                    ["1", "0.250000", "0", "100000000000000000000.000000"])

            // Mute bookkeeping (fake taps): a list refresh queued just before a Mute must not forget the app, or the
            // next ToggleMute would mute it again instead of unmuting it.
            if #available(macOS 14.2, *) {
                let catalog = AudioAppCatalog()
                let tapLock = NSLock()
                var liveApps = apps
                var made: [pid_t] = []
                var destroyed: [AudioObjectID] = []
                func locked<T>(_ body: () -> T) -> T { tapLock.lock(); defer { tapLock.unlock() }; return body() }
                catalog.readApps = { locked { liveApps } }
                catalog.makeMuteTap = { pid in locked { made.append(pid) }; return AudioObjectID(1000 + pid) }
                catalog.destroyTap = { tap in locked { destroyed.append(tap) } }
                catalog.captureAllowed = { true }
                let gate = DispatchSemaphore(value: 0)
                AudioHAL.queue.async { gate.wait() }
                t.equal(catalog.list(), [], "the first read runs in the background")
                t.equal(catalog.setMuted(100, true), nil)
                t.check(catalog.isMuted(100), "muted at once")
                gate.signal()
                drainHAL()
                t.check(catalog.isMuted(100), "still muted after the refresh that was queued first")
                t.equal(locked { made }, [100])
                t.equal(catalog.list().map(\.pid), apps.map(\.pid))
                _ = catalog.setMuted(100, !catalog.isMuted(100))
                drainHAL()
                t.check(!catalog.isMuted(100), "ToggleMute unmutes")
                t.equal(locked { destroyed }, [1100])
                // A muted app that quits: its tap goes and it no longer counts as muted.
                _ = catalog.setMuted(102, true)
                drainHAL()
                locked { liveApps.removeAll { $0.pid == 102 } }
                catalog.scheduleRefresh()
                drainHAL()
                t.check(!catalog.isMuted(102))
                t.equal(locked { destroyed }, [1100, 1102])
                // A refused tap (no permission, the app went away) does not leave the app marked muted.
                catalog.makeMuteTap = { _ in nil }
                _ = catalog.setMuted(101, true)
                drainHAL()
                t.check(!catalog.isMuted(101))
                // Command-line modes never create taps.
                catalog.captureAllowed = { false }
                t.check(catalog.setMuted(100, true) != nil)
                t.check(!catalog.isMuted(100))
            }

            let ini = """
            [Parent]
            Measure=Plugin
            Plugin=AppVolume
            ExcludeApp=Safari.exe

            [ChildIndex]
            Measure=Plugin
            Plugin=AppVolume
            Parent=Parent
            Index=1
            StringType=FilePath

            [ChildName]
            Measure=Plugin
            Plugin=AppVolume
            Parent=Parent
            AppName=Spotify.exe
            NumType=Volume

            [ChildMissing]
            Measure=Plugin
            Plugin=AppVolume
            Parent=Parent
            Index=5
            """
            let skin = try makeSkin(t, ini)
            withExtendedLifetime(skin) {
                var measures: [String: AppVolumeMeasure] = [:]
                for n in ["Parent", "ChildIndex", "ChildName", "ChildMissing"] {
                    let m = AppVolumeMeasure(name: n, section: skin.document.section(named: n)!, skin: skin,
                                             type: "appvolume")
                    m.catalog = { apps }
                    m.deviceName = { "MacBook Pro Speakers" }
                    m.engine = makeEngine { _ in nil }
                    m.parentLookup = { measures[$0.lowercased()] }
                    measures[n.lowercased()] = m
                    m.readOptions()
                }
                let parent = measures["parent"]!
                t.equal(parent.computeValue(), 1, "Safari excluded, system sounds ignored")
                t.equal(parent.pluginString, "MacBook Pro Speakers")
                let byIndex = measures["childindex"]!
                t.equal(byIndex.computeValue(), 1, "volume is 100 %")
                t.equal(byIndex.pluginString, "/Applications/Spotify.app/Contents/MacOS/Spotify")
                let byName = measures["childname"]!
                t.equal(byName.computeValue(), 1)
                t.equal(byName.pluginString, "Spotify")
                let missing = measures["childmissing"]!
                t.equal(missing.computeValue(), 0)
                t.equal(missing.pluginString, "")
                t.equal(parent.sectionVariableFunction("GetFileNameFromIndex(1)"), "Spotify")
                t.equal(parent.sectionVariableFunction("GetFilePathFromIndex(9)"), "")
                t.equal(parent.sectionVariableFunction("GetVolumeFromAppName(spotify.exe)"), "1")
                t.equal(parent.sectionVariableFunction("GetVolumeFromIndex(3)"), "0")
                t.equal(parent.sectionVariableFunction("GetPeakFromIndex(1)"), "0", "no child follows its peak")
                t.equal(parent.sectionVariableFunction("SomethingElse(1)"), nil)
            }
        }
    }

    // MARK: Registration

    static func registrationTests(_ t: AppTestRunner) {
        t.suite("App: Audio registration") {
            AudioPlugins.register()
            t.check(MeasureRegistry.plugin(named: "AudioLevel") == AudioLevelMeasure.self)
            t.check(MeasureRegistry.plugin(named: "audiolevel.dll") == AudioLevelMeasure.self)
            t.check(MeasureRegistry.plugin(named: "Plugins\\Win7AudioPlugin.dll") == Win7AudioMeasure.self)
            t.check(MeasureRegistry.plugin(named: "Win7Audio") == Win7AudioMeasure.self)
            t.check(MeasureRegistry.plugin(named: "AppVolume.dll") == AppVolumeMeasure.self)
        }
    }

    // MARK: Devices (read-only, this Mac)

    static func deviceTests(_ t: AppTestRunner) {
        t.suite("App: Audio devices (read-only)") {
            // Reads the real device list and output volume (no permission involved, nothing is changed).
            let system = AudioSystem()
            system.activateIfNeeded(wait: 5)
            let s = system.snapshot()
            t.check(s.loaded, "device list read")
            for d in s.devices {
                t.check(!d.uid.isEmpty && !d.name.isEmpty, "device \(d.id) has a UID and a name")
                t.check(!d.uid.hasPrefix(AudioHAL.ownDevicePrefix), "Deskset's own devices are hidden")
                t.check(d.inputChannels >= 0 && d.outputChannels >= 0)
            }
            if let out = s.defaultOutput {
                t.check(s.device(out) != nil || s.devices.isEmpty, "the default output is listed")
                t.equal(s.output.deviceID, out)
                if let v = s.output.volume { t.check(v >= 0 && v <= 1, "volume \(v)") }
                let values = Win7AudioMeasure.values(s)
                t.check(values.number == -1 || (values.number >= 0 && values.number <= 100))
            }
            t.check(s.outputDevices.allSatisfy { $0.outputChannels > 0 })
            let list = AudioLevelMeasure.deviceList(s.outputDevices)
            t.equal(list.split(separator: "\n").count, s.outputDevices.count)

            // Whether other apps play sound: Core Audio's process objects, read and listened to (nothing captured).
            t.check(AudioCaptureEngine.shared.outputActivity == nil, "command-line modes capture nothing, so watch nothing")
            if #available(macOS 14.2, *) {
                guard let activity = CoreAudioOutputActivity.makeIfSupported() else {
                    return t.check(false, "process objects exist on macOS 14.2 and later")
                }
                // Another app may start or stop playing between the reads, so only that they answer is checked.
                AudioHAL.queue.sync {
                    _ = activity.othersPlay()
                    activity.observe {}
                    _ = activity.othersPlay()
                    activity.stopObserving()
                }
                let me = getpid()
                t.check(AudioHAL.queue.sync { AudioProcesses.objects().contains { AudioProcesses.pid(of: $0) == me } },
                        "Core Audio lists Deskset among its client processes")
                // The silence watchdog's evidence: apps with a Dock icon, never Deskset itself.
                let apps = AudioHAL.queue.sync { AudioProcesses.appsRunningOutput() }
                t.check(!apps.contains(me), "Deskset is not an app that plays")
                t.check(apps.allSatisfy { NSRunningApplication(processIdentifier: $0)?.activationPolicy == .regular },
                        "only regular apps: \(apps)")
            } else {
                t.check(CoreAudioOutputActivity.makeIfSupported() == nil)
            }
        }
    }

    // MARK: Test skins

    static func testSkinTests(_ t: AppTestRunner) {
        t.suite("App: Audio test skins") {
            guard let folder = Paths.repositoryFolder("TestSkins")?.appendingPathComponent("Audio") else {
                print("    (skipped: TestSkins not found; run from the repository)")
                return
            }
            for (config, file, meters) in [("Audio\\Visualizer", "Visualizer.ini", 20),
                                           ("Audio\\Volume", "Volume.ini", 8)] {
                let url = folder.appendingPathComponent(config.replacingOccurrences(of: "Audio\\", with: ""))
                    .appendingPathComponent(file)
                let skin = Skin(config: config, fileURL: url, skinsDirectory: folder.deletingLastPathComponent(),
                                system: SystemMonitor.shared, host: host)
                do {
                    try skin.load()
                } catch {
                    t.check(false, "\(config) loads: \(error)")
                    continue
                }
                skin.update()
                skin.update()
                t.check(skin.meters.count >= meters, "\(config): \(skin.meters.count) meters")
                t.check(skin.width > 0 && skin.height > 0, "\(config) has a size")
            }
        }

        t.suite("App: Audio event-driven OnAudioStartAction and OnAudioEndAction wake Update=-1 skins") {
            let ini = """
            [Rainmeter]
            Update=-1
            [Audio]
            Measure=AudioLevel
            Port=Output
            OnAudioStartAction=[!SetVariable EventLog "[#EventLog]start;"]
            OnAudioEndAction=[!SetVariable EventLog "[#EventLog]end;"]
            [Variables]
            EventLog=
            """
            let dir = t.temporaryDirectory("audio-events")
            let url = dir.appendingPathComponent("Test.ini")
            try ini.write(to: url, atomically: true, encoding: .utf8)
            let skin = Skin(config: "AudioEvents", fileURL: url, skinsDirectory: dir.deletingLastPathComponent(),
                            system: SystemMonitor.shared, host: host)
            try skin.load()
            defer { skin.close() }
            let engine = makeEngine { _ in FakeBackend() }
            let measure = skin.measure(named: "Audio") as! AudioLevelMeasure
            measure.engine = engine
            measure.system = { fakeSnapshot() }
            measure.prepareSystem = {}
            measure.mayCapture = { _ in true }

            // Initial update subscribes the parent; no regular polling updates follow under Update=-1.
            skin.update()
            engine.drain()
            guard let analyzer = measure.analyzer else {
                t.check(false, "parent has analyzer")
                return
            }
            func waitMain(timeout: TimeInterval = 3, until condition: () -> Bool) -> Bool {
                let end = Date().addingTimeInterval(timeout)
                while !condition() && Date() < end {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                }
                return condition()
            }
            analyzer.publishGiven(channels: 2, sampleRate: 48_000, rms: [0.4, 0.4], peak: [0.6, 0.6],
                                  bands: [], fft: [])
            t.check(waitMain { (skin.variable("EventLog") ?? "").contains("start;") },
                    "OnAudioStartAction fired via event callback without polling computeValue")
            analyzer.reset()
            t.check(waitMain { (skin.variable("EventLog") ?? "") == "start;end;" },
                    "OnAudioEndAction fired on audio stop without polling computeValue")
        }
    }
}
