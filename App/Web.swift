import SwiftUI
import WebKit
import Combine

private enum ReadingZoom: Int, CaseIterable {
    case compact = 80, normal = 100, medium = 115, large = 125, extraLarge = 150
    var scale: CGFloat { CGFloat(rawValue) / 100 }
    var label: String { "\(rawValue) %" }
}

@MainActor
final class WebPage: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let tool: Tool
    let view: WKWebView
    @Published private(set) var address: URL?
    @Published private(set) var loading = false
    @Published private(set) var back = false
    @Published private(set) var forward = false
    @Published var problem: String?
    @Published fileprivate var zoom: ReadingZoom = .normal
    private var requested: URL?
    private var pendingPixels: CGFloat = 0
    private var scrolling = false

    init(tool: Tool) {
        self.tool = tool
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        view = WKWebView(frame: .zero, configuration: config)
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.publisher(for: \.url).assign(to: &$address)
        view.publisher(for: \.isLoading).assign(to: &$loading)
        view.publisher(for: \.canGoBack).assign(to: &$back)
        view.publisher(for: \.canGoForward).assign(to: &$forward)
    }

    var domain: String { address?.host ?? requested?.host ?? tool.title }

    func open(_ url: URL) {
        guard WebAddress.allowed(url) else { return }
        requested = url
        problem = nil
        view.load(URLRequest(url: url))
    }

    func locate(_ text: String, backwards: Bool) async -> Bool {
        guard !text.isEmpty else { return false }
        let options = WKFindConfiguration()
        options.backwards = backwards
        options.wraps = true
        options.caseSensitive = false
        return await withCheckedContinuation { result in
            view.find(text, configuration: options) { match in
                result.resume(returning: match.matchFound)
            }
        }
    }

    func refresh() {
        if loading { view.stopLoading(); return }
        if problem != nil, let requested { open(requested); return }
        problem = nil
        if view.url != nil { view.reload() }
        else if let requested { open(requested) }
    }

    func scroll(_ direction: CGFloat) {
        let s = view.scrollView
        let top = -s.adjustedContentInset.top
        let bottom = s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom
        let y = max(top, min(bottom, s.contentOffset.y + direction * s.bounds.height * 0.72))
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: y), animated: true)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.targetFrame?.isMainFrame == false {
            decisionHandler(.allow)
            return
        }
        guard let url = action.request.url, WebAddress.allowed(url), !action.shouldPerformDownload else {
            decisionHandler(.cancel)
            problem = "Solo se admiten páginas HTTPS sin credenciales en la dirección."
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated { open(url) }
            else { problem = "Este sitio solicita una ventana adicional." }
            return
        }
        problem = nil
        requested = url
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame && (!response.canShowMIMEType ||
                                      response.response.url.map(WebAddress.allowed) != true) {
            decisionHandler(.cancel)
            problem = "No se puede mostrar este contenido."
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) { failed(error) }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!,
                 withError error: Error) { failed(error) }

    private func failed(_ error: Error) {
        let cause = error as NSError
        if cause.domain == NSURLErrorDomain && cause.code == NSURLErrorCancelled { return }
        if cause.domain == "WebKitErrorDomain" && cause.code == 102 { return }
        problem = "No se pudo cargar la página. Comprueba la conexión o vuelve a intentarlo."
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        problem = "La página se ha detenido. Pulsa recargar."
    }
}

// Un contenedor distinto por escena. Solo el destino activo aloja la página.
private struct WebSurface: UIViewRepresentable {
    let page: WebPage
    var scale: CGFloat = 1
    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.clipsToBounds = true
        page.view.removeFromSuperview()
        page.view.frame = box.bounds
        page.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(page.view)
        page.view.pageZoom = scale
        return box
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard page.view.superview === uiView, page.view.pageZoom != scale else { return }
        page.view.pageZoom = scale
    }
}

struct WebWindow: View {
    @ObservedObject var page: WebPage
    let host: Bool
    let visible: Bool

