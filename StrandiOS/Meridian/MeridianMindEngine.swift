#if os(iOS)
import Foundation
import AVFoundation
import Combine

// MARK: - Mind Library Models (1:1 port of Android MindLibrary.kt)

enum MeridianMindTechnique: String, CaseIterable, Sendable {
    case breath = "Breath"
    case bodyScan = "BodyScan"
    case noting = "Noting"
    case picture = "Picture"
    case kindness = "Kindness"
    case compassion = "Compassion"
    case openAwareness = "OpenAwareness"
    case question = "Question"
    case sound = "Sound"
    case movement = "Movement"
    case story = "Story"

    var displayName: String {
        switch self {
        case .bodyScan: return "Body scan"
        case .openAwareness: return "Open awareness"
        default: return rawValue
        }
    }

    static func parse(_ s: String) -> MeridianMindTechnique {
        let norm = s.replacingOccurrences(of: " ", with: "").lowercased()
        return allCases.first { $0.rawValue.lowercased() == norm } ?? .breath
    }
}

enum MeridianSoundBed: String, CaseIterable, Identifiable, Sendable {
    case none = "None"
    case rain = "Rain"
    case waves = "Waves"
    case stream = "Stream"
    case wind = "Wind"
    case fire = "Fire"
    case night = "Night"
    case train = "Train"
    case brown = "Brown noise"
    case white = "White noise"
    case bowls = "Bowls"
    case drift = "Drift"
    case focus = "Deep focus"

    var id: String { rawValue }
    var label: String { rawValue }

    var gain: Float {
        switch self {
        case .rain: return 0.75
        case .waves: return 0.85
        case .stream: return 1.30
        case .wind: return 1.50
        case .night: return 3.20
        case .train: return 0.75
        case .brown: return 0.55
        case .bowls: return 1.90
        case .drift: return 0.80
        default: return 1.0
        }
    }

    var systemImage: String {
        switch self {
        case .none: return "speaker.slash"
        case .rain: return "cloud.rain.fill"
        case .waves: return "water.waves"
        case .stream: return "drop.fill"
        case .wind: return "wind"
        case .fire: return "flame.fill"
        case .night: return "moon.stars.fill"
        case .train: return "tram.fill"
        case .brown, .white: return "waveform"
        case .bowls: return "bell.fill"
        case .drift: return "sparkles"
        case .focus: return "brain.head.profile"
        }
    }

    static func parse(_ s: String) -> MeridianSoundBed {
        allCases.first { $0.rawValue.caseInsensitiveCompare(s) == .orderedSame } ?? .none
    }
}

enum MeridianVoiceGuide: String, CaseIterable, Identifiable, Sendable {
    case iris = "Iris"
    case cole = "Cole"
    case rowan = "Rowan"

    var id: String { rawValue }
    var folder: String { rawValue.lowercased() }
    static let pickable: [MeridianVoiceGuide] = [.iris, .cole]
}

struct MeridianMindLine: Equatable, Sendable {
    let text: String
    let quiet: Int
    let optional: Bool
}

struct MeridianMindSession: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let about: String
    let technique: MeridianMindTechnique
    let topic: String
    let lengths: [Int]
    let usual: Int
    let sound: MeridianSoundBed
    let lines: [MeridianMindLine]
}

struct MeridianMindCourse: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let about: String
}

struct MeridianMindCue: Equatable, Sendable {
    let startMs: Int64
    let text: String
    let lineIndex: Int
}

final class MeridianMindLibrary: Sendable {
    static let shared: MeridianMindLibrary = {
        if let url = Bundle.main.url(forResource: "library", withExtension: "txt", subdirectory: "Mind"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return MeridianMindLibrary.parse(text)
        }
        return MeridianMindLibrary(courses: [], sessions: [])
    }()

    let courses: [MeridianMindCourse]
    let sessions: [MeridianMindSession]
    private let byId: [String: MeridianMindSession]

    init(courses: [MeridianMindCourse], sessions: [MeridianMindSession]) {
        self.courses = courses
        self.sessions = sessions
        self.byId = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
    }

