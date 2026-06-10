# Freeform Box Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an independent "freeform box" mode to CutPic where the user draws arbitrary rectangles on the image, edits them (move/resize/delete/numeric), and exports each as a PNG.

**Architecture:** A new pure-geometry unit `FreeformModel` holds all box math (clamp/move/resize/makeRect) and is fully unit-tested. `AppState` gains `editMode`, a `freeformBoxes: [CropRect]` list, and a `selectedBoxIndex`; in freeform mode `cropRects` is fed directly from `freeformBoxes` (bypassing `GridModel`). `PreviewView` branches on `editMode` to render boxes + corner handles and emit semantic drag events; `ParameterPanel` adds a third segment and a numeric box editor; `Exporter` gains sequential `<base>_<n>.png` naming.

**Tech Stack:** Swift 6 / SwiftUI / `@Observable` / swift-testing (`import Testing`, `@Test`, `#expect`). Build: `swift build`. Test: `swift test`.

**Spec:** `docs/superpowers/specs/2026-06-10-freeform-mode-design.md`

---

## File Structure

| File | Responsibility | Change |
|------|----------------|--------|
| `Sources/CutPic/FreeformModel.swift` | Pure box geometry: clamp, move, resize, makeRect | **Create** |
| `Sources/CutPic/Exporter.swift` | Add sequential naming path; DRY the per-rect PNG write | Modify |
| `Sources/CutPic/AppState.swift` | `editMode`, `freeformBoxes`, `selectedBoxIndex`, box ops, export fork | Modify |
| `Sources/CutPic/PreviewView.swift` | Freeform rendering + gesture branch | Modify |
| `Sources/CutPic/ParameterPanel.swift` | 3-segment picker; freeform numeric editor | Modify |
| `Sources/CutPic/ContentView.swift` | Wire new PreviewView params; `.onDeleteCommand` | Modify |
| `Tests/CutPicTests/FreeformModelTests.swift` | Geometry unit tests | **Create** |
| `Tests/CutPicTests/ExporterTests.swift` | Add sequential-naming test | Modify |
| `Tests/CutPicTests/AppStateFreeformTests.swift` | Box add/delete/move state tests | **Create** |

Existing `CropRect` (in `GridParams.swift`) is reused as the box type: `CropRect(x:y:width:height:)`, all `Int`.

---

## Task 1: FreeformModel — pure geometry

**Files:**
- Create: `Sources/CutPic/FreeformModel.swift`
- Test: `Tests/CutPicTests/FreeformModelTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `Tests/CutPicTests/FreeformModelTests.swift`:

```swift
import Testing
import CoreGraphics
@testable import CutPic

struct FreeformModelTests {

    @Test("clamp: 越左边界归零, 越右边界卡住")
    func clampBounds() {
        let a = FreeformModel.clamp(CropRect(x: -10, y: 5, width: 40, height: 30),
                                    imageWidth: 100, imageHeight: 80)
        #expect(a == CropRect(x: 0, y: 5, width: 40, height: 30))

        let b = FreeformModel.clamp(CropRect(x: 90, y: 5, width: 40, height: 30),
                                    imageWidth: 100, imageHeight: 80)
        #expect(b == CropRect(x: 60, y: 5, width: 40, height: 30))  // x = min(90, 100-40)
    }

    @Test("move: 平移并贴边停住, 不改宽高")
    func moveClamped() {
        let a = FreeformModel.move(CropRect(x: 10, y: 10, width: 40, height: 30),
                                   dx: 5, dy: 5, imageWidth: 100, imageHeight: 80)
        #expect(a == CropRect(x: 15, y: 15, width: 40, height: 30))

        let b = FreeformModel.move(CropRect(x: 70, y: 10, width: 40, height: 30),
                                   dx: 20, dy: 0, imageWidth: 100, imageHeight: 80)
        #expect(b == CropRect(x: 60, y: 10, width: 40, height: 30))  // x clamps to 100-40
    }

    @Test("resize 右下角: 对角(左上)固定")
    func resizeBottomRight() {
        let r = FreeformModel.resize(CropRect(x: 10, y: 10, width: 40, height: 30),
                                     corner: .bottomRight, dx: 10, dy: 10,
                                     imageWidth: 1000, imageHeight: 1000)
        #expect(r == CropRect(x: 10, y: 10, width: 50, height: 40))
    }

    @Test("resize 缩到最小: 卡 minSize")
    func resizeMin() {
        let r = FreeformModel.resize(CropRect(x: 10, y: 10, width: 40, height: 30),
                                     corner: .bottomRight, dx: -40, dy: -40,
                                     imageWidth: 1000, imageHeight: 1000)
        #expect(r.width == FreeformModel.minSize)
        #expect(r.height == FreeformModel.minSize)
        #expect(r.x == 10 && r.y == 10)
    }