    var body: some View {
        if visible && host {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: page.tool.symbol)
                    Text(page.domain).lineLimit(1).truncationMode(.middle)
                    if page.zoom != .normal {
                        Text(page.zoom.label).monospacedDigit().fixedSize()
                    }
                    if page.loading { ProgressView() }
                }.font(.system(size: 16, weight: .medium))
                    .padding(.horizontal, 80).frame(maxWidth: .infinity, minHeight: Workspace.addressHeight, maxHeight: Workspace.addressHeight)
                if let problem = page.problem {
                    Text(problem).font(.system(size: 16)).padding(8)
                }
                WebSurface(page: page, scale: page.zoom.scale)
                    .id(ObjectIdentifier(page)).allowsHitTesting(false)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: visible ? "display" : "eye.slash")
                    .font(.system(size: 32)).foregroundStyle(.mint)
                Text(visible ? page.domain : "Página oculta").font(.system(size: 21, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle)
                Text(visible ? "En el monitor" : "Haz clic para abrir en el iPhone")
                    .font(.system(size: 16))
            }.padding(.horizontal, 16)
        }
    }
}

private struct WebButton: View {
    let name: String
    let symbol: String
    let action: () -> Void
    init(_ name: String, _ symbol: String, action: @escaping () -> Void) {
        self.name = name
        self.symbol = symbol
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 44, height: 44)
        }.accessibilityLabel(name)
    }
}

struct WebControls: View {
    @ObservedObject var page: WebPage
    @ObservedObject private var desktop = Desktop.shared
    var body: some View {
        HStack(spacing: 0) {
            let visible = desktop.projected.contains(page.tool)
            Button {
                if visible { desktop.address(page) } else { desktop.interact(page.tool) }
            } label: {
                Label(visible ? "URL" : "Abrir", systemImage: visible ? "magnifyingglass" : "hand.tap")
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.background(.indigo.opacity(0.38), in: Capsule())
            if visible {
                Menu {
                    Button { desktop.beginFind(page) } label: {
                        Label("Buscar en la página", systemImage: "doc.text.magnifyingglass")
                    }.disabled(page.loading || page.problem != nil)
                    Picker("Zoom de la página", selection: $page.zoom) {
                        ForEach(ReadingZoom.allCases, id: \.rawValue) { level in
                            Text(level.label).tag(level)
                        }
                    }.pickerStyle(.inline)
                    Divider()
                    Button { page.view.goForward() } label: {
                        Label("Adelante", systemImage: "chevron.right")
                    }.disabled(!page.forward)
                    Button { page.refresh() } label: {
                        Label(page.loading ? "Detener" : "Recargar",
                              systemImage: page.loading ? "xmark" : "arrow.clockwise")
                    }
                    Button { desktop.interact(page.tool) } label: {
                        Label("Modo privado en el iPhone", systemImage: "iphone")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Zoom y opciones de página")
                .accessibilityValue(page.zoom.label)
            }
            WebButton("Atrás", "chevron.left") { page.view.goBack() }
                .disabled(!page.back || !desktop.projected.contains(page.tool))
            WebButton("Subir", "arrow.up") { page.scrollAt(desktop.space.webPoint(page.tool), direction: -1) }.disabled(!desktop.projected.contains(page.tool))
            WebButton("Bajar", "arrow.down") { page.scrollAt(desktop.space.webPoint(page.tool), direction: 1) }.disabled(!desktop.projected.contains(page.tool))
            if desktop.projected.contains(page.tool) {
                WebButton("Ocultar página", "eye.slash") { desktop.projected.remove(page.tool) }
            } else {
                WebButton("Revisar antes de mostrar", "eye") { desktop.interact(page.tool) }
            }
        }.tint(.mint)
    }
}

struct PageSearch: View {
    @ObservedObject var page: WebPage
    @ObservedObject private var desktop = Desktop.shared
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var query = ""
    @State private var status = ""
    @State private var busy = false
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Texto de la página", text: $query)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .focused($typing).submitLabel(.search).onSubmit { search(false) }
                        if !query.isEmpty {
                            WebButton("Borrar búsqueda", "xmark.circle.fill") { query = ""; typing = true }
                        }
                    }.frame(minHeight: 44).padding(.horizontal, 12)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    HStack(spacing: 12) {
                        Button { search(true) } label: {
                            Label("Anterior", systemImage: "chevron.up").frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.bordered)
                        Button { search(false) } label: {
                            Label("Siguiente", systemImage: "chevron.down").frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.borderedProminent)
                    }.disabled(term.isEmpty || busy || page.loading)
                    Text(busy ? "Buscando…" : status.isEmpty ? "Busca en el contenido cargado de esta ventana. Los resultados se ven en la pantalla compartida." : status)
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(16)
            }
            .navigationTitle("Buscar en la página").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        .onAppear { typing = true }
        .onChange(of: query) { _, _ in status = "" }
        .onChange(of: page.address) { _, _ in dismiss() }
        .onChange(of: page.loading) { _, loading in if loading { dismiss() } }
        .onDisappear { query = ""; status = "" }
    }