    func session(_ id: String) -> MeridianMindSession? { byId[id] }
    func topic(_ topic: String) -> [MeridianMindSession] { sessions.filter { $0.topic == topic } }

    static let leadMs: Int64 = 6_000
    static let tailMs: Int64 = 9_000
    private static let storyQuietMs: Int64 = 2_200

    static func parse(_ text: String) -> MeridianMindLibrary {
        var courses: [MeridianMindCourse] = []
        var sessions: [MeridianMindSession] = []
        var currentLines: [MeridianMindLine] = []
        var currentHeader: (id: String, title: String, about: String, tech: MeridianMindTechnique, topic: String, lengths: [Int], usual: Int, sound: MeridianSoundBed)?

        func flush() {
            guard let h = currentHeader else { return }
            sessions.append(MeridianMindSession(
                id: h.id, title: h.title, about: h.about, technique: h.tech,
                topic: h.topic, lengths: h.lengths, usual: h.usual, sound: h.sound, lines: currentLines
            ))
            currentHeader = nil
            currentLines = []
        }

        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let row = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if row.isEmpty || row.hasPrefix("#") { continue }
            if row.hasPrefix("@course ") {
                flush()
                let parts = row.dropFirst(8).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count >= 3 {
                    courses.append(MeridianMindCourse(id: parts[0], title: parts[1], about: parts[2]))
                }
            } else if row.hasPrefix("@ ") {
                flush()
                let f = row.dropFirst(2).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                guard f.count >= 7 else { continue }
                let lenTokens = f[5].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                let lengths = lenTokens.compactMap { Int($0.replacingOccurrences(of: "*", with: "")) }
                let usual = lenTokens.first(where: { $0.hasSuffix("*") })
                    .flatMap { Int($0.dropLast()) } ?? lengths.first ?? 5
                currentHeader = (
                    id: f[0], title: f[1], about: f[2],
                    tech: MeridianMindTechnique.parse(f[3]),
                    topic: f[4], lengths: lengths.isEmpty ? [5] : lengths,
                    usual: usual, sound: MeridianSoundBed.parse(f[6])
                )
            } else if currentHeader != nil {
                var rest = row
                let optional = rest.hasPrefix("+ ")
                if optional { rest = String(rest.dropFirst(2)) }
                var quiet = 1
                if rest.hasPrefix("~"), rest.count >= 2 {
                    let digitChar = rest[rest.index(after: rest.startIndex)]
                    if let d = digitChar.wholeNumberValue {
                        quiet = max(1, d)
                        if let sp = rest.firstIndex(of: " ") {
                            rest = String(rest[rest.index(after: sp)...])
                        }
                    }
                }
                currentLines.append(MeridianMindLine(text: rest, quiet: quiet, optional: optional))
            }
        }
        flush()
        return MeridianMindLibrary(courses: courses, sessions: sessions)
    }

    static func plan(session: MeridianMindSession, minutes: Int, lengthsMs: [Int64]?) -> [MeridianMindCue] {
        func spoken(_ i: Int) -> Int64 {
            if let lengthsMs, i < lengthsMs.count { return lengthsMs[i] }
            return 500 + Int64(session.lines[i].text.count) * 1000 / 12
        }
        let room = Int64(minutes) * 60_000 - leadMs - tailMs
        let allIndices = Array(session.lines.indices)
        let totalSpokenAll = allIndices.reduce(Int64(0)) { $0 + spoken($1) }
        let chosen = (minutes >= 10 || totalSpokenAll < room / 2)
            ? allIndices
            : allIndices.filter { !session.lines[$0].optional }
        let totalSpoken = chosen.reduce(Int64(0)) { $0 + spoken($1) }
        let quietBudget = max(0, room - totalSpoken)
        let quietWeight = max(1, chosen.reduce(0) { $0 + session.lines[$1].quiet })
        var unit = quietBudget / Int64(quietWeight)
        if session.technique == .story { unit = min(unit, storyQuietMs) }

        var at = leadMs
        return chosen.map { idx in
            let cue = MeridianMindCue(startMs: at, text: session.lines[idx].text, lineIndex: idx)
            at += spoken(idx) + unit * Int64(session.lines[idx].quiet)
            return cue
        }
    }

    func pickForNow(done: Set<String>, date: Date = Date()) -> MeridianMindSession? {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: date)
        let dayOrdinal = cal.ordinality(of: .day, in: .era, for: date) ?? 0
        if hour >= 21 || hour < 4 {
            let evening = ["wind-down", "sleep-breath"]
            return session(evening[dayOrdinal % evening.count]) ?? sessions.first
        }
        let basics = topic("basics")
        if let nextBasic = basics.first(where: { !done.contains($0.id) }) {
            return nextBasic
        }
        let pool = hour < 11
            ? ["morning", "gratitude", "walk"]
            : ["reset", "scan", "river", "metta", "tension", "forgive", "bowls", "sit"]
        return session(pool[dayOrdinal % pool.count]) ?? sessions.first
    }
}

