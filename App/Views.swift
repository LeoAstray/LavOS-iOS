import SwiftUI
import SafariServices
import WebKit

struct Remote: View {
    @ObservedObject private var desktop = Desktop.shared
    @Environment(\.scenePhase) private var phase
    @State private var launcher = false
    @State private var openChat = false
    #if targetEnvironment(simulator)
    @State private var launched = false
    @State private var diagnostics = ProcessInfo.processInfo.arguments.contains("--diagnostics")
    #else
    @State private var diagnostics = false
    #endif
    @State private var reset = false

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
            layout {
                VStack(spacing: 12) {
                    HStack {
                        Text("LavOS").font(.title2.bold())
                        Spacer()
                        Label(desktop.displays.isEmpty ? "Vista previa" : "Conectado", systemImage: "display")
                            .font(.subheadline).foregroundStyle(.mint)
                    }
                    Monitor().aspectRatio(16.0 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityHidden(true)
                    HStack(spacing: 2) {
                        Button {
                            desktop.space.show(.web)
                            if desktop.projected.contains(.web), let page = desktop.pages[.web] {
                                desktop.address(page)
                            } else { desktop.interact(.web) }
                        } label: {
                            Image(systemName: "globe").frame(width: 44, height: 44)
                        }.accessibilityLabel("Abrir navegador")
                        Button { desktop.space.release(); launcher = true } label: {
                            Label("ChatGPT", systemImage: "bubble.left").frame(minWidth: 44, minHeight: 44)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                        Button { desktop.space.release(); desktop.space.layoutRequested = true } label: {
                            Image(systemName: "rectangle.split.2x2").frame(width: 44, height: 44)
                        }.accessibilityLabel("Distribuir ventanas")
                        Button { desktop.space.toggleFullScreen() } label: {
                            Image(systemName: desktop.space.fullScreen == nil
                                  ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                                .frame(width: 44, height: 44)
                        }.accessibilityLabel(desktop.space.fullScreen == nil ? "Pantalla completa" : "Salir de pantalla completa")
                            .disabled(desktop.space.order.isEmpty)
                        Button { desktop.space.release(); diagnostics = true } label: {
                            Image(systemName: "info.circle").frame(width: 44, height: 44)
                        }.accessibilityLabel("Diagnóstico de instalación")
                        Button { reset = true } label: {
                            Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
                        }.accessibilityLabel("Restablecer escritorio")
                    }.tint(.mint)
                }.frame(maxWidth: wide ? geo.size.width * 0.41 : .infinity)
                VStack(spacing: 12) {
                    if let tool = desktop.space.order.last, let page = desktop.pages[tool] {
                        WebControls(page: page)
                    }
                    pad
                    windowControls
                }
            }.padding(16).frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color(red: 0.045, green: 0.055, blue: 0.10).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $launcher, onDismiss: {
            if openChat {
                openChat = false
                desktop.space.show(.chat)
                if !desktop.projected.contains(.chat) { desktop.interact(.chat) }
            }
        }) { ChatLauncher(openChat: $openChat) }
        .fullScreenCover(item: $desktop.editing) { page in WebEditor(page: page) }
        .sheet(item: $desktop.finding) { page in
            PageSearch(page: page).presentationDetents([.medium, .large])
        }
        .sheet(item: $desktop.keyboard) { request in
            RemoteKeyboard(request: request).presentationDetents([.medium, .large])
        }
        .alert("Control web", isPresented: Binding(get: { desktop.webHint != nil },
                                                  set: { if !$0 { desktop.webHint = nil } })) {
            Button("Aceptar") { desktop.webHint = nil }
        } message: { Text(desktop.webHint ?? "") }
        .sheet(isPresented: $diagnostics) { InstallationView() }
        .sheet(isPresented: $desktop.space.layoutRequested) { ArrangeWindows() }
        #if targetEnvironment(simulator)
        .onAppear {
            guard !launched else { return }
            launched = true
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--find") {
                desktop.space.show(.web)
                desktop.projected.insert(.web)
                if let page = desktop.pages[.web] {
                    page.view.navigationDelegate = nil
                    page.view.loadHTMLString("<h1>LavOS</h1><p>Ventana de prueba</p>", baseURL: nil)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { desktop.beginFind(page) }
                }
            }
            if args.contains("--pointer") {
                desktop.space.show(.web)
                desktop.space.toggleFullScreen()
                desktop.projected.insert(.web)
                desktop.pages[.web]?.testPointer()
            }
            if args.contains("--pair") { desktop.space.splitRecent(.emphasize) }
            if args.contains("--tiles") { desktop.space.arrange(.quarters, active: .clock, zone: 0) }
            if args.contains("--layouts") { desktop.space.layoutRequested = true }
            if args.contains("--full") { desktop.space.toggleFullScreen() }
            if args.contains("--browser") { desktop.space.show(.web); desktop.interact(.web) }
            if args.contains("--reading") {
                desktop.space.show(.web)
                desktop.pages[.web]?.open(URL(string: "https://example.com/")!)
                desktop.interact(.web)
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                    desktop.editing = nil
                    desktop.projected.insert(.web)
                    desktop.space.toggleFullScreen()
                }
            }
            if args.contains("--chat") {
                desktop.space.show(.web)
                desktop.pages[.web]?.open(URL(string: "https://example.com/")!)
                desktop.space.show(.chat)
                desktop.space.arrange(.halves, active: .chat, zone: 1)
                desktop.projected = [.web, .chat]
            }
        }
        #endif
        .confirmationDialog("¿Restablecer el escritorio y borrar las sesiones web?", isPresented: $reset, titleVisibility: .visible) {
            Button("Restablecer", role: .destructive) { desktop.reset() }
        }
        .onChange(of: phase) { _, value in
            if value != .active { desktop.projected.removeAll(); desktop.space.release() }
        }
    }

    private var windowControls: some View {
        let active = desktop.space.order.last
        let previous = desktop.space.previousWindow
        return HStack(spacing: 8) {
            Button {
                if let previous { desktop.focusWindow(previous) }
            } label: {
                Image(systemName: "arrow.left.arrow.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Ventana anterior")
            .accessibilityValue(previous?.title ?? "Ninguna")
            .disabled(previous == nil)

            Button { desktop.click() } label: {
                Text(desktop.space.dragging ? "Soltar" : "Clic").bold()
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.borderedProminent).tint(.indigo)

            Menu {
                if let previous, let active {
                    Section("\(previous.title) y \(active.title)") {
                        Button { desktop.split(.equal) } label: {
                            Label("Dividir en mitades", systemImage: "rectangle.split.2x1")
                        }
                        Button { desktop.split(.emphasize) } label: {
                            Label("Ampliar \(active.title)", systemImage: "arrow.left.and.right")
                        }
                        if desktop.space.editingPair {
                            Button { desktop.split(.swap) } label: {
                                Label("Intercambiar lados", systemImage: "arrow.left.arrow.right")
                            }
                            Button { desktop.split(nil) } label: {
                                Label("Deshacer división", systemImage: "arrow.uturn.backward")
                            }
                        }
                    }
                }
                ForEach(Array(desktop.space.order.reversed()), id: \.self) { tool in
                    Button { desktop.focusWindow(tool) } label: {
                        let hidden = tool.isWeb && !desktop.projected.contains(tool)
                        Label(hidden ? "\(tool.title) · Oculta" : tool.title,
                              systemImage: active == tool ? "checkmark" : tool.symbol)
                    }.disabled(active == tool)
                }
            } label: {
                Image(systemName: "rectangle.on.rectangle").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Ventanas abiertas")
            .accessibilityValue(active?.title ?? "Ninguna")
            .disabled(active == nil)
        }.tint(.mint)
    }

    private var pad: some View {
        let held = desktop.space.dragging
        return ZStack {
            RoundedRectangle(cornerRadius: 26).fill(.white.opacity(0.06))
            RoundedRectangle(cornerRadius: 26).stroke(held ? Color.mint : .white.opacity(0.22), lineWidth: 2)
            let title = held ? "Toca para soltar" : (desktop.space.order.last?.title ?? "Trackpad")
            ViewThatFits(in: .vertical) {
                VStack(spacing: 10) {
                    Image(systemName: held ? "hand.draw.fill" : "hand.point.up.left")
                        .font(.largeTitle).foregroundStyle(.mint)
                    Text(title).font(.headline)
                    Text(held ? "Desliza para ajustar la ventana" : "Un dedo mueve\nDos desplazan")
                        .font(.footnote).foregroundStyle(.secondary)
                }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding()
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .overlay(PadSurface())
    }
}

private struct PadSurface: UIViewRepresentable {
    func makeUIView(context: Context) -> PadView {
        let view = PadView()
        view.isMultipleTouchEnabled = true
        return view
    }
    func updateUIView(_ uiView: PadView, context: Context) {}
}

private final class PadView: UIView {
    private var contacts = Set<UITouch>()
    private var motion = PadMotion()

    private func sample() {
        let sum = contacts.reduce(CGPoint.zero) { total, touch in
            let p = touch.location(in: self)
            return CGPoint(x: total.x + p.x, y: total.y + p.y)
        }
        let n = CGFloat(max(1, contacts.count))
        let desktop = Desktop.shared
        switch motion.update(count: contacts.count, center: CGPoint(x: sum.x / n, y: sum.y / n)) {
        case .none: break
        case .click: desktop.click()
        case .move(let delta): desktop.space.move(delta.x, delta.y)
        case .scroll(let delta):
            guard !desktop.space.dragging, let tool = desktop.space.order.last,
                  desktop.projected.contains(tool), let page = desktop.pages[tool] else { return }
            page.pan(desktop.space.webPoint(tool), pixels: delta)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        contacts.formUnion(touches)
        sample()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { sample() }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !contacts.isDisjoint(with: touches) else { return }
        sample()
        contacts.subtract(touches)
        sample()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        contacts.removeAll()
        motion = PadMotion()
    }
}

private struct ArrangeWindows: View {
    @ObservedObject private var desktop = Desktop.shared
    @Environment(\.dismiss) private var dismiss
    @State private var active = Desktop.shared.space.order.last ?? .guide
    @State private var fill = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Ventana").font(.headline)
                        Spacer()
                        Picker("Ventana", selection: $active) {
                            ForEach(Tool.allCases, id: \.self) { tool in
                                Label(tool.title, systemImage: tool.symbol).tag(tool)
                            }
                        }.labelsHidden().frame(minHeight: 44)
                    }
                    Text("Toca la zona que ocupará \(active.title). Las demás ventanas se colocan por orden de uso.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
                        ForEach(Tiling.allCases, id: \.self) { layout in
                            VStack(spacing: 8) {
                                diagram(layout)
                                Text(layout.title).font(.footnote.weight(.medium))
                            }
                        }
                    }
                    Toggle("Abrir apps para llenar los huecos", isOn: $fill)
                    Divider()
                    Button {
                        desktop.space.show(active)
                        desktop.space.toggleFullScreen()
                        dismiss()
                    } label: {
                        Label("Pantalla completa", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(minHeight: 44)
                    }
                    if desktop.space.canRestore {
                        Button { desktop.space.restore(); dismiss() } label: {
                            Label("Deshacer distribución", systemImage: "arrow.uturn.backward")
                                .frame(minHeight: 44)
                        }
                    }
                }.padding(.horizontal, 20).padding(.bottom, 20)
            }
            .navigationTitle("Distribuir").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancelar") { dismiss() } }
        }.tint(.mint)
    }

    private func diagram(_ layout: Tiling) -> some View {
        GeometryReader { geo in
            let area = Workspace.area
            let zones = layout.zones
            ForEach(zones.indices, id: \.self) { i in
                let zone = zones[i]
                Button {
                    desktop.space.arrange(layout, active: active, zone: i, fill: fill)
                    dismiss()
                } label: {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(i == 0 ? Color.indigo : Color.indigo.opacity(0.48))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.38)))
                        .overlay(Text("\(i + 1)").font(.headline).foregroundStyle(.white))
                        .padding(2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width: zone.width / area.width * geo.size.width,
                       height: zone.height / area.height * geo.size.height)
                .position(x: (zone.midX - area.minX) / area.width * geo.size.width,
                          y: (zone.midY - area.minY) / area.height * geo.size.height)
                .accessibilityLabel("\(layout.title), zona \(i + 1) de \(zones.count)")
            }
        }.frame(height: 100)
    }
}

