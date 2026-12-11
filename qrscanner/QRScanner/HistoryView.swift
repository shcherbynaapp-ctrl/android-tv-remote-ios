import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: HistoryStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var appStore: AppStoreInfo
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var selected: ScanItem?
    @State private var confirmClear = false

    private var shown: [ScanItem] {
        store.items.filter { item in
            (!favoritesOnly || item.favorite)
                && (query.isEmpty || item.payload.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { item in
                    Button { selected = item } label: { HistoryRow(item: item).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            Button { store.toggleFavorite(item) } label: {
                                Label("Favorite", systemImage: item.favorite ? "star.slash" : "star")
                            }
                            .tint(.yellow)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { store.delete([item.id]) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button { UIPasteboard.general.string = item.payload } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                            ShareLink(item: item.payload)
                            Button(role: .destructive) { store.delete([item.id]) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if shown.isEmpty {
                    if store.items.isEmpty {
                        ContentUnavailableView("No scans yet", systemImage: "qrcode.viewfinder",
                                               description: Text("Codes you scan are saved here."))
                    } else {
                        ContentUnavailableView.search
                    }
                }
            }
            .searchable(text: $query, prompt: Text("Search"))
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Filter", selection: $favoritesOnly) {
                        Text("All").tag(false)
                        Text("Favorites").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        if let url = appStore.writeReviewURL {
                            Button {
                                ReviewPolicy.rated()
                                openURL(url)
                            } label: { Label("Rate the app", systemImage: "star") }
                        }
                        if let url = appStore.pageURL {
                            ShareLink(item: url) { Label("Share the app", systemImage: "square.and.arrow.up") }
                        }
                        Link(destination: URL(string: "https://shcherbynaapp-ctrl.github.io/android-tv-remote-ios/qrscanner/privacy/")!) {
                            Label("Privacy Policy", systemImage: "hand.raised")
                        }
                        Divider()
                        Button(role: .destructive) { confirmClear = true } label: {
                            Label("Clear history", systemImage: "trash")
                        }
                        .disabled(store.items.isEmpty)
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("More")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.bold()
                }
            }
            .confirmationDialog("Clear history?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete all scans", role: .destructive) { store.clear() }
            }
            .sheet(item: $selected) { item in
                ResultView(item: item).presentationDetents([.medium, .large]).presentationCornerRadius(32)
            }
        }
    }
}

private struct HistoryRow: View {
    let item: ScanItem

    var body: some View {
        HStack(spacing: 14) {
            KindBadge(kind: item.kind)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.display).font(.body.weight(.medium)).lineLimit(1).foregroundStyle(.primary)
                Text("\(item.kind.title) · \(item.date.formatted(.relative(presentation: .named)))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if item.favorite {
                Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow)
            }
        }
        .padding(.vertical, 4)
    }
}