// MARK: - Procedural DSP Sound Bed Engine (port of SoundBed.kt)

private final class MeridianDSPGenerator {
    static let sampleRate: Double = 24_000.0

    private final class XorNoise {
        var s: Int32
        init(_ seed: Int32) { self.s = seed == 0 ? 1 : seed }
        func next() -> Float {
            s ^= s << 13
            s ^= Int32(bitPattern: UInt32(bitPattern: s) >> 17)
            s ^= s << 5
            return Float(s) / 2_147_483_648.0
        }
        func chance(perSecond: Float) -> Bool {
            abs(next()) < perSecond / Float(MeridianDSPGenerator.sampleRate)
        }
    }

    private final class ResonantFilter {
        var f: Float = 0
        var q: Float
        var low: Float = 0
        var band: Float = 0
        init(hz: Float, q: Float) { self.q = q; tune(hz) }
        func tune(_ hz: Float) {
            f = min(Float(2.0 * sin(Double.pi * Double(hz) / MeridianDSPGenerator.sampleRate)), 0.9)
        }
        func lowPass(_ x: Float) -> Float { step(x); return low }
        func bandPass(_ x: Float) -> Float { step(x); return band }
        private func step(_ x: Float) {
            low += f * band
            band += f * (x - low - q * band)
        }
    }

    private final class BellRing {
        let step: Double
        var level: Float
        let decay: Float
        var phase: Double = 0
        var rise: Float = 0
        let pan: Float
        var isOver: Bool { level < 0.0002 }

        init(hz: Double, level: Float, seconds: Float, pan: Float) {
            self.step = 2.0 * Double.pi * hz / MeridianDSPGenerator.sampleRate
            self.level = level
            self.decay = exp(-6.9 / (seconds * Float(MeridianDSPGenerator.sampleRate)))
            self.pan = pan
        }

        func next() -> Float {
            phase += step
            level *= decay
            if rise < 1.0 { rise += 1.0 / (0.012 * Float(MeridianDSPGenerator.sampleRate)) }
            return Float(sin(phase)) * level * min(rise, 1.0)
        }
    }

    private let lock = NSLock()
    private var bed: MeridianSoundBed = .none
    private var volume: Float = 0.5
    private var running: Bool = false

    private let noises: [XorNoise]
    private let fl: [ResonantFilter]
    private let fr: [ResonantFilter]
    private var brownState: [Float] = [0, 0]
    private var rings: [BellRing] = []
    private var t: Int64 = 0
    private var hit: Float = 0
    private var nextRing: Int64 = 0
    private var phases = [Double](repeating: 0, count: 16)

    private static let voiceWeights: [Float] = [0.15, 0.10, 0.075, 0.05]
    private static let bowls: [Double] = [196.0, 220.0, 261.63, 293.66, 329.63]
    private static let driftChords: [[Double]] = [
        [110.0, 164.81, 220.0, 329.63], [87.31, 130.81, 220.0, 349.23],
        [98.0, 146.83, 246.94, 293.66], [82.41, 123.47, 196.0, 329.63],
    ]
    private static let focusChords: [[Double]] = [
        [73.42, 146.83, 220.0, 293.66], [65.41, 130.81, 196.0, 329.63],
        [87.31, 130.81, 220.0, 261.63],
    ]

