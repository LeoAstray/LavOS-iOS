import Foundation

/// Solo conservamos resultados de comprobaciones sobre el paquete de LavOS.
struct InstallReport {
    private static let originalID = "dev.leoastray.lavos"
    let version: String
    let originalMatch: String
    let openLink: String
    let profile: String

    init(info: [String: Any], hasProfile: Bool) {
        let versionNumber = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        version = "\(versionNumber) (\(build))"
        if let original = info["ALTBundleIdentifier"] as? String {
            originalMatch = original == Self.originalID ? "Coincide" : "Diferente"
        } else {
            originalMatch = "Sin dato"
        }
        let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        openLink = schemes.contains("altstore-" + Self.originalID) ? "Presente" : "Ausente"
        profile = hasProfile ? "Presente" : "Ausente"
    }

    static var current: InstallReport {
        let app = Bundle.main
        return InstallReport(info: app.infoDictionary ?? [:],
                             hasProfile: app.url(forResource: "embedded", withExtension: "mobileprovision") != nil)
    }

    var summary: String {
        """
        LavOS \(version)
        ID original · \(originalMatch)
        Enlace de AltStore · \(openLink)
        Perfil integrado · \(profile)
        """
    }
}

#if canImport(UIKit)
import SwiftUI

struct InstallationView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    private let report = InstallReport.current

    var body: some View {
        NavigationStack {
            List {
                Section("App en ejecución") {
                    LabeledContent("LavOS", value: report.version)
                }
                Section {
                    LabeledContent("ID original", value: report.originalMatch)
                    LabeledContent("Enlace de AltStore", value: report.openLink)
                    LabeledContent("Perfil integrado", value: report.profile)
                } header: {
                    Text("Datos de instalación")
                } footer: {
                    Text("Estos datos pertenecen a la app abierta. Para confirmar que puedes renovarla, busca LavOS en My Apps dentro de AltStore.")
                }
                Section {
                    Button {
                        UIPasteboard.general.setItems([["public.utf8-plain-text": report.summary]],
                                                       options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
                        copied = true
                    } label: {
                        Label(copied ? "Resumen copiado" : "Copiar resumen",
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                            .frame(minHeight: 44)
                    }
                } footer: {
                    Text("Solo se copian la versión y los tres resultados. El resumen caduca en cinco minutos.")
                }
            }
            .navigationTitle("Diagnóstico")
            .toolbar { Button("Listo") { dismiss() } }
        }
    }
}
#endif
