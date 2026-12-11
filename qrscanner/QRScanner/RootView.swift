import AVFoundation
import PhotosUI
import StoreKit
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: HistoryStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.requestReview) private var requestReview
    @State private var result: ScanItem?
    @State private var showHistory = false
    @State private var torchOn = false
    @State private var photo: PhotosPickerItem?
    @State private var cameraDenied = false
    @State private var notFound = false
    @State private var pulse = false
    @State private var showReview = false
    @State private var reviewRated = false
    @State private var wasInBackground = false
    @StateObject private var appStore = AppStoreInfo()
    @StateObject private var camera = CameraScanner()

    private var scanning: Bool {
        result == nil && !showHistory && !showReview && phase == .active && !cameraDenied && !ScreenshotMode.isOn
    }

    var body: some View {
        ZStack {
            cameraView.ignoresSafeArea()
            Viewfinder(pulse: pulse).ignoresSafeArea().allowsHitTesting(false)
            VStack {
                hint
                Spacer()
                if cameraDenied { deniedCard }
                controls
            }
            .padding()
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .sheet(item: $result, onDismiss: afterResult) { item in
            ResultView(item: item)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(32)
        }
        .sheet(isPresented: $showHistory) { HistoryView().environmentObject(appStore) }
        .sheet(isPresented: $showReview, onDismiss: reviewClosed) {
            ReviewPromptView(onRate: {
                reviewRated = true
                showReview = false
            }, onLater: { showReview = false })
            .presentationDetents([.height(440)])
            .presentationCornerRadius(32)
        }
        .alert("Update available", isPresented: Binding(
            get: { appStore.updateVersion != nil && result == nil && !showReview },
            set: { if !$0 { appStore.updateVersion = nil } })) {
            Button("Update") {
                AppAnalytics.log("update_prompt_update")
                if let url = appStore.pageURL { UIApplication.shared.open(url) }
                appStore.updateVersion = nil
            }
            Button("Later", role: .cancel) {
                AppAnalytics.log("update_prompt_later")
                appStore.snoozeUpdate()
            }
        } message: {
            Text("A new version of the app is ready in the App Store. Update to get the latest improvements.")
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .background: wasInBackground = true
            case .active:
                wasInBackground = false
                Task { await appStore.refresh() }
            default: break
            }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await read(item) }
        }
        .onChange(of: scanning) { _, on in updateCamera(on) }
        .task {
            camera.onFound = { value, symbology in found(value, symbology, source: "camera") }
            await checkCamera()
            updateCamera(scanning)
            await appStore.refresh()
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true }
            // Screenshot scenes open their sheet a moment after launch: a sheet presented
            // in the very first frame is sometimes dropped by SwiftUI.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                switch ScreenshotMode.scene {
                case "result": result = store.items[0]
                case "wifi": result = store.items[1]
                case "product": result = store.items[2]
                case "history": showHistory = true
                default: break
                }
            }
        }
        .alert("No code found in this photo", isPresented: $notFound) { Button("OK", role: .cancel) {} }
    }

    @ViewBuilder private var cameraView: some View {
        if ScreenshotMode.isOn {
            ScreenshotBackdrop()
        } else if CameraScanner.isAvailable && !cameraDenied {
            CameraPreview(scanner: camera)
        } else {
            LinearGradient(colors: [.black, Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
        }
    }

    private var hint: some View {
        Label(CameraScanner.isAvailable || ScreenshotMode.isOn ? "Point at a QR code or barcode" : "Pick a photo with a code",
              systemImage: "viewfinder")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 8)
    }

    private var controls: some View {
        HStack(spacing: 0) {
            PhotosPicker(selection: $photo, matching: .images) {
                ControlIcon(symbol: "photo.on.rectangle.angled", title: "Photo")
            }
            Button {
                torchOn.toggle()
                camera.setTorch(torchOn)
            } label: {
                ControlIcon(symbol: torchOn ? "flashlight.on.fill" : "flashlight.off.fill", title: "Light",
                            active: torchOn)
            }
            .disabled(!camera.hasTorch && !ScreenshotMode.isOn)
            Button { showHistory = true } label: {
                ControlIcon(symbol: "clock.arrow.circlepath", title: "History")
                    .overlay(alignment: .topTrailing) {
                        if !store.items.isEmpty {
                            Text("\(min(store.items.count, 99))")
                                .font(.caption2.bold()).monospacedDigit()
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.accentColor, in: Capsule())
                                .offset(x: -14, y: -4)
                        }
                    }
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .sensoryFeedback(.selection, trigger: torchOn)
    }

    private var deniedCard: some View {
        VStack(spacing: 10) {
            Text("Camera access is off").font(.headline)
            Text("Allow the camera in Settings to scan codes. You can still read codes from photos.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.bottom, 12)
    }

    /// Runs the camera only while the scan screen is visible. Stopping the session turns
    /// the light off, so it is switched back on when the camera resumes.
    private func updateCamera(_ on: Bool) {
        guard !ScreenshotMode.isOn, CameraScanner.isAvailable else { return }
        if on {
            camera.start()
            if torchOn { camera.setTorch(true) }
        } else {
            camera.stop()
        }
    }

    private func checkCamera() async {
        guard !ScreenshotMode.isOn else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: cameraDenied = !(await AVCaptureDevice.requestAccess(for: .video))
        case .denied, .restricted: cameraDenied = true
        default: cameraDenied = false
        }
    }

    private func read(_ item: PhotosPickerItem) async {
        defer { photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let hit = await ImageDecoder.decode(data) else {
            notFound = true
            return
        }
        found(hit.0, hit.1, source: "photo")
    }

    private func found(_ value: String, _ symbology: String, source: String) {
        guard result == nil else { return }
        let item = store.add(payload: value, symbology: symbology)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        ReviewPolicy.scanned()
        AppAnalytics.log("scan", ["kind": item.kind.analyticsName, "source": source])
        result = item
    }

    /// A "happy moment": the result was useful and nothing else is open.
    private func afterResult() {
        guard ReviewPolicy.shouldPrompt else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            guard result == nil, !showHistory, !showReview, !cameraDenied, ReviewPolicy.shouldPrompt else { return }
            ReviewPolicy.markShown()
            reviewRated = false
            showReview = true
        }
    }

    private func reviewClosed() {
        if reviewRated {
            ReviewPolicy.rated()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { requestReview() }
        } else {
            ReviewPolicy.postpone()
        }
    }
}

private struct ControlIcon: View {
    let symbol: String
    let title: LocalizedStringKey
    var active = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .frame(width: 52, height: 52)
                .background(active ? Color.accentColor : .white.opacity(0.12), in: Circle())
            Text(title).font(.caption.weight(.medium))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Dimmed screen with a clear rounded window and glowing corners.
private struct Viewfinder: View {
    var pulse: Bool

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width * 0.68, 300)
            let rect = CGRect(x: (geo.size.width - side) / 2, y: geo.size.height * 0.42 - side / 2,
                              width: side, height: side)
            ZStack {
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size))
                    p.addRoundedRect(in: rect, cornerSize: CGSize(width: 36, height: 36), style: .continuous)
                }
                .fill(.black.opacity(0.45), style: FillStyle(eoFill: true))
                Corners()
                    .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: side, height: side)
                    .scaleEffect(pulse ? 1.03 : 0.98)
                    .shadow(color: Color.accentColor.opacity(0.9), radius: pulse ? 14 : 6)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
    }
}

private struct Corners: Shape {
    func path(in r: CGRect) -> Path {
        let l: CGFloat = 44, c: CGFloat = 36
        var p = Path()
        for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0),
                               (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
            p.move(to: CGPoint(x: x, y: y + dy * l))
            p.addLine(to: CGPoint(x: x, y: y + dy * c))
            p.addQuadCurve(to: CGPoint(x: x + dx * c, y: y), control: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + dx * l, y: y))
        }
        return p
    }
}

/// Stand-in for the camera in App Store screenshots.
private struct ScreenshotBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width * 0.68, 300) * 0.78
            ZStack {
                LinearGradient(colors: [Color(red: 0.16, green: 0.13, blue: 0.30), Color(red: 0.05, green: 0.06, blue: 0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let img = CodeImage.qr("https://www.apple.com/iphone/") {
                    Image(uiImage: img).interpolation(.none).resizable()
                        .frame(width: side, height: side)
                        .padding(14)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                        .rotation3DEffect(.degrees(8), axis: (x: 1, y: -0.4, z: 0))
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
                }
            }
        }
    }
}