    init() {
        let seed: Int32 = 0x2F6E2B1
        self.noises = (0..<4).map { XorNoise(seed &+ Int32($0) &* 7919) }
        self.fl = (0..<4).map { _ in ResonantFilter(hz: 400, q: 0.9) }
        self.fr = (0..<4).map { _ in ResonantFilter(hz: 400, q: 0.9) }
    }

    func configure(bed: MeridianSoundBed, volume: Float, running: Bool) {
        lock.lock()
        self.bed = bed
        self.volume = volume
        self.running = running
        lock.unlock()
    }

    func strikeSessionBell() {
        lock.lock()
        let parts: [(Double, Float)] = [(528.0, 0.20), (530.6, 0.10), (1457.0, 0.07), (2851.0, 0.02)]
        for (i, part) in parts.enumerated() {
            if rings.count < 48 {
                rings.append(BellRing(hz: part.0, level: part.1, seconds: 7.0 / (1.0 + Float(i) * 0.55), pan: 0))
            }
        }
        lock.unlock()
    }

    func render(frameCount: Int, leftOut: UnsafeMutablePointer<Float>, rightOut: UnsafeMutablePointer<Float>) {
        lock.lock()
        let activeBed = bed
        let gain = volume * activeBed.gain
        let isRunning = running
        if !isRunning {
            lock.unlock()
            for i in 0..<frameCount { leftOut[i] = 0; rightOut[i] = 0 }
            return
        }

        tune(for: activeBed)

        for i in 0..<frameCount {
            var l: Float = 0
            var r: Float = 0
            switch activeBed {
            case .none:
                break
            case .rain:
                l = fl[0].bandPass(noises[0].next()) * 0.32 + fl[1].lowPass(noises[2].next()) * 0.10
                r = fr[0].bandPass(noises[1].next()) * 0.32 + fr[1].lowPass(noises[3].next()) * 0.10
                if noises[2].chance(perSecond: 14) {
                    addRing(1400.0 + 1800.0 * Double(abs(noises[2].next())), 0.05 * abs(noises[3].next()), 0.05, noises[3].next())
                }
            case .waves:
                let a = swell(0.0)
                let b = swell(0.09)
                l = fl[0].lowPass(noises[0].next()) * a * 0.75 + brown(0) * 0.12
                r = fr[0].lowPass(noises[1].next()) * b * 0.75 + brown(1) * 0.12
            case .stream:
                l = fl[0].bandPass(noises[0].next()) * 0.20 + fl[1].bandPass(noises[2].next()) * 0.16
                r = fr[0].bandPass(noises[1].next()) * 0.20 + fr[1].bandPass(noises[3].next()) * 0.16
                if noises[2].chance(perSecond: 22) {
                    addRing(420.0 + 900.0 * Double(abs(noises[2].next())), 0.05 * abs(noises[3].next()), 0.09, noises[3].next())
                }
            case .wind:
                l = fl[0].lowPass(noises[0].next()) * (0.25 + 0.45 * sway(17.0)) * 0.8 + fl[1].bandPass(noises[0].next()) * 0.05 * sway(9.0)
                r = fr[0].lowPass(noises[1].next()) * (0.25 + 0.45 * sway(17.0, shift: 0.1)) * 0.8 + fr[1].bandPass(noises[1].next()) * 0.05 * sway(11.0)
            case .fire:
                if noises[2].chance(perSecond: 7) { hit = 0.25 + 0.6 * pow(abs(noises[2].next()), 3) }
                hit *= 0.9965
                let snap = fl[1].bandPass(noises[3].next()) * hit
                l = brown(0) * 0.34 * (0.7 + 0.3 * sway(3.1)) + snap * 0.8
                r = brown(1) * 0.34 * (0.7 + 0.3 * sway(3.7)) + snap * 0.6
            case .night:
                l = fl[0].lowPass(noises[0].next()) * 0.14 + cricket(0, 4180, 1.9, 0.0) * 0.030 + cricket(2, 3650, 2.6, 0.4) * 0.012
                r = fr[0].lowPass(noises[1].next()) * 0.14 + cricket(4, 3890, 2.3, 0.2) * 0.026 + cricket(6, 4420, 3.1, 0.7) * 0.010
            case .train:
                clack()
                let knock = fl[1].lowPass(noises[2].next()) * hit * 1.7
                l = brown(0) * 0.32 + fl[0].bandPass(noises[0].next()) * 0.05 + knock
                r = brown(1) * 0.32 + fr[0].bandPass(noises[1].next()) * 0.05 + knock
            case .brown:
                l = brown(0) * 0.62; r = brown(1) * 0.62
            case .white:
                l = fl[0].lowPass(noises[0].next()) * 0.16; r = fr[0].lowPass(noises[1].next()) * 0.16
            case .bowls:
                if t >= nextRing {
                    strikeBowl()
                    nextRing = t + Int64(Self.sampleRate * Double(13.0 + 7.0 * abs(noises[0].next())))
                }
                l = brown(0) * 0.03; r = brown(1) * 0.03
            case .drift:
                l = chord(Self.driftChords, seconds: 24.0, at: 0, detune: 0.0)
                r = chord(Self.driftChords, seconds: 24.0, at: 8, detune: 0.35)
            case .focus:
                let pulse = Float(0.72 + 0.28 * sin(2.0 * Double.pi * Double(t) * 10.0 / Self.sampleRate))
                l = chord(Self.focusChords, seconds: 16.0, at: 0, detune: 0.0) * pulse + brown(0) * 0.10
                r = chord(Self.focusChords, seconds: 16.0, at: 8, detune: 0.35) * pulse + brown(1) * 0.10
            }

            var bellL: Float = 0
            var bellR: Float = 0
            if !rings.isEmpty {
                var anyOver = false
                for ring in rings {
                    let v = ring.next()
                    bellL += v * (1.0 - ring.pan * 0.6)
                    bellR += v * (1.0 + ring.pan * 0.6)
                    if ring.isOver { anyOver = true }
                }
                if anyOver { rings.removeAll { $0.isOver } }
            }

            leftOut[i] = max(-0.98, min(0.98, l * gain + bellL))
            rightOut[i] = max(-0.98, min(0.98, r * gain + bellR))
            t &+= 1
        }
        lock.unlock()
    }

