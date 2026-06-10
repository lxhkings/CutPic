# 导出压缩 / 限宽 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 给导出加格式(PNG/JPEG)、JPEG 质量、每块最大宽度三项可调选项,减小切图体积以适配微信公众号。

**Architecture:** Exporter 增加 `format / quality / maxWidth` 参数,裁剪后按需等比缩小再用 ImageIO 写出(JPEG 带有损质量)。AppState 持有可观察的导出设置并透传。ParameterPanel 在导出按钮上方加控件。

**Tech Stack:** Swift 6, SwiftUI, `@Observable`, ImageIO / CoreGraphics, swift-testing (`import Testing`)。

测试命令: `swift test --filter Exporter`(Exporter 用例) / `swift test`(全量)。

---

## File Structure

| 文件 | 改动 | 责任 |
|------|------|------|
| `Sources/CutPic/Exporter.swift` | 修改 | 加 `ExportFormat` 枚举、`resized`、`writeImage`,`export`/`exportSequential` 透传新参数 |
| `Sources/CutPic/AppState.swift` | 修改 | 加导出设置可观察属性 + `effectiveMaxWidth`,`triggerExport` 透传 |
| `Sources/CutPic/ParameterPanel.swift` | 修改 | 导出控件(格式 Picker、质量 Slider、限宽 Toggle+数字框) |
| `Tests/CutPicTests/ExporterTests.swift` | 修改 | JPEG / 缩小 / 不放大 用例 |
| `Tests/CutPicTests/AppStateExportSettingsTests.swift` | 新建 | `effectiveMaxWidth` 逻辑用例 |

**关键约定:** `Exporter` 的新参数默认值为 `format: .png, quality: 1.0, maxWidth: nil` —— 保持现有 3 个 ExporterTests 用例不改即通过;JPEG 默认只存在于 AppState/UI 层。

---

## Task 1: Exporter 支持 JPEG 与等比缩小

**Files:**
- Modify: `Sources/CutPic/Exporter.swift`
- Test: `Tests/CutPicTests/ExporterTests.swift`

- [ ] **Step 1: 加 JPEG 导出失败测试**

在 `Tests/CutPicTests/ExporterTests.swift` 的 `struct ExporterTests {` 内追加:

```swift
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
```

- [ ] **Step 2: 跑测试确认编译失败**

Run: `swift test --filter Exporter`
Expected: 编译失败 —— `export` 没有 `format:` 等参数。

- [ ] **Step 3: 改造 Exporter(枚举 + writeImage + resized + 透传)**

把 `Sources/CutPic/Exporter.swift` 整体替换为:

```swift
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
```

- [ ] **Step 4: 跑测试确认通过**

Run: `swift test --filter Exporter`
Expected: PASS —— 含原 3 个用例 + 新 `exportJPEG`。原用例不传新参数,走 `.png` 默认,扩展名仍 `.png`。

- [ ] **Step 5: 加缩小 + 不放大测试**

在 `ExporterTests` 内追加两个用例:

```swift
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
```

- [ ] **Step 6: 跑测试确认通过**

Run: `swift test --filter Exporter`
Expected: PASS —— 全部 6 个用例。

- [ ] **Step 7: 提交**

```bash
git add Sources/CutPic/Exporter.swift Tests/CutPicTests/ExporterTests.swift
git commit -m "feat: Exporter 支持 JPEG 输出与等比限宽缩小"
```

---

## Task 2: AppState 导出设置与透传

**Files:**
- Modify: `Sources/CutPic/AppState.swift`(属性区 + `triggerExport`)
- Test: `Tests/CutPicTests/AppStateExportSettingsTests.swift`(新建)

- [ ] **Step 1: 写 effectiveMaxWidth 测试**

新建 `Tests/CutPicTests/AppStateExportSettingsTests.swift`:

```swift
import Testing
@testable import CutPic

@MainActor
struct AppStateExportSettingsTests {

    @Test("默认导出设置")
    func defaults() {
        let s = AppState()
        #expect(s.exportFormat == .jpeg)
        #expect(s.exportJpegQuality == 0.8)
        #expect(s.exportLimitWidth == true)
        #expect(s.exportMaxWidth == 1080)
    }

    @Test("限宽开启 → effectiveMaxWidth = 设定值")
    func limitOn() {
        let s = AppState()
        s.exportLimitWidth = true
        s.exportMaxWidth = 900
        #expect(s.effectiveMaxWidth == 900)
    }

    @Test("限宽关闭 → effectiveMaxWidth = nil")
    func limitOff() {
        let s = AppState()
        s.exportLimitWidth = false
        #expect(s.effectiveMaxWidth == nil)
    }
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `swift test --filter AppStateExportSettings`
Expected: 编译失败 —— `exportFormat` 等属性不存在。

- [ ] **Step 3: 加属性 + 计算属性**

在 `Sources/CutPic/AppState.swift` 的 `var exportCompleteMessage: String?`(第 58 行)之后插入:

```swift

    // 导出设置(会话内有效, 不持久化)
    var exportFormat: ExportFormat = .jpeg
    var exportJpegQuality: Double = 0.8
    var exportLimitWidth: Bool = true
    var exportMaxWidth: Int = 1080

    var effectiveMaxWidth: Int? {
        exportLimitWidth ? exportMaxWidth : nil
    }
