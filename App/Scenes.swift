import UIKit
import SwiftUI

@main
final class LavOSApp: UIResponder, UIApplicationDelegate {}

@MainActor
final class Desktop: ObservableObject {
    static let shared = Desktop()
    @Published var space = Workspace() {
        didSet {
            guard space.order != oldValue.order else { return }
            for tool in space.order where tool.isWeb && pages[tool] == nil {
                let page = WebPage(tool: tool)
                pages[tool] = page
                if tool == .chat { page.open(Launcher.web) }
            }
        }
    }
    @Published var pages = [Tool: WebPage]()
    @Published var editing: WebPage?
    @Published var projected = Set<Tool>() {
        didSet {
            if let finding, !projected.contains(finding.tool) { self.finding = nil }
            if let keyboard, !projected.contains(keyboard.page.tool) { self.keyboard = nil }
        }
    }
    @Published var finding: WebPage?
    @Published var keyboard: WebKeyboard?
    @Published var webHint: String?
    private var sequence = 0

    func split(_ action: Workspace.PairAction?) {
        guard editing == nil, keyboard == nil else { return }
        sequence += 1
        if let action { space.splitRecent(action) }
        else if space.editingPair { space.restore() }
    }

    func focusWindow(_ tool: Tool) {
        guard editing == nil, keyboard == nil, space.order.contains(tool) else { return }
        sequence += 1
        space.focusWindow(tool)
    }

    func beginFind(_ page: WebPage) {
        guard projected.contains(page.tool), pages[page.tool] === page,
              space.order.last == page.tool, editing == nil, keyboard == nil else { return }
        sequence += 1
        space.release()
        finding = page
    }

    func address(_ page: WebPage) {
        space.release()
        keyboard = WebKeyboard(page: page, token: nil)
    }

    private func point(_ tool: Tool, sequence: Int) {
        guard let page = pages[tool] else { return }
        guard projected.contains(tool) else { interact(tool); return }
        guard let location = space.webPoint(tool), page.problem == nil else { address(page); return }
        let token = UUID().uuidString
        Task {
            let result = await page.pointer(location, token: token)
            guard self.sequence == sequence, projected.contains(tool), space.order.last == tool,
                  pages[tool] === page, editing == nil, keyboard == nil, finding == nil else { return }
            if result == "edit" || result == "composer" {
                keyboard = WebKeyboard(page: page, token: token, composer: result == "composer")
            }
            if result == "private" { webHint = "Usa el modo privado del iPhone para este control." }
        }
    }

    func interact(_ tool: Tool) {
        space.release()
        projected.remove(tool)
        editing = pages[tool]
    }

    func click() {
        sequence += 1
        let before = space.order
        space.click()
        for tool in before where tool.isWeb && !space.order.contains(tool) {
            pages.removeValue(forKey: tool)?.view.stopLoading()
            projected.remove(tool)
        }
        if let tool = space.webRequested { point(tool, sequence: sequence) }
        else if let tool = space.order.last, tool.isWeb, !before.contains(tool),
                !projected.contains(tool) { interact(tool) }
    }

    func reset() {
        projected.removeAll()
        pages.values.forEach { $0.view.stopLoading() }
        pages.removeAll()
        space = Workspace()
    }

    @Published var selection = 0
    @Published var displays = Set<String>()
}

final class PhoneScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let screen = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: screen)
        window.rootViewController = UIHostingController(rootView: Remote())
        self.window = window
        window.makeKeyAndVisible()
    }
}

final class DisplayScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let screen = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: screen)
        Desktop.shared.projected.removeAll()
        window.rootViewController = UIHostingController(rootView: Monitor(displayID: session.persistentIdentifier))
        self.window = window
        Desktop.shared.displays.insert(session.persistentIdentifier)
        window.isHidden = false
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        Desktop.shared.projected.removeAll()
        Desktop.shared.space.release()
        Desktop.shared.displays.remove(scene.session.persistentIdentifier)
        window = nil
    }
}