private struct ChatLauncher: View {
    @Binding var openChat: Bool
    @ObservedObject private var desktop = Desktop.shared
    @Environment(\.dismiss) private var dismiss
    @State private var browsing = false
    @State private var confirm = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Escritorio") {
                    Button { openChat = true; dismiss() } label: {
                        Label("Abrir ChatGPT en ventana", systemImage: "macwindow")
                    }
                    Text("Usa Mostrar para compartir la página en el monitor. Comprueba quién puede verla.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Solo en el iPhone") {
                    Picker("Destino", selection: $desktop.selection) {
                        Text("Web").tag(0)
                        Text("App").tag(1)
                    }.pickerStyle(.segmented)
                    Button(desktop.selection == 0 ? "Abrir web en el iPhone" : "Abrir app en el iPhone") {
                        if desktop.selection == 0 { browsing = true } else { confirm = true }
                    }
                }
                Section("Configurar la app") {
                    Text("En Atajos, crea «\(Launcher.shortcutName)» con una sola acción, «Abrir app», y elige ChatGPT. Comprueba el contenido antes de ejecutarlo.")
                    Text("Al cambiar de app, el monitor podría duplicar la pantalla del iPhone. Usa un monitor privado.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("ChatGPT")
            .toolbar { Button("Listo") { dismiss() } }
            .sheet(isPresented: $browsing) { Browser() }
            .confirmationDialog("¿Ejecutar «\(Launcher.shortcutName)» en Atajos?",
                                isPresented: $confirm, titleVisibility: .visible) {
                Button("Ejecutar atajo") {
                    UIApplication.shared.open(Launcher.shortcut, options: [:]) { accepted in
                        failed = !accepted
                    }
                }
                Button("Cancelar", role: .cancel) {}
            }
            .alert("No se pudo abrir Atajos", isPresented: $failed) {
                Button("Aceptar", role: .cancel) {}
            } message: {
                Text("Comprueba que tienes Atajos o usa la opción web.")
            }
        }
    }
}

private struct Browser: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: Launcher.web)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
