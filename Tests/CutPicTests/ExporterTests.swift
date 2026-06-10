import Testing
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import CutPic

struct ExporterTests {

    @Test("导出一块 → 写临时 PNG → 读回校验尺寸")
    func exportSingleTile() throws {
        let image = createTestImage(width: 100, height: 80)
        let tiles = [Exporter.TileExport(rect: CropRect(x: 10, y: 10, width: 40, height: 30), row: 0, col: 0)]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutpic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let urls = try Exporter.export(cgImage: image, tiles: tiles, to: tmpDir, baseName: "test")

        #expect(urls.count == 1)
        #expect(urls[0].lastPathComponent == "test_r0_c0.png")

        guard let savedSource = CGImageSourceCreateWithURL(urls[0] as CFURL, nil) else {
            Issue.record("无法读取导出的 PNG")
            return
        }
        guard let savedImage = CGImageSourceCreateImageAtIndex(savedSource, 0, nil) else {
            Issue.record("无法解码导出的 PNG")
            return
        }

        #expect(savedImage.width == 40)
        #expect(savedImage.height == 30)
    }

    @Test("导出多块的命名")
    func exportMultipleTiles() throws {
        let image = createTestImage(width: 200, height: 100)
        let tiles = [
            Exporter.TileExport(rect: CropRect(x: 0, y: 0, width: 100, height: 100), row: 0, col: 0),
            Exporter.TileExport(rect: CropRect(x: 100, y: 0, width: 100, height: 100), row: 0, col: 1),
        ]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutpic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let urls = try Exporter.export(cgImage: image, tiles: tiles, to: tmpDir, baseName: "photo")

        #expect(urls.count == 2)
        let names = urls.map { $0.lastPathComponent }.sorted()
        #expect(names == ["photo_r0_c0.png", "photo_r0_c1.png"])
    }

    @Test("JPEG 导出: 扩展名 .jpg, 可读回")
    func exportJPEG() throws {
        let image = createTestImage(width: 100, height: 80)
        let tiles = [Exporter.TileExport(rect: CropRect(x: 0, y: 0, width: 60, height: 40), row: 0, col: 0)]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutpic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let urls = try Exporter.export(
            cgImage: image, tiles: tiles, to: tmpDir, baseName: "t",
            format: .jpeg, quality: 0.8, maxWidth: nil)

        #expect(urls.count == 1)
        #expect(urls[0].lastPathComponent == "t_r0_c0.jpg")

        guard let src = CGImageSourceCreateWithURL(urls[0] as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            Issue.record("无法读回 JPEG"); return
        }
        #expect(img.width == 60)
        #expect(img.height == 40)
    }

    @Test("自由框导出: 顺序命名 export_1/2/3.png")
    func exportSequentialNaming() throws {
        let image = createTestImage(width: 300, height: 100)
        let rects = [
            CropRect(x: 0,   y: 0, width: 100, height: 100),
            CropRect(x: 100, y: 0, width: 80,  height: 60),
            CropRect(x: 200, y: 0, width: 50,  height: 50),
        ]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutpic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let urls = try Exporter.exportSequential(cgImage: image, rects: rects, to: tmpDir, baseName: "export")

        #expect(urls.count == 3)
        #expect(urls.map { $0.lastPathComponent } == ["export_1.png", "export_2.png", "export_3.png"])

        guard let src = CGImageSourceCreateWithURL(urls[1] as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            Issue.record("无法读取 export_2.png")
            return
        }
        #expect(img.width == 80)
        #expect(img.height == 60)
    }

    @Test("限宽: 块宽 > maxWidth → 等比缩小, 宽=maxWidth, 比例保持")
    func exportShrinkToMaxWidth() throws {
        let image = createTestImage(width: 400, height: 300)
        // 裁出 200×100 的块, 限宽 100 → 应缩到 100×50
        let tiles = [Exporter.TileExport(rect: CropRect(x: 0, y: 0, width: 200, height: 100), row: 0, col: 0)]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutpic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let urls = try Exporter.export(
            cgImage: image, tiles: tiles, to: tmpDir, baseName: "t",
            format: .png, quality: 1.0, maxWidth: 100)

        guard let src = CGImageSourceCreateWithURL(urls[0] as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            Issue.record("无法读回"); return
        }
        #expect(img.width == 100)
        #expect(img.height == 50)
    }

    @Test("限宽: 块宽 <= maxWidth → 不放大")
    func exportNoUpscale() throws {
        let image = createTestImage(width: 400, height: 300)
        let tiles = [Exporter.TileExport(rect: CropRect(x: 0, y: 0, width: 80, height: 60), row: 0, col: 0)]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutpic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let urls = try Exporter.export(
            cgImage: image, tiles: tiles, to: tmpDir, baseName: "t",
            format: .png, quality: 1.0, maxWidth: 1080)

        guard let src = CGImageSourceCreateWithURL(urls[0] as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            Issue.record("无法读回"); return
        }
        #expect(img.width == 80)
        #expect(img.height == 60)
    }
}