    private func sway(_ seconds: Double, shift: Double = 0.0) -> Float {
        Float(0.5 + 0.5 * sin(2.0 * Double.pi * (Double(t) / (seconds * Self.sampleRate) + shift)))
    }

    private func brown(_ idx: Int) -> Float {
        brownState[idx] = brownState[idx] * 0.996 + noises[idx].next() * 0.06
        return brownState[idx]
    }

    private func osc(_ idx: Int, hz: Double) -> Float {
        phases[idx] = (phases[idx] + hz / Self.sampleRate).truncatingRemainder(dividingBy: 1.0)
        return Float(sin(2.0 * Double.pi * phases[idx]))
    }

    private func addRing(_ hz: Double, _ level: Float, _ seconds: Float, _ pan: Float) {
        if rings.count < 40 { rings.append(BellRing(hz: hz, level: level, seconds: seconds, pan: pan)) }
    }

    private func swell(_ shift: Double) -> Float {
        let p = (Double(t) / (11.0 * Self.sampleRate) + shift).truncatingRemainder(dividingBy: 1.0)
        let x = p < 0.35 ? p / 0.35 : 1.0 - (p - 0.35) / 0.65
        return Float(0.10 + 0.90 * x * x * (3.0 - 2.0 * x))
    }

    private func clack() {
        let period = Int64(1.9 * Self.sampleRate)
        let beat = t % period
        if beat == 0 || beat == Int64(0.22 * Self.sampleRate) { hit = 0.85 }
        if beat == Int64(0.95 * Self.sampleRate) || beat == Int64(1.17 * Self.sampleRate) { hit = 0.50 }
        hit *= 0.9992
    }

    private func cricket(_ idx: Int, _ hz: Double, _ every: Double, _ shift: Double) -> Float {
        let p = (Double(t) / (every * Self.sampleRate) + shift).truncatingRemainder(dividingBy: 1.0)
        if p > 0.34 { return 0 }
        let chirp = Float(sin(Double.pi * (p * every * 26.0).truncatingRemainder(dividingBy: 1.0)))
        return osc(idx, hz: hz) * chirp * chirp * Float(sin(Double.pi * p / 0.34))
    }

