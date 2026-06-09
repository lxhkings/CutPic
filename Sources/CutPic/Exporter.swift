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

    /// 按 cropRects 裁剪 CGImage,写出 PNG 到目标文件夹
    /// 命名: `<baseName>_r<row>_c<col>.png`
    static func export(
        cgImage: CGImage,
        tiles: [TileExport],
        to directoryURL: URL,
        baseName: String
    ) throws -> [URL] {
        var writtenURLs: [URL] = []

        for tile in tiles {
            guard let cropped = cgImage.cropping(to: CGRect(
                x: CGFloat(tile.rect.x),
                y: CGFloat(tile.rect.y),
                width: CGFloat(tile.rect.width),
                height: CGFloat(tile.rect.height)
            )) else {
                continue
            }

            let fileName = "\(baseName)_r\(tile.row)_c\(tile.col).png"
            let fileURL = directoryURL.appendingPathComponent(fileName)

            guard let destination = CGImageDestinationCreateWithURL(
                fileURL as CFURL,
                UTType.png.identifier as CFString,
                1,
                nil
            ) else {
                throw ExporterError.cannotCreateDestination(fileURL.path)
            }

            CGImageDestinationAddImage(destination, cropped, nil)
            if !CGImageDestinationFinalize(destination) {
                throw ExporterError.writeFailed(fileURL.path)
            }

            writtenURLs.append(fileURL)
        }

        return writtenURLs
    }
}