```

- [ ] **Step 4: 跑测试确认通过**

Run: `swift test --filter AppStateExportSettings`
Expected: PASS —— 3 个用例。

- [ ] **Step 5: triggerExport 透传设置**

在 `Sources/CutPic/AppState.swift` 的 `triggerExport()` 内,把 do 块里两处导出调用替换。

原:
```swift
            if editMode == .freeform {
                urls = try Exporter.exportSequential(
                    cgImage: cgImage, rects: freeformBoxes, to: dirURL, baseName: "export")
            } else {
                urls = try Exporter.export(
                    cgImage: cgImage, tiles: buildTileExports(), to: dirURL, baseName: "export")
            }
```
改为:
```swift
            if editMode == .freeform {
                urls = try Exporter.exportSequential(
                    cgImage: cgImage, rects: freeformBoxes, to: dirURL, baseName: "export",
                    format: exportFormat, quality: exportJpegQuality, maxWidth: effectiveMaxWidth)
            } else {
                urls = try Exporter.export(
                    cgImage: cgImage, tiles: buildTileExports(), to: dirURL, baseName: "export",
                    format: exportFormat, quality: exportJpegQuality, maxWidth: effectiveMaxWidth)
            }
```

- [ ] **Step 6: 跑全量测试确认通过**

Run: `swift test`
Expected: PASS —— 全部用例(含 Exporter、AppState、Freeform、Grid)。

- [ ] **Step 7: 提交**

```bash
git add Sources/CutPic/AppState.swift Tests/CutPicTests/AppStateExportSettingsTests.swift
git commit -m "feat: AppState 导出设置(格式/质量/限宽)并透传 Exporter"
```

---

## Task 3: ParameterPanel 导出控件

**Files:**
- Modify: `Sources/CutPic/ParameterPanel.swift`(导出按钮区 + 私有绑定)

> 说明: SwiftUI 视图无单元测试。本任务验证 = 编译通过 + 运行手测。

- [ ] **Step 1: 在导出按钮上方加控件**

在 `Sources/CutPic/ParameterPanel.swift` 中,定位 `Divider()`(第 152 行)与「导出按钮」注释之间,插入导出设置控件。把这段:

```swift
                Divider()

                // 导出按钮
                Button {
                    appState.triggerExport()
                } label: {
                    Label("导出 PNG", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
```
替换为:
```swift
                Divider()

                // 导出设置
                GroupBox("导出设置") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("格式", selection: $appState.exportFormat) {
                            Text("PNG").tag(ExportFormat.png)
                            Text("JPEG").tag(ExportFormat.jpeg)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        if appState.exportFormat == .jpeg {
                            HStack(spacing: 8) {
                                Text("质量")
                                    .frame(width: 28, alignment: .leading)
                                    .font(.callout)
                                Slider(value: $appState.exportJpegQuality, in: 0.1...1.0)
                                Text("\(Int(appState.exportJpegQuality * 100))%")
                                    .font(.callout)
                                    .monospacedDigit()
                                    .frame(width: 40, alignment: .trailing)
                            }
                        }

                        Toggle("限制最大宽度", isOn: $appState.exportLimitWidth)
                            .font(.callout)

                        if appState.exportLimitWidth {
                            labeledControl("宽", value: $appState.exportMaxWidth, range: 1...20000)
                        }
                    }
                }

                // 导出按钮
                Button {
                    appState.triggerExport()
                } label: {
                    Label(appState.exportFormat == .jpeg ? "导出 JPEG" : "导出 PNG",
                          systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
```

- [ ] **Step 2: 编译确认通过**

Run: `swift build`
Expected: Build complete, 无报错。

- [ ] **Step 3: 运行手测**

Run: `swift run CutPic`(或 `make run` / `./build-app.sh` 视项目习惯)
手测清单:
- 导入一张图,切几块。
- 格式切 JPEG → 出现「质量」滑块;切 PNG → 滑块消失。
- 拖质量滑块 → 百分比数字随动。
- 「限制最大宽度」关 → 宽度数字框消失;开 → 出现,默认 1080。
- 按钮文字随格式变「导出 JPEG / 导出 PNG」。
- 点导出 → 选目录 → 输出文件扩展名与格式一致;限宽生效时宽块被缩小。

- [ ] **Step 4: 提交**

```bash
git add Sources/CutPic/ParameterPanel.swift
git commit -m "feat: 导出设置 UI(格式/质量/限宽控件)"
```

---

## Self-Review 结论

- **Spec 覆盖:** 格式(Task1+3)、JPEG 质量(Task1+2+3)、限宽语义/不放大(Task1)、UI(Task3)、文件名扩展(Task1)、不持久化(Task2 注释)、错误回退(Task1 `resized` 回退)、测试矩阵(Task1+2)—— 全覆盖。
- **占位符:** 无。
- **类型一致:** `ExportFormat`(.png/.jpeg)、`export/exportSequential` 新参数名 `format/quality/maxWidth`、AppState `exportFormat/exportJpegQuality/exportLimitWidth/exportMaxWidth/effectiveMaxWidth` —— 跨任务一致。
- **回归:** Exporter 新参数给 PNG 默认值,原 3 个 ExporterTests 不改即过。
