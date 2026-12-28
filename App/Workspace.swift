import Foundation
import CoreGraphics

enum Tool: Int, CaseIterable {
    case guide, clock, counter, stopwatch, web, chat

    var isWeb: Bool { self == .web || self == .chat }

    var title: String { ["Guía rápida", "Reloj", "Contador", "Cronómetro", "Navegador", "ChatGPT"][rawValue] }
    var symbol: String { ["book.fill", "clock.fill", "number", "stopwatch.fill", "globe", "bubble.left.fill"][rawValue] }
    var initial: CGRect {
        [CGRect(x: 86, y: 108, width: 540, height: 394),
         CGRect(x: 704, y: 146, width: 468, height: 336),
         CGRect(x: 388, y: 218, width: 450, height: 300),
         CGRect(x: 504, y: 164, width: 464, height: 344),
         CGRect(x: 60, y: 58, width: 914, height: 548),
         CGRect(x: 546, y: 62, width: 702, height: 542)][rawValue]
    }
    var dockX: CGFloat { 640 + (CGFloat(rawValue) - CGFloat(Tool.allCases.count - 1) / 2) * 96 }
}

enum Tiling: Int, CaseIterable {
    case halves, leftWide, rightWide, columns, sidebar, quarters

    var title: String {
        ["Mitades", "Izquierda amplia", "Derecha amplia", "Tres columnas",
         "Principal y dos", "Cuadrícula"][rawValue]
    }

    var zones: [CGRect] {
        let a = Workspace.area
        let gap: CGFloat = 12
        let half = (a.width - gap) / 2
        let third = (a.width - 2 * gap) / 3
        let row = (a.height - gap) / 2
        let left = CGRect(x: a.minX, y: a.minY, width: half, height: a.height)
        let right = left.offsetBy(dx: half + gap, dy: 0)
        let small = CGRect(x: a.minX, y: a.minY, width: third, height: a.height)
        let wide = CGRect(x: a.minX, y: a.minY, width: a.width - third - gap, height: a.height)
        func top(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: a.minY, width: rect.width, height: row)
        }
        func bottom(_ rect: CGRect) -> CGRect { top(rect).offsetBy(dx: 0, dy: row + gap) }
        switch self {
        case .halves: return [left, right]
        case .leftWide: return [wide, small.offsetBy(dx: wide.width + gap, dy: 0)]
        case .rightWide: return [small, wide.offsetBy(dx: third + gap, dy: 0)]
        case .columns: return (0..<3).map { small.offsetBy(dx: CGFloat($0) * (third + gap), dy: 0) }
        case .sidebar: return [left, top(right), bottom(right)]
        case .quarters: return [top(left), top(right), bottom(left), bottom(right)]
        }
    }
}

struct Stopwatch {
    private var start: TimeInterval?
    private var accumulated: TimeInterval = 0
    var running: Bool { start != nil }
    func elapsed(at now: TimeInterval) -> TimeInterval {
        accumulated + max(0, now - (start ?? now))
    }
    mutating func toggle(at now: TimeInterval) {
        accumulated = elapsed(at: now)
        start = running ? nil : now
    }
}

struct Workspace {
    static let size = CGSize(width: 1280, height: 720)
    static let area = CGRect(x: 12, y: 48, width: 1256, height: 566)
    var frames = Tool.allCases.map { $0.initial }
    var order: [Tool] = [.guide, .clock]
    var cursor = CGPoint(x: 645, y: 375)
    var count = 0
    var useSeconds = true
    var stopwatch = Stopwatch()
    private(set) var fullScreen: Tool?
    private var previous: (frames: [CGRect], order: [Tool])?
    var canRestore: Bool { previous != nil }
    var layoutRequested = false
    var webRequested: Tool?
    static let addressHeight: CGFloat = 34

