//
//  CameraStreamManager.swift
//  Task2
//
//  Created by Rahul on 11/11/25.
//
import AVFoundation
import UIKit
import Combine


final class CameraStreamManager: NSObject, ObservableObject {
    @Published var isAuthorized: Bool = false
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "camera.session.queue")
    private let videoQueue = DispatchQueue(label: "camera.frame.queue")

    private let videoOutput = AVCaptureVideoDataOutput()
    private let ciContext = CIContext()

    // ✅ Your hooks
    var onFrame: ((_ pixelBuffer: CVPixelBuffer, _ timestamp: CMTime) -> Void)?
    var onFrameImage: ((_ image: UIImage, _ timestamp: CMTime) -> Void)?

    // ✅ Simple throttle (target ~10 fps)
    private var lastProcessedTime: CMTime = .zero
    private let minFrameInterval = CMTime(value: 1, timescale: 10) // 10 fps

    override init() {
        super.init()
        sessionQueue.async { [weak self] in self?.configureSession() }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .high

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else { session.commitConfiguration(); return }
        session.addInput(input)

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        guard session.canAddOutput(videoOutput) else { session.commitConfiguration(); return }
        session.addOutput(videoOutput)

        if let c = videoOutput.connection(with: .video), c.isVideoOrientationSupported {
            c.videoOrientation = .portrait
        }
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)

        session.commitConfiguration()
    }

    func start() {
        YOLOManager.shared.detections.removeAll()
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            sessionQueue.async { [weak self] in
                guard let self, !self.session.isRunning else { return }
                self.session.startRunning()
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async { self?.isAuthorized = granted }
                guard let self, granted else { return }
                self.sessionQueue.async {
                    if !self.session.isRunning { self.session.startRunning() }
                }
            }
        default:
            DispatchQueue.main.async { self.isAuthorized = false }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }
}

extension CameraStreamManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        // Throttle
        if lastProcessedTime != .zero {
            let delta = CMTimeSubtract(ts, lastProcessedTime)
            if delta < minFrameInterval { return }
        }
        lastProcessedTime = ts

        // 1) Fast path: give raw pixel buffer to your function
        onFrame?(pixelBuffer, ts)

        // 2) Optional: also hand out a UIImage (slower)
        // Comment out if you don't need images.
        let ci = CIImage(cvPixelBuffer: pixelBuffer)
        if let cg = ciContext.createCGImage(ci, from: ci.extent) {
            let ui = UIImage(cgImage: cg, scale: UIScreen.main.scale, orientation: .right)
            onFrameImage?(ui, ts)
        }
    }
}

// Convenience CMTime subtraction
private func - (lhs: CMTime, rhs: CMTime) -> CMTime {
    CMTimeSubtract(lhs, rhs)
}
