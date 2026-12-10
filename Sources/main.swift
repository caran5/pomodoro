import AppKit
import Combine
import SwiftUI

// MARK: - Palette

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }
    static let panel = Color(hex: 0x262626)
    static let coral = Color(hex: 0xE07A64)
    static let coralDark = Color(hex: 0xA9584A)
    static let cream = Color(hex: 0xE9DCC6)
    static let dim = Color(hex: 0x8B8680)
    static let barOff = Color(hex: 0x3D3937)
    static let leaf = Color(hex: 0x8FAE6B)
}

func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
}

// MARK: - Model

enum Phase {
    case focus, short, long
    var label: String {
        switch self {
        case .focus: return "Focus"
        case .short: return "Short break"
        case .long: return "Long break"
        }
    }
}

final class PomodoroModel: ObservableObject {
    @Published var phase: Phase = .focus
    @Published var session = 1
    @Published var running = false
    @Published var done = false
    @Published var finishedLabel = ""
    @Published var now = Date()
    @Published var mini = false
    /// which pixel character is shown; remembered between launches
    @Published var buddy = Buddy(rawValue: UserDefaults.standard.string(forKey: "buddy") ?? "") ?? .capybara {
        didSet { UserDefaults.standard.set(buddy.rawValue, forKey: "buddy") }
    }
    @Published var focusMin = 25 { didSet { minutesChanged() } }
    @Published var shortMin = 5 { didSet { minutesChanged() } }
    @Published var longMin = 15 { didSet { minutesChanged() } }
    /// focus sessions per cycle; the long break comes after the last one
    @Published var cycleLength = 4 {
        didSet {
            let c = max(1, min(12, cycleLength))
            if c != cycleLength { cycleLength = c; return }
            if session > c { session = c }
        }
    }

    private var endTime = Date()
    private var remaining: TimeInterval = 25 * 60
    private var timer: Timer?

    init() {
        remaining = duration(.focus)
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func duration(_ p: Phase) -> TimeInterval {
        let m: Int
        switch p {
        case .focus: m = focusMin
        case .short: m = shortMin
        case .long: m = longMin
        }
        return TimeInterval(max(1, min(180, m)) * 60)
    }

    var timeLeft: TimeInterval { running ? max(0, endTime.timeIntervalSince(now)) : remaining }
    var progress: Double { done ? 1 : min(1, max(0, 1 - timeLeft / duration(phase))) }
    var blink: Bool { Int(now.timeIntervalSince1970 / 0.7) % 2 == 0 }

    var timeString: String {
        if done { return "00:00" }
        let s = Int(timeLeft.rounded(.up))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    var status: String {
        if done { return "✓ \(finishedLabel) complete · \(phase.label.lowercased()) next" }
        if running { return "~/" + (phase == .focus ? "focusing" : "resting") + (blink ? " ▍" : "") }
        return timeLeft == duration(phase) ? "~/ready · press space" : "~/paused"
    }

    func start() {
        done = false
        guard !running else { return }
        now = Date()
        endTime = now.addingTimeInterval(remaining)
        running = true
    }

    func pause() {
        guard running else { return }
        now = Date()
        remaining = timeLeft
        running = false
    }

    func toggle() { running ? pause() : start() }

    func reset() {
        running = false
        done = false
        remaining = duration(phase)
        now = Date()
    }

    func skip() {
        running = false
        done = false
        advance()
        now = Date()
    }

    private func advance() {
        if phase == .focus {
            phase = session >= cycleLength ? .long : .short
        } else {
            if phase == .long { session = 0 }
            session += 1
            phase = .focus
        }
        remaining = duration(phase)
    }

    /// Silent: only a visual state change, never a sound.
    private func finish() {
        running = false
        finishedLabel = phase.label.lowercased()
        advance()
        done = true
    }

    private func tick() {
        now = Date()
        if running && timeLeft <= 0 { finish() }
    }

    private func minutesChanged() {
        if !running && !done { remaining = duration(phase) }
    }
}

// MARK: - Readout

struct Readout: View {
    @ObservedObject var m: PomodoroModel
    let scale: CGFloat
    let showStatus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6 * scale) {
            (Text(m.done ? "Done" : m.phase.label).bold().foregroundColor(.cream)
                + Text(" · session \(m.session)/\(m.cycleLength)").foregroundColor(.dim))
                .font(mono(20 * scale))
                .lineLimit(1)

            Text(m.timeString)
                .font(mono(76 * scale, .bold))
                .foregroundColor(m.done && !m.blink ? .dim : .cream)
                .lineLimit(1)
                .fixedSize()

            HStack(spacing: 10 * scale) {
                let on = Int((m.progress * 20).rounded())
                HStack(spacing: 2.5 * scale) {
                    ForEach(0..<20, id: \.self) { i in
                        Rectangle()
                            .fill(i < on ? Color.coral : Color.barOff)
                            .frame(width: 11 * scale, height: 15 * scale)
                    }
                }
                Text("\(Int((m.progress * 100).rounded()))%")
                    .font(mono(16 * scale))
                    .foregroundColor(.dim)
            }

            if showStatus {
                Text(m.status)
                    .font(mono(17 * scale))
                    .foregroundColor(m.done ? .coral : .dim)
                    .lineLimit(1)
                    .padding(.top, 4 * scale)
            }
        }
    }
}

