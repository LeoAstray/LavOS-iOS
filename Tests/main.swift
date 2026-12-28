import Foundation
import CoreGraphics

precondition(Launcher.web.absoluteString == "https://chatgpt.com/")
precondition(Launcher.shortcut.absoluteString == "shortcuts://run-shortcut?name=LavOS%20ChatGPT")
for initial in 0...1 {
    precondition(Launcher.selection(afterSwipe: -36, current: initial) == 0)
    precondition(Launcher.selection(afterSwipe: 36, current: initial) == 1)
    for distance in [-35.0, 0, 35] {
        precondition(Launcher.selection(afterSwipe: distance, current: initial) == initial)
    }
}
print("Launcher OK")

for bad in ["", "http://example.org", "https://user:pass@example.org", "file:///tmp/x",
            "javascript:alert(1)", "shortcuts://run-shortcut?name=x", "https://", "//example.com",
            "data:text/html,hello", "me@example.org", "http://a.b/test", "https://a.com\nx"] {
    precondition(WebAddress.resolve(bad) == nil, bad)
}
precondition(WebAddress.resolve(" example.org/a?x=3 ")?.absoluteString == "https://example.org/a?x=3")
precondition(WebAddress.resolve("https://chatgpt.com/") == Launcher.web)
let query = WebAddress.resolve("c++ & diseño")!
precondition(query.host == "duckduckgo.com" && query.absoluteString.contains("%2B"))
precondition(URLComponents(url: query, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == "c++ & diseño")
print("WebAddress OK")

let original = "dev.leoastray.lavos"
let noMetadata = InstallReport(info: [:], hasProfile: false)
precondition(noMetadata.originalMatch == "Sin dato" && noMetadata.openLink == "Ausente")
let signed = InstallReport(info: [
    "CFBundleShortVersionString": "0.2.2", "CFBundleVersion": "4",
    "CFBundleIdentifier": "private.value", "ALTBundleIdentifier": original,
    "CFBundleURLTypes": [["CFBundleURLSchemes": ["other", "altstore-" + original]]]
], hasProfile: true)
precondition(signed.version == "0.2.2 (4)" && signed.profile == "Presente")
precondition(signed.originalMatch == "Coincide" && signed.openLink == "Presente")
precondition(!signed.summary.contains("private") && !signed.summary.contains(original))
let mismatch = InstallReport(info: ["ALTBundleIdentifier": "private.value"], hasProfile: false)
precondition(mismatch.originalMatch == "Diferente" && !mismatch.summary.contains("private"))
print("Diagnostics OK")

var desk = Workspace()
func click(_ x: CGFloat, _ y: CGFloat) {
    desk.move(x - desk.cursor.x, y - desk.cursor.y)
    desk.click()
}
click(180, 130)
precondition(desk.dragging && desk.order.last == .guide)
desk.move(-9999, -9999)
precondition(desk.frames[0].origin == Workspace.area.origin)
// Interrumpir el gesto sin confirmar el encaje de la esquina.
precondition(desk.snap == Tiling.quarters.zones[0])
desk.release()
click(540, 430)
desk.move(-9999, -9999)
precondition(desk.frames[0].size == CGSize(width: 364, height: 268))
desk.move(9999, 9999)
precondition(desk.frames[0] == Workspace.area)
desk.release()
click(1250, 68)
precondition(desk.order == [.clock])
click(Tool.clock.dockX, 666)
click(820, 300)
precondition(!desk.useSeconds && desk.order == [.clock])
click(Tool.counter.dockX, 666)
click(729, 395)
precondition(desk.count == 1 && desk.order.last == .counter)
click(Tool.guide.dockX, 666)
precondition(desk.order.last == .guide)
for layout in Tiling.allCases {
    let zones = layout.zones
    for (i, zone) in zones.enumerated() {
        precondition(Workspace.area.contains(zone))
        precondition(zone.width >= 364 && zone.height >= 268)
        precondition(zones.enumerated().allSatisfy { $0.offset == i || !$0.element.intersects(zone) })
        for tool in Tool.allCases {
            desk = Workspace()
            let originalFrames = desk.frames
            let originalOrder = desk.order
            desk.arrange(layout, active: tool, zone: i)
            precondition(desk.order.last == tool && desk.order.count == zones.count)
            precondition(desk.frames[tool.rawValue] == zone)
            precondition(Set(desk.order).count == zones.count)
            precondition(zones.allSatisfy { z in desk.order.contains { desk.frames[$0.rawValue] == z } })
            click(zone.maxX - 81, zone.minY + 27)
            precondition(desk.fullScreen == tool)
            click(1242, 38)
            precondition(desk.fullScreen == nil && desk.frames[tool.rawValue] == zone)
            desk.restore()
            precondition(desk.frames == originalFrames && desk.order == originalOrder && !desk.canRestore)
        }
    }
}
desk = Workspace()
desk.arrange(.quarters, active: .clock, zone: 3, fill: false)
precondition(desk.order.count == 2)
desk.restore()
click(180, 130)
desk.move(-1000, 100)
precondition(desk.snap == Tiling.halves.zones[0])
desk.click()
precondition(desk.frames[0] == Tiling.halves.zones[0])
desk.restore()
precondition(desk.frames[0] == Tool.guide.initial)
click(180, 130)
desk.move(1100, 600)
desk.click()
precondition(desk.frames[0] == Tiling.quarters.zones[3])
desk.restore()
click(180, 130)
desk.move(0, -180)
desk.click()
precondition(desk.fullScreen == .guide)
desk.toggleFullScreen()
precondition(desk.frames[0] == Tool.guide.initial)
click(Tool.guide.initial.maxX - 135, 130)
precondition(desk.layoutRequested)
desk = Workspace()
desk.show(.counter)
desk.toggleFullScreen()
click(872, 360)
precondition(desk.count == 1)
desk.show(.stopwatch)
var timer = Stopwatch()
timer.toggle(at: 20)
timer.toggle(at: 25)
timer.toggle(at: 40)
precondition(timer.elapsed(at: 43) == 8)
print("Layouts OK")
desk = Workspace()
desk.arrange(.quarters, active: .clock, zone: 0)
precondition(!desk.order.contains(where: { $0.isWeb }))
for tool in [Tool.web, .chat] {
    click(tool.dockX, 666)
    precondition(desk.order.last == tool)
    let r = desk.frames[tool.rawValue]
    click(r.midX, r.midY)
    precondition(desk.webRequested == tool)
    desk.toggleFullScreen()
    click(180, 130)
    precondition(desk.webRequested == tool)
    click(1242, 38)
    precondition(desk.webRequested == nil)
    click(r.maxX - 27, r.minY + 27)
    precondition(!desk.order.contains(tool))
}
for tool in [Tool.web, .chat] {
    for layout in Tiling.allCases {
        desk.arrange(layout, active: tool, zone: 0)
        let r = layout.zones[0]
        click(r.midX, r.minY + 70)
        precondition(desk.webPoint(tool) == nil)
        click(r.midX, r.midY + 44)
        let mid = desk.webPoint(tool)!
        precondition(abs(mid.x - 0.5) < 0.0001 && abs(mid.y - 0.5) < 0.0001)
        desk.toggleFullScreen()
        click(640, 377)
        precondition(desk.webPoint(tool) == CGPoint(x: 0.5, y: 0.5))
    }
}
print("Web windows OK")
for i in 1...4000 {
    desk.move(CGFloat(i * 83 % 401 - 200), CGFloat(i * 117 % 379 - 189))
    if i % 7 == 0 { desk.click() }
    precondition(desk.frames.allSatisfy { Workspace.area.contains($0) })
    precondition(Set(desk.order).count == desk.order.count)
}
var switching = Workspace()
switching.order = []
precondition(switching.previousWindow == nil)
switching.focusWindow(.chat)
precondition(switching.order.isEmpty)
switching.show(.web)
precondition(switching.previousWindow == nil)
switching.show(.clock)
switching.show(.chat)
let savedFrames = switching.frames
switching.focusWindow(.web)
precondition(switching.order == [.clock, .chat, .web] && switching.fullScreen == nil)
switching.toggleFullScreen()
for _ in 0..<20 {
    let last = switching.order.last
    let target = switching.previousWindow!
    switching.focusWindow(target)
    precondition(switching.fullScreen == target && switching.order.last == target)
    precondition(switching.previousWindow == last && switching.frames == savedFrames)
}
switching.focusWindow(.counter)
precondition(switching.order == [.clock, .chat, .web] && switching.fullScreen == .web)
switching.toggleFullScreen()
precondition(switching.fullScreen == nil && switching.frames == savedFrames)
print("Window switching OK")
var paired = Workspace()
paired.order = [.web]
paired.splitRecent(.equal)
precondition(!paired.canRestore)
paired.show(.clock)
paired.show(.chat)
let pairFrames = paired.frames
let originalOrder = paired.order
paired.toggleFullScreen()
paired.splitRecent(.equal)
precondition(paired.fullScreen == nil && paired.editingPair && paired.order == originalOrder)
let chatIndex = Tool.chat.rawValue
let clockIndex = Tool.clock.rawValue
let firstSide = paired.frames[chatIndex]
precondition(Tiling.halves.zones.contains(firstSide))
paired.splitRecent(.swap)
precondition(paired.frames[clockIndex] == firstSide)
paired.focusWindow(.clock)
paired.splitRecent(.emphasize)
precondition(paired.frames[clockIndex].width > paired.frames[chatIndex].width)
precondition(!paired.frames[clockIndex].intersects(paired.frames[chatIndex]))
precondition(paired.frames[Tool.web.rawValue] == pairFrames[Tool.web.rawValue])
let wideWidth = paired.frames[clockIndex].width
paired.splitRecent(.swap)
precondition(paired.frames[clockIndex].width == wideWidth)
precondition(!paired.frames[clockIndex].intersects(paired.frames[chatIndex]))
paired.restore()
precondition(paired.frames == pairFrames && paired.order == originalOrder && paired.fullScreen == .chat)
paired.splitRecent(.equal)
paired.focusWindow(.web)
precondition(!paired.editingPair && !paired.canRestore)
print("Pair OK")
print("Workspace OK")

var pad = PadMotion()
func finger(_ n: Int, _ y: CGFloat) -> PadMotion.Action {
    pad.update(count: n, center: CGPoint(x: 0, y: y))
}
precondition(finger(1, 0) == .none && finger(0, 0) == .click)
precondition(finger(1, 0) == .none && finger(1, 5) == .move(CGPoint(x: 0, y: 12)))
precondition(finger(0, 0) == .none)
precondition(finger(1, 0) == .none && finger(2, 45) == .none)
precondition(finger(2, 35) == .scroll(20) && finger(2, 45) == .scroll(-20))
precondition(finger(1, 60) == .none && finger(1, 10) == .none && finger(0, 0) == .none)
precondition(finger(2, 0) == .none && finger(0, 0) == .none)
print("Pad OK")