    private func strikeBowl() {
        let idx = min(Self.bowls.count - 1, Int(abs(noises[1].next()) * Float(Self.bowls.count)))
        let base = Self.bowls[idx]
        let pan = noises[1].next() * 0.7
        addRing(base, 0.17, 15, pan)
        addRing(base * 1.004, 0.10, 13, -pan)
        addRing(base * 2.76, 0.06, 7, pan)
        addRing(base * 5.40, 0.018, 3, -pan)
    }

    private func chord(_ set: [[Double]], seconds: Double, at: Int, detune: Double) -> Float {
        let pos = Double(t) / (seconds * Self.sampleRate)
        let a = Int(pos)
        let frac = max(0.0, (pos - Double(a)) * 2.0 - 1.0)
        let mix = Float(frac * frac * (3.0 - 2.0 * frac))
        let from = set[a % set.count]
        let to = set[(a + 1) % set.count]
        var v: Float = 0
        for k in 0..<4 {
            let even = (a % 2 == 0) ? from : to
            let odd = (a % 2 == 0) ? to : from
            let evenLevel: Float = (a % 2 == 0) ? (1.0 - mix) : mix
            v += osc(at + k, hz: even[k] + detune) * evenLevel * Self.voiceWeights[k]
            v += osc(at + 4 + k, hz: odd[k] + detune) * (1.0 - evenLevel) * Self.voiceWeights[k]
        }
        return v
    }

    private func tune(for activeBed: MeridianSoundBed) {
        func both(_ i: Int, _ left: Float, _ right: Float? = nil) {
            fl[i].tune(left); fr[i].tune(right ?? left)
        }
        switch activeBed {
        case .rain: both(0, 2600 + 500 * sway(21.0)); both(1, 420)
        case .waves: both(0, 260 + 1500 * swell(0.0), 260 + 1500 * swell(0.09))
        case .stream: both(0, 900 + 260 * sway(5.0), 1000 + 260 * sway(6.1)); both(1, 2100 + 500 * sway(3.7))
        case .wind: both(0, 220 + 420 * sway(17.0), 220 + 420 * sway(17.0, shift: 0.1)); both(1, 700 + 500 * sway(9.0))
        case .fire: both(1, 2300)
        case .night: both(0, 380)
        case .train: both(0, 620); both(1, 520)
        case .white: both(0, 7200)
        default: break
        }
    }
}

// MARK: - Unified Meridian Mind Player (Voice M4A cues + Procedural Sound Bed + Bells)

@MainActor
final class MeridianMindPlayer: ObservableObject {
    static let shared = MeridianMindPlayer()

    enum PlayKind: Equatable { case guided, timer, sound }

    struct ActiveState: Equatable {
        let kind: PlayKind
        let title: String
        let session: MeridianMindSession?
        let totalMs: Int64?
        var bed: MeridianSoundBed
        var posMs: Int64
        var running: Bool
        var currentLine: String?
        var finished: Bool
    }

    @Published var now: ActiveState?
    @Published var voiceGuide: MeridianVoiceGuide = .iris {
        didSet { UserDefaults.standard.set(voiceGuide.rawValue, forKey: "meridian.mind.guide") }
    }
    @Published var voiceLevel: Float = 0.85 {
        didSet {
            UserDefaults.standard.set(voiceLevel, forKey: "meridian.mind.voiceLevel")
            voiceAudioPlayer?.volume = voiceLevel
        }
    }
    @Published var bedLevel: Float = 0.50 {
        didSet {
            UserDefaults.standard.set(bedLevel, forKey: "meridian.mind.bedLevel")
            updateDSP()
        }
    }
    @Published var favourites: Set<String> = []
    @Published var completed: Set<String> = []
    @Published var recent: [String] = []
    @Published var presentFullPlayer = false

    private let dsp = MeridianDSPGenerator()
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var voiceAudioPlayer: AVAudioPlayer?
    private var tickTimer: Timer?
    private var cues: [MeridianMindCue] = []
    private var lastCuePlayed: Int = -1
    private var activeGuideFolder: String = "iris"
    private var activeSessionId: String?
    private var bellEveryMs: Int64?
    private var lastBellIndex: Int = 0