// MARK: - Controls

struct KeyButton: View {
    let key: String
    let label: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            (Text("[\(key)]").foregroundColor(.coral) + Text(" \(label)").foregroundColor(hover ? .cream : .dim))
                .font(mono(13))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hover = $0 }
    }
}

struct IconButton: View {
    let symbol: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(hover ? .cream : .dim)
                .frame(width: 22, height: 22)
                .background(Color.panel.opacity(0.9))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hover = $0 }
    }
}

struct MinutesField: View {
    let label: String
    @Binding var value: Int
    var unit = "min"

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
            TextField("", value: $value, format: .number)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .foregroundColor(.cream)
                .frame(width: 34)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.barOff).frame(height: 1) }
                .onSubmit { NSApp.keyWindow?.makeFirstResponder(nil) }
            Text(unit)
        }
        .font(mono(12))
        .foregroundColor(.dim)
    }
}

// MARK: - Views

struct FullView: View {
    @ObservedObject var m: PomodoroModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            (Text("(focus) ~/timer app$ ") + Text("pomodoro").foregroundColor(.cream))
                .font(mono(12))
                .foregroundColor(.dim)
                .padding(.top, 22)

            HStack(alignment: .center, spacing: 34) {
                BuddyView(buddy: m.buddy, progress: m.progress, px: 7.5, sparkles: !m.running || m.blink)
                Readout(m: m, scale: 1, showStatus: true)
            }
            .padding(.top, 22)

            Spacer(minLength: 0)

            HStack(spacing: 20) {
                KeyButton(key: "space", label: "start/pause") { m.toggle() }
                KeyButton(key: "r", label: "reset") { m.reset() }
                KeyButton(key: "s", label: "skip") { m.skip() }
                KeyButton(key: "p", label: "floating window") { m.mini = true }
                KeyButton(key: "c", label: "character") { m.buddy = m.buddy.next }
            }

