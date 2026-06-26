import Foundation
import AVFoundation
import AppKit
import Observation

/// Drives an AVCaptureSession for snapping slide photos.
/// Discovers built-in, external (USB), and iPhone Continuity Camera devices.
@MainActor
@Observable
final class SlideCaptureService: NSObject {
    let session = AVCaptureSession()
    private(set) var devices: [AVCaptureDevice] = []
    var selectedDeviceID: String?
    private(set) var isRunning = false

    private let photoOutput = AVCapturePhotoOutput()
    private var currentInput: AVCaptureDeviceInput?
    private let sessionQueue = DispatchQueue(label: "com.kenwu.slidecapture.session")
    private var photoContinuation: CheckedContinuation<NSImage?, Never>?

    // MARK: Permission

    func requestCameraAccess() async -> Bool {
        await withCheckedContinuation { cont in
            AVCaptureDevice.requestAccess(for: .video) { cont.resume(returning: $0) }
        }
    }

    // MARK: Device discovery

    func discoverDevices() {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
        types.append(.continuityCamera)   // iPhone as wireless camera (macOS 14+)
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: types, mediaType: .video, position: .unspecified)
        devices = discovery.devices
        if selectedDeviceID == nil {
            // Prefer a Continuity Camera (points at the projector) when present.
            let preferred = devices.first { $0.deviceType == .continuityCamera } ?? devices.first
            selectedDeviceID = preferred?.uniqueID
        }
    }

    // MARK: Session lifecycle

    func start() {
        discoverDevices()
        guard let id = selectedDeviceID, let device = devices.first(where: { $0.uniqueID == id }) else { return }
        configureSession(for: device)
        sessionQueue.async { [session] in
            if !session.isRunning { session.startRunning() }
        }
        isRunning = true
    }

    func switchDevice(to id: String) {
        selectedDeviceID = id
        guard let device = devices.first(where: { $0.uniqueID == id }) else { return }
        configureSession(for: device)
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
        isRunning = false
    }

    private func configureSession(for device: AVCaptureDevice) {
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let currentInput { session.removeInput(currentInput) }
        if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            currentInput = input
        }
        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        session.commitConfiguration()
    }

    // MARK: Capture

    func capture() async -> NSImage? {
        guard session.isRunning else { return nil }
        return await withCheckedContinuation { (cont: CheckedContinuation<NSImage?, Never>) in
            photoContinuation = cont
            let settings = AVCapturePhotoSettings()
            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
}

extension SlideCaptureService: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput,
                                 didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: Error?) {
        let image: NSImage? = {
            guard error == nil, let data = photo.fileDataRepresentation() else { return nil }
            return NSImage(data: data)
        }()
        Task { @MainActor in
            self.photoContinuation?.resume(returning: image)
            self.photoContinuation = nil
        }
    }
}
