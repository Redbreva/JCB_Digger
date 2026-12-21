import AVFoundation
import Foundation
import JCBDiggerCore
import os.lock

/// Authentic BBC Micro SN76489 3-tone + noise audio engine driven by extracted OSWORD 7 SFX blocks
/// and the 3-channel MODE 7 title tune (&3C54..&3CCB).
final class AudioEngine {
    private let sampleRate: Double = 44100.0
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var lock = os_unfair_lock()

    private struct Voice {
        var active = false
        var isNoise = false
        var phase: Double = 0
        var freq: Double = 220
        var targetFreq: Double = 220
        var freqSlide: Double = 0
        var gain: Double = 0
        var decay: Double = 0
        var remaining: Int = 0
        var lfsr: UInt16 = 0xACE1
    }

    private var voices: [Voice] = Array(repeating: Voice(), count: 4)
    private var engineRumbleActive = false
    private var musicActive = false
    private var musicIdx = 0
    private var musicSamplesLeft = 0
    private var musicNotes: [(Int, Int)] = [] // (bbcPitch, dur50Hz)

    var enabled: Bool = true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "soundEnabled")
            if !enabled { stopAll() }
        }
    }

    init() {
        if let saved = UserDefaults.standard.object(forKey: "soundEnabled") as? Bool {
            self.enabled = saved
        }
        parseTitleTune()
        setupEngine()
    }

    deinit {
        engine?.stop()
    }

    private func parseTitleTune() {
        let bytes = JCBDiggerAssets.titleTuneBytes
        guard bytes.count > 20 else { return }
        // Parse Voice 0 stream starting at offset 16 until 254 sentinel
        var i = 16
        while i + 1 < bytes.count {
            let p = Int(bytes[i])
            let d = Int(bytes[i + 1])
            i += 2
            if p == 254 { break }
            musicNotes.append((p, max(1, d)))
        }
    }

    /// BBC Micro SOUND pitch byte (0..255) to frequency in Hz (middle C ≈ pitch 101).
    private func bbcPitchToHz(_ pitch: Int) -> Double {
        let semi = Double(pitch - 101) / 4.0
        return 261.63 * pow(2.0, semi / 12.0)
    }

    private func setupEngine() {
        let av = AVAudioEngine()
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let node = AVAudioSourceNode(format: fmt) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let count = Int(frameCount)
            guard let lPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rPtr = (abl.count > 1 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil) else {
                return noErr
            }

            os_unfair_lock_lock(&self.lock)
            let isOn = self.enabled
            for i in 0..<count {
                if !isOn {
                    lPtr[i] = 0
                    rPtr[i] = 0
                    continue
                }

                // Title tune sequencer (voice 2)
                if self.musicActive && !self.musicNotes.isEmpty {
                    if self.musicSamplesLeft <= 0 {
                        let (p, d) = self.musicNotes[self.musicIdx]
                        self.musicIdx = (self.musicIdx + 1) % self.musicNotes.count
                        let hz = self.bbcPitchToHz(p + 84)
                        self.voices[2].active = true
                        self.voices[2].isNoise = false
                        self.voices[2].freq = hz
                        self.voices[2].gain = 0.09
                        self.voices[2].decay = 0.09 / Double(max(1, d) * 2600)
                        self.voices[2].remaining = d * 2400
                        self.musicSamplesLeft = d * 2640
                    }
                    self.musicSamplesLeft -= 1
                }

                var mix: Double = 0
                for v in 0..<4 {
                    if !self.voices[v].active { continue }
                    let freq = max(25.0, self.voices[v].freq)
                    self.voices[v].phase += freq / self.sampleRate
                    if self.voices[v].phase >= 1.0 {
                        self.voices[v].phase -= 1.0
                        if self.voices[v].isNoise {
                            let bit = ((self.voices[v].lfsr >> 0) ^ (self.voices[v].lfsr >> 2) ^ (self.voices[v].lfsr >> 3) ^ (self.voices[v].lfsr >> 5)) & 1
                            self.voices[v].lfsr = (self.voices[v].lfsr >> 1) | (bit << 15)
                        }
                    }
                    let wave: Double = self.voices[v].isNoise
                        ? ((self.voices[v].lfsr & 1) == 0 ? 1.0 : -1.0)
                        : (self.voices[v].phase < 0.5 ? 1.0 : -1.0)
                    mix += wave * self.voices[v].gain

                    self.voices[v].freq += self.voices[v].freqSlide
                    if self.voices[v].remaining > 0 {
                        self.voices[v].remaining -= 1
                        self.voices[v].gain = max(0, self.voices[v].gain - self.voices[v].decay)
                        if self.voices[v].remaining == 0 {
                            self.voices[v].active = false
                        }
                    }
                }
                let s = Float(max(-0.85, min(0.85, mix)))
                lPtr[i] = s
                rPtr[i] = s
            }
            os_unfair_lock_unlock(&self.lock)
            return noErr
        }
        av.attach(node)
        av.connect(node, to: av.mainMixerNode, format: fmt)
        av.mainMixerNode.outputVolume = 0.5
        try? av.start()
        self.engine = av
        self.sourceNode = node
    }

    func setTitleMusic(_ active: Bool) {
        os_unfair_lock_lock(&lock)
        if active != musicActive {
            musicActive = active
            if active {
                musicIdx = 0
                musicSamplesLeft = 0
            } else {
                voices[2].active = false
            }
        }
        os_unfair_lock_unlock(&lock)
    }

    func stopAll() {
        os_unfair_lock_lock(&lock)
        for i in 0..<4 { voices[i].active = false }
        engineRumbleActive = false
        musicActive = false
        os_unfair_lock_unlock(&lock)
    }

    func play(_ event: SoundEvent) {
        guard enabled else { return }
        os_unfair_lock_lock(&lock)
        switch event {
        case .engineOn:
            // SFX 0: noise channel ch=16, pitch=6, continuous rumble
            engineRumbleActive = true
            voices[0].active = true
            voices[0].isNoise = true
            voices[0].freq = 120
            voices[0].freqSlide = 0
            voices[0].gain = 0.045
            voices[0].decay = 0
            voices[0].remaining = -1
        case .engineOff:
            // SFX 2: silence engine noise
            engineRumbleActive = false
            voices[0].active = false
        case .splashHit:
            // SFX 1: ch 1, ENV 3, pitch 100, dur 10 (falling warble / hit)
            voices[1].active = true
            voices[1].isNoise = false
            voices[1].freq = 580
            voices[1].freqSlide = -0.022
            voices[1].gain = 0.16
            voices[1].decay = 0.16 / Double(Int(sampleRate * 0.5))
            voices[1].remaining = Int(sampleRate * 0.5)
        case .digBury:
            // SFX 3: ch 2, ENV 2, pitch 33, dur 16
            voices[1].active = true
            voices[1].isNoise = false
            voices[1].freq = 210
            voices[1].freqSlide = 0.006
            voices[1].gain = 0.14
            voices[1].decay = 0.14 / Double(Int(sampleRate * 0.16))
            voices[1].remaining = Int(sampleRate * 0.16)
        case .stageClear:
            // SFX 4: ch 2, ENV 2, pitch 80, dur 40
            voices[3].active = true
            voices[3].isNoise = false
            voices[3].freq = 330
            voices[3].freqSlide = 0.015
            voices[3].gain = 0.16
            voices[3].decay = 0.16 / Double(Int(sampleRate * 0.55))
            voices[3].remaining = Int(sampleRate * 0.55)
        case .islandClear, .extraLife:
            // Ascending celebratory chime
            voices[3].active = true
            voices[3].isNoise = false
            voices[3].freq = 440
            voices[3].freqSlide = 0.022
            voices[3].gain = 0.18
            voices[3].decay = 0.18 / Double(Int(sampleRate * 0.65))
            voices[3].remaining = Int(sampleRate * 0.65)
        }
        os_unfair_lock_unlock(&lock)
    }
}
