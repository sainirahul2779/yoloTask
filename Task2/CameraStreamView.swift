//
//  Untitled.swift
//  Task2
//
//  Created by Rahul on 11/11/25.
//

import AVFoundation
import UIKit
import SwiftUI

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        let l = v.videoPreviewLayer
        l.session = session
        l.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        // Keep session attached; layer resizes automatically with the view
        uiView.videoPreviewLayer.session = session
    }
}


// MARK: - SwiftUI camera screen
struct CameraStreamView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var manager = CameraStreamManager()

    var body: some View {
        ZStack {
            CameraPreviewView(session: manager.session).ignoresSafeArea()

            VStack {
                Spacer()
                Button("Close") { dismiss() }
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 24)
            }
            GlobalToastView()

        }
        .onAppear {
            // Receive frames (background thread)
            manager.onFrame = { pixelBuffer, timestamp in
                // Your processing here (still on videoQueue)
                YOLOManager.shared.processFrame(pixelBuffer: pixelBuffer, time: timestamp)
            }
            manager.start()
        }
        .onDisappear {
            manager.stop()
            manager.onFrame = nil
            manager.onFrameImage = nil
        }
    }
}
