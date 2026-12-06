import Foundation
import AppKit
import Vision

/// 使用 macOS 原生 Vision 框架离线识别图片文字，支持中英文。
enum OCRService {
    enum OCRError: LocalizedError {
        case noCGImage
        var errorDescription: String? { "无法读取图片内容" }
    }

    static func recognize(image: NSImage, completion: @escaping (Result<String, Error>) -> Void) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            completion(.failure(OCRError.noCGImage))
            return
        }

        let request = VNRecognizeTextRequest { req, error in
            if let error {
                completion(.failure(error))
                return
            }
            let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
            let text = observations
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
            completion(.success(text))
        }
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                completion(.failure(error))
            }
        }
    }
}
