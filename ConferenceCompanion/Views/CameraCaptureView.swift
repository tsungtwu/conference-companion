import SwiftUI
import AVFoundation
import AppKit

/// Sheet that previews a camera (built-in / USB / iPhone Continuity Camera) and snaps a slide photo.
struct CameraCaptureView: View {
    var onCapture: (NSImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var cam = SlideCaptureService()
    @State private var accessDenied = false
    @State private var capturing = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            preview
            Divider().overlay(Theme.border)
            footer
        }
        .frame(width: 720, height: 560)
        .background(Theme.base)
        .task { await setup() }
        .onDisappear { cam.stop() }
    }

    private var header: some View {
        HStack(spacing: Space.m) {
            Label("拍投影片", systemImage: "camera.viewfinder")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text1)
            Spacer()
            if cam.devices.count > 1 {
                Picker("", selection: Binding(
                    get: { cam.selectedDeviceID ?? "" },
                    set: { cam.switchDevice(to: $0) })) {
                    ForEach(cam.devices, id: \.uniqueID) { d in
                        Text(d.localizedName).tag(d.uniqueID)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 240)
            }
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.text2)
        }
        .padding(Space.l)
    }

    @ViewBuilder private var preview: some View {
        ZStack {
            Color.black
            if accessDenied {
                EmptyState(systemImage: "camera.fill",
                           title: "沒有相機權限",
                           message: "請到「系統設定 ▸ 隱私權與安全性 ▸ 相機」開啟後重試。")
            } else if cam.devices.isEmpty {
                VStack(spacing: Space.m) {
                    ProgressView().controlSize(.large)
                    Text("尋找相機中… 把 iPhone 拿近並解鎖即可用連續互通相機拍投影幕")
                        .font(.system(size: 12)).foregroundStyle(Theme.text2)
                        .multilineTextAlignment(.center)
                }.padding()
            } else {
                CameraPreview(session: cam.session)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack {
            Text(cam.devices.first(where: { $0.uniqueID == cam.selectedDeviceID })?.localizedName ?? "—")
                .font(.system(size: 12)).foregroundStyle(Theme.text3)
            Spacer()
            CapsuleButton(title: capturing ? "擷取中…" : "拍下這張",
                          systemImage: "camera.fill", prominent: true) {
                Task {
                    capturing = true
                    if let img = await cam.capture() { onCapture(img); dismiss() }
                    capturing = false
                }
            }
            .disabled(capturing || !cam.isRunning)
        }
        .padding(Space.l)
    }

    private func setup() async {
        let granted = await cam.requestCameraAccess()
        if granted { cam.start() } else { accessDenied = true }
    }
}

// MARK: - AVCaptureVideoPreviewLayer host

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> PreviewNSView {
        let v = PreviewNSView()
        v.previewLayer.session = session
        return v
    }
    func updateNSView(_ nsView: PreviewNSView, context: Context) {
        nsView.previewLayer.session = session
    }
}

private final class PreviewNSView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspect
        layer = CALayer()
        layer?.addSublayer(previewLayer)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        previewLayer.frame = bounds
    }
}
