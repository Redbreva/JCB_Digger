import AVFoundation
import Foundation
import JCBDiggerCore
import os.lock

/// Dual-mode lock-free stereo audio engine:
/// - **2027 Hi-Res mode (`hiResMode == true`):** ZERO square waves! Warm marimba + acoustic bass +
///   soft electric-piano island soundtrack (`F4`), filtered diesel engine purr, tactile earth dig
///   thump, water splash chime, and celebratory chord arpeggios.
/// - **1984 BBC Micro mode (`hiResMode == false`):** Authentic SN76489 square-wave + LFSR noise SFX
///   and extracted title tune (`&3C54..&3CCB`).
final class AudioEngine {
    private let sampleRate: Double = 44100.0
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var lock = os_unfair_lock()

    private struct Voice {
        var active = false
        var isNoise = false
        var waveType: Int = 0 // 0=square (BBC), 1=sine/marimba, 2=warm triangle, 3=soft brass/saw filtered
        var phase: Double = 0
        var freq: Double = 220
        var freqSlide: Double = 0
        var gain: Double = 0
        var decay: Double = 0
        var remaining: Int = 0
        var pan: Double = 0.0 // -1..+1
        var lfsr: UInt16 = 0xACE1
        var lpState: Double = 0
    }

    private var voices: [Voice] = Array(repeating: Voice(), count: 10)
    private var musicActive = false
    private var musicIsTitle = true
    private var musicIdx = 0
    private var musicSamplesLeft = 0
    private var bbcTitleNotes: [(Int, Int)] = []

    // Warm sunny C-major / F-major / G-major island work-day progression for Hi-Res mode
    private let hiResTitleMelody: [(Double, Int)] = [
        (523.25, 2), (659.25, 2), (783.99, 2), (659.25, 2),
        (587.33, 2), (698.46, 2), (880.00, 4),
        (783.99, 2), (659.25, 2), (523.25, 2), (587.33, 2),
        (659.25, 6), (0, 2),
        (523.25, 2), (659.25, 2), (783.99, 2), (1046.50, 2),
        (880.00, 2), (783.99, 2), (698.46, 4),
        (659.25, 2), (587.33, 2), (523.25, 2), (493.88, 2),
        (523.25, 6), (0, 2),
    ]
    private let hiResGameMelody: [(Double, Double, Int)] = [ // (marimbaHz, bassHz, steps)
        (523.25, 130.81, 2), (0, 0, 1), (659.25, 196.00, 2), (783.99, 0, 1),
        (659.25, 130.81, 2), (0, 196.00, 2), (523.25, 146.83, 2),
        (587.33, 174.61, 2), (698.46, 0, 2), (880.00, 130.81, 2),
        (783.99, 196.00, 2), (659.25, 0, 1), (587.33, 146.83, 2), (0, 196.00, 1),
        (440.00, 110.00, 2), (523.25, 0, 2), (659.25, 164.81, 2),
        (587.33, 146.83, 2), (523.25, 196.00, 2), (493.88, 0, 2),
        (523.25, 130.81, 4), (0, 196.00, 2),
    ]

