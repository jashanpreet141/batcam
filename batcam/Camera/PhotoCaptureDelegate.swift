import AVFoundation
import Foundation

/// Collects the processed and/or RAW data for a single still capture.
final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let expectsRaw: Bool
    private let expectsProcessed: Bool
    private let processedExtension: String
    private let completion: (PhotoCaptureResult) -> Void

    private let lock = NSLock()
    private var rawData: Data?
    private var processedData: Data?
    private var rawError: String?
    private var processedError: String?

    init(
        expectsRaw: Bool,
        expectsProcessed: Bool,
        processedExtension: String,
        completion: @escaping (PhotoCaptureResult) -> Void
    ) {
        self.expectsRaw = expectsRaw
        self.expectsProcessed = expectsProcessed
        self.processedExtension = processedExtension
        self.completion = completion
        super.init()
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        lock.lock()
        if photo.isRawPhoto {
            rawData = data
            rawError = error?.localizedDescription
        } else {
            processedData = data
            processedError = error?.localizedDescription
        }
        lock.unlock()
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        lock.lock()
        let raw = rawData
        let processed = processedData
        let rawFailure = rawError
        let processedFailure = processedError
        lock.unlock()

        var files: [CapturedFile] = []
        var errors: [String] = []

        if let error {
            errors.append(error.localizedDescription)
        }

        if let raw {
            files.append(CapturedFile(data: raw, fileExtension: "dng", label: "RAW"))
        } else if expectsRaw {
            errors.append(rawFailure ?? "RAW data was not delivered.")
        }

        if let processed {
            let isHEIC = processedExtension.lowercased() == "heic"
            files.append(
                CapturedFile(
                    data: processed,
                    fileExtension: processedExtension,
                    label: isHEIC ? "HEIC" : "JPG"
                )
            )
        } else if expectsProcessed {
            errors.append(processedFailure ?? "Processed photo data was not delivered.")
        }

        let message = errors.isEmpty ? nil : errors.joined(separator: " · ")
        completion(PhotoCaptureResult(files: files, error: message))
    }
}
