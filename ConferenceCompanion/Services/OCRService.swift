import Foundation
import Vision
import AppKit

/// Text recognition for captured slide images.
enum OCRService {
    static func recognizeText(in image: NSImage) async -> String {
        guard let cg = image.cgImageForOCR() else { return "" }
        return await withCheckedContinuation { cont in
            let request = VNRecognizeTextRequest { req, _ in
                let lines = (req.results as? [VNRecognizedTextObservation])?
                    .compactMap { $0.topCandidates(1).first?.string } ?? []
                cont.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            // Slides are commonly English; include zh as a courtesy.
            request.recognitionLanguages = ["en-US", "zh-Hant"]
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            do { try handler.perform([request]) }
            catch { cont.resume(returning: "") }
        }
    }
}

extension NSImage {
    func cgImageForOCR() -> CGImage? {
        var rect = CGRect(origin: .zero, size: size)
        return cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}
