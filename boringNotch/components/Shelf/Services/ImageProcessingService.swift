//
//  ImageProcessingService.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-16.
//

import Foundation
import AppKit
import CoreImage
import CoreGraphics
import Vision
import PDFKit
import UniformTypeIdentifiers
import ImageIO

/// Options for image conversion
struct ImageConversionOptions {
    enum ImageFormat {
        case png, jpeg, heic, tiff, bmp
        
        var utType: UTType {
            switch self {
            case .png: return .png
            case .jpeg: return .jpeg
            case .heic: return .heic
            case .tiff: return .tiff
            case .bmp: return .bmp
            }
        }
        
        var fileExtension: String {
            switch self {
            case .png: return "png"
            case .jpeg: return "jpg"
            case .heic: return "heic"
            case .tiff: return "tiff"
            case .bmp: return "bmp"
            }
        }
    }
    
    let format: ImageFormat
    let compressionQuality: Double // 0.0 to 1.0, only applies to JPEG/HEIC
    let maxDimension: CGFloat? // Max width or height, nil for no scaling
    let removeMetadata: Bool
}

/// Service for processing images (background removal, conversion, PDF creation, OCR).
/// Heavy Vision / CoreImage / PDF work runs off the main actor; only UI modal presentation is `@MainActor`.
final class ImageProcessingService: @unchecked Sendable {
    static let shared = ImageProcessingService()
    
    private init() {}
    private let ciContext = CIContext(options: nil)
    
    // MARK: - Remove Background
    
    /// Removes the background from an image using Vision framework
    func removeBackground(from url: URL) async throws -> URL? {
        let context = self.ciContext
        let finalData: Data = try await Task.detached(priority: .userInitiated) {
            guard let inputImage = NSImage(contentsOf: url),
                  let cgImage = inputImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw ImageProcessingError.invalidImage
            }
            
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage)
            
            try handler.perform([request])
            
            guard let result = request.results?.first else {
                throw ImageProcessingError.backgroundRemovalFailed
            }
            
            let mask = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
            let output = try Self.applyMask(mask, to: cgImage, using: context)
            let processedImage = NSImage(cgImage: output, size: inputImage.size)
            