    func webPoint(_ tool: Tool) -> CGPoint? {
        guard tool.isWeb, order.last == tool else { return nil }
        let frame = fullScreen == tool ? Self.screen : frames[tool.rawValue]
        let top = frame.minY + (fullScreen == nil ? 54 : 0) + Self.addressHeight
        guard frame.contains(cursor), cursor.y >= top else { return nil }
        return CGPoint(x: (cursor.x - frame.minX) / frame.width,
                       y: (cursor.y - top) / (frame.maxY - top))
    }
    static let screen = CGRect(origin: .zero, size: size)
    private var drag: (tool: Tool, resize: Bool, origin: CGPoint, frame: CGRect)?
    var dragging: Bool { drag != nil }

    mutating func release() { drag = nil }

    mutating func show(_ tool: Tool) {
        release()
        fullScreen = nil
        order.removeAll { $0 == tool }
        order.append(tool)
        if !pair.isEmpty && !editingPair { endPair() }
    }

    var previousWindow: Tool? { order.dropLast().last }

    enum PairAction { case equal, swap, emphasize }

    // Los cambios de proporción de la misma pareja comparten un único deshacer.
    private var pair: Set<Tool> = []
    private var priorFullScreen: Tool?
    var editingPair: Bool {
        !pair.isEmpty && Set(order.suffix(2)) == pair && previous != nil
    }

    mutating func splitRecent(_ action: PairAction) {
        guard let active = order.last, let other = previousWindow else { return }
        let a = active.rawValue
        let b = other.rawValue
        if action == .swap && !editingPair { return }
        if !editingPair {
            previous = (frames, order)
            priorFullScreen = fullScreen
            pair = [active, other]
        }
        let activeLeft = frames[a].midX < frames[b].midX
        release()
        webRequested = nil
        fullScreen = nil
        if action == .swap {
            let left = activeLeft ? a : b
            let right = activeLeft ? b : a
            let newX = Self.area.maxX - frames[left].width
            frames[left].origin.x = newX
            frames[right].origin.x = Self.area.minX
            return
        }
        let layout: Tiling = action == .equal ? .halves : (activeLeft ? .leftWide : .rightWide)
        frames[a] = layout.zones[activeLeft ? 0 : 1]
        frames[b] = layout.zones[activeLeft ? 1 : 0]
    }

    private mutating func endPair() {
        if !pair.isEmpty { previous = nil }
        pair.removeAll()
        priorFullScreen = nil
    }

    mutating func focusWindow(_ tool: Tool) {
        guard order.contains(tool), order.last != tool else { return }
        let expanded = fullScreen != nil
        show(tool)
        if expanded { fullScreen = tool }
        webRequested = nil
    }

    mutating func toggleFullScreen() {
        release()
        fullScreen = fullScreen == nil ? order.last : nil
    }

    mutating func arrange(_ layout: Tiling, active: Tool, zone: Int, fill: Bool = true) {
        let slots = layout.zones
        guard slots.indices.contains(zone) else { return }
        endPair()
        previous = (frames, order)
        show(active)
        var candidates = Array(order.dropLast().reversed())
        if fill { candidates += Tool.allCases.filter { !$0.isWeb && !order.contains($0) } }
        let others = Array(candidates.prefix(slots.count - 1))
        frames[active.rawValue] = slots[zone]
        for (tool, index) in zip(others, slots.indices.filter({ $0 != zone })) {
            frames[tool.rawValue] = slots[index]
        }
        order = Array(others.reversed()) + [active]
    }

    mutating func restore() {
        guard let saved = previous else { return }
        release()
        fullScreen = priorFullScreen
        endPair()
        frames = saved.frames
        order = saved.order
        previous = nil
    }

    var snap: CGRect? {
        guard let drag, !drag.resize else { return nil }
        let left = cursor.x <= 24
        let right = cursor.x >= Self.size.width - 24
        if left || right {
            let col = left ? 0 : 1
            if cursor.y < 90 { return Tiling.quarters.zones[col] }
            if cursor.y > Self.size.height - 90 { return Tiling.quarters.zones[col + 2] }
            return Tiling.halves.zones[col]
        }
        return cursor.y <= 24 ? Self.screen : nil
    }