    init() {
        if let raw = UserDefaults.standard.string(forKey: "meridian.mind.guide"),
           let g = MeridianVoiceGuide(rawValue: raw), g != .rowan {
            voiceGuide = g
        }
        if UserDefaults.standard.object(forKey: "meridian.mind.voiceLevel") != nil {
            voiceLevel = UserDefaults.standard.float(forKey: "meridian.mind.voiceLevel")
        }
        if UserDefaults.standard.object(forKey: "meridian.mind.bedLevel") != nil {
            bedLevel = UserDefaults.standard.float(forKey: "meridian.mind.bedLevel")
        }
        favourites = Set(UserDefaults.standard.stringArray(forKey: "meridian.mind.favourites") ?? [])
        completed = Set(UserDefaults.standard.stringArray(forKey: "meridian.mind.done") ?? [])
        recent = UserDefaults.standard.stringArray(forKey: "meridian.mind.recent") ?? []
    }

    func toggleFavourite(_ id: String) {
        if favourites.contains(id) { favourites.remove(id) } else { favourites.insert(id) }
        UserDefaults.standard.set(Array(favourites), forKey: "meridian.mind.favourites")
    }

    func startGuided(_ session: MeridianMindSession, minutes: Int, bed: MeridianSoundBed? = nil) {
        let guide: MeridianVoiceGuide = (session.topic == "story") ? .rowan : voiceGuide
        let lengths = Self.loadLineLengths(guide: guide, sessionId: session.id)
        let planned = MeridianMindLibrary.plan(session: session, minutes: minutes, lengthsMs: lengths)

        recent = ([session.id] + recent.filter { $0 != session.id }).prefix(6).map { $0 }
        UserDefaults.standard.set(recent, forKey: "meridian.mind.recent")

        begin(
            state: ActiveState(
                kind: .guided,
                title: session.title,
                session: session,
                totalMs: Int64(minutes) * 60_000,
                bed: bed ?? session.sound,
                posMs: 0,
                running: true,
                currentLine: nil,
                finished: false
            ),
            cues: planned,
            guideFolder: guide.folder,
            sessionId: session.id,
            bellEveryMs: nil
        )
        presentFullPlayer = true
    }

    func startTimer(minutes: Int, bellEveryMinutes: Int?, bed: MeridianSoundBed) {
        begin(
            state: ActiveState(
                kind: .timer,
                title: "Silent sit · \(minutes) min",
                session: nil,
                totalMs: Int64(minutes) * 60_000,
                bed: bed,
                posMs: 0,
                running: true,
                currentLine: nil,
                finished: false
            ),
            cues: [],
            guideFolder: voiceGuide.folder,
            sessionId: nil,
            bellEveryMs: bellEveryMinutes.map { Int64($0) * 60_000 }
        )
        presentFullPlayer = true
    }

    func startSound(_ bed: MeridianSoundBed, minutes: Int?) {
        begin(
            state: ActiveState(
                kind: .sound,
                title: bed.label,
                session: nil,
                totalMs: minutes.map { Int64($0) * 60_000 },
                bed: bed,
                posMs: 0,
                running: true,
                currentLine: nil,
                finished: false
            ),
            cues: [],
            guideFolder: voiceGuide.folder,
            sessionId: nil,
            bellEveryMs: nil
        )
        presentFullPlayer = true
    }

    func togglePlayPause() {
        guard var st = now, !st.finished else { return }
        st.running.toggle()
        now = st
        if st.running {
            voiceAudioPlayer?.play()
        } else {
            voiceAudioPlayer?.pause()
        }
        updateDSP()
    }

    func skip(deltaMs: Int64) {
        guard var st = now, let total = st.totalMs, !st.finished else { return }
        let target = max(0, min(total - 1_000, st.posMs + deltaMs))
        st.posMs = target
        now = st
        voiceAudioPlayer?.stop()
        voiceAudioPlayer = nil
        lastCuePlayed = cues.lastIndex(where: { $0.startMs <= target }) ?? -1
        if lastCuePlayed >= 0 {
            now?.currentLine = cues[lastCuePlayed].text
        }
    }

