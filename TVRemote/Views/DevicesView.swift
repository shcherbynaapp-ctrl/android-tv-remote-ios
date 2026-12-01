import SwiftUI

struct DevicesView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var discovery = TVDiscovery()
    @State private var manualIP = ""
    @State private var resolving: String?
    @State private var errorText: String?
    @FocusState private var ipFocused: Bool

    var body: some View {
        ZStack {
            NeonBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("Телевизоры"))
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(Neon.ink)
                            Text(L("Ищу Android TV в вашей Wi-Fi сети"))
                                .font(.system(size: 14))
                                .foregroundStyle(Neon.muted)
                        }
                        Spacer()
                        if model.current != nil {
                            Button { dismiss() } label: {
                                Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                            }
                            .buttonStyle(GlassKeyStyle(cornerRadius: 20, height: 40))
                            .frame(width: 40)
                        }
                    }
                    .padding(.top, 24)

                    RadarView(active: discovery.isSearching)
                        .frame(height: 190)
                        .frame(maxWidth: .infinity)

                    if let error = discovery.errorText ?? errorText {
                        Text(error)
                            .font(.system(size: 14))
                            .foregroundStyle(Neon.magenta)
                            .transition(.opacity)
                    }

                    if !discovery.devices.isEmpty {
                        SectionLabel(text: L("Найдены рядом"))
                        ForEach(Array(discovery.devices.enumerated()), id: \.element.id) { index, tv in
                            DeviceRow(name: tv.name, detail: "Android TV", busy: resolving == tv.id) {
                                connect(tv)
                            }
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                            .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(index) * 0.08), value: discovery.devices)
                        }
                    } else if discovery.isSearching {
                        Text(L("Пока никого не нашёл. Убедитесь, что телевизор включён и подключён к той же сети."))
                            .font(.system(size: 14))
                            .foregroundStyle(Neon.muted)
                    }

                    if !model.savedTVs.isEmpty {
                        SectionLabel(text: L("Сохранённые"))
                        ForEach(model.savedTVs) { tv in
                            DeviceRow(name: tv.name, detail: tv.host, busy: false, selected: tv.host == model.current?.host) {
                                model.select(name: tv.name, host: tv.host)
                            }
                            .contextMenu {
                                Button(role: .destructive) { model.forget(tv) } label: {
                                    Label(L("Забыть"), systemImage: "trash")
                                }
                            }
                        }
                    }

                    SectionLabel(text: L("Ввести IP вручную"))
                    HStack(spacing: 8) {
                        TextField("", text: $manualIP, prompt: Text(L("Например 192.168.1.34")).foregroundColor(Neon.muted))
                            .keyboardType(.decimalPad)
                            .focused($ipFocused)
                            .font(.system(size: 16))
                            .foregroundStyle(Neon.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(ipFocused ? Neon.cyan : Neon.line, lineWidth: ipFocused ? 1.5 : 1))
                        Button("OK") {
                            let ip = manualIP.trimmingCharacters(in: .whitespaces)
                            guard !ip.isEmpty else { return }
                            model.select(name: String(format: L("Телевизор %@"), ip), host: ip)
                        }
                        .font(.system(size: 16, weight: .bold))
                        .buttonStyle(GlassKeyStyle(cornerRadius: 16, height: 50))
                        .frame(width: 64)
                    }
                    Text(L("IP-адрес телевизора: Настройки → Сеть и Интернет → ваша Wi-Fi сеть."))
                        .font(.system(size: 12))
                        .foregroundStyle(Neon.muted)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.current == nil)
        .onAppear { discovery.start() }
        .onDisappear { discovery.stop() }
    }

    private func connect(_ tv: DiscoveredTV) {
        resolving = tv.id
        errorText = nil
        TVDiscovery.resolveHost(tv.endpoint) { host in
            resolving = nil
            if let host {
                model.select(name: tv.name, host: host)
            } else {
                withAnimation { errorText = String(format: L("Не удалось получить адрес «%@». Попробуйте ещё раз или введите IP."), tv.name) }
            }
        }
    }
}

struct DeviceRow: View {
    let name: String
    let detail: String
    let busy: Bool
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(LinearGradient(colors: [Neon.cyan.opacity(0.25), Neon.violet.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "tv")
                        .foregroundStyle(Neon.cyan)
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Neon.ink).lineLimit(1)
                    Text(detail).font(.system(size: 12)).foregroundStyle(Neon.muted)
                }
                Spacer()
                if busy {
                    ProgressView().tint(Neon.cyan)
                } else if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Neon.cyan).shadow(color: Neon.cyan, radius: 6)
                } else {
                    Image(systemName: "chevron.right").foregroundStyle(Neon.muted)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(selected ? Neon.cyan.opacity(0.5) : Neon.line))
        }
        .buttonStyle(SpringPressStyle())
    }
}

/// Expanding neon waves around a TV icon.
struct RadarView: View {
    var active: Bool

    var body: some View {
        TimelineView(.animation(paused: !active)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let phase = (t / 3 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .stroke(Neon.cyan.opacity(0.8), lineWidth: 1.5)
                        .frame(width: 60, height: 60)
                        .scaleEffect(0.6 + phase * 2.6)
                        .opacity(active ? (1 - phase) * 0.9 : 0)
                }
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.11, green: 0.16, blue: 0.27), Color(red: 0.04, green: 0.05, blue: 0.09)],
                                         center: .center, startRadius: 0, endRadius: 40))
                    .frame(width: 72, height: 72)
                    .shadow(color: Neon.cyan.opacity(0.6), radius: 20)
                Image(systemName: "tv")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Neon.cyan)
                    .shadow(color: Neon.cyan, radius: 6)
            }
        }
    }
}
