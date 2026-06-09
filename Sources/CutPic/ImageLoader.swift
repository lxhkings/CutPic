import AppKit

enum ImageLoaderError: LocalizedError {
    case cannotReadFile
    case unsupportedFormat
    case failedToCreateCGImage

    var errorDescription: String? {
        switch self {
        case .cannotReadFile: return "无法读取文件,文件可能不存在或已损坏。"
        case .unsupportedFormat: return "不支持的图片格式。"
        case .failedToCreateCGImage: return "无法解码图片,文件可能已损坏。"
        }
    }
}

struct ImageLoader {

    /// 从文件 URL 加载图片,返回 CGImage 和像素尺寸
    static func load(from url: URL) throws -> (cgImage: CGImage, width: Int, height: Int) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        guard let image = NSImage(contentsOf: url) else {
            throw ImageLoaderError.cannotReadFile
        }

        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            throw ImageLoaderError.unsupportedFormat
        }

        guard let cgImage = bitmap.cgImage else {
            throw ImageLoaderError.failedToCreateCGImage
        }

        let width = Int(bitmap.pixelsWide)
        let height = Int(bitmap.pixelsHigh)

        return (cgImage, width, height)
    }
}