    mutating func click() {
        webRequested = nil
        if let d = drag {
            if let target = snap {
                frames[d.tool.rawValue] = d.frame
                if target == Self.screen {
                    fullScreen = d.tool
                } else {
                    endPair()
                    previous = (frames, order)
                    frames[d.tool.rawValue] = target
                }
            }
            release()
            return
        }
        if let tool = fullScreen {
            if cursor.x >= Self.size.width - 76 && cursor.y < 76 {
                toggleFullScreen()
            } else {
                interact(tool, center: CGPoint(x: Self.size.width / 2, y: Self.size.height / 2))
            }
            return
        }
        for tool in Tool.allCases where abs(cursor.x - tool.dockX) <= 38 && abs(cursor.y - 666) <= 38 {
            show(tool)
            return
        }
        guard let tool = order.last(where: { frames[$0.rawValue].contains(cursor) }) else { return }
        let frame = frames[tool.rawValue]
        let x = cursor.x - frame.minX
        let y = cursor.y - frame.minY
        show(tool)
        if y < 54 && x >= frame.width - 54 {
            endPair()
            order.removeLast()
        } else if y < 54 && x >= frame.width - 108 {
            toggleFullScreen()
        } else if y < 54 && x >= frame.width - 162 {
            layoutRequested = true
        } else if y < 54 || (x >= frame.width - 54 && y >= frame.height - 54) {
            endPair()
            drag = (tool, y >= 54, cursor, frame)
        } else {
            interact(tool, center: CGPoint(x: frame.midX, y: frame.midY + 27))
        }
    }

    private mutating func interact(_ tool: Tool, center: CGPoint) {
        let scale: CGFloat = fullScreen == nil ? 1 : 2
        let dx = (cursor.x - center.x) / scale
        let dy = (cursor.y - center.y) / scale
        if tool.isWeb {
            webRequested = tool
        } else if tool == .clock {
            useSeconds.toggle()
        } else if tool == .counter && abs(dy) <= 36 {
            if abs(abs(dx) - 116) <= 36 { count = min(999, max(-999, count + (dx > 0 ? 1 : -1))) }
        } else if tool == .stopwatch && abs(dy - 42) <= 29 {
            if abs(dx + 64) <= 54 { stopwatch.toggle(at: ProcessInfo.processInfo.systemUptime) }
            if abs(dx - 64) <= 54 { stopwatch = Stopwatch() }
        }
    }

    mutating func move(_ dx: CGFloat, _ dy: CGFloat) {
        cursor.x = min(Self.size.width - 1, max(0, cursor.x + dx))
        cursor.y = min(Self.size.height - 1, max(0, cursor.y + dy))
        guard let d = drag else { return }
        let area = Self.area
        var f = d.frame
        let x = cursor.x - d.origin.x
        let y = cursor.y - d.origin.y
        if d.resize {
            f.size.width = min(area.maxX - f.minX, max(364, f.width + x))
            f.size.height = min(area.maxY - f.minY, max(268, f.height + y))
        } else {
            f.origin.x = min(area.maxX - f.width, max(area.minX, f.minX + x))
            f.origin.y = min(area.maxY - f.height, max(area.minY, f.minY + y))
        }
        frames[d.tool.rawValue] = f
    }
}

struct PadMotion {
    enum Action: Equatable { case none, click, move(CGPoint), scroll(CGFloat) }
    private var last: CGPoint?
    private var fingers = 0
    private var multiple = false
    private var moved = false

    mutating func update(count: Int, center: CGPoint) -> Action {
        if count == 0 {
            let tap = fingers == 1 && !multiple && !moved
            self = PadMotion()
            return tap ? .click : .none
        }
        multiple = multiple || count > 1
        guard count == fingers, let origin = last else {
            last = center
            fingers = count
            return .none
        }
        let dx = center.x - origin.x, dy = center.y - origin.y
        if count == 2 {
            last = center
            return dy == 0 ? .none : .scroll(-dy * 2)
        }
        guard count == 1, !multiple, moved || abs(dx) + abs(dy) >= 4 else { return .none }
        last = center
        moved = true
        return .move(CGPoint(x: dx * 2.4, y: dy * 2.4))
    }
}
