import SwiftUI

/// Find a TV: radar while scanning, saved TVs, TVs found on Wi-Fi, manual add by IP.
struct DevicesView: View {
    @EnvironmentObject var remote: RemoteModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var discovery = TVDiscovery()
    @State private var showManual = false
    @State private var showHelp = false

    private var found: [TVDevice] {
        let list = ScreenshotMode.isOn ? ScreenshotMode.devices : discovery.found
        let saved = Set(remote.store.saved.map(\.id))
        return list.filter { !saved.contains($0.id) }
    }

    private var saved: [TVDevice] { ScreenshotMode.isOn ? [] : remote.store.saved }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Radar(scanning: discovery.isScanning || ScreenshotMode.isOn, count: found.count + saved.count)
                        .frame(height: 210)
                    if discovery.permissionProblem { permissionCard }
                    if !saved.isEmpty { section(L("Your TVs"), saved, removable: true) }
                    section(discovery.isScanning ? L("Searching your Wi-Fi…") : L("Found on Wi-Fi"), found, removable: false)
                    if found.isEmpty && saved.isEmpty && !discovery.isScanning && !ScreenshotMode.isOn {
                        Text("No TVs found yet. Make sure the TV is on and connected to the same Wi-Fi as this iPhone.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    HStack(spacing: 12) {
                        Button { discovery.start() } label: { chip(L("Search again"), "arrow.clockwise") }
                            .disabled(discovery.isScanning)
                        Button { showManual = true } label: { chip(L("Add by IP"), "plus") }
                    }
                    .buttonStyle(PressStyle())
                    DisclosureGroup(isExpanded: $showHelp) {
                        HelpList().padding(.top, 8)
                    } label: {
                        Label("Can’t find your TV?", systemImage: "questionmark.circle").font(.subheadline.weight(.semibold))
                    }
                    .tint(Theme.cyan)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
                }
                .padding(20)
            }
            .background(AppBackground())
            .navigationTitle(Text("Choose your TV"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
            .sheet(isPresented: $showManual) {
                ManualAddView { device in
                    showManual = false
                    pick(device)
                }
                .presentationDetents([.medium, .large])
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { if !ScreenshotMode.isOn { discovery.start() } }
        .onDisappear { discovery.stop() }
    }

    private func pick(_ device: TVDevice) {
        remote.connect(device)
        dismiss()
    }

    private func section(_ title: String, _ list: [TVDevice], removable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.system(.headline, design: .rounded))
                if discovery.isScanning && !removable { ProgressView().controlSize(.small).tint(Theme.cyan) }
            }
            ForEach(list) { device in
                Button { pick(device) } label: { DeviceRow(device: device, current: device.id == remote.device?.id) }
                    .buttonStyle(PressStyle())
                    .contextMenu {
                        if removable {
                            Button(role: .destructive) { withAnimation { remote.forget(device) } } label: {
                                Label("Forget this TV", systemImage: "trash")
                            }
                        }
                    }
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: list)
    }

    private func chip(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .padding(.horizontal, 16).frame(height: 44)
            .background(Capsule().fill(Theme.surface))
            .overlay(Capsule().strokeBorder(Theme.stroke))
            .foregroundStyle(.white)
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Allow Local Network", systemImage: "wifi.exclamationmark").font(.headline).foregroundStyle(Theme.amber)
            Text("TV Remote needs Local Network access to find and control your TV. Turn it on in Settings.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.subheadline.weight(.bold)).tint(Theme.cyan)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.amber.opacity(0.1)))
    }
}

struct DeviceRow: View {
    let device: TVDevice
    var current = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(device.platform.tint.opacity(0.18))
                Image(systemName: "tv.fill").font(.system(size: 20)).foregroundStyle(device.platform.tint)
            }
            .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                HStack(spacing: 6) {
                    PlatformBadge(platform: device.platform)
                    Text(device.model.isEmpty ? device.host : device.model).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: current ? "checkmark.circle.fill" : "chevron.right")
                .foregroundStyle(current ? Theme.green : .secondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(current ? Theme.green.opacity(0.5) : Theme.stroke))
    }
}

/// Radar sweep with expanding rings while searching.
struct Radar: View {
    let scanning: Bool
    let count: Int
    @State private var spin = false
    @State private var wave = false

    var body: some View {
        ZStack {
            ForEach(0..<3) { i in
                Circle().stroke(Theme.cyan.opacity(0.25), lineWidth: 1).frame(width: CGFloat(80 + i * 60))
            }
            if scanning {
                ForEach(0..<2) { i in
                    Circle().stroke(Theme.cyan.opacity(0.6), lineWidth: 2)
                        .frame(width: 60).scaleEffect(wave ? 3.4 : 0.6).opacity(wave ? 0 : 0.9)
                        .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(i) * 1.1), value: wave)
                }
                Circle()
                    .fill(AngularGradient(colors: [Theme.cyan.opacity(0.45), .clear, .clear], center: .center))
                    .frame(width: 200)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(.linear(duration: 2.4).repeatForever(autoreverses: false), value: spin)
            }
            ForEach(0..<min(count, 6), id: \.self) { i in
                Circle().fill(Theme.violet).frame(width: 10).shadow(color: Theme.violet, radius: 6)
                    .offset(x: cos(Double(i) * 2.1) * Double(50 + i * 12), y: sin(Double(i) * 2.1) * Double(50 + i * 12))
                    .transition(.scale)
            }
            ZStack {
                Circle().fill(Theme.accent).frame(width: 64)
                Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 26, weight: .semibold)).foregroundStyle(.white)
            }
            .shadow(color: Theme.cyan.opacity(0.6), radius: 16)
        }
        .onAppear {
            guard !ScreenshotMode.isOn else { return }
            spin = true
            wave = true
        }
    }
}

/// Add a TV by its IP address (Settings → Network on the TV shows it).
struct ManualAddView: View {
    var onAdd: (TVDevice) -> Void
    @State private var ip = ""
    @State private var platform: TVPlatform = .samsung
    @State private var name = ""

    private var valid: Bool {
        let parts = ip.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("192.168.1.20", text: $ip).keyboardType(.decimalPad).font(.body.monospacedDigit())
                    TextField(L("Name (optional)"), text: $name)
                } header: {
                    Text("TV IP address")
                } footer: {
                    Text("You’ll find it on the TV: Settings → Network → Network status.")
                }
                Section("TV type") {
                    Picker("TV type", selection: $platform) {
                        ForEach(TVPlatform.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(Text("Add by IP"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Connect") {
                        onAdd(TVDevice(name: name.isEmpty ? platform.title : name, model: "", host: ip, platform: platform))
                    }
                    .disabled(!valid)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// What to check when the TV isn't found, per platform.
struct HelpList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            tip("wifi", L("iPhone and TV must be on the same Wi-Fi network (not a guest network)."))
            tip("power", L("Turn the TV on. Some TVs can’t be found while in standby."))
            tip("lock.shield", L("Allow Local Network for TV Remote in iPhone Settings."))
            tip("tv", L("Samsung: allow the connection on the TV when asked."))
            tip("tv", L("LG: turn on Settings → Connection → Mobile TV On / LG Connect Apps."))
            tip("tv", L("Sony (older Bravia): Settings → Network → IP control → Pre-Shared Key."))
            tip("tv", L("Roku: Settings → System → Advanced → Control by mobile apps → Enabled."))
            tip("number", L("Still nothing? Add the TV by its IP address."))
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.8))
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Theme.cyan).frame(width: 20)
            Text(text)
        }
    }
}