    var enabled: Bool = true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "soundEnabled")
            if !enabled { stopAllSFX() }
        }
    }

    var musicEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: "musicEnabled")
            if !musicEnabled { stopMusicVoices() }
        }
    }

    var hiResMode: Bool = true {
        didSet {
            os_unfair_lock_lock(&lock)
            musicIdx = 0
            musicSamplesLeft = 0
            for i in 0..<voices.count { voices[i].active = false }
            os_unfair_lock_unlock(&lock)
        }
    }

    init() {
        if let saved = UserDefaults.standard.object(forKey: "soundEnabled") as? Bool {
            self.enabled = saved
        }
        if let saved = UserDefaults.standard.object(forKey: "musicEnabled") as? Bool {
            self.musicEnabled = saved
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
        var i = 16
        while i + 1 < bytes.count {
            let p = Int(bytes[i])
            let d = Int(bytes[i + 1])
            i += 2
            if p == 254 { break }
            bbcTitleNotes.append((p, max(1, d)))
        }
    }

    private func bbcPitchToHz(_ pitch: Int) -> Double {
        let semi = Double(pitch - 101) / 4.0
        return 261.63 * pow(2.0, semi / 12.0)
    }

    private func triggerHiResNote(slot: Int, hz: Double, wave: Int, gain: Double, durationSec: Double, pan: Double, slide: Double = 0) {
        guard hz > 10 else { return }
        voices[slot].active = true
        voices[slot].isNoise = false
        voices[slot].waveType = wave
        voices[slot].phase = 0
        voices[slot].freq = hz
        voices[slot].freqSlide = slide
        voices[slot].gain = gain
        voices[slot].pan = pan
        let samples = max(64, Int(durationSec * sampleRate))
        voices[slot].remaining = samples
        voices[slot].decay = gain / Double(samples)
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
            let sfxOn = self.enabled
            let musOn = self.musicEnabled
            let modern = self.hiResMode
            let musicActive = self.musicActive
            let isTitle = self.musicIsTitle

            for i in 0..<count {
                // Sequencer step
                if musicActive && ((modern && musOn) || (!modern && isTitle && sfxOn)) {
                    if self.musicSamplesLeft <= 0 {
                        if modern {
                            if isTitle {
                                let (hz, steps) = self.hiResTitleMelody[self.musicIdx % self.hiResTitleMelody.count]
                                self.musicIdx = (self.musicIdx + 1) % self.hiResTitleMelody.count
                                if hz > 0 {
                                    self.triggerHiResNote(slot: 6, hz: hz, wave: 1, gain: 0.085, durationSec: 0.24, pan: -0.2)
                                    self.triggerHiResNote(slot: 7, hz: hz * 0.5, wave: 2, gain: 0.045, durationSec: 0.34, pan: 0.25)
                                }
                                self.musicSamplesLeft = steps * 4800
                            } else {
                                let (melHz, bassHz, steps) = self.hiResGameMelody[self.musicIdx % self.hiResGameMelody.count]
                                self.musicIdx = (self.musicIdx + 1) % self.hiResGameMelody.count
                                if melHz > 0 {
                                    self.triggerHiResNote(slot: 6, hz: melHz, wave: 1, gain: 0.06, durationSec: 0.22, pan: -0.18)
                                }
                                if bassHz > 0 {
                                    self.triggerHiResNote(slot: 7, hz: bassHz, wave: 2, gain: 0.075, durationSec: 0.36, pan: 0.12)
                                }
                                self.musicSamplesLeft = steps * 5600
                            }
                        } else if !self.bbcTitleNotes.isEmpty {
                            let (p, d) = self.bbcTitleNotes[self.musicIdx % self.bbcTitleNotes.count]
                            self.musicIdx = (self.musicIdx + 1) % self.bbcTitleNotes.count
                            let hz = self.bbcPitchToHz(p + 84)
                            self.voices[6].active = true
                            self.voices[6].isNoise = false
                            self.voices[6].waveType = 0
                            self.voices[6].freq = hz
                            self.voices[6].freqSlide = 0
                            self.voices[6].gain = 0.085
                            self.voices[6].pan = 0
                            self.voices[6].remaining = d * 2400
                            self.voices[6].decay = 0.085 / Double(max(1, d) * 2600)
                            self.musicSamplesLeft = d * 2640
                        }
                    }
                    self.musicSamplesLeft -= 1
                }

                var mixL: Double = 0
                var mixR: Double = 0
                for v in 0..<self.voices.count {
                    if !self.voices[v].active { continue }
                    let isMusVoice = (v >= 6)
                    if isMusVoice && !((modern && musOn && musicActive) || (!modern && isTitle && sfxOn && musicActive)) {
                        self.voices[v].active = false
                        continue
                    }
                    if !isMusVoice && !sfxOn { continue }

                    let freq = max(25.0, self.voices[v].freq)
                    self.voices[v].phase += freq / self.sampleRate
                    if self.voices[v].phase >= 1.0 {
                        self.voices[v].phase -= 1.0
                        if self.voices[v].isNoise {
                            let bit = ((self.voices[v].lfsr >> 0) ^ (self.voices[v].lfsr >> 2) ^ (self.voices[v].lfsr >> 3) ^ (self.voices[v].lfsr >> 5)) & 1
                            self.voices[v].lfsr = (self.voices[v].lfsr >> 1) | (bit << 15)
                        }
                    }

                    let raw: Double
                    if self.voices[v].isNoise {
                        let n = (self.voices[v].lfsr & 1) == 0 ? 1.0 : -1.0
                        if modern {
                            // Soft low-pass filtered brush / earth texture
                            self.voices[v].lpState += (n - self.voices[v].lpState) * 0.14
                            raw = self.voices[v].lpState
                        } else {
                            raw = n
                        }
                    } else {
                        let p = self.voices[v].phase
                        switch self.voices[v].waveType {
                        case 1: // Warm marimba-like sine + subtle 2nd harmonic shimmer
                            raw = sin(p * 2.0 * .pi) * 0.85 + sin(p * 4.0 * .pi) * 0.15
                        case 2: // Warm rounded triangle (acoustic bass / gentle diesel hum)
                            let tri = 4.0 * abs(p - 0.5) - 1.0
                            self.voices[v].lpState += (tri - self.voices[v].lpState) * 0.28
                            raw = self.voices[v].lpState
                        case 3: // Warm filtered brass/lead
                            let saw = 2.0 * p - 1.0
                            self.voices[v].lpState += (saw - self.voices[v].lpState) * 0.18
                            raw = self.voices[v].lpState
                        default: // Authentic 1984 BBC SN76489 square wave
                            raw = p < 0.5 ? 1.0 : -1.0
                        }
                    }

                    let s = raw * self.voices[v].gain
                    let pNorm = (self.voices[v].pan + 1.0) * 0.5
                    mixL += s * (1.0 - pNorm * 0.45)
                    mixR += s * (0.55 + pNorm * 0.45)

                    self.voices[v].freq += self.voices[v].freqSlide
                    if self.voices[v].remaining > 0 {
                        self.voices[v].remaining -= 1
                        self.voices[v].gain = max(0, self.voices[v].gain - self.voices[v].decay)
                        if self.voices[v].remaining == 0 {
                            self.voices[v].active = false
                        }
                    }
                }
                lPtr[i] = Float(max(-0.85, min(0.85, mixL)))
                rPtr[i] = Float(max(-0.85, min(0.85, mixR)))
            }
            os_unfair_lock_unlock(&self.lock)
            return noErr
        }
        av.attach(node)
        av.connect(node, to: av.mainMixerNode, format: fmt)
        av.mainMixerNode.outputVolume = 0.55
        try? av.start()
        self.engine = av
        self.sourceNode = node
    }

    func setMusicContext(active: Bool, isTitle: Bool) {
        os_unfair_lock_lock(&lock)
        if active != musicActive || isTitle != musicIsTitle {
            musicActive = active
            musicIsTitle = isTitle
            musicIdx = 0
            musicSamplesLeft = 0
            if !active {
                voices[6].active = false
                voices[7].active = false
            }
        }
        os_unfair_lock_unlock(&lock)
    }

    private func stopMusicVoices() {
        os_unfair_lock_lock(&lock)
        voices[6].active = false
        voices[7].active = false
        os_unfair_lock_unlock(&lock)
    }

    private func stopAllSFX() {
        os_unfair_lock_lock(&lock)
        for i in 0..<6 { voices[i].active = false }
        if !hiResMode {
            voices[6].active = false
            voices[7].active = false
        }
        os_unfair_lock_unlock(&lock)
    }

    func play(_ event: SoundEvent) {
        guard enabled else { return }
        os_unfair_lock_lock(&lock)
        if hiResMode {
            switch event {
            case .engineOn:
                // Warm low diesel purr (filtered triangle + subtle sub hum)
                voices[0].active = true; voices[0].isNoise = false; voices[0].waveType = 2
                voices[0].freq = 58; voices[0].freqSlide = 0; voices[0].gain = 0.042; voices[0].pan = 0; voices[0].remaining = -1
            case .engineOff:
                voices[0].active = false
            case .digBury:
                // Tactile earthy thump + crisp marimba pop
                triggerHiResNote(slot: 1, hz: 135, wave: 2, gain: 0.16, durationSec: 0.14, pan: -0.1, slide: -0.008)
                voices[2].active = true; voices[2].isNoise = true; voices[2].gain = 0.07; voices[2].pan = 0.1
                let nS = Int(0.10 * sampleRate); voices[2].remaining = nS; voices[2].decay = 0.07 / Double(nS)
            case .splashHit:
                // Warm comedic descending horn/slide
                triggerHiResNote(slot: 1, hz: 420, wave: 3, gain: 0.16, durationSec: 0.55, pan: 0, slide: -0.013)
                triggerHiResNote(slot: 2, hz: 210, wave: 2, gain: 0.12, durationSec: 0.55, pan: 0, slide: -0.006)
            case .stageClear:
                triggerHiResNote(slot: 3, hz: 523.25, wave: 1, gain: 0.14, durationSec: 0.35, pan: -0.25)
                triggerHiResNote(slot: 4, hz: 659.25, wave: 1, gain: 0.14, durationSec: 0.45, pan: 0.0)
                triggerHiResNote(slot: 5, hz: 783.99, wave: 1, gain: 0.16, durationSec: 0.60, pan: 0.25)
            case .islandClear, .extraLife:
                triggerHiResNote(slot: 3, hz: 523.25, wave: 1, gain: 0.14, durationSec: 0.35, pan: -0.3)
                triggerHiResNote(slot: 4, hz: 659.25, wave: 1, gain: 0.14, durationSec: 0.45, pan: 0.0)
                triggerHiResNote(slot: 5, hz: 1046.50, wave: 1, gain: 0.16, durationSec: 0.72, pan: 0.3)
            }
        } else {
            switch event {
            case .engineOn:
                voices[0].active = true; voices[0].isNoise = true
                voices[0].freq = 120; voices[0].freqSlide = 0; voices[0].gain = 0.045; voices[0].decay = 0; voices[0].remaining = -1
            case .engineOff:
                voices[0].active = false
            case .splashHit:
                voices[1].active = true; voices[1].isNoise = false; voices[1].waveType = 0
                voices[1].freq = 580; voices[1].freqSlide = -0.022; voices[1].gain = 0.16
                let s = Int(sampleRate * 0.5); voices[1].remaining = s; voices[1].decay = 0.16 / Double(s)
            case .digBury:
                voices[1].active = true; voices[1].isNoise = false; voices[1].waveType = 0
                voices[1].freq = 210; voices[1].freqSlide = 0.006; voices[1].gain = 0.14
                let s = Int(sampleRate * 0.16); voices[1].remaining = s; voices[1].decay = 0.14 / Double(s)
            case .stageClear:
                voices[3].active = true; voices[3].isNoise = false; voices[3].waveType = 0
                voices[3].freq = 330; voices[3].freqSlide = 0.015; voices[3].gain = 0.16
                let s = Int(sampleRate * 0.55); voices[3].remaining = s; voices[3].decay = 0.16 / Double(s)
            case .islandClear, .extraLife:
                voices[3].active = true; voices[3].isNoise = false; voices[3].waveType = 0
                voices[3].freq = 440; voices[3].freqSlide = 0.022; voices[3].gain = 0.18
                let s = Int(sampleRate * 0.65); voices[3].remaining = s; voices[3].decay = 0.18 / Double(s)
            }
        }
        os_unfair_lock_unlock(&lock)
    }
}
