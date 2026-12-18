import AppKit
import SwiftUI

struct Server: Decodable, Identifiable {
    let name: String
    let tool: String
    let port: Int
    let ram: Double
    let cpu: Double
    let rss: Double
    let pids: [Int32]
    var id: Int { port }
    var url: URL { URL(string: "http://localhost:\(port)")! }
}

/// Formats with the user's locale, so decimals follow the system language (2.7 or 2,7).
func number(_ x: Double, _ digits: Int) -> String {
    x.formatted(.number.precision(.fractionLength(digits)))
}

func formatRam(_ mb: Double) -> String {
    mb >= 1024 ? number(mb / 1024, 1) + " GB" : number(mb, 0) + " MB"
}

final class Store: ObservableObject {
    @Published var servers: [Server] = []
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard let script = Bundle.main.path(forResource: "devservers", ofType: "py") else { return }
        DispatchQueue.global(qos: .utility).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            p.arguments = ["-I", script]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard let list = try? JSONDecoder().decode([Server].self, from: data) else { return }
            DispatchQueue.main.async { self.servers = list }
        }
    }

    func killAll() {
        servers.flatMap(\.pids).forEach { Darwin.kill($0, SIGTERM) }
        servers = []
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.refresh() }
    }

    func kill(_ server: Server) {
        server.pids.forEach { Darwin.kill($0, SIGTERM) }
        servers.removeAll { $0.id == server.id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.refresh() }
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    var destructive = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 22)
                .foregroundStyle(hover ? (destructive ? Color.red : Color.primary) : Color.secondary)
                .background(Circle().fill(hover ? (destructive ? Color.red.opacity(0.15) : Color.primary.opacity(0.1)) : .clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .onHover { hover = $0 }
    }
}

struct ServerRow: View {
    let server: Server
    @EnvironmentObject var store: Store
    @State private var hover = false

    var ramColor: Color { server.ram >= 3072 ? .red : server.ram >= 1536 ? .orange : .primary }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(server.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text("\(server.tool)  ·  localhost:\(String(server.port))")
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatRam(server.ram))
                    .font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(ramColor)
                Text(formatRam(server.rss) + " in RAM  ·  " + number(server.cpu, 1) + " % CPU")
                    .font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
            }
            .help("Memory footprint (as in Activity Monitor), then the part actually resident in physical RAM. The rest is compressed or swapped.")
            HStack(spacing: 2) {
                IconButton(symbol: "arrow.up.right", label: "Open in browser") { NSWorkspace.shared.open(server.url) }
                IconButton(symbol: "xmark", label: "Stop server", destructive: true) { store.kill(server) }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(hover ? Color.primary.opacity(0.06) : .clear))
        .onHover { hover = $0 }
    }
}

struct Panel: View {
    @EnvironmentObject var store: Store
    @State private var confirmStopAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Dev servers").font(.system(size: 13, weight: .bold))
                Spacer()
                if !store.servers.isEmpty {
                    Text("\(store.servers.count) running  ·  \(formatRam(store.servers.map(\.ram).reduce(0, +)))")
                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)

            if store.servers.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "moon.zzz").font(.system(size: 20)).foregroundStyle(.tertiary)
                    Text("No dev server running").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 22)
            } else {
                VStack(spacing: 0) {
                    ForEach(store.servers) { ServerRow(server: $0) }
                }
                .padding(.horizontal, 6)
            }

            Divider().padding(.top, 6)
            HStack {
                Button("Refresh") { store.refresh() }
                Spacer()
                if !store.servers.isEmpty {
                    // Two-step click: the first arms the button for 3 s, the second stops everything.
                    Button(confirmStopAll ? "Click again to stop all" : "Stop all") {
                        if confirmStopAll {
                            store.killAll()
                            confirmStopAll = false
                        } else {
                            confirmStopAll = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { confirmStopAll = false }
                        }
                    }
                    .foregroundStyle(confirmStopAll ? Color.red : Color.secondary)
                    Spacer()
                }
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).padding(.vertical, 9)
        }
        .frame(width: 410)
        .onAppear { store.refresh() }
    }
}

@main
struct DevServersApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        MenuBarExtra {
            Panel().environmentObject(store)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "server.rack")
                Text("\(store.servers.count)")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
