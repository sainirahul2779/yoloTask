//
//  ViewModel.swift
//  Task2
//
//  Created by Rahul on 11/11/25.
//

import Foundation
import AVFoundation
import CoreMedia
import CoreImage
import Accelerate
import CoreML
import UIKit

let classLabels: [Int: String] = [0: "person", 1: "bicycle", 2: "car", 3: "motorcycle", 4: "airplane", 5: "bus", 6: "train", 7: "truck", 8: "boat", 9: "traffic light", 10: "fire hydrant", 11: "stop sign", 12: "parking meter", 13: "bench", 14: "bird", 15: "cat", 16: "dog", 17: "horse", 18: "sheep", 19: "cow", 20: "elephant", 21: "bear", 22: "zebra", 23: "giraffe", 24: "backpack", 25: "umbrella", 26: "handbag", 27: "tie", 28: "suitcase", 29: "frisbee", 30: "skis", 31: "snowboard", 32: "sports ball", 33: "kite", 34: "baseball bat", 35: "baseball glove", 36: "skateboard", 37: "surfboard", 38: "tennis racket", 39: "bottle", 40: "wine glass", 41: "cup", 42: "fork", 43: "knife", 44: "spoon", 45: "bowl", 46: "banana", 47: "apple", 48: "sandwich", 49: "orange", 50: "broccoli", 51: "carrot", 52: "hot dog", 53: "pizza", 54: "donut", 55: "cake", 56: "chair", 57: "couch", 58: "potted plant", 59: "bed", 60: "dining table", 61: "toilet", 62: "tv", 63: "laptop", 64: "mouse", 65: "remote", 66: "keyboard", 67: "cell phone", 68: "microwave", 69: "oven", 70: "toaster", 71: "sink", 72: "refrigerator", 73: "book", 74: "clock", 75: "vase", 76: "scissors", 77: "teddy bear", 78: "hair drier", 79: "toothbrush"]

struct Detection: Identifiable {
    let id = UUID()
    let rect: CGRect
    let label: String
    let confidence: Float
}

class YOLOManager:NSObject {
    
    static let shared = YOLOManager()
    private var lastHash: UInt64?
    var similarityBitsThreshold: Int = 6
    private let ciContext = CIContext()
    var detections: [Detection] = []
    var lastDetection: Detection?

    
    private override init() {
        super.init()
    }
    
    func processFrame(pixelBuffer: CVPixelBuffer, time: CMTime) {
        print("========")
        if let hash = aHash(pixelBuffer: pixelBuffer, ciContext: ciContext) {
            if let prev = lastHash, hammingDistance(hash, prev) <= similarityBitsThreshold {
                // Too similar → ignore this frame
                return
            }
            lastHash = hash
        }
        processUniqueFrame(pixelBuffer: pixelBuffer, time: time)
    }
    