    @Test("makeRect: 过小丢弃, 正常有效")
    func makeRectDiscard() {
        #expect(FreeformModel.makeRect(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 5, y: 5),
                                       imageWidth: 100, imageHeight: 100) == nil)
        let r = FreeformModel.makeRect(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 20, y: 20),
                                       imageWidth: 100, imageHeight: 100)
        #expect(r == CropRect(x: 0, y: 0, width: 20, height: 20))
    }

    @Test("makeRect: 反向拖拽仍得正向矩形")
    func makeRectReversed() {
        let r = FreeformModel.makeRect(from: CGPoint(x: 30, y: 30), to: CGPoint(x: 5, y: 5),
                                       imageWidth: 100, imageHeight: 100)
        #expect(r == CropRect(x: 5, y: 5, width: 25, height: 25))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test --filter FreeformModelTests`
Expected: FAIL — compile error "cannot find 'FreeformModel' in scope".

- [ ] **Step 3: Implement FreeformModel**

Create `Sources/CutPic/FreeformModel.swift`:

```swift
import Foundation
import CoreGraphics

enum Corner {
    case topLeft, topRight, bottomLeft, bottomRight
}

/// 自由框的纯几何运算 — 无 UI 依赖, 全部可独测。
enum FreeformModel {
    static let minSize = 8

    /// 把矩形限制在 [0,W]×[0,H] 内; 宽高至少 minSize 且不超过图像。
    static func clamp(_ rect: CropRect, imageWidth: Int, imageHeight: Int) -> CropRect {
        let w = min(max(minSize, rect.width), imageWidth)
        let h = min(max(minSize, rect.height), imageHeight)
        let x = max(0, min(rect.x, imageWidth - w))
        let y = max(0, min(rect.y, imageHeight - h))
        return CropRect(x: x, y: y, width: w, height: h)
    }

    /// 平移; 宽高不变, 位置贴边即停。
    static func move(_ rect: CropRect, dx: Int, dy: Int, imageWidth: Int, imageHeight: Int) -> CropRect {
        let x = max(0, min(rect.x + dx, imageWidth - rect.width))
        let y = max(0, min(rect.y + dy, imageHeight - rect.height))
        return CropRect(x: x, y: y, width: rect.width, height: rect.height)
    }

    /// 拖某角, 对角点固定; 宽高不小于 minSize; 边界 clamp。
    static func resize(_ rect: CropRect, corner: Corner, dx: Int, dy: Int,
                       imageWidth: Int, imageHeight: Int) -> CropRect {
        var left = rect.x
        var top = rect.y
        var right = rect.x + rect.width
        var bottom = rect.y + rect.height

        switch corner {
        case .topLeft:     left += dx;  top += dy
        case .topRight:    right += dx; top += dy
        case .bottomLeft:  left += dx;  bottom += dy
        case .bottomRight: right += dx; bottom += dy
        }

        // 边界 clamp
        left = max(0, min(left, imageWidth))
        right = max(0, min(right, imageWidth))
        top = max(0, min(top, imageHeight))
        bottom = max(0, min(bottom, imageHeight))

        // 最小尺寸: 推回被拖动的那条边
        if right - left < minSize {
            switch corner {
            case .topLeft, .bottomLeft:   left = max(0, right - minSize)
            case .topRight, .bottomRight: right = min(imageWidth, left + minSize)
            }
        }
        if bottom - top < minSize {
            switch corner {
            case .topLeft, .topRight:       top = max(0, bottom - minSize)
            case .bottomLeft, .bottomRight: bottom = min(imageHeight, top + minSize)
            }
        }

        return CropRect(x: left, y: top,
                        width: max(minSize, right - left),
                        height: max(minSize, bottom - top))
    }

    /// 两个拖拽端点 → 规范化矩形 (处理反向拖拽); 面积过小返回 nil。
    static func makeRect(from a: CGPoint, to b: CGPoint,
                         imageWidth: Int, imageHeight: Int) -> CropRect? {
        let x0 = Int(min(a.x, b.x).rounded())
        let y0 = Int(min(a.y, b.y).rounded())
        let x1 = Int(max(a.x, b.x).rounded())
        let y1 = Int(max(a.y, b.y).rounded())
        let w = x1 - x0
        let h = y1 - y0
        if w < minSize || h < minSize { return nil }
        return clamp(CropRect(x: x0, y: y0, width: w, height: h),
                     imageWidth: imageWidth, imageHeight: imageHeight)
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter FreeformModelTests`
Expected: PASS — 6 tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/CutPic/FreeformModel.swift Tests/CutPicTests/FreeformModelTests.swift
git commit -m "feat: FreeformModel — pure box geometry (clamp/move/resize/makeRect)"
```

---

## Task 2: Exporter — sequential naming

**Files:**
- Modify: `Sources/CutPic/Exporter.swift`
- Test: `Tests/CutPicTests/ExporterTests.swift`

- [ ] **Step 1: Write the failing test**

Append to `Tests/CutPicTests/ExporterTests.swift` (inside the `struct ExporterTests { ... }`):

```swift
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ExporterTests`
Expected: FAIL — "type 'Exporter' has no member 'exportSequential'".

- [ ] **Step 3: Implement sequential export + DRY the write**

In `Sources/CutPic/Exporter.swift`, replace the body of `export(cgImage:tiles:to:baseName:)` to use a shared private helper, and add `exportSequential`. Replace the existing `export` method (lines 29-68) with:

```swift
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
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter ExporterTests`
Expected: PASS — all 3 ExporterTests pass (existing 2 + new 1).

- [ ] **Step 5: Commit**

```bash
git add Sources/CutPic/Exporter.swift Tests/CutPicTests/ExporterTests.swift
git commit -m "feat: Exporter.exportSequential for freeform box naming"
```

---

## Task 3: AppState — freeform state, ops, export fork

**Files:**
- Modify: `Sources/CutPic/AppState.swift`
- Test: `Tests/CutPicTests/AppStateFreeformTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `Tests/CutPicTests/AppStateFreeformTests.swift`:

```swift
import Testing
import CoreGraphics
@testable import CutPic

@MainActor
struct AppStateFreeformTests {

    private func stateWithImage(_ w: Int, _ h: Int) -> AppState {
        let s = AppState()
        s.cgImage = createTestImage(width: w, height: h)
        s.imageWidth = w
        s.imageHeight = h
        return s
    }

    @Test("拖画新框: 加入 freeformBoxes 并选中, cropRects 同步")
    func addBox() {
        let s = stateWithImage(200, 200)
        s.setEditMode(.freeform)
        s.addFreeformBox(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 60, y: 50))
        #expect(s.freeformBoxes == [CropRect(x: 10, y: 10, width: 50, height: 40)])
        #expect(s.selectedBoxIndex == 0)
        #expect(s.cropRects == s.freeformBoxes)
    }

    @Test("过小的框丢弃")
    func tinyBoxDiscarded() {
        let s = stateWithImage(200, 200)
        s.setEditMode(.freeform)
        s.addFreeformBox(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 13, y: 13))
        #expect(s.freeformBoxes.isEmpty)
        #expect(s.selectedBoxIndex == nil)
    }

    @Test("删除选中框")
    func deleteBox() {
        let s = stateWithImage(200, 200)
        s.setEditMode(.freeform)
        s.addFreeformBox(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 40, y: 40))
        s.deleteSelectedBox()
        #expect(s.freeformBoxes.isEmpty)
        #expect(s.selectedBoxIndex == nil)
        #expect(s.cropRects.isEmpty)
    }

    @Test("移动选中框")
    func moveBox() {
        let s = stateWithImage(200, 200)
        s.setEditMode(.freeform)
        s.addFreeformBox(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 50, y: 50))
        s.moveSelectedBox(dx: 5, dy: 7)
        #expect(s.freeformBoxes[0] == CropRect(x: 15, y: 17, width: 40, height: 40))
    }

    @Test("切到 grid 再切回, 框保留")
    func boxesSurviveModeSwitch() {
        let s = stateWithImage(200, 200)
        s.setEditMode(.freeform)
        s.addFreeformBox(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 40, y: 40))
        s.setEditMode(.grid)
        #expect(s.selectedBoxIndex == nil)
        s.setEditMode(.freeform)
        #expect(s.freeformBoxes.count == 1)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test --filter AppStateFreeformTests`
Expected: FAIL — "value of type 'AppState' has no member 'setEditMode'".

- [ ] **Step 3: Add freeform state and ops to AppState**

In `Sources/CutPic/AppState.swift`, add the nested enum and fields near the top of the class (after `var isCustomMode: Bool = false`):

```swift
    enum EditMode { case grid, freeform }
    var editMode: EditMode = .grid
    var freeformBoxes: [CropRect] = []
    var selectedBoxIndex: Int? = nil
```

Add these methods inside the class (e.g. after `updateCropRects()`):

```swift
    // MARK: - 模式切换

    func setEditMode(_ mode: EditMode) {
        editMode = mode
        selectedBoxIndex = nil
        refreshRects()
    }

    /// 按当前模式刷新 cropRects: grid 走 GridModel, freeform 直接用 freeformBoxes。
    private func refreshRects() {
        if editMode == .freeform {
            cropRects = freeformBoxes
            validationError = nil
        } else {
            updateCropRects()
        }
    }

    // MARK: - 自由框操作

    func addFreeformBox(from start: CGPoint, to end: CGPoint) {
        guard cgImage != nil, imageWidth > 0, imageHeight > 0 else { return }
        guard let rect = FreeformModel.makeRect(from: start, to: end,
                                                imageWidth: imageWidth, imageHeight: imageHeight) else { return }
        freeformBoxes.append(rect)
        selectedBoxIndex = freeformBoxes.count - 1
        cropRects = freeformBoxes
    }

    func selectFreeformBox(at index: Int?) {
        selectedBoxIndex = index
    }

    func moveSelectedBox(dx: Int, dy: Int) {
        guard let i = selectedBoxIndex, freeformBoxes.indices.contains(i) else { return }
        freeformBoxes[i] = FreeformModel.move(freeformBoxes[i], dx: dx, dy: dy,
                                              imageWidth: imageWidth, imageHeight: imageHeight)
        cropRects = freeformBoxes
    }

    func resizeSelectedBox(corner: Corner, dx: Int, dy: Int) {
        guard let i = selectedBoxIndex, freeformBoxes.indices.contains(i) else { return }
        freeformBoxes[i] = FreeformModel.resize(freeformBoxes[i], corner: corner, dx: dx, dy: dy,
                                                imageWidth: imageWidth, imageHeight: imageHeight)
        cropRects = freeformBoxes
    }

    func deleteSelectedBox() {
        guard editMode == .freeform, let i = selectedBoxIndex,
              freeformBoxes.indices.contains(i) else { return }
        freeformBoxes.remove(at: i)
        selectedBoxIndex = nil
        cropRects = freeformBoxes
    }

    /// 数值面板改框 → clamp 后写回。
    func updateSelectedBox(_ rect: CropRect) {
        guard let i = selectedBoxIndex, freeformBoxes.indices.contains(i) else { return }
        freeformBoxes[i] = FreeformModel.clamp(rect, imageWidth: imageWidth, imageHeight: imageHeight)
        cropRects = freeformBoxes
    }
```

- [ ] **Step 4: Make `loadImage` reset freeform and respect mode**

In `loadImage(from:)`, in the success branch, replace the existing `isCustomMode = false` / `updateCropRects()` lines with freeform-aware reset:

Find:
```swift
            imageHeight = result.height
            isCustomMode = false
            updateCropRects()
```
Replace with:
```swift
            imageHeight = result.height
            isCustomMode = false
            freeformBoxes = []
            selectedBoxIndex = nil
            refreshRects()
```

- [ ] **Step 5: Fork `triggerExport` by mode**

In `triggerExport()`, replace the opening guard and the export call. Find:
```swift
    func triggerExport() {
        updateCropRects()  // 确保 cropRects 是最新的
        guard let cgImage, !cropRects.isEmpty else { return }
```
Replace with:
```swift
    func triggerExport() {
        if editMode == .grid { updateCropRects() }  // grid 模式确保最新
        guard let cgImage, !cropRects.isEmpty else { return }
```

Then find the `do { ... }` export block:
```swift
        let tiles = buildTileExports()

        do {
            let urls = try Exporter.export(
                cgImage: cgImage,
                tiles: tiles,
                to: dirURL,
                baseName: "export"
            )
            exportCompleteMessage = "已导出 \(urls.count) 块到 \(dirURL.path)"
            NSWorkspace.shared.open(dirURL)
        } catch {
            errorMessage = error.localizedDescription
        }
```
Replace with:
```swift
        do {
            let urls: [URL]
            if editMode == .freeform {
                urls = try Exporter.exportSequential(
                    cgImage: cgImage, rects: freeformBoxes, to: dirURL, baseName: "export")
            } else {
                urls = try Exporter.export(
                    cgImage: cgImage, tiles: buildTileExports(), to: dirURL, baseName: "export")
            }
            exportCompleteMessage = "已导出 \(urls.count) 块到 \(dirURL.path)"
            NSWorkspace.shared.open(dirURL)
        } catch {
            errorMessage = error.localizedDescription
        }
```

- [ ] **Step 6: Run tests to verify they pass**

Run: `swift test --filter AppStateFreeformTests`
Expected: PASS — 5 tests pass.

Then run the full suite to confirm no regression:
Run: `swift test`
Expected: PASS — all suites green (FreeformModel 6, Exporter 3, GridModel 3, AppStateFreeform 5).

- [ ] **Step 7: Commit**

```bash
git add Sources/CutPic/AppState.swift Tests/CutPicTests/AppStateFreeformTests.swift
git commit -m "feat: AppState freeform box state, ops, and export fork"
```

---

## Task 4: PreviewView — freeform rendering + gestures

**Files:**
- Modify: `Sources/CutPic/PreviewView.swift`

This is a view; verification is build + manual run (no unit test).

- [ ] **Step 1: Add new inputs to PreviewView**

After the existing `var onLineDrag: ((DragTarget, CGFloat) -> Void)?` property, add:

```swift
    let editMode: AppState.EditMode
    let selectedBoxIndex: Int?
    var onBoxDraw: ((CGPoint, CGPoint) -> Void)?      // 图像坐标 起点,终点
    var onBoxSelect: ((Int?) -> Void)?
    var onBoxMove: ((Int, Int) -> Void)?               // dx,dy 图像像素
    var onBoxResize: ((Corner, Int, Int) -> Void)?
```

Add freeform gesture state after the existing `@State private var candidates...`:

```swift
    enum FFDrag: Equatable { case none, drawing, moving, resizing(Corner) }
    @State private var ffDrag: FFDrag = .none
    @State private var ffStartImage: CGPoint = .zero
    @State private var ffLastImage: CGPoint = .zero
    @State private var ffCurrentImage: CGPoint = .zero
    private let handleSize: CGFloat = 10
```

- [ ] **Step 2: Branch the Canvas drawing on editMode**

In `body`, the `Canvas { context, size in ... }` currently draws the image then `for line in makeGridLines(...)`. Replace the grid-line loop with a mode branch. Find:

```swift
                    for line in makeGridLines(transform: t) {
                        var path = Path()
                        path.move(to: line.start)
                        path.addLine(to: line.end)
                        let color: Color = line.isMargin ? .orange : .blue
                        let lw: CGFloat = line.isMargin ? marginLineWidth : innerLineWidth
                        context.stroke(path, with: .color(color), lineWidth: lw)
                    }
```
Replace with:
```swift
                    if editMode == .freeform {
                        drawFreeform(context: &context, transform: t)
                    } else {
                        for line in makeGridLines(transform: t) {
                            var path = Path()
                            path.move(to: line.start)
                            path.addLine(to: line.end)
                            let color: Color = line.isMargin ? .orange : .blue
                            let lw: CGFloat = line.isMargin ? marginLineWidth : innerLineWidth
                            context.stroke(path, with: .color(color), lineWidth: lw)
                        }
                    }
```

- [ ] **Step 3: Branch the gesture on editMode**

Replace the `.gesture(...)` modifier on the `ZStack` with a branch. Find:
```swift
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        handleDrag(value, canvasSize: canvasSize)
                    }
                    .onEnded { _ in
                        activeTarget = nil
                        lastDragDelta = 0
                        candidates = []
                    }
            )
```
Replace with:
```swift
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        if editMode == .freeform {
                            handleFreeformDrag(value, canvasSize: canvasSize)
                        } else {
                            handleDrag(value, canvasSize: canvasSize)
                        }
                    }
                    .onEnded { value in
                        if editMode == .freeform {
                            endFreeformDrag(value, canvasSize: canvasSize)
                        } else {
                            activeTarget = nil
                            lastDragDelta = 0
                            candidates = []
                        }
                    }
            )
```

- [ ] **Step 4: Add freeform helpers**

Add these methods to `PreviewView` (e.g. before the closing brace, after `distToLine`):

```swift
    // MARK: - 自由框: 坐标换算

    private func toImage(_ p: CGPoint, transform t: (scale: CGFloat, ox: CGFloat, oy: CGFloat)) -> CGPoint {
        CGPoint(x: (p.x - t.ox) / t.scale, y: (p.y - t.oy) / t.scale)
    }

    private func toCanvas(_ p: CGPoint, transform t: (scale: CGFloat, ox: CGFloat, oy: CGFloat)) -> CGPoint {
        CGPoint(x: t.ox + p.x * t.scale, y: t.oy + p.y * t.scale)
    }

    private func corners(of rect: CropRect) -> [(Corner, CGPoint)] {
        [(.topLeft,     CGPoint(x: rect.x, y: rect.y)),
         (.topRight,    CGPoint(x: rect.x + rect.width, y: rect.y)),
         (.bottomLeft,  CGPoint(x: rect.x, y: rect.y + rect.height)),
         (.bottomRight, CGPoint(x: rect.x + rect.width, y: rect.y + rect.height))]
    }

    // MARK: - 自由框: 绘制

    private func drawFreeform(context: inout GraphicsContext, transform t: (scale: CGFloat, ox: CGFloat, oy: CGFloat)) {
        for (i, box) in cropRects.enumerated() {
            let origin = toCanvas(CGPoint(x: box.x, y: box.y), transform: t)
            let rect = CGRect(x: origin.x, y: origin.y,
                              width: CGFloat(box.width) * t.scale,
                              height: CGFloat(box.height) * t.scale)
            let isSel = (i == selectedBoxIndex)
            context.stroke(Path(rect), with: .color(isSel ? .orange : .blue),
                           lineWidth: isSel ? 2.5 : 1.5)
            if isSel {
                for (_, cp) in corners(of: box) {
                    let c = toCanvas(cp, transform: t)
                    let hr = CGRect(x: c.x - handleSize / 2, y: c.y - handleSize / 2,
                                    width: handleSize, height: handleSize)
                    context.fill(Path(hr), with: .color(.orange))
                }
            }
        }
        // 正在拖画的虚线框
        if ffDrag == .drawing {
            let a = toCanvas(ffStartImage, transform: t)
            let b = toCanvas(ffCurrentImage, transform: t)
            let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                              width: abs(b.x - a.x), height: abs(b.y - a.y))
            context.stroke(Path(rect), with: .color(.orange),
                           style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
        }
    }

    // MARK: - 自由框: 手势

    private func handleFreeformDrag(_ value: DragGesture.Value, canvasSize: CGSize) {
        guard cgImage != nil, imageWidth > 0, imageHeight > 0 else { return }
        let t = makeTransform(canvasSize: canvasSize)
        let img = toImage(value.location, transform: t)

        if ffDrag == .none {
            // 1. 选中框的角手柄?
            if let i = selectedBoxIndex, cropRects.indices.contains(i) {
                for (corner, cp) in corners(of: cropRects[i]) {
                    let c = toCanvas(cp, transform: t)
                    if hypot(value.startLocation.x - c.x, value.startLocation.y - c.y) <= handleSize {
                        ffDrag = .resizing(corner)
                        ffLastImage = img
                        return
                    }
                }
            }
            // 2. 命中某框内部? (倒序 = 取最上层)
            let startImg = toImage(value.startLocation, transform: t)
            if let hit = boxIndex(at: startImg) {
                onBoxSelect?(hit)
                ffDrag = .moving
                ffLastImage = img
                return
            }
            // 3. 空白 → 画新框
            onBoxSelect?(nil)
            ffDrag = .drawing
            ffStartImage = startImg
            ffCurrentImage = img
            return
        }

        switch ffDrag {
        case .drawing:
            ffCurrentImage = img
        case .moving:
            let dx = Int((img.x - ffLastImage.x).rounded())
            let dy = Int((img.y - ffLastImage.y).rounded())
            if dx != 0 || dy != 0 { onBoxMove?(dx, dy); ffLastImage = img }
        case .resizing(let corner):
            let dx = Int((img.x - ffLastImage.x).rounded())
            let dy = Int((img.y - ffLastImage.y).rounded())
            if dx != 0 || dy != 0 { onBoxResize?(corner, dx, dy); ffLastImage = img }
        case .none:
            break
        }
    }

    private func endFreeformDrag(_ value: DragGesture.Value, canvasSize: CGSize) {
        if ffDrag == .drawing {
            let t = makeTransform(canvasSize: canvasSize)
            onBoxDraw?(ffStartImage, toImage(value.location, transform: t))
        }
        ffDrag = .none
    }

    /// 命中测试: 返回包含该图像坐标点的最上层框下标。
    private func boxIndex(at imagePoint: CGPoint) -> Int? {
        for i in cropRects.indices.reversed() {
            let b = cropRects[i]
            if imagePoint.x >= CGFloat(b.x), imagePoint.x <= CGFloat(b.x + b.width),
               imagePoint.y >= CGFloat(b.y), imagePoint.y <= CGFloat(b.y + b.height) {
                return i
            }
        }
        return nil
    }
```

- [ ] **Step 5: Build to verify it compiles**

Run: `swift build`
Expected: FAIL — `ContentView.swift` does not yet pass `editMode`/`selectedBoxIndex` to `PreviewView` (missing argument). This is fixed in Task 6. To verify Task 4 in isolation, instead temporarily check only the file compiles by completing Task 6 next.

> Note: Tasks 4, 5, 6 together form one buildable unit (PreviewView and ParameterPanel gain required initializer args that ContentView must supply). Build green is expected only after Task 6. Do not commit Task 4 alone.

---

## Task 5: ParameterPanel — 3-segment picker + numeric editor

**Files:**
- Modify: `Sources/CutPic/ParameterPanel.swift`

- [ ] **Step 1: Extend the mode Picker to 3 segments**

In the `GroupBox("网格模式")`, the `Picker("模式", selection: $modeType)` currently has two `.tag(0)/.tag(1)` options and an `.onChange`. Replace the Picker's content and `.onChange`/`.onAppear` block. Find:

```swift
                    Picker("模式", selection: $modeType) {
                        Text("N × M 行列").tag(0)
                        Text("像素尺寸").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .onChange(of: modeType) { _, newType in
                        if newType == 0 {
                            appState.params.mode = .rowCol(rows: appState.savedRowColRows, cols: appState.savedRowColCols)
                        } else {
                            appState.params.mode = .pixelSize(tileW: appState.savedPixelTileW, tileH: appState.savedPixelTileH)
                        }
                    }
                    .onAppear {
                        modeType = appState.currentModeType
                    }
```
Replace with:
```swift
                    Picker("模式", selection: $modeType) {
                        Text("N × M 行列").tag(0)
                        Text("像素尺寸").tag(1)
                        Text("自由框").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .onChange(of: modeType) { _, newType in
                        switch newType {
                        case 0:
                            appState.setEditMode(.grid)
                            appState.params.mode = .rowCol(rows: appState.savedRowColRows, cols: appState.savedRowColCols)
                        case 1:
                            appState.setEditMode(.grid)
                            appState.params.mode = .pixelSize(tileW: appState.savedPixelTileW, tileH: appState.savedPixelTileH)
                        default:
                            appState.setEditMode(.freeform)
                        }
                    }
                    .onAppear {
                        modeType = appState.editMode == .freeform ? 2 : appState.currentModeType
                    }
```

- [ ] **Step 2: Show grid controls only in grid mode; add freeform editor**

The `switch appState.params.mode { case .rowCol: ... case .pixelSize: ... }` block (the 行/列 and 块宽/块高 controls) and the `GroupBox("间隙")` and `GroupBox("显示")` should only appear in grid mode. Wrap them.

Find the row/col switch block inside `GroupBox("网格模式")`:
```swift
                    switch appState.params.mode {
                    case .rowCol:
                        HStack {
                            labeledControl("行", value: rowsBinding, range: 1...50)
                            labeledControl("列", value: colsBinding, range: 1...50)
                        }
                    case .pixelSize:
                        HStack {
                            labeledControl("块宽", value: tileWBinding, range: 1...10000)
                            labeledControl("块高", value: tileHBinding, range: 1...10000)
                        }
                    }
```
Wrap it:
```swift
                    if appState.editMode == .grid {
                        switch appState.params.mode {
                        case .rowCol:
                            HStack {
                                labeledControl("行", value: rowsBinding, range: 1...50)
                                labeledControl("列", value: colsBinding, range: 1...50)
                            }
                        case .pixelSize:
                            HStack {
                                labeledControl("块宽", value: tileWBinding, range: 1...10000)
                                labeledControl("块高", value: tileHBinding, range: 1...10000)
                            }
                        }
                    }
```

Wrap the `GroupBox("间隙")` and `GroupBox("显示")` together in `if appState.editMode == .grid { ... }`. Find the line `// 间隙参数` and its `GroupBox("间隙") { ... }` plus the following `// 显示` `GroupBox("显示") { ... }`, and wrap both in:
```swift
                if appState.editMode == .grid {
                    // 间隙参数
                    GroupBox("间隙") { /* …unchanged… */ }
                    // 显示
                    GroupBox("显示") { /* …unchanged… */ }
                }
```

After that `if` block, add the freeform editor:
```swift
                if appState.editMode == .freeform {
                    GroupBox("自由框") {
                        if let i = appState.selectedBoxIndex, appState.freeformBoxes.indices.contains(i) {
                            HStack {
                                labeledControl("X", value: boxXBinding, range: 0...100000)
                                labeledControl("Y", value: boxYBinding, range: 0...100000)
                            }
                            HStack {
                                labeledControl("宽", value: boxWBinding, range: 8...100000)
                                labeledControl("高", value: boxHBinding, range: 8...100000)
                            }
                            Button("删除此框") { appState.deleteSelectedBox() }
                                .padding(.top, 4)
                        } else {
                            Text("在图上拖出一个框,或点选已有框")
                                .font(.callout)
                                .foregroundColor(.secondary)
                        }
                        Text("共 \(appState.freeformBoxes.count) 个框")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
```

- [ ] **Step 3: Add the box numeric bindings**

Add these computed bindings to `ParameterPanel` (next to `rowsBinding` etc.):

```swift
    // 自由框选中框的数值绑定
    private func selectedBox() -> CropRect? {
        guard let i = appState.selectedBoxIndex, appState.freeformBoxes.indices.contains(i) else { return nil }
        return appState.freeformBoxes[i]
    }

    private var boxXBinding: Binding<Int> {
        Binding(get: { selectedBox()?.x ?? 0 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: v, y: b.y, width: b.width, height: b.height)) } })
    }
    private var boxYBinding: Binding<Int> {
        Binding(get: { selectedBox()?.y ?? 0 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: b.x, y: v, width: b.width, height: b.height)) } })
    }
    private var boxWBinding: Binding<Int> {
        Binding(get: { selectedBox()?.width ?? 8 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: b.x, y: b.y, width: v, height: b.height)) } })
    }
    private var boxHBinding: Binding<Int> {
        Binding(get: { selectedBox()?.height ?? 8 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: b.x, y: b.y, width: b.width, height: v)) } })
    }
```

> Build is expected to remain red until Task 6 wires ContentView. Do not commit alone.

---

## Task 6: ContentView — wire inputs + Delete key; build + run

**Files:**
- Modify: `Sources/CutPic/ContentView.swift`

- [ ] **Step 1: Pass new params to PreviewView**

In `ContentView.body`, the `PreviewView(...)` call passes `cgImage … onLineDrag`. Add the freeform inputs. Find the closing of the PreviewView init:
```swift
                marginLineWidth: appState.marginLineWidth,
                innerLineWidth: appState.innerLineWidth,
                onLineDrag: { target, delta in
                    appState.handleLineDrag(target, delta)
                }
            )
```
Replace with:
```swift
                marginLineWidth: appState.marginLineWidth,
                innerLineWidth: appState.innerLineWidth,
                onLineDrag: { target, delta in
                    appState.handleLineDrag(target, delta)
                },
                editMode: appState.editMode,
                selectedBoxIndex: appState.selectedBoxIndex,
                onBoxDraw: { start, end in appState.addFreeformBox(from: start, to: end) },
                onBoxSelect: { idx in appState.selectFreeformBox(at: idx) },
                onBoxMove: { dx, dy in appState.moveSelectedBox(dx: dx, dy: dy) },
                onBoxResize: { corner, dx, dy in appState.resizeSelectedBox(corner: corner, dx: dx, dy: dy) }
            )
```

> Swift requires arguments in declaration order. `editMode` and `selectedBoxIndex` are declared (Task 4) immediately after `onLineDrag`, followed by the four closures — matching the order above. If the compiler complains about argument order, reorder to match the `PreviewView` property declarations.

- [ ] **Step 2: Add Delete-key handling**

On the `HSplitView { ... }` (the outer container), add `.onDeleteCommand` after the existing `.frame(minWidth: 800, minHeight: 500)`:

Find:
```swift
        .frame(minWidth: 800, minHeight: 500)
        .toolbar {
```
Replace with:
```swift
        .frame(minWidth: 800, minHeight: 500)
        .onDeleteCommand { appState.deleteSelectedBox() }
        .toolbar {
```

(`deleteSelectedBox` is a no-op unless `editMode == .freeform` with a selection, so this is safe in grid mode.)

- [ ] **Step 3: Build the whole app**

Run: `swift build`
Expected: PASS — "Build complete!".

- [ ] **Step 4: Run the full test suite**

Run: `swift test`
Expected: PASS — all suites green (FreeformModel 6, Exporter 3, GridModel 3, AppStateFreeform 5).

- [ ] **Step 5: Manual smoke test**

Run:
```bash
bash build-app.sh
```
Expected: the app launches. Verify by hand:
1. Import an image (drag in or ⌘O).
2. Switch the mode segment to **自由框** — grid/margin controls disappear, "自由框" panel shows the prompt text.
3. Drag on the image → a new box appears and is selected (orange + 4 corner handles).
4. Drag inside the box → it moves; drag a corner handle → it resizes; values update in the panel.
5. Edit X/Y/宽/高 fields → box updates on canvas.
6. Select a box, press **Delete** → box removed.
7. Draw 2–3 boxes, click **导出 PNG**, pick a folder → `export_1.png`, `export_2.png`, … written; Finder opens.
8. Switch back to **N × M 行列** → grid returns, boxes preserved when switching back to 自由框.

- [ ] **Step 6: Commit**

```bash
git add Sources/CutPic/PreviewView.swift Sources/CutPic/ParameterPanel.swift Sources/CutPic/ContentView.swift
git commit -m "feat: freeform box mode UI — canvas draw/move/resize, numeric editor, Delete key"
```

---

## Self-Review

**Spec coverage:**

| Spec section | Task |
|--------------|------|
| §3 数据模型 (editMode/freeformBoxes/selectedBoxIndex, cropRects 分叉) | Task 3 |
| §4 Canvas 交互 (画/选/移/缩/删 + 命中优先级) | Task 4 |
| §5 FreeformModel 接口 (clamp/move/resize/makeRect/minSize/Corner) | Task 1 |
| §6 导出 (序号命名 + triggerExport 分叉) | Task 2 (naming), Task 3 (fork) |
| §7 数值编辑面板 | Task 5 |
| §8 边界 (过小丢弃/clamp/最小8/无框禁用导出/删除后提示/切模式保留) | Task 1 (geometry), Task 3 (state), Task 5 (prompt), existing export-button `disabled` |
| §9 测试 | Tasks 1, 2, 3 |
| §10 涉及文件 | all tasks |

**Notes:**
- "freeform 无框就导出禁用" relies on the existing export `Button.disabled(... || appState.cropRects.isEmpty ...)`; in freeform `cropRects == freeformBoxes`, so empty boxes disables export. No new code needed.
- "未导入图片时 freeform 画框禁用": `addFreeformBox` guards `cgImage != nil` — covered in Task 3.
- Tasks 4 and 5 individually leave the build red (new required initializer args); Task 6 closes the loop. They must land together or in immediate succession; the per-task commits for 4/5 are deferred into Task 6's single UI commit.

**Type consistency:** `Corner` (Task 1) used identically in `FreeformModel.resize`, `AppState.resizeSelectedBox`, `PreviewView.onBoxResize`. `AppState.EditMode` referenced as `AppState.EditMode` in `PreviewView`. `CropRect(x:y:width:height:)` Int throughout. `FreeformModel.minSize` = 8 referenced in tests and clamp/resize.