    private func search(_ backwards: Bool) {
        let target = term
        guard !target.isEmpty, !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            guard desktop.finding === page, desktop.projected.contains(page.tool),
                  desktop.space.order.last == page.tool, !page.loading, term == target else { return }
            let found = await page.locate(target, backwards: backwards)
            guard desktop.finding === page, term == target, !page.loading else { return }
            status = found ? "Coincidencia encontrada" : "Sin coincidencias"
            UIAccessibility.post(notification: .announcement, argument: status)
        }
    }
}

struct WebEditor: View {
    @ObservedObject var page: WebPage
    @ObservedObject private var desktop = Desktop.shared
    @State private var input = ""
    @FocusState private var typing: Bool
    @State private var invalid = false
    private var start: Bool { page.address == nil && !page.loading && page.problem == nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Ocultar") { finish(show: false) }.frame(minHeight: 44)
                Spacer()
                Text(page.domain).font(.subheadline.weight(.medium))
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Mostrar") { finish(show: true) }.bold().frame(minHeight: 44)
                    .disabled(page.address == nil && !page.loading)
            }.padding(.horizontal, 16)
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Buscar o escribir una URL", text: $input)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(.webSearch).submitLabel(.go).focused($typing)
                    .onSubmit(submit).frame(minHeight: 44)
                if typing {
                    WebButton("Borrar", "xmark.circle.fill") { input = "" }
                } else {
                    WebButton(page.loading ? "Detener" : "Recargar", page.loading ? "xmark" : "arrow.clockwise") {
                        page.refresh()
                    }
                }
            }.padding(.leading, 14).background(.quaternary, in: Capsule()).padding(.horizontal, 12)
            if page.loading { ProgressView().progressViewStyle(.linear) }
            if invalid || page.problem != nil {
                Text(invalid ? "Comprueba la dirección HTTPS o escribe una búsqueda." : (page.problem ?? ""))
                    .font(.footnote).foregroundStyle(.orange).padding(8)
            }
            ZStack {
                WebSurface(page: page).opacity(start ? 0 : 1).accessibilityHidden(start)
                if start {
                    ScrollView {
                        VStack(spacing: 16) {
                            Image(systemName: "globe").font(.largeTitle).foregroundStyle(.mint)
                            Text("Navegador").font(.title2.bold())
                            Text("Busca con DuckDuckGo o abre una página HTTPS. Pulsa Mostrar para verla en el escritorio.")
                                .foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Button("Wikipedia") { page.open(URL(string: "https://es.wikipedia.org/")!) }
                                .buttonStyle(.bordered).frame(minHeight: 44)
                        }.padding(24).frame(maxWidth: .infinity)
                    }.frame(maxWidth: .infinity).background(Color(uiColor: .systemBackground))
                }
            }.padding(.top, 8)
            HStack(spacing: 8) {
                WebButton("Atrás", "chevron.left") { page.view.goBack() }.disabled(!page.back)
                WebButton("Adelante", "chevron.right") { page.view.goForward() }.disabled(!page.forward)
                Spacer()
                Label("Solo en el iPhone", systemImage: "eye.slash").font(.footnote)
                if page.tool == .chat {
                    WebButton("Volver a ChatGPT", "bubble.left") { page.open(Launcher.web) }
                }
            }.padding(.horizontal, 12)
        }
        .tint(.mint).preferredColorScheme(.dark)
        .onAppear { input = page.address?.absoluteString ?? "" }
        .onChange(of: page.address) { _, url in
            if !typing { input = url?.absoluteString ?? "" }
        }
        .onChange(of: input) { _, _ in invalid = false }
        .interactiveDismissDisabled()
    }

    private func submit() {
        guard let url = WebAddress.resolve(input) else { invalid = true; return }
        typing = false
        input = url.absoluteString
        page.open(url)
    }

    private func finish(show: Bool) {
        typing = false
        page.view.endEditing(true)
        desktop.editing = nil
        if show { desktop.projected.insert(page.tool) }
    }
}