            HStack(spacing: 20) {
                MinutesField(label: "focus", value: $m.focusMin)
                MinutesField(label: "short break", value: $m.shortMin)
                MinutesField(label: "long break", value: $m.longMin)
                MinutesField(label: "sessions", value: $m.cycleLength, unit: "")
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct MiniView: View {
    @ObservedObject var m: PomodoroModel
    @State private var hover = false

    var body: some View {
        HStack(spacing: 18) {
            BuddyView(buddy: m.buddy, progress: m.progress, px: 3.5, sparkles: !m.running || m.blink)
            Readout(m: m, scale: 0.52, showStatus: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { m.mini = false }
        .overlay(alignment: .topTrailing) {
            if hover {
                HStack(spacing: 4) {
                    IconButton(symbol: m.running ? "pause.fill" : "play.fill") { m.toggle() }
                    IconButton(symbol: "forward.end.fill") { m.skip() }
                    IconButton(symbol: "arrow.up.left.and.arrow.down.right") { m.mini = false }
                }
                .padding(8)
            }
        }
        .onHover { hover = $0 }
    }
}

struct ContentView: View {
    @ObservedObject var m: PomodoroModel
    let compact: Bool

    var body: some View {
        ZStack {
            Color.panel
            if compact { MiniView(m: m) } else { FullView(m: m) }
            // silent "time's up" cue: pulsing coral frame
            if m.done && m.blink {
                Rectangle().strokeBorder(Color.coral, lineWidth: compact ? 3 : 4)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Characters

/// A pixel-art character. Cells whose character is in `unripe` start in that colour and
/// switch to their real colour row by row, bottom-up through `fillRows`, as the session
/// progresses. `*` cells are sparkles that twinkle while the session has some progress.
struct Sprite {
    let grid: [String]
    let colors: [Character: Color]
    let unripe: [Character: Color]
    let fillRows: ClosedRange<Int>
    let sparkle: Color
    var width: Int { grid.map(\.count).max() ?? 0 }
    var height: Int { grid.count }
}

enum Buddy: String, CaseIterable {
    case capybara, frog, tomato, scientist, panda, cheetah, otter, penguin

    var name: String {
        switch self {
        case .capybara: return "Capybara"
        case .frog: return "MEP Frog"
        case .tomato: return "Tomato"
        case .scientist: return "Scientist"
        case .panda: return "Panda"
        case .cheetah: return "Cheetah"
        case .otter: return "Sea Otter"
        case .penguin: return "Penguin"
        }
    }

    var next: Buddy {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    var sprite: Sprite {
        switch self {
        case .capybara: return Self.capybaraSprite
        case .frog: return Self.frogSprite
        case .tomato: return Self.tomatoSprite
        case .scientist: return Self.scientistSprite
        case .panda: return Self.pandaSprite
        case .cheetah: return Self.cheetahSprite
        case .otter: return Self.otterSprite
        case .penguin: return Self.penguinSprite
        }
    }

    /// Every sprite is drawn inside a box this many pixels big, so switching doesn't shift the layout.
    static let boxWidth = 22, boxHeight = 19

    /// A capybara with a tomato on its head; the tomato ripens.
    static let capybaraSprite = Sprite(
        grid: [
            "...............L....*.",
            ".............RLLLR....",
            "............RRRRRRR..*",
            "............RRRRRRr...",
            "..........dd.rrrrr.*..",
            "..........dBBBBBBBBB..",
            ".....BBBBBBBBBBBBBBBB.",
            "...BBBBBBBBBBBBBEBBBBB",
            "..BBBBBBBBBBBBBBBBBBNB",
            ".BBBBBBBBBBBBBDBBBBBBB",
            ".BBBBBBBBBBBBBDBBBBBBB",
            "BBBBBBBBBBBBBBBDmmmmm.",
            "BBBBBBBBBBBBBBBBD.....",
            "BBBBBBBBBBBBBBBBD.....",
            ".BBBBBBBBBBBBBBBD.....",
            ".DBBBBBBBBBBBBBD......",
            "..DD..DD....DD.DD.....",
            "..DD..DD....DD.DD.....",
        ],
        colors: [
            "B": Color(hex: 0xA87445), "D": Color(hex: 0x7A502E), "d": Color(hex: 0x7A502E),
            "m": Color(hex: 0x8E5E37), "E": Color(hex: 0x1A120E), "N": Color(hex: 0x3E2618),
            "R": .coral, "r": .coralDark, "L": .leaf,
        ],
        unripe: ["R": Color(hex: 0x4A4442), "r": Color(hex: 0x3D3937)],
        fillRows: 1...4,
        sparkle: Color(hex: 0xFFE7A8))

    /// A frog that turns green from the feet up.
    static let frogSprite = Sprite(
        grid: [
            "...GGGG......GGGG...",
            "..GWWWWG....GWWWWG..",
            "..GWKKWG....GWKKWG.*",
            "..GWKKWGGGGGGWKKWG..",
            "..GGWWGGGGGGGGWWGG*.",
            ".GGGGGGGGGGGGGGGGGG.",
            ".GGcGGGGGGGGGGGGcGG*",
            ".GGGMGGGGGGGGGGMGGG.",
            "..GGGMMMMMMMMMMGGG..",
            "...GGGGGGGGGGGGGG...",
            "..GGGYYYYYYYYYYGGG..",
            ".GGGYYYYYYYYYYYYGGG.",
            ".GGGYYYYYYYYYYYYGGG.",
            "GGGGGYYYYYYYYYYGGGGG",
            "GgGgGGGGGGGGGGGGgGgG",
            "gggg............gggg",
        ],
        colors: [
            "G": Color(hex: 0x6FB04A), "g": Color(hex: 0x4E8A34), "Y": Color(hex: 0xD8E8A0),
            "W": Color(hex: 0xF5F3EF), "K": Color(hex: 0x111111),
            "c": Color(hex: 0xE89A8A), "M": Color(hex: 0x2E4A22),
        ],
        unripe: ["G": Color(hex: 0x4A4442), "g": Color(hex: 0x3D3937), "Y": Color(hex: 0x5A5552)],
        fillRows: 0...15,
        sparkle: Color(hex: 0xFFE7A8))

    /// A tomato that ripens from green to red, bottom-up.
    static let tomatoSprite = Sprite(
        grid: [
            "........LL.........",
            "......L.LL.L.....*.",
            ".....LLLLLLLL......",
            "...RRRLLRRLLRRR...*",
            "..RRRRRRRRRRRRRR...",
            ".RRRRRRRRRRRRRhRR.*",
            ".RRRRRRRRRRRRRhhR..",
            "RRRRRRRRRRRRRRRhRR.",
            "RRRREERRRRRREERRRR.",
            "RRRREERRRRRREERRRR.",
            "RRRRRRRRRRRRRRRRRR.",
            "RRRccRRRrrRRRccRRR.",
            "RRRRRRRRRrrRRRRRRR.",
            ".RRRRRRRRRRRRRRRR..",
            ".RRRRRRRRRRRRRRRR..",
            "..RRRRRRRRRRRRRR...",
            "...rrRRRRRRRRrr....",
            ".....rrrrrrrr......",
        ],
        colors: [
            "R": .coral, "r": .coralDark, "h": Color(hex: 0xF2A893), "L": .leaf,
            "E": Color(hex: 0x1A120E), "c": Color(hex: 0xF0A0A0),
        ],
        unripe: ["R": Color(hex: 0x7FA35A), "r": Color(hex: 0x5E7F42),
                 "h": Color(hex: 0xA8C88A), "c": Color(hex: 0x95B872)],
        fillRows: 3...17,
        sparkle: Color(hex: 0xFFE7A8))

    /// A panda; the bamboo beside it grows green.
    static let pandaSprite = Sprite(
        grid: [
            "..KK..........KK....L.",
            ".KKKK.WWWWWW.KKKK..LB.",
            ".KKKWWWWWWWWWWKKK...B.",
            "..KWWWWWWWWWWWWK....b.",
            "..WWWWWWWWWWWWWW....B.",
            ".WWWKKKWWWWKKKWWW...B.",
            ".WWKKEKWWWWKEKKWW...B.",
            ".WWKKKKWWWWKKKKWW...b.",
            ".WWWKKWWWNNWWKKWWW..B.",
            ".WWPWWWWWWNWWWWPWW..B.",
            "..WWWWWWWMWMWWWWW..LB.",
            "...WWWWWWWWWWWWW...Lb.",
            "..KKKWWWWWWWWKKKKKKKB.",
            ".KKKKWWWWWWWWKKKKKKKB.",
            ".KKKWWWWWWWWWWKKK...B.",
            ".KKWWWWWWWWWWWWKK...b.",
            "..KKKWWWWWWWWKKK....B.",
            ".KKKK.WWWWWW.KKKK...B.",
            ".KKKK........KKKK..BBB",
        ],
        colors: ["K": Color(hex: 0x1C1C1C), "W": Color(hex: 0xF2F0EC), "E": Color(hex: 0xFFFFFF), "N": Color(hex: 0x1C1C1C), "M": Color(hex: 0x1C1C1C), "P": Color(hex: 0xF0A8A8), "B": Color(hex: 0x7CB342), "b": Color(hex: 0x4E7D2A), "L": Color(hex: 0x9CCC65)],
        unripe: ["B": Color(hex: 0x4A4442), "b": Color(hex: 0x3D3937), "L": Color(hex: 0x5A5552)],
        fillRows: 0...18,
        sparkle: Color(hex: 0xFFE7A8))

    /// A cheetah that gets its colour from the paws up, with speed lines.
    static let cheetahSprite = Sprite(
        grid: [
            "................Y..Y..",
            "...............YYYYYY.",
            "...............YYEYYYY",
            "...............YKYYWWN",
            "..Y............YKYWWW.",
            ".Y.............YYWWW..",
            "*Y.YYYYYYYYYYYYYYY....",
            "..YYSYYYSYYYSYYYYY....",
            "*..YYYYSYYYSYYYSYY....",
            "...YSYYYYSYYYYYYYY....",
            "*..YYYSYYYYSYYSYYY....",
            "....WWWWWWWWWWWWW.....",
            "....YY.YY....YY.YY....",
            "....YY.YY....YY.YY....",
            "....YS.YS....YS.YS....",
            "....YY.YY....YY.YY....",
            "...YYY.YYY..YYY.YYY...",
        ],
        colors: ["Y": Color(hex: 0xE0A848), "S": Color(hex: 0x3A2A1A), "W": Color(hex: 0xF5EBD8), "K": Color(hex: 0x1A1A1A), "E": Color(hex: 0x1A1A1A), "N": Color(hex: 0x3A2A1A)],
        unripe: ["Y": Color(hex: 0x4A4442), "W": Color(hex: 0x5A5552)],
        fillRows: 0...16,
        sparkle: Color(hex: 0xFFE7A8))

    /// A sea otter floating with a clam, colouring in from the water up.
    static let otterSprite = Sprite(
        grid: [
            ".....BB........BB.....",
            "....BBBBBBBBBBBBBB....",
            "...BBBBBBBBBBBBBBBB...",
            "...BBllllllllllllBB...",
            "..BBlllKllllllKlllBB..",
            "..BBlllKllllllKlllBB..",
            "..BBllllllNNllllllBB..",
            "..BBlllllMllMlllllBB..",
            "...BBllllllllllllBB...",
            "....BBBBBBBBBBBBBB....",
            "...BBBBBBBBBBBBBBBB...",
            "..BBBBBPPPPPPPPBBBBB..",
            "..BBBBdPpPPpPPpdBBBB..",
            "..BBBBBdPPPPPPdBBBBB..",
            "AAABBBBBBBBBBBBBBBBAAA",
            "AaaAAAaaAAAAaaAAAaaAAa",
            "AAAAAAAAAAAAAAAAAAAAAA",
        ],
        colors: ["B": Color(hex: 0x8A5A3A), "l": Color(hex: 0xD8C0A0), "K": Color(hex: 0x1A1A1A), "N": Color(hex: 0x1A1A1A), "M": Color(hex: 0x5A3A2A), "P": Color(hex: 0xF0B0A8), "p": Color(hex: 0xC88078), "d": Color(hex: 0x5A3A22), "A": Color(hex: 0x5BA4CF), "a": Color(hex: 0x8CC4E4)],
        unripe: ["B": Color(hex: 0x4A4442), "l": Color(hex: 0x5A5552), "d": Color(hex: 0x3D3937), "P": Color(hex: 0x5A5552), "p": Color(hex: 0x4A4442)],
        fillRows: 0...14,
        sparkle: Color(hex: 0xFFE7A8))

    /// A goofy penguin with mismatched eyes, balancing a fish on its head; the fish fills in.
    static let penguinSprite = Sprite(
        grid: [
            "......FFFF..f........",
            ".....FeFFFFff........",
            "......FFFF..f........",
            ".......KKKKKK........",
            "......KKKKKKKK.......",
            ".....KWWWWKKKKK......",
            ".....WWWWWWKWWKK.....",
            ".K..KWWWWWWKWEKK.....",
            ".KK.KWWEEWWKKKKK.....",
            "..KKKWWEEWWOOOOOO....",
            "...KKKWWWWOOOOOOOO...",
            "...KKKKKKKKRRRRKKK...",
            "....KKWWWWWWRRWWKKK..",
            "....KWWWWWWWRRWWKKKK.",
            "....KWWWWWWWWWWWK..KK",
            "....KWWWWWWWWWWWK....",
            "....KKWWWWWWWWWKK....",
            ".....KKKKKKKKKKK.....",
            "...OOOO.....OOOO.....",
        ],
        colors: ["K": Color(hex: 0x1C1C24), "W": Color(hex: 0xF2F0EC), "E": Color(hex: 0x1C1C24), "O": Color(hex: 0xF0A030), "R": Color(hex: 0xE05A6A), "F": Color(hex: 0x8FB8DE), "f": Color(hex: 0x5A88B8), "e": Color(hex: 0x1C1C24)],
        unripe: ["F": Color(hex: 0x4A4442), "f": Color(hex: 0x3D3937)],
        fillRows: 0...2,
        sparkle: Color(hex: 0xFFE7A8))

    /// A cool scientist in shades holding a flask; the flask fills up.
    static let scientistSprite = Sprite(
        grid: [
            "..H..HH..HH..H......",
            ".HHH.HHHHHH.HHH.....",
            "HHHHHHHHHHHHHHHH....",
            "HHhHHHHHHHHHHhHH....",
            "HhHSSSSSSSSSSHhH.*..",
            ".HSSSSSSSSSSSSH.....",
            ".HGGGGGGGGGGGGH...*.",
            ".HGxgggGGxgggGH.....",
            "..SGggGSSGggGS..*...",
            "..SSSSSSSSSSSS.KKKK.",
            "..SSSSSsSSSSSS..KK..",
            "...SSMMMMMMSS...KK..",
            "....SSSSSSSS...KLLK.",
            "..WWWWwTTwWWWW.KLLK.",
            ".WWWWWwTTwWWWWKLLLLK",
            ".WWwWWwTTwWWSSKLLLLK",
            ".WWwWWwTTwWWWWKKKKKK",
            ".WWwWWWwwWWWWW......",
            ".WWwWWWWWWWWWW......",
        ],
        colors: [
            "H": Color(hex: 0xF5F3EF), "h": Color(hex: 0xB9B4AE),
            "S": Color(hex: 0xE8B08A), "s": Color(hex: 0xC98E6A),
            "G": Color(hex: 0x111111), "g": Color(hex: 0x3FB8C9), "x": Color(hex: 0xFFFFFF),
            "M": Color(hex: 0x7A3B2E),
            "W": Color(hex: 0xE9DCC6), "w": Color(hex: 0xB3A68F), "T": .coral,
            "K": Color(hex: 0xA9C7D6), "L": Color(hex: 0x8FE36B),
        ],
        unripe: ["L": Color(hex: 0x3A4448)],
        fillRows: 12...15,
        sparkle: Color(hex: 0xC6F7A8))
}

struct BuddyView: View {
    let buddy: Buddy
    var progress: Double = 1
    let px: CGFloat
    var sparkles = false
    /// draw inside the shared fixed-size box (true) or trimmed to the sprite (false)
    var boxed = true

    var body: some View {
        let sp = buddy.sprite
        let w = CGFloat(boxed ? Buddy.boxWidth : sp.width) * px
        let h = CGFloat(boxed ? Buddy.boxHeight : sp.height) * px
        Canvas { ctx, _ in
            // centre horizontally, sit on the bottom edge
            let ox = ((w - CGFloat(sp.width) * px) / 2).rounded()
            let oy = (h - CGFloat(sp.height) * px).rounded()
            let rows = sp.fillRows.count
            let filled = Int((progress * Double(rows)).rounded())
            let gap = px >= 5 ? max(1, px * 0.14) : 0
            for (r, row) in sp.grid.enumerated() {
                for (c, ch) in row.enumerated() where ch != "." {
                    let color: Color
                    if ch == "*" {
                        guard sparkles && filled > 0 else { continue }
                        color = sp.sparkle
                    } else if let raw = sp.unripe[ch], sp.fillRows.contains(r) {
                        color = (sp.fillRows.upperBound - r) < filled ? sp.colors[ch]! : raw
                    } else if let col = sp.colors[ch] {
                        color = col
                    } else { continue }
                    // snap to whole points so neighbouring blocks don't show hairline seams
                    let x0 = (ox + CGFloat(c) * px).rounded(), x1 = (ox + CGFloat(c + 1) * px).rounded()
                    let y0 = (oy + CGFloat(r) * px).rounded(), y1 = (oy + CGFloat(r + 1) * px - gap).rounded()
                    ctx.fill(Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)), with: .color(color))
                }
            }
        }
        .frame(width: w, height: h)
    }
}

// MARK: - Icon

@MainActor
func makeIcon(size: CGFloat) -> NSImage? {
    let view = ZStack {
        RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
            .fill(Color.panel)
            .frame(width: size * 0.82, height: size * 0.82)
        BuddyView(buddy: .capybara, px: size * 0.031, boxed: false)
    }
    .frame(width: size, height: size)
    let r = ImageRenderer(content: view)
    r.scale = 1
    return r.nsImage
}

// MARK: - Full-screen "done" overlay

struct OverlayView: View {
    @ObservedObject var m: PomodoroModel
    let dismiss: () -> Void

    var body: some View {
        let finished = m.finishedLabel.prefix(1).uppercased() + m.finishedLabel.dropFirst()
        let next = m.phase.label.lowercased()
        ZStack {
            Color.panel.opacity(0.97)
            VStack(spacing: 26) {
                BuddyView(buddy: m.buddy, px: 9, sparkles: m.blink)
                VStack(spacing: 14) {
                    Text("~/lab: reaction complete")
                        .font(mono(16))
                        .foregroundColor(.dim)
                    Text("✓ \(finished) complete")
                        .font(mono(48, .bold))
                        .foregroundColor(.cream)
                    (Text(next).foregroundColor(.coral)
                        + Text(" next · session \(m.session)/\(m.cycleLength)").foregroundColor(.dim))
                        .font(mono(22))
                }
                HStack(spacing: 30) {
                    KeyButton(key: "space", label: "start \(next)") { m.start() }
                    KeyButton(key: "esc", label: "dismiss") { dismiss() }
                }
                .scaleEffect(1.3)
                .padding(.top, 8)
            }
            .padding(.horizontal, 60)
            .padding(.vertical, 40)
            .background(Color.panel.opacity(0.95))
            .overlay(Rectangle().strokeBorder(Color.coral, lineWidth: 4))
            // silent attention cue: pulsing coral frame around the whole screen
            Rectangle()
                .strokeBorder(Color.coral.opacity(m.blink ? 1 : 0.25), lineWidth: 10)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

/// Borderless windows can't take keyboard focus unless told they may.
final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - App

/// Lives in the menu bar: the bar shows the chosen character + time, a click opens the timer,
/// and `p` pops out a small floating window that stays on top of everything.
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let model = PomodoroModel()
    var statusItem: NSStatusItem!
    var popover: NSPopover!
    var panel: NSPanel!
    var subs = Set<AnyCancellable>()
    var activity: NSObjectProtocol?
    var lastTitle = ""
    var overlays: [NSWindow] = []

    static let popoverSize = NSSize(width: 700, height: 330)
    static let miniSize = NSSize(width: 330, height: 118)

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMenu()
        // keep ticking smoothly in the background (prevents App Nap throttling)
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep], reason: "Pomodoro timer")

        // menu bar item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.image = makeBarIcon()
            b.imagePosition = .imageLeading
            b.target = self
            b.action = #selector(statusClicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        // the full timer, shown under the menu bar item
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentSize = Self.popoverSize
        let pc = NSHostingController(rootView: ContentView(m: model, compact: false))
        pc.sizingOptions = []
        popover.contentViewController = pc

        // the floating mini window ("picture-in-picture")
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.miniSize),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = NSColor(red: 0x26 / 255, green: 0x26 / 255, blue: 0x26 / 255, alpha: 1)
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(b)?.isHidden = true
        }
        let host = NSHostingView(rootView: ContentView(m: model, compact: true))
        host.sizingOptions = []
        panel.contentView = host
        if let vis = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: vis.maxX - Self.miniSize.width - 20,
                                         y: vis.maxY - Self.miniSize.height - 20))
        }

        model.$now.sink { [weak self] _ in DispatchQueue.main.async { self?.updateTitle() } }.store(in: &subs)
        model.$done.removeDuplicates().sink { [weak self] done in
            DispatchQueue.main.async { done ? self?.showOverlay() : self?.hideOverlay() }
        }.store(in: &subs)
        model.$buddy.dropFirst().removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.statusItem.button?.image = self?.makeBarIcon() }
        }.store(in: &subs)
        model.$mini.dropFirst().removeDuplicates().sink { [weak self] in self?.setMini($0) }.store(in: &subs)

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            let win = NSApp.keyWindow
            if win?.firstResponder is NSTextView {
                if e.keyCode == 53 || e.keyCode == 48 { // esc / tab: leave the field
                    win?.makeFirstResponder(nil)
                    return nil
                }
                return e
            }
            if !e.modifierFlags.intersection([.command, .control, .option]).isEmpty { return e }
            switch e.charactersIgnoringModifiers?.lowercased() {
            case " ": self.model.toggle()
            case "r": self.model.reset()
            case "s": self.model.skip()
            case "p": self.model.mini.toggle()
            case "c": self.model.buddy = self.model.buddy.next
            default:
                if e.keyCode == 53 {
                    if !self.overlays.isEmpty { self.hideOverlay() }
                    else if self.popover.isShown { self.popover.performClose(nil) }
                    else if self.model.mini { self.model.mini = false }
                    return nil
                }
                return e
            }
            return nil
        }

        updateTitle()
        showPopover() // show it once on launch so it's obvious where it went
        if CommandLine.arguments.contains("--demo") { // preview the "time's up" flood
            model.finishedLabel = "focus"
            model.done = true
        }
    }

    // MARK: menu bar title

    func updateTitle() {
        let m = model
        let text: String
        let color: NSColor
        if m.done {
            text = m.blink ? " ✓ done" : " ✓    "
            color = NSColor(red: 0xE0 / 255, green: 0x7A / 255, blue: 0x64 / 255, alpha: 1)
        } else {
            text = " " + m.timeString
            color = m.running ? .labelColor : .secondaryLabelColor
        }
        let key = text + (m.running ? "r" : "p")
        guard key != lastTitle, let b = statusItem?.button else { return }
        lastTitle = key
        b.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
            .foregroundColor: color,
        ])
    }

    @MainActor
    func makeBarIcon() -> NSImage? {
        let r = ImageRenderer(content: BuddyView(buddy: model.buddy, px: 1, boxed: false))
        r.scale = NSScreen.main?.backingScaleFactor ?? 2
        return r.nsImage
    }

    // MARK: clicks

    @objc func statusClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    func showPopover() {
        guard let b = statusItem.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        DispatchQueue.main.async {
            self.popover.contentViewController?.view.window?.makeFirstResponder(nil)
        }
    }

    func showMenu() {
        let menu = NSMenu()
        func add(_ title: String, _ sel: Selector, _ key: String = "") {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            i.target = self
            menu.addItem(i)
        }
        add(model.running ? "Pause" : "Start", #selector(menuToggle))
        add("Reset", #selector(menuReset))
        add("Skip", #selector(menuSkip))
        menu.addItem(.separator())
        add(model.mini ? "Hide Floating Window" : "Show Floating Window", #selector(menuMini))
        add("Open Timer", #selector(menuOpen))
        menu.addItem(.separator())
        let chars = NSMenu()
        for b in Buddy.allCases {
            let i = NSMenuItem(title: b.name, action: #selector(menuBuddy(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = b.rawValue
            i.state = b == model.buddy ? .on : .off
            chars.addItem(i)
        }
        let charItem = NSMenuItem(title: "Character", action: nil, keyEquivalent: "")
        charItem.submenu = chars
        menu.addItem(charItem)
        menu.addItem(.separator())
        add("Quit Pomodoro", #selector(menuQuit), "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc func menuToggle() { model.toggle() }
    @objc func menuReset() { model.reset() }
    @objc func menuSkip() { model.skip() }
    @objc func menuMini() { model.mini.toggle() }
    @objc func menuOpen() { showPopover() }
    @objc func menuBuddy(_ item: NSMenuItem) {
        if let raw = item.representedObject as? String, let b = Buddy(rawValue: raw) { model.buddy = b }
    }
    @objc func menuQuit() { NSApp.terminate(nil) }

    // MARK: full-screen overlay

    func showOverlay() {
        guard overlays.isEmpty else { return }
        popover.performClose(nil)
        for screen in NSScreen.screens {
            let w = OverlayWindow(contentRect: screen.frame, styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.level = .screenSaver // above the menu bar, the Dock and full-screen apps
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.isOpaque = false
            w.backgroundColor = .clear
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: OverlayView(m: model) { [weak self] in self?.hideOverlay() })
            w.alphaValue = 0
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.35; w.animator().alphaValue = 1 }
            overlays.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        overlays.first?.makeKey()
    }

    func hideOverlay() {
        let ws = overlays
        overlays = []
        for w in ws {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; w.animator().alphaValue = 0 },
                                                 completionHandler: { w.orderOut(nil); w.contentView = nil })
        }
    }

    // MARK: floating window

    func setMini(_ mini: Bool) {
        if mini {
            popover.performClose(nil)
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
            showPopover()
        }
    }

    func buildMenu() {
        // not visible (menu bar app), but gives text fields copy/paste/select-all shortcuts
        let main = NSMenu()
        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = main
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }
}

// `Pomodoro --icon out.png` writes the app icon (used by build.sh)
let args = CommandLine.arguments
if args.count == 3 && args[1] == "--icon" {
    MainActor.assumeIsolated {
        if let img = makeIcon(size: 1024), let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: args[2]))
        }
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
