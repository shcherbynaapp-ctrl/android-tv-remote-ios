import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var remote: RemoteModel
    @ObservedObject var appStore: AppStoreInfo
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @AppStorage("keepAwake") private var keepAwake = false
    @AppStorage("onboarded") private var onboarded = true
    private let site = "https://shcherbynaapp-ctrl.github.io/android-tv-remote-ios/alltv/"

    var body: some View {
        NavigationStack {
            Form {
                Section("Remote") {
                    Toggle(isOn: $remote.haptics) { Label("Vibration on press", systemImage: "iphone.radiowaves.left.and.right") }
                    Toggle(isOn: $keepAwake) { Label("Keep screen on", systemImage: "sun.max") }
                        .onChange(of: keepAwake) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
                }
                if !remote.store.saved.isEmpty {
                    Section("Your TVs") {
                        ForEach(remote.store.saved) { d in
                            DeviceRow(device: d, current: d.id == remote.device?.id).listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        }
                        .onDelete { idx in idx.map { remote.store.saved[$0] }.forEach(remote.forget) }
                    }
                }
                Section("Help") {
                    DisclosureGroup { HelpList().padding(.vertical, 6) } label: {
                        Label("How to connect", systemImage: "questionmark.circle")
                    }
                    Button { onboarded = false; dismiss() } label: { Label("Show the intro again", systemImage: "sparkles") }
                }
                Section("About") {
                    Button {
                        ReviewPolicy.rated()
                        if let url = appStore.writeReviewURL { UIApplication.shared.open(url) } else { requestReview() }
                    } label: { Label("Rate the app", systemImage: "star.fill") }
                    if let url = appStore.pageURL {
                        ShareLink(item: url) { Label("Share with friends", systemImage: "square.and.arrow.up") }
                    }
                    Link(destination: URL(string: site + "support/")!) { Label("Support", systemImage: "envelope") }
                    Link(destination: URL(string: site + "privacy/")!) { Label("Privacy Policy", systemImage: "hand.raised") }
                    HStack {
                        Label("Version", systemImage: "info.circle")
                        Spacer()
                        Text(verbatim: AppStoreInfo.currentVersion).foregroundStyle(.secondary)
                    }
                }
                Section {
                } footer: {
                    Text("TV Remote is an independent app and is not affiliated with Samsung, LG, Sony, Xiaomi, TCL, Hisense, Philips, Roku, Vizio or Google. All brand names are trademarks of their owners.")
                }
            }
            .tint(Theme.cyan)
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(Text("Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
        }
        .preferredColorScheme(.dark)
    }
}