    func setBed(_ bed: MeridianSoundBed) {
        guard var st = now else { return }
        st.bed = bed
        now = st
        updateDSP()
    }

    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        voiceAudioPlayer?.stop()
        voiceAudioPlayer = nil
        dsp.configure(bed: .none, volume: 0, running: false)
        engine?.stop()
        engine = nil
        sourceNode = nil
        now = nil
        presentFullPlayer = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func begin(
        state: ActiveState,
        cues: [MeridianMindCue],
        guideFolder: String,
        sessionId: String?,
        bellEveryMs: Int64?
    ) {
        stop()
        self.cues = cues
        self.activeGuideFolder = guideFolder
        self.activeSessionId = sessionId
        self.bellEveryMs = bellEveryMs
        self.lastCuePlayed = -1
        self.lastBellIndex = 0
        self.now = state

        startAudioEngine()
        updateDSP()
        if state.kind != .sound {
            dsp.strikeSessionBell()
        }

        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.tickTimer = timer
    }

    private func tick() {
        guard var st = now, st.running, !st.finished else { return }
        st.posMs += 250

        if let total = st.totalMs, st.posMs >= total {
            st.posMs = total
            st.running = false
            st.finished = true
            now = st
            voiceAudioPlayer?.stop()
            if st.kind != .sound { dsp.strikeSessionBell() }
            if let sid = st.session?.id {
                completed.insert(sid)
                UserDefaults.standard.set(Array(completed), forKey: "meridian.mind.done")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7.5) { [weak self] in
                if self?.now?.finished == true { self?.updateDSP() }
            }
            return
        }

        // Interval bell for silent sit timer
        if let every = bellEveryMs, every > 0 {
            let idx = Int(st.posMs / every)
            if idx > lastBellIndex {
                lastBellIndex = idx
                dsp.strikeSessionBell()
            }
        }

        // Trigger next guided voice cue
        let nextIdx = lastCuePlayed + 1
        if nextIdx < cues.count, st.posMs >= cues[nextIdx].startMs {
            lastCuePlayed = nextIdx
            let cue = cues[nextIdx]
            st.currentLine = cue.text
            playVoiceCue(lineIndex: cue.lineIndex)
        }

        now = st
    }

    private func playVoiceCue(lineIndex: Int) {
        guard let sid = activeSessionId else { return }
        let subdir = "Mind/voice/\(activeGuideFolder)/\(sid)"
        guard let url = Bundle.main.url(forResource: "\(lineIndex)", withExtension: "m4a", subdirectory: subdir) else {
            return
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = voiceLevel
            player.prepareToPlay()
            player.play()
            self.voiceAudioPlayer = player
        } catch {
            // Keep subtitle visible even if audio file fails to decode
        }
    }

    private func startAudioEngine() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers])
            try audioSession.setActive(true)

            let eng = AVAudioEngine()
            guard let format = AVAudioFormat(standardFormatWithSampleRate: MeridianDSPGenerator.sampleRate, channels: 2) else {
                return
            }
            let generator = self.dsp
            let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                generator.render(frameCount: Int(frameCount), leftOut: left, rightOut: right)
                return noErr
            }
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: format)
            try eng.start()
            self.engine = eng
            self.sourceNode = node
        } catch {
            // Fallback silently if audio hardware unavailable (e.g. simulator)
        }
    }

    private func updateDSP() {
        guard let st = now else {
            dsp.configure(bed: .none, volume: 0, running: false)
            return
        }
        dsp.configure(bed: st.bed, volume: bedLevel, running: st.running)
    }

    private static func loadLineLengths(guide: MeridianVoiceGuide, sessionId: String) -> [Int64]? {
        let subdir = "Mind/voice/\(guide.folder)/\(sessionId)"
        guard let url = Bundle.main.url(forResource: "ms", withExtension: "txt", subdirectory: subdir),
              let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let nums = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ",")
            .compactMap { Int64($0.trimmingCharacters(in: .whitespaces)) }
        return nums.isEmpty ? nil : nums
    }
}
#endif
