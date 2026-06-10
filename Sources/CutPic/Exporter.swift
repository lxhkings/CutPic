import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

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

    /// 按 cropRects 裁剪 CGImage,写出 PNG。命名: `<baseName>_r<row>_c<col>.png`
    static func export(
        cgImage: CGImage,
        tiles: [TileExport],
        to directoryURL: URL,
        baseName: String
    ) throws -> [URL] {
        var writtenURLs: [URL] = []
        for tile in tiles {
            let fileName = "\(baseName)_r\(tile.row)_c\(tile.col).png"
            let fileURL = directoryURL.appendingPathComponent(fileName)
            if try writePNG(cgImage: cgImage, rect: tile.rect, to: fileURL) {
                writtenURLs.append(fileURL)
            }
        }
        return writtenURLs
    }

    /// 自由框导出: 顺序命名 `<baseName>_<n>.png`, n 从 1 起, 按数组顺序。
    static func exportSequential(
        cgImage: CGImage,
        rects: [CropRect],
        to directoryURL: URL,
        baseName: String
    ) throws -> [URL] {
        var writtenURLs: [URL] = []
        for (i, rect) in rects.enumerated() {
            let fileName = "\(baseName)_\(i + 1).png"
            let fileURL = directoryURL.appendingPathComponent(fileName)
            if try writePNG(cgImage: cgImage, rect: rect, to: fileURL) {
                writtenURLs.append(fileURL)
            }
        }
        return writtenURLs
    }

    /// 裁一块写一个 PNG。裁剪失败返回 false(跳过), 写入失败抛错。
    private static func writePNG(cgImage: CGImage, rect: CropRect, to fileURL: URL) throws -> Bool {
        guard let cropped = cgImage.cropping(to: CGRect(
            x: CGFloat(rect.x), y: CGFloat(rect.y),
            width: CGFloat(rect.width), height: CGFloat(rect.height)
        )) else {
            return false
        }
        guard let destination = CGImageDestinationCreateWithURL(
            fileURL as CFURL, UTType.png.identifier as CFString, 1, nil
        ) else {
            throw ExporterError.cannotCreateDestination(fileURL.path)
        }
        CGImageDestinationAddImage(destination, cropped, nil)
        if !CGImageDestinationFinalize(destination) {
            throw ExporterError.writeFailed(fileURL.path)
        }
        return true
    }
}