    func processUniqueFrame(pixelBuffer: CVPixelBuffer, time: CMTime) {
        do {
            guard let resized = resizePixelBuffer(pixelBuffer) else { return }
            let model = try yolo11n(configuration: MLModelConfiguration())

            let prediction = try model.prediction(
                image: resized,
                iouThreshold: 0.45,
                confidenceThreshold: 0.25
            )
            

            let coords = prediction.coordinates
            let scores = prediction.confidence
            print(coords)
            print(scores)
            print(prediction.confidenceShapedArray)

            let width  = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)

            let detections = decodeYOLOOutput(coordinates: coords,
                                              confidence: scores,
                                              originalSize: CGSize(width: width, height: height))
            if detections.count > 0 {
                print(detections)
                if let result = detections.max(by: { $0.confidence < $1.confidence }) {
                    if lastDetection?.label == result.label {
                        return
                    }
                    lastDetection = result
                    ToastManager.shared.show("\(result.label) is detected with confidance \(result.confidence)")
                    self.detections.append(result)

                }
            }

        } catch {
            print("❌ Prediction failed:", error.localizedDescription)
        }
        
    }
    func resizePixelBuffer(_ pixelBuffer: CVPixelBuffer, width: Int = 640, height: Int = 640, ciContext: CIContext? = nil) -> CVPixelBuffer? {
        let context = ciContext ?? CIContext()

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let scaleX = CGFloat(width) / ciImage.extent.width
        let scaleY = CGFloat(height) / ciImage.extent.height
        let scaledImage = ciImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))

        var resizedBuffer: CVPixelBuffer?
        let attrs = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ] as CFDictionary

        let status = CVPixelBufferCreate(kCFAllocatorDefault,
                                         width,
                                         height,
                                         CVPixelBufferGetPixelFormatType(pixelBuffer),
                                         attrs,
                                         &resizedBuffer)

        guard status == kCVReturnSuccess, let dstBuffer = resizedBuffer else {
            print("❌ Failed to create destination pixel buffer")
            return nil
        }

        context.render(scaledImage, to: dstBuffer)
        return dstBuffer
    }
    


    func decodeYOLOOutput(coordinates: MLMultiArray,
                          confidence: MLMultiArray,
                          originalSize: CGSize,
                          threshold: Float = 0.45) -> [Detection] {

        let numDetections = coordinates.shape[0].intValue
        let numClasses = confidence.shape[1].intValue
        var detections: [Detection] = []

        for i in 0..<numDetections {
            var bestScore: Float = 0
            var bestClassIndex: Int = -1

            for j in 0..<numClasses {
                let score = Float(truncating: confidence[i * numClasses + j])
                if score > bestScore {
                    bestScore = score
                    bestClassIndex = j
                }
            }

            if bestScore < threshold { continue }

            // Normalized center-based box
            let x = Float(truncating: coordinates[i * 4 + 0])
            let y = Float(truncating: coordinates[i * 4 + 1])
            let w = Float(truncating: coordinates[i * 4 + 2])
            let h = Float(truncating: coordinates[i * 4 + 3])

            // Convert to top-left CGRect in 640x640 space
            let originX = CGFloat((x - w / 2) * Float(640))
            let originY = CGFloat((y - h / 2) * Float(640))
            let width = CGFloat(w * Float(640))
            let height = CGFloat(h * Float(640))
            let rectLetterboxed = CGRect(x: originX, y: originY, width: width, height: height)

            // ✅ Reverse letterbox to match original image
            let rect = reverseLetterbox(rectLetterboxed,
                                        inputSize: CGSize(width: 640, height: 640),
                                        originalSize: originalSize)

            let label = classLabels[bestClassIndex] ?? "Unknown"
            detections.append(Detection(rect: rect, label: label, confidence: bestScore))
        }

        return detections
    }
    
    func reverseLetterbox(_ box: CGRect, inputSize: CGSize, originalSize: CGSize) -> CGRect {
        let gain = min(inputSize.width / originalSize.width, inputSize.height / originalSize.height)
        let padX = (inputSize.width - originalSize.width * gain) / 2
        let padY = (inputSize.height - originalSize.height * gain) / 2

        let x = (box.origin.x - padX) / gain
        let y = (box.origin.y - padY) / gain
        let width = box.width / gain
        let height = box.height / gain

        return CGRect(x: x, y: y, width: width, height: height)
    }

    
    @inline(__always)
    func hammingDistance(_ a: UInt64, _ b: UInt64) -> Int {
        (a ^ b).nonzeroBitCount
    }
    
    func aHash(pixelBuffer: CVPixelBuffer, ciContext: CIContext) -> UInt64? {
        let ci = CIImage(cvPixelBuffer: pixelBuffer)

        // Downscale to 8x8
        let targetSize = CGSize(width: 8, height: 8)
        let scaleX = targetSize.width / ci.extent.width
        let scaleY = targetSize.height / ci.extent.height
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]) // grayscale

        // Render to 8x8 RGBA8 buffer
        var bytes = [UInt8](repeating: 0, count: 8 * 8 * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        ciContext.render(
            scaled,
            toBitmap: &bytes,
            rowBytes: 8 * 4,
            bounds: CGRect(origin: .zero, size: targetSize),
            format: .RGBA8,
            colorSpace: colorSpace
        )

        // Compute luminance, average, then 64-bit hash
        var luminances = [UInt8](repeating: 0, count: 64)
        var sum: Int = 0
        for i in 0..<64 {
            let r = bytes[i*4 + 0]
            let g = bytes[i*4 + 1]
            let b = bytes[i*4 + 2]
            // Rec. 601 luma
            let y = Int(0.299 * Float(r) + 0.587 * Float(g) + 0.114 * Float(b))
            luminances[i] = UInt8(clamping: y)
            sum += y
        }
        let avg = sum / 64

        var hash: UInt64 = 0
        for i in 0..<64 {
            if Int(luminances[i]) >= avg {
                hash |= (1 << UInt64(63 - i))
            }
        }
        return hash
    }

}