            guard let pngData = processedImage.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: pngData),
                  let data = bitmap.representation(using: .png, properties: [:]) else {
                throw ImageProcessingError.saveFailed
            }
            return data
        }.value
        
        // Create temporary file
        let originalName = url.deletingPathExtension().lastPathComponent
        let newName = "\(originalName)_no_bg.png"
        
        guard let tempURL = await TemporaryFileStorageService.shared.createTempFile(
            for: .data(finalData, suggestedName: newName)
        ) else {
            throw ImageProcessingError.saveFailed
        }
        
        return tempURL
    }
    
    private static func applyMask(_ mask: CVPixelBuffer, to image: CGImage, using context: CIContext) throws -> CGImage {
        let ciImage = CIImage(cgImage: image)
        let maskImage = CIImage(cvPixelBuffer: mask)
        
        let filter = CIFilter.blendWithMask()
        filter.inputImage = ciImage
        filter.maskImage = maskImage
        filter.backgroundImage = CIImage.empty()
        
        guard let output = filter.outputImage,
              let result = context.createCGImage(output, from: output.extent) else {
            throw ImageProcessingError.backgroundRemovalFailed
        }
        
        return result
    }
    
    // MARK: - Convert Image
    
    /// Converts an image with specified options
    func convertImage(from url: URL, options: ImageConversionOptions) async throws -> URL? {
        let context = self.ciContext
        let data: Data = try await Task.detached(priority: .userInitiated) {
            guard var inputImage = NSImage(contentsOf: url) else {
                throw ImageProcessingError.invalidImage
            }
            
            if let maxDim = options.maxDimension {
                inputImage = Self.scaleImage(inputImage, maxDimension: maxDim, using: context)
            }
            
            let imageData: Data?
            if options.removeMetadata {
                guard let cgImage = inputImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                    throw ImageProcessingError.invalidImage
                }
                let newImage = NSImage(cgImage: cgImage, size: inputImage.size)
                imageData = try Self.convertToFormat(newImage, format: options.format, quality: options.compressionQuality, using: context)
            } else {
                imageData = try Self.convertToFormat(inputImage, format: options.format, quality: options.compressionQuality, using: context)
            }
            
            guard let data = imageData else {
                throw ImageProcessingError.conversionFailed
            }
            return data
        }.value
        
        let originalName = url.deletingPathExtension().lastPathComponent
        let newName = "\(originalName)_converted.\(options.format.fileExtension)"
        
        guard let tempURL = await TemporaryFileStorageService.shared.createTempFile(
            for: .data(data, suggestedName: newName)
        ) else {
            throw ImageProcessingError.saveFailed
        }
        
        return tempURL
    }
    
    private static func convertToFormat(_ image: NSImage, format: ImageConversionOptions.ImageFormat, quality: Double, using context: CIContext) throws -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }
        
        switch format {
        case .png:
            return bitmap.representation(using: .png, properties: [:])
        case .jpeg:
            let properties: [NSBitmapImageRep.PropertyKey: Any] = [
                .compressionFactor: quality
            ]
            return bitmap.representation(using: .jpeg, properties: properties)
        case .tiff:
            let properties: [NSBitmapImageRep.PropertyKey: Any] = [
                .compressionMethod: NSNumber(value: NSBitmapImageRep.TIFFCompression.lzw.rawValue)
            ]
            return bitmap.representation(using: .tiff, properties: properties)
        case .bmp:
            return bitmap.representation(using: .bmp, properties: [:])
        case .heic:
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                return nil
            }
            let ciImage = CIImage(cgImage: cgImage)
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
            let options: [CIImageRepresentationOption: Any] = [
                CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): quality
            ]
            return context.heifRepresentation(of: ciImage, format: .RGBA8, colorSpace: colorSpace, options: options)
        }
    }
    
    private static func scaleImage(_ image: NSImage, maxDimension: CGFloat, using context: CIContext) -> NSImage {
        guard maxDimension > 0 else { return image }

        guard let srcCG = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return image
        }

        let srcMax = max(srcCG.width, srcCG.height)
        if CGFloat(srcMax) <= maxDimension {
            return image
        }

        let scale = maxDimension / CGFloat(srcMax)

        let ciImage = CIImage(cgImage: srcCG)
        let lanczos = CIFilter.lanczosScaleTransform()
        lanczos.inputImage = ciImage
        lanczos.scale = Float(scale)
        lanczos.aspectRatio = 1.0

        guard let output = lanczos.outputImage else {
            return image
        }

        let colorSpace = srcCG.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let dstCG = context.createCGImage(output, from: output.extent, format: .RGBA8, colorSpace: colorSpace) else {
            return image
        }

        return NSImage(cgImage: dstCG, size: NSSize(width: dstCG.width, height: dstCG.height))
    }
    
    // MARK: - Create PDF
    
    /// Creates a PDF from multiple image URLs
    func createPDF(from imageURLs: [URL], outputName: String? = nil) async throws -> URL? {
        guard !imageURLs.isEmpty else {
            throw ImageProcessingError.noImagesProvided
        }
        
        let pdfData: Data = try await Task.detached(priority: .userInitiated) {
            let pdfDocument = PDFDocument()
            
            for url in imageURLs {
                guard let image = NSImage(contentsOf: url),
                      let page = PDFPage(image: image) else {
                    continue
                }
                pdfDocument.insert(page, at: pdfDocument.pageCount)
            }
            
            guard pdfDocument.pageCount > 0,
                  let data = pdfDocument.dataRepresentation() else {
                throw ImageProcessingError.pdfCreationFailed
            }
            return data
        }.value
        
        let name = outputName ?? "images_\(Date().timeIntervalSince1970).pdf"
        let pdfName = name.hasSuffix(".pdf") ? name : "\(name).pdf"
        
        guard let tempURL = await TemporaryFileStorageService.shared.createTempFile(
            for: .data(pdfData, suggestedName: pdfName)
        ) else {
            throw ImageProcessingError.saveFailed
        }
        
        return tempURL
    }
    
    // MARK: - Extract Text (OCR - Gravity Feature)

    /// Checks if a URL is an image or PDF suitable for OCR text extraction
    func isOCRCompatible(_ url: URL) -> Bool {
        if isImageFile(url) { return true }
        guard let contentType = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType else {
            return url.pathExtension.lowercased() == "pdf"
        }
        return contentType.conforms(to: .pdf)
    }

    /// Extracts text from an image or PDF using Vision framework (VNRecognizeTextRequest)
    func extractText(from url: URL) async throws -> String {
        return try await Task.detached(priority: .userInitiated) {
            if url.pathExtension.lowercased() == "pdf" || ((try? url.resourceValues(forKeys: [.contentTypeKey]).contentType?.conforms(to: .pdf)) == true) {
                if let pdf = PDFDocument(url: url) {
                    if let directText = pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines), !directText.isEmpty {
                        return directText
                    }
                    var pageTexts: [String] = []
                    for idx in 0..<min(pdf.pageCount, 10) {
                        if let page = pdf.page(at: idx) {
                            let pageRect = page.bounds(for: .mediaBox)
                            let img = page.thumbnail(of: NSSize(width: pageRect.width * 2, height: pageRect.height * 2), for: .mediaBox)
                            if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
                               let recognized = try? Self.recognizeTextSync(in: cg), !recognized.isEmpty {
                                pageTexts.append(recognized)
                            }
                        }
                    }
                    let combined = pageTexts.joined(separator: "\n\n")
                    if !combined.isEmpty { return combined }
                }
            }

            let cgImage: CGImage
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                cgImage = decoded
            } else if let inputImage = NSImage(contentsOf: url),
                      let fallback = inputImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                cgImage = fallback
            } else {
                throw ImageProcessingError.invalidImage
            }
            return try Self.recognizeTextSync(in: cgImage)
        }.value
    }

    func recognizeText(in image: NSImage) async throws -> String {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw ImageProcessingError.invalidImage
        }
        return try await Task.detached(priority: .userInitiated) {
            try Self.recognizeTextSync(in: cgImage)
        }.value
    }

    /// Runs `VNRecognizeTextRequest` synchronously without a completionHandler to avoid double-resuming continuations.
    /// On macOS 27+, Vision's `.accurate` neural reader can stall 15-30s and fail with `CRImageReaderError error 1`,
    /// so we run `.fast` directly on macOS 27+ and also fall back to `.fast` on earlier macOS versions if `.accurate` throws.
    private static func recognizeTextSync(in cgImage: CGImage) throws -> String {
        let preferredLangs = Locale.preferredLanguages.isEmpty ? ["en-US"] : Locale.preferredLanguages
        let isMacOS27OrLater = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27

        func run(level: VNRequestTextRecognitionLevel, preferCPU: Bool) throws -> String {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = level
            request.usesLanguageCorrection = true
            if level == .accurate {
                request.automaticallyDetectsLanguage = true
            } else {
                request.recognitionLanguages = preferredLangs
            }
            if preferCPU,
               let cpu = MLComputeDevice.allComputeDevices.first(where: {
                   if case .cpu = $0 { return true }
                   return false
               }) {
                request.setComputeDevice(cpu, for: .main)
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])
            let observations = request.results ?? []
            let lines = observations.compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if isMacOS27OrLater {
            do {
                return try run(level: .fast, preferCPU: false)
            } catch {
                return try run(level: .fast, preferCPU: true)
            }
        }

        do {
            return try run(level: .accurate, preferCPU: false)
        } catch {
            return try run(level: .fast, preferCPU: true)
        }
    }

    @MainActor
    func presentOCRResultModal(text: String, sourceName: String) {
        NSApp.activate(ignoringOtherApps: true)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            let alert = NSAlert()
            alert.messageText = String(localized: "No Text Found")
            alert.informativeText = String(localized: "No readable text was detected in \"\(sourceName)\".")
            alert.alertStyle = .informational
            alert.addButton(withTitle: String(localized: "OK"))
            alert.runModal()
            return
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)

        let alert = NSAlert()
        alert.messageText = String(localized: "Extracted Text (OCR) - Copied to Clipboard")
        alert.informativeText = String(localized: "From \"\(sourceName)\" (\(trimmed.count) characters):")
        alert.alertStyle = .informational
        alert.addButton(withTitle: String(localized: "Done"))
        alert.addButton(withTitle: String(localized: "Save to Shelf (.txt)"))

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 180))
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder

        let textView = NSTextView(frame: scrollView.bounds)
        textView.isEditable = true
        textView.isSelectable = true
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.string = trimmed
        textView.textContainerInset = NSSize(width: 8, height: 8)
        scrollView.documentView = textView

        alert.accessoryView = scrollView
        let response = alert.runModal()
        let finalString = textView.string
        if finalString != trimmed {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(finalString, forType: .string)
        }

        if response == .alertSecondButtonReturn {
            Task { @MainActor in
                let baseName = (sourceName as NSString).deletingPathExtension
                let data = Data(finalString.utf8)
                if let tempURL = await TemporaryFileStorageService.shared.createTempFile(for: .data(data, suggestedName: "\(baseName)_ocr.txt")),
                   let bookmark = try? Bookmark(url: tempURL) {
                    let item = ShelfItem(kind: .file(bookmark: bookmark.data), isTemporary: true)
                    ShelfStateViewModel.shared.add([item])
                }
            }
        }
    }

    // MARK: - Helper Methods
    
    /// Checks if a URL is an image file
    func isImageFile(_ url: URL) -> Bool {
        guard let contentType = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType else {
            return false
        }
        return contentType.conforms(to: .image)
    }
}

// MARK: - Errors

enum ImageProcessingError: LocalizedError {
    case invalidImage
    case backgroundRemovalFailed
    case conversionFailed
    case pdfCreationFailed
    case noImagesProvided
    case saveFailed
    
    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "The file is not a valid image"
        case .backgroundRemovalFailed:
            return "Failed to remove background from image"
        case .conversionFailed:
            return "Failed to convert image format"
        case .pdfCreationFailed:
            return "Failed to create PDF from images"
        case .noImagesProvided:
            return "No images were provided"
        case .saveFailed:
            return "Failed to save processed file"
        }
    }
}
