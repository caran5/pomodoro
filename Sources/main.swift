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
                Capybara(progress: m.progress, px: 7.5, sparkles: !m.running || m.blink)
                Readout(m: m, scale: 1, showStatus: true)
            }
            .padding(.top, 22)

            Spacer(minLength: 0)

            HStack(spacing: 20) {
                KeyButton(key: "space", label: "start/pause") { m.toggle() }
                KeyButton(key: "r", label: "reset") { m.reset() }
                KeyButton(key: "s", label: "skip") { m.skip() }
                KeyButton(key: "p", label: "floating window") { m.mini = true }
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
            Capybara(progress: m.progress, px: 3.5, sparkles: !m.running || m.blink)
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

// MARK: - Capybara

/// A pixel capybara with a tomato on its head; the tomato ripens from the bottom up
/// as the session progresses, and sparkles twinkle beside it.
struct Capybara: View {
    var progress: Double = 1
    let px: CGFloat
    var sparkles = false

    static let grid = [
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
    ]

    static let colors: [Character: Color] = [
        "B": Color(hex: 0xA87445), "D": Color(hex: 0x7A502E), "d": Color(hex: 0x7A502E),
        "m": Color(hex: 0x8E5E37), "E": Color(hex: 0x1A120E), "N": Color(hex: 0x3E2618),
        "R": .coral, "r": .coralDark, "L": .leaf,
    ]
    static let unripe: [Character: Color] = ["R": Color(hex: 0x4A4442), "r": Color(hex: 0x3D3937)]
    static let sparkle = Color(hex: 0xFFE7A8)

    var body: some View {
        Canvas { ctx, _ in
            let filled = Int((progress * 4).rounded()) // ripe tomato rows (1-4), counted from the bottom
            let gap = px >= 5 ? max(1, px * 0.14) : 0
            for (r, row) in Self.grid.enumerated() {
                for (c, ch) in row.enumerated() where ch != "." {
                    let color: Color
                    switch ch {
                    case "R", "r":
                        color = (4 - r) < filled ? Self.colors[ch]! : Self.unripe[ch]!
                    case "*":
                        guard sparkles && filled > 0 else { continue }
                        color = Self.sparkle
                    default:
                        guard let c = Self.colors[ch] else { continue }
                        color = c
                    }
                    let x0 = (CGFloat(c) * px).rounded(), x1 = (CGFloat(c + 1) * px).rounded()
                    let y0 = (CGFloat(r) * px).rounded(), y1 = (CGFloat(r + 1) * px - gap).rounded()
                    ctx.fill(Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)), with: .color(color))
                }
            }
        }
        .frame(width: px * 22, height: px * 18)
    }
}

// MARK: - Icon

@MainActor
func makeIcon(size: CGFloat) -> NSImage? {
    let view = ZStack {
        RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
            .fill(Color.panel)
            .frame(width: size * 0.82, height: size * 0.82)
        Capybara(px: size * 0.031)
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
                Capybara(px: 9, sparkles: m.blink)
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

/// Lives in the menu bar: the bar shows a capybara + time, a click opens the timer,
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
        let r = ImageRenderer(content: Capybara(px: 1))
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
