import SwiftUI

private extension Tool {
    var tint: Color { [Color.indigo, .teal, .orange, .pink, .blue, .green][rawValue] }
}

struct Monitor: View {
    var displayID: String? = nil
    @ObservedObject private var desktop = Desktop.shared
    private var space: Workspace { desktop.space }

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 1280, geo.size.height / 720)
            canvas
                .frame(width: 1280, height: 720)
                .scaleEffect(scale)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .background(Color(red: 0.035, green: 0.055, blue: 0.13))
        .clipped()
        .environment(\.dynamicTypeSize, .medium)
    }

    private var canvas: some View {
        ZStack {
            if let tool = space.fullScreen {
                Color(red: 0.075, green: 0.10, blue: 0.18)
                content(tool).scaleEffect(tool.isWeb ? 1 : 2)
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 24, weight: .semibold))
                    .frame(width: 56, height: 56).background(.black.opacity(0.7), in: Circle())
                    .position(x: 1242, y: 38)
            } else {
                desktopView
            }
            Image(systemName: space.dragging ? "hand.draw.fill" : "cursorarrow")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(space.dragging ? Color.yellow : .white)
                .shadow(color: .black, radius: 2)
                .position(x: space.cursor.x + 10, y: space.cursor.y + 13)
        }.frame(width: 1280, height: 720).clipped().foregroundStyle(.white)
    }

    private var desktopView: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.09, blue: 0.23), .indigo, .teal],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.08)).frame(width: 920).offset(x: 350, y: 460)
            Circle().stroke(.white.opacity(0.15), lineWidth: 2).frame(width: 860).offset(x: 350, y: 460)
            HStack(spacing: 18) {
                Image(systemName: "square.stack.3d.up.fill")
                Text("LavOS").bold()
                Text(space.order.last?.title ?? "Escritorio")
                Spacer()
                if space.dragging { Text("Toca para soltar").bold() }
                Text(Date(), style: .time)
            }
            .font(.system(size: 18)).padding(.horizontal, 26)
            .frame(width: 1280, height: 42).background(.black.opacity(0.3))
            .position(x: 640, y: 21)

            ForEach(space.order, id: \.self) { tool in
                let rect = space.frames[tool.rawValue]
                panel(tool, rect: rect).position(x: rect.midX, y: rect.midY)
            }
            Capsule().fill(.black.opacity(0.45)).frame(width: CGFloat(Tool.allCases.count) * 96 + 20, height: 88)
                .position(x: 640, y: 666)
            ForEach(Tool.allCases, id: \.self) { tool in
                VStack(spacing: 4) {
                    Image(systemName: tool.symbol).font(.system(size: 25, weight: .semibold))
                        .frame(width: 46, height: 42).background(tool.tint, in: RoundedRectangle(cornerRadius: 13))
                    Text(tool.title).font(.system(size: 13, weight: .medium))
                    Capsule().fill(space.order.contains(tool) ? Color.white : .clear).frame(width: 16, height: 3)
                }.position(x: tool.dockX, y: 666)
            }
            if let target = space.snap {
                RoundedRectangle(cornerRadius: 20).fill(.mint.opacity(0.23))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(.mint, lineWidth: 3))
                    .frame(width: target.width - 6, height: target.height - 6)
                    .position(x: target.midX, y: target.midY)
            }
        }.frame(width: 1280, height: 720)
    }

    private func panel(_ tool: Tool, rect: CGRect) -> some View {
        let focused = tool == space.order.last
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: tool.symbol).foregroundStyle(.mint).padding(.horizontal, 12)
                Text(tool.title).bold().lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                ForEach(["rectangle.split.2x2", "arrow.up.left.and.arrow.down.right", "xmark.circle.fill"], id: \.self) { symbol in
                    Image(systemName: symbol).font(.system(size: 22))
                        .frame(width: 54, height: 54)
                }
            }
            .font(.system(size: 19))
            .frame(height: 54).background(.white.opacity(focused ? 0.13 : 0.06))
            content(tool).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: rect.width, height: rect.height)
        .background(Color(red: 0.075, green: 0.10, blue: 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "arrow.down.right").font(.system(size: 22, weight: .bold))
                .foregroundStyle(.mint).frame(width: 54, height: 54)
                .background(.black.opacity(tool.isWeb ? 0.68 : 0), in: Circle())
        }
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(focused ? 0.7 : 0.2), lineWidth: 2))
        .shadow(color: .black.opacity(0.28), radius: 16, y: 10)
    }

    @ViewBuilder private func content(_ tool: Tool) -> some View {
        switch tool {
        case .web, .chat:
            if let page = desktop.pages[tool] {
                WebWindow(page: page, host: displayID == desktop.displays.sorted().first,
                          visible: desktop.projected.contains(tool))
            }
        case .guide:
            VStack(alignment: .leading, spacing: 12) {
                Label("Toca la barra y desliza", systemImage: "hand.draw")
                Label("Acerca al borde para encajar", systemImage: "rectangle.lefthalf.filled")
                Label("Toca ↘ para ajustar el tamaño", systemImage: "arrow.down.right")
                Label("Toca otra vez para soltar", systemImage: "hand.tap")
                Label("Elige el reparto en el iPhone", systemImage: "rectangle.split.2x2")
            }.font(.system(size: 18, weight: .medium)).labelStyle(.titleAndIcon)
        case .clock:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 10) {
                    Text(context.date.formatted(date: .complete, time: .omitted)).foregroundStyle(.mint)
                    Text(context.date.formatted(date: .omitted, time: space.useSeconds ? .standard : .shortened))
                        .font(.system(size: 66, weight: .medium, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 24)
                    Text("Toca para alternar los segundos").foregroundStyle(.secondary)
                }.font(.system(size: 18))
            }
        case .stopwatch:
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                let tenths = Int(space.stopwatch.elapsed(at: ProcessInfo.processInfo.systemUptime) * 10)
                ZStack {
                    Text(String(format: "%02d:%02d.%d", tenths / 600, tenths / 10 % 60, tenths % 10))
                        .font(.system(size: 48, weight: .medium, design: .rounded)).monospacedDigit()
                        .offset(y: -32)
                    Text(space.stopwatch.running ? "Pausar" : "Iniciar")
                        .frame(width: 108, height: 58).background(.indigo, in: Capsule())
                        .offset(x: -64, y: 42)
                    Text("Reiniciar").frame(width: 108, height: 58)
                        .background(.white.opacity(0.14), in: Capsule()).offset(x: 64, y: 42)
                }.font(.system(size: 18, weight: .semibold))
            }
        case .counter:
            ZStack {
                Text(String(space.count)).font(.system(size: 46, weight: .semibold, design: .rounded))
                ForEach([-1, 1], id: \.self) { sign in
                    Image(systemName: sign < 0 ? "minus" : "plus")
                        .font(.system(size: 27, weight: .bold))
                        .frame(width: 72, height: 72).background(.indigo, in: Circle())
                        .offset(x: CGFloat(sign) * 116)
                }
            }
        }
    }
}
