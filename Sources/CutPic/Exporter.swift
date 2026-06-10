import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum ExportFormat: Equatable {
    case png
    case jpeg
}

enum ExporterError: LocalizedError {
    case cannotCreateDestination(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .cannotCreateDestination(let path):
            return "无法创建目标文件: \(path)"
        case .writeFailed(let path):
            return "写入文件失败,请检查磁盘空间和权限: \(path)"
        }
    }
}

struct Exporter {

    struct TileExport {
        let rect: CropRect
        let row: Int
        let col: Int
    }

    /// 按 cropRects 裁剪 CGImage,写出。命名: `<baseName>_r<row>_c<col>.<ext>`
    static func export(
        cgImage: CGImage,
        tiles: [TileExport],
        to directoryURL: URL,
        baseName: String,
        format: ExportFormat = .png,
        quality: Double = 1.0,
        maxWidth: Int? = nil
    ) throws -> [URL] {
        let ext = fileExtension(for: format)
        var writtenURLs: [URL] = []
        for tile in tiles {
            let fileName = "\(baseName)_r\(tile.row)_c\(tile.col).\(ext)"
            let fileURL = directoryURL.appendingPathComponent(fileName)
            if try writeImage(cgImage: cgImage, rect: tile.rect, to: fileURL,
                              format: format, quality: quality, maxWidth: maxWidth) {
                writtenURLs.append(fileURL)
            }
        }
        return writtenURLs
    }

    /// 自由框导出: 顺序命名 `<baseName>_<n>.<ext>`, n 从 1 起, 按数组顺序。
    static func exportSequential(
        cgImage: CGImage,
        rects: [CropRect],
        to directoryURL: URL,
        baseName: String,
        format: ExportFormat = .png,
        quality: Double = 1.0,
        maxWidth: Int? = nil
    ) throws -> [URL] {
        let ext = fileExtension(for: format)
        var writtenURLs: [URL] = []
        for (i, rect) in rects.enumerated() {
            let fileName = "\(baseName)_\(i + 1).\(ext)"
            let fileURL = directoryURL.appendingPathComponent(fileName)
            if try writeImage(cgImage: cgImage, rect: rect, to: fileURL,
                              format: format, quality: quality, maxWidth: maxWidth) {
                writtenURLs.append(fileURL)
            }
        }
        return writtenURLs
    }

    private static func fileExtension(for format: ExportFormat) -> String {
        format == .jpeg ? "jpg" : "png"
    }

    /// 等比缩小到目标宽度。失败回退原图。
    private static func resized(_ image: CGImage, toWidth targetWidth: Int) -> CGImage {
        let scale = Double(targetWidth) / Double(image.width)
        let targetHeight = max(1, Int((Double(image.height) * scale).rounded()))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: targetWidth, height: targetHeight,
            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return ctx.makeImage() ?? image
    }

    /// 裁一块,按需缩小,写一个文件。裁剪失败返回 false(跳过), 写入失败抛错。
    private static func writeImage(
        cgImage: CGImage,
        rect: CropRect,
        to fileURL: URL,
        format: ExportFormat,
        quality: Double,
        maxWidth: Int?
    ) throws -> Bool {
        guard var cropped = cgImage.cropping(to: CGRect(
            x: CGFloat(rect.x), y: CGFloat(rect.y),
            width: CGFloat(rect.width), height: CGFloat(rect.height)
        )) else {
            return false
        }
        if let maxWidth, cropped.width > maxWidth {
            cropped = resized(cropped, toWidth: maxWidth)
        }
        let utType: UTType = (format == .jpeg) ? .jpeg : .png
        guard let destination = CGImageDestinationCreateWithURL(
            fileURL as CFURL, utType.identifier as CFString, 1, nil
        ) else {
            throw ExporterError.cannotCreateDestination(fileURL.path)
        }
        let props: CFDictionary? = (format == .jpeg)
            ? [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
            : nil
        CGImageDestinationAddImage(destination, cropped, props)
        if !CGImageDestinationFinalize(destination) {
            throw ExporterError.writeFailed(fileURL.path)
        }
        return true
    }
}