struct WebKeyboard: Identifiable {
    let id = UUID()
    let page: WebPage
    let token: String?
    var composer = false
}

private struct RemoteKeyboardBody: View {
    let request: WebKeyboard
    @ObservedObject var page: WebPage
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var failure = ""
    @State private var busy = false
    @State private var applied = ""
    @State private var sending = false
    @State private var warning = ""
    private var canSend: Bool {
        request.composer && page.address?.scheme == "https" && page.address?.host == "chatgpt.com"
    }
    @FocusState private var focused: Bool
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Label(page.domain, systemImage: "display").font(.headline)
                    TextField(request.token == nil ? "URL o búsqueda" : "Escribe para el monitor",
                              text: $draft, axis: .vertical)
                        .lineLimit(2...6).focused($focused)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
                        .disabled(sending || (!failure.isEmpty && request.token != nil))
                        .onChange(of: draft) { _, _ in synchronize() }
                    Text(request.token == nil ? "Las búsquedas se envían a DuckDuckGo." :
                         "En directo · El sitio recibe lo que escribes. Para contraseñas y códigos usa el modo privado.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !failure.isEmpty { Text(failure).foregroundStyle(.orange) }
                }.padding(16)
            }
            .safeAreaInset(edge: .bottom) {
                if canSend {
                    sendBar
                }
            }
            .navigationTitle(request.token == nil ? "Navegar" : "Teclado")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if request.token == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(request.token == nil ? "Ir" : "Listo") { submit() }
                        .disabled(sending || busy || (request.token == nil && draft.isEmpty))
                }
            }
        }.preferredColorScheme(.dark).tint(.mint).interactiveDismissDisabled(busy || request.token != nil)
            .onAppear { focused = true }
    }

    private var sendBar: some View {
        VStack(spacing: 6) {
            if !warning.isEmpty {
                Text(warning).font(.footnote).foregroundStyle(.orange)
            }
            Button {
                guard !sending, !busy, draft == applied, failure.isEmpty,
                      !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      let token = request.token else { return }
                sending = true
                warning = ""
                Task { @MainActor in
                    let desktop = Desktop.shared
                    guard desktop.keyboard?.id == request.id, desktop.projected.contains(page.tool),
                          desktop.pages[page.tool] === page, desktop.space.order.last == page.tool,
                          canSend else { sending = false; return }
                    if await page.sendChat(token: token, draft: draft) {
                        dismiss()
                    } else {
                        warning = "Comprueba el borrador y el botón de envío en el monitor."
                        sending = false
                    }
                }
            } label: {
                Label(sending ? "Enviando…" : "Enviar", systemImage: "arrow.up.circle.fill")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(.indigo)
            .accessibilityLabel("Enviar a ChatGPT")
            .disabled(sending || busy || draft != applied || !failure.isEmpty ||
                      draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.padding(.horizontal, 16).padding(.vertical, 6).background(.bar)
    }

    private func submit() {
        let desktop = Desktop.shared
        guard desktop.keyboard?.id == request.id, desktop.projected.contains(page.tool),
              desktop.pages[page.tool] === page else { dismiss(); return }
        if request.token == nil {
            guard let url = WebAddress.resolve(draft) else { failure = "Comprueba la dirección HTTPS."; return }
            page.open(url)
        } else if draft != applied && failure.isEmpty { synchronize(); return }
        dismiss()
    }

    private func synchronize() {
        guard let token = request.token, !busy, failure.isEmpty else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            while draft != applied {
                let desktop = Desktop.shared
                guard desktop.keyboard?.id == request.id, desktop.projected.contains(page.tool),
                      desktop.pages[page.tool] === page else { return }
                let next = draft
                guard await page.syncText(from: applied, to: next, token: token) else {
                    failure = "Se detuvo la escritura. Revisa el monitor y vuelve a elegir el campo."
                    return
                }
                applied = next
            }
        }
    }
}

struct RemoteKeyboard: View {
    let request: WebKeyboard
    var body: some View { RemoteKeyboardBody(request: request, page: request.page) }
}

extension WebPage {
    // Solo el documento principal. Los datos se pasan aparte del código en un mundo aislado.
    private func run(_ script: String, _ arguments: [String: Any]) async -> String {
        do {
            return try await withCheckedThrowingContinuation { continuation in
                view.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .defaultClient) { result in
                    switch result {
                    case .success(let value): continuation.resume(returning: value as? String ?? "private")
                    case .failure(let error): continuation.resume(throwing: error)
                    }
                }
            }
        } catch {
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--pointer") {
                let detail = error as NSError
                return "WK\(detail.code) " + (detail.userInfo["WKJavaScriptExceptionMessage"] as? String ?? "")
            }
            #endif
            return "private"
        }
    }

    private static let rules = """
    function editable(e) {
        if (!e || !e.isConnected || e.disabled || e.readOnly || !e.getClientRects().length) return false;
        if (/password|one-time-code|cc-|webauthn/i.test(e.getAttribute('autocomplete') || '')) return false;
        if (e instanceof HTMLInputElement) return ['text','search','url','email','tel'].includes(e.type);
        return e instanceof HTMLTextAreaElement || e.isContentEditable;
    }
    """

    func pointer(_ p: CGPoint, token: String) async -> String {
        let scroll = view.scrollView
        guard !scroll.isZooming, !scroll.isDecelerating, !view.isLoading else { return "private" }
        return await run(Self.rules + """
        window.lavosField = null;
        const x = px * (window.visualViewport?.width || innerWidth);
        const y = py * (window.visualViewport?.height || innerHeight);
        const hit = document.elementFromPoint(x,y);
        if (!hit || hit === document.body || hit === document.documentElement || hit.closest('iframe,select,video,audio,object')) return 'private';
        let e = hit.closest('input,textarea,[contenteditable=true],[contenteditable=""],[contenteditable=plaintext-only]');
        if (!e && hit.closest('label')) e = hit.closest('label').control;
        if (editable(e)) {
            e.focus({preventScroll:true});
            if (document.activeElement !== e) return 'private';
            if (e.isContentEditable && e.contains(hit)) {
                const r = document.caretRangeFromPoint?.(x,y);
                if (r && e.contains(r.startContainer)) {
                    const sel = getSelection(); sel.removeAllRanges(); sel.addRange(r);
                }
            }
            window.lavosField = {e, token, url:location.href, length:0};
            e.addEventListener('blur', () => {
                if (window.lavosField?.token === token) window.lavosField = null;
            }, {once:true});
            return location.origin === 'https://chatgpt.com' && e.id === 'prompt-textarea' ? 'composer' : 'edit';
        }
        if (e && !(e instanceof HTMLInputElement && ['checkbox','radio','button','reset','submit'].includes(e.type))) return 'private';
        const control = hit.closest('button,a[href],input,label,summary,[role=button],[role=link]') || hit;
        if (control instanceof HTMLAnchorElement && !['https:'].includes(control.protocol)) return 'private';
        if (typeof control.click !== 'function') return 'private';
        control.click();
        return 'ok';
        """, ["px": Double(p.x), "py": Double(p.y), "token": token])
    }

    // Solo se activa por una pulsación explícita. Nunca se reintenta un clic.
    private static let sendScript = """
    const t = window.lavosField;
    if (location.origin !== expectedOrigin || !t || t.token !== token ||
        t.url !== location.href || !draft.trim() || t.length !== draft.length) return 'blocked';
    const e = t.e;
    if (document.activeElement !== e || !editable(e) || e.id !== 'prompt-textarea' ||
        document.getElementById('prompt-textarea') !== e) return 'blocked';
    const clean = s => s.replaceAll('\\u00a0',' ').replaceAll('\\r\\n','\\n').trim().normalize();
    const text = e.isContentEditable ? e.innerText : e.value;
    if (clean(text) !== clean(draft)) return 'blocked';
    const root = e.closest('form') || document;
    const buttons = root.querySelectorAll('button[data-testid="send-button"],button#composer-submit-button');
    if (buttons.length !== 1) return 'blocked';
    const b = buttons[0];
    if (b.matches(':disabled') || b.closest('[inert],[hidden],[aria-disabled="true"],[aria-hidden="true"]') ||
        !b.getClientRects().length || getComputedStyle(b).visibility !== 'visible' ||
        (b.dataset.testid && b.dataset.testid !== 'send-button') ||
        (b.dataset.testid !== 'send-button' && !/^(send|enviar)( (message|prompt|mensaje))?$/i.test(b.ariaLabel || '')))
        return 'blocked';
    window.lavosField = null;
    b.click();
    return 'clicked';
    """

    func sendChat(token: String, draft: String) async -> Bool {
        guard view.url?.scheme == "https", view.url?.host == "chatgpt.com", !view.isLoading else { return false }
        let result = await run(Self.rules + Self.sendScript, ["expectedOrigin": "https://chatgpt.com",
                                                               "token": token, "draft": draft])
        return result == "clicked"
    }

    func syncText(from previous: String, to text: String, token: String) async -> Bool {
        var common = zip(previous, text).prefix { $0.0 == $0.1 }.count
        // WebKit puede absorber el espacio contiguo al borrar una selección.
        // Reponerlo en la misma operación mantiene la separación entre palabras.
        if common > 0, common == text.count, previous.count > common, text.last == " " {
            common -= 1
        }
        let remove = String(previous.dropFirst(common))
        let add = String(text.dropFirst(common))
        let result = await run(Self.rules + """
        const t = window.lavosField;
        if (!t || t.token !== token || t.url !== location.href || t.length !== oldLength) return 'lost';
        const e = t.e, sel = getSelection();
        if (document.activeElement !== e || !editable(e)) return 'lost';
        if (e.isContentEditable) {
            if (!sel.isCollapsed || !e.contains(sel.anchorNode)) return 'lost';
            if (remove) {
                const end = sel.anchorNode, offset = sel.anchorOffset;
                for (let i=0; i<count; i++) sel.modify('extend','backward','character');
                if (!e.contains(sel.focusNode) || sel.toString().replaceAll('\\u00a0',' ') !== remove.replaceAll('\\u00a0',' ')) {
                    sel.collapse(end,offset);
                    return 'lost';
                }
            }
        } else if (remove) {
            const end = e.selectionEnd;
            if (end === null || e.selectionStart !== end || end < remove.length ||
                e.value.slice(end-remove.length,end) !== remove) return 'lost';
            e.setSelectionRange(end-remove.length,end);
        }
        if (document.activeElement !== e || !editable(e) || window.lavosField !== t) return 'lost';
        const ok = add ? document.execCommand('insertText',false,add) : document.execCommand('delete');
        t.length = oldLength - remove.length + add.length;
        return ok ? 'ok' : 'lost';
        """, ["token": token, "remove": remove, "add": add, "count": remove.count,
              "oldLength": previous.utf16.count])
        return result == "ok"
    }

    private static let center = CGPoint(x: 0.5, y: 0.5)

    func pan(_ point: CGPoint?, pixels: CGFloat) {
        pendingPixels += pixels
        guard !scrolling else { return }
        scrolling = true
        Task {
            defer { scrolling = false; pendingPixels = 0 }
            while pendingPixels != 0 && Desktop.shared.projected.contains(tool) {
                let delta = pendingPixels
                pendingPixels = 0
                await moveContent(point ?? Self.center, pixels: delta)
            }
        }
    }

    func moveContent(_ point: CGPoint, pixels: CGFloat) async {
        _ = await run("""
        let node = document.elementFromPoint(px * visualViewport.width, py * visualViewport.height);
        while (node && node !== document.scrollingElement) {
            if (/auto|scroll/.test(getComputedStyle(node).overflowY) && node.scrollHeight > node.clientHeight) {
                node.scrollBy({top:delta,behavior:'instant'});
                return 'ok';
            }
            node = node.parentElement;
        }
        window.scrollBy({top:delta,behavior:'instant'});
        return 'ok';
        """, ["px": Double(point.x), "py": Double(point.y), "delta": Double(pixels)])
    }

    func scrollAt(_ p: CGPoint?, direction: CGFloat) {
        let point = p ?? CGPoint(x: 0.5, y: 0.5)
        Task {
            let result = await run("""
            let node = document.elementFromPoint(px * visualViewport.width, py * visualViewport.height);
            for (; node && node !== document.scrollingElement; node = node.parentElement) {
                if (/auto|scroll/.test(getComputedStyle(node).overflowY) && node.scrollHeight > node.clientHeight) {
                    node.scrollBy({top:dir * node.clientHeight * 0.72,behavior:'smooth'});
                    return 'ok';
                }
            }
            return 'main';
            """, ["px": Double(point.x), "py": Double(point.y), "dir": Double(direction)])
            if result != "ok" { scroll(direction) }
        }
    }

    #if targetEnvironment(simulator)
    func testPointer() {
        view.navigationDelegate = nil
        view.loadHTMLString("""
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>body{background:#112034;color:white;font:32px system-ui;text-align:center}
        div,button,input{position:fixed;left:15%;width:70%;height:18%;font:inherit;border-radius:20px}
        div{top:12%;background:#213954} button{top:42%;background:#66ead0} input{top:72%}</style>
        <button id="submit-test" data-testid="send-button" disabled
                style="left:86%;width:13%;top:12%;font-size:18px"
                onclick="this.textContent=String(Number(this.textContent)+1)">0</button>
        <div id="prompt-textarea" contenteditable="true"></div><button onclick="this.textContent='Clic OK'">Probar</button>
        <aside style="position:fixed;top:0;height:10%;width:80%;overflow:auto"><section style="height:600px">Desplazamiento</section></aside>
        <input type=password placeholder="Privado">
        """, baseURL: nil)
        Task {
            var ready = ""
            for _ in 0..<200 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if view.bounds.isEmpty { continue }
                ready = await run("""
                const el = document.elementFromPoint(innerWidth / 2, innerHeight / 2);
                return el?.tagName || 'waiting';
                """, [:])
                if ready == "BUTTON" { break }
            }
            guard ready == "BUTTON" else {
                problem = "La prueba no encontró el botón"
                FileHandle.standardOutput.write(Data("POINTER_FAILED\n".utf8))
                return
            }
            var zoomOK = true
            for level in [ReadingZoom.compact, .extraLarge, .normal] {
                zoom = level
                var hit = false
                for _ in 0..<160 {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    guard abs(view.pageZoom - level.scale) < 0.001 else { continue }
                    let result = await run("""
                    const viewport = window.visualViewport;
                    const el = document.elementFromPoint(viewport.width / 2, viewport.height / 2);
                    return el?.textContent === 'Probar' ? 'ok' : 'waiting';
                    """, [:])
                    if result == "ok" { hit = true; break }
                }
                zoomOK = zoomOK && hit
                FileHandle.standardOutput.write(Data("PRUEBA_ZOOM \(level.rawValue) \(hit)\n".utf8))
            }
            let found = await locate("desplazamiento", backwards: false)
            let reverse = await locate("Desplazamiento", backwards: true)
            let missing = await locate("lavos-no-existe-711", backwards: false)
            let findOK = found && reverse && !missing
            FileHandle.standardOutput.write(Data("PRUEBA_BUSCAR \(found) \(reverse) \(missing)\n".utf8))
            // Esperar al encuadre del resultado sin repetir ningún clic.
            var stable = 0
            for _ in 0..<100 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                let aligned = await run("""
                const at = y => document.elementFromPoint(visualViewport.width / 2, visualViewport.height * y);
                return at(.5)?.textContent === 'Probar' && at(.8)?.type === 'password' &&
                  at(.2)?.id === 'prompt-textarea' ? 'ok' : 'moving';
                """, [:])
                stable = aligned == "ok" && !view.scrollView.isZooming && !view.scrollView.isDecelerating ? stable + 1 : 0
                if stable == 3 { break }
            }
            FileHandle.standardOutput.write(Data("PRUEBA_BUSCAR encuadre \(stable)\n".utf8))
            guard stable == 3 else {
                FileHandle.standardOutput.write(Data("POINTER_FAILED\n".utf8))
                return
            }
            let click = await pointer(CGPoint(x: 0.5,y: 0.5), token: "a")
            // Comprobar las coordenadas antes de que el teclado redimensione la vista.
            let blocked = await pointer(CGPoint(x: 0.5,y: 0.8), token: "c")
            await moveContent(CGPoint(x: 0.4,y: 0.05), pixels: 60)
            let scrollOK = await run("return document.querySelector('aside').scrollTop > 0 ? 'ok' : 'scroll';", [:])
            let field = await pointer(CGPoint(x: 0.5,y: 0.2), token: "b")
            let start = await syncText(from: "", to: "Holx", token: "b")
            let correction = await syncText(from: "Holx", to: "Hola 👋", token: "b")
            let erase = await syncText(from: "Hola 👋", to: "Hola ", token: "b")
            let typed = await syncText(from: "Hola ", to: "Hola mundo", token: "b")
            let check = await run("""
            if (document.querySelector('div').textContent.replaceAll('\\u00a0',' ') !== 'Hola mundo') return 'texto';
            return 'ok';
            """, [:])
            let repeatWrite = await syncText(from: "", to: "Error", token: "b")
            // Prueba aislada con un contador local. El flujo de producción exige chatgpt.com.
            func attempt(_ draft: String, origin: String? = nil) async -> String {
                let script = Self.rules + "const expectedOrigin = testOrigin || location.origin;" + Self.sendScript
                return await run(script, ["token": "b", "draft": draft, "testOrigin": origin ?? ""])
            }
            let disabled = await attempt("Hola mundo")
            _ = await run("document.getElementById('submit-test').disabled=false; return 'ok';", [:])
            let wrongSite = await attempt("Hola mundo", origin: "https://chatgpt.com")
            let mismatch = await attempt("Hola lunes")
            let sent = await attempt("Hola mundo")
            let duplicate = await attempt("Hola mundo")
            let clicks = await run("return document.getElementById('submit-test').textContent;", [:])
            let sendOK = disabled == "blocked" && wrongSite == "blocked" && mismatch == "blocked"
                && sent == "clicked" && duplicate == "blocked" && clicks == "1"
            FileHandle.standardOutput.write(Data("PRUEBA_ENVIO \(sendOK) clics \(clicks)\n".utf8))
            let valid = findOK && scrollOK == "ok" && zoomOK && sendOK && click == "ok" && field == "edit" && start && correction && erase && typed && check == "ok" && !repeatWrite && blocked == "private"
            problem = valid ? "Texto, desplazamiento y envío único correctos" : "\(ready) · \(click) · \(field) · \(start) \(correction) \(erase) \(typed) \(check) · \(blocked)"
            FileHandle.standardOutput.write(Data("PRUEBA_WEB \(click) \(field) \(start) \(correction) \(erase) \(typed) \(check) \(scrollOK) \(repeatWrite) \(blocked)\n".utf8))
            FileHandle.standardOutput.write(Data((valid ? "POINTER_OK\n" : "POINTER_FAILED\n").utf8))
        }
    }
    #endif
}
