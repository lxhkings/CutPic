import SwiftUI
import Observation
import AppKit

@MainActor
@Observable
final class AppState {
    var cgImage: CGImage?
    var imageWidth: Int = 0
    var imageHeight: Int = 0
    private var isDraggingLine = false
    var isCustomMode: Bool = false

    enum EditMode { case grid, freeform }
    var editMode: EditMode = .grid
    var freeformBoxes: [CropRect] = []
    var selectedBoxIndex: Int? = nil

    // 注意: @Observable 储存属性上不能挂 didSet —— 宏生成的访问器会与 didSet
    // 互相递归调用导致栈溢出崩溃。改用 ObservationIgnored 后备字段 + computed
    // 属性, 在 setter 里手动通知 observation 并执行副作用。
    @ObservationIgnored private var _paramsStorage = GridParams()
    var params: GridParams {
        get {
            access(keyPath: \.params)
            return _paramsStorage
        }
        set {
            withMutation(keyPath: \.params) {
                _paramsStorage = newValue
            }
            paramsDidChange()
        }
    }

    private func paramsDidChange() {
        if isDraggingLine {
            updateCropRects()
        } else {
            isCustomMode = false
            scheduleUpdate()
        }
    }

    private var updateTask: Task<Void, Never>?

    private func scheduleUpdate() {
        updateTask?.cancel()
        updateTask = Task { @MainActor in
            updateCropRects()
        }
    }
    var cropRects: [CropRect] = []
    var marginLineWidth: Double = 1.5
    var innerLineWidth: Double = 1.5
    var validationError: String?
    var errorMessage: String?
    var exportCompleteMessage: String?

    // 导出设置(会话内有效, 不持久化)
    var exportFormat: ExportFormat = .jpeg
    var exportJpegQuality: Double = 0.8
    var exportLimitWidth: Bool = true
    var exportMaxWidth: Int = 1080

    var effectiveMaxWidth: Int? {
        exportLimitWidth ? exportMaxWidth : nil
    }

    // 记录每个模式的上次参数,切换模式时恢复
    var savedRowColRows: Int = 3
    var savedRowColCols: Int = 3
    var savedPixelTileW: Int = 256
    var savedPixelTileH: Int = 256

    var currentModeType: Int {
        switch params.mode {
        case .rowCol: return 0
        case .pixelSize: return 1
        }
    }

    // MARK: - 图片加载

    func loadImage(from url: URL) {
        errorMessage = nil
        exportCompleteMessage = nil
        do {
            let result = try ImageLoader.load(from: url)
            cgImage = result.cgImage
            imageWidth = result.width
            imageHeight = result.height
            isCustomMode = false
            freeformBoxes = []
            selectedBoxIndex = nil
            refreshRects()
        } catch {
            errorMessage = error.localizedDescription
            cgImage = nil
            imageWidth = 0
            imageHeight = 0
            cropRects = []
        }
    }

    // MARK: - 裁剪计算

    func updateCropRects() {
        updateTask?.cancel()

        guard cgImage != nil, imageWidth > 0, imageHeight > 0 else {
            cropRects = []
            validationError = nil
            return
        }

        validationError = validateParams()
        if validationError != nil {
            cropRects = []
            return
        }

        cropRects = GridModel.compute(
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            params: params,
            isCustomMode: isCustomMode,
            marginLineWidth: marginLineWidth,
            innerLineWidth: innerLineWidth
        )
    }

    private func validateParams() -> String? {
        switch params.mode {
        case .rowCol(let n, let m):
            if n <= 0 || m <= 0 {
                return "行列数必须大于 0"
            }
            if n > imageHeight || m > imageWidth {
                return "行列数超过图片尺寸"
            }
        case .pixelSize(let tileW, let tileH):
            if tileW <= 0 || tileH <= 0 {
                return "块尺寸必须大于 0"
            }
            if tileW > imageWidth || tileH > imageHeight {
                return "块尺寸超过图片尺寸"
            }
        }
        return nil
    }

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

    // MARK: - 拖拽裁剪线

    func handleLineDrag(_ target: DragTarget, _ delta: CGFloat) {
        let step = Int(delta.rounded())
        guard step != 0 else { return }

        isDraggingLine = true
        defer { isDraggingLine = false }

        // 首次拖拽: 切换到自定义模式,快照当前线坐标
        if !isCustomMode {
            let snap = GridModel.snapshotLines(
                imageWidth: imageWidth, imageHeight: imageHeight, params: params
            )
            params.customColLines = snap.colLines
            params.customRowLines = snap.rowLines
            isCustomMode = true
        }

        switch target {
        case .marginLeft:
            if !params.customColLines.isEmpty {
                let d = params.customColLines[0]
                params.customColLines[0] = max(0, d + step)
            }
        case .marginRight:
            if params.customColLines.count >= 2 {
                let last = params.customColLines.count - 1
                params.customColLines[last] = max(params.customColLines[last - 1] + 1,
                                                   params.customColLines[last] + step)
            }
        case .marginTop:
            if !params.customRowLines.isEmpty {
                let d = params.customRowLines[0]
                params.customRowLines[0] = max(0, d + step)
            }
        case .marginBottom:
            if params.customRowLines.count >= 2 {
                let last = params.customRowLines.count - 1
                params.customRowLines[last] = max(params.customRowLines[last - 1] + 1,
                                                   params.customRowLines[last] + step)
            }
        case .vSpacing(let idx):
            let colIdx = idx + 1
            if colIdx > 0, colIdx < params.customColLines.count - 1 {
                let newVal = params.customColLines[colIdx] + step
                params.customColLines[colIdx] = max(params.customColLines[colIdx - 1] + 1,
                                                     min(newVal, params.customColLines[colIdx + 1] - 1))
            }
        case .hSpacing(let idx):
            let rowIdx = idx + 1
            if rowIdx > 0, rowIdx < params.customRowLines.count - 1 {
                let newVal = params.customRowLines[rowIdx] + step
                params.customRowLines[rowIdx] = max(params.customRowLines[rowIdx - 1] + 1,
                                                     min(newVal, params.customRowLines[rowIdx + 1] - 1))
            }
        }
    }

    /// 当前模式的行列数(供 Preview 显示)
    var gridRows: Int {
        switch params.mode {
        case .rowCol(let r, _): return r
        case .pixelSize: return cropRects.isEmpty ? 1 : Set(cropRects.map { $0.y }).count
        }
    }

    var gridCols: Int {
        switch params.mode {
        case .rowCol(_, let c): return c
        case .pixelSize: return cropRects.isEmpty ? 1 : Set(cropRects.map { $0.x }).count
        }
    }

    // MARK: - 导出

    func triggerExport() {
        if editMode == .grid { updateCropRects() }  // grid 模式确保最新
        guard let cgImage, !cropRects.isEmpty else { return }
        exportCompleteMessage = nil
        errorMessage = nil

        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "导出到这里"
        panel.message = "选择导出文件夹"

        guard panel.runModal() == .OK, let dirURL = panel.url else { return }

        do {
            let urls: [URL]
            if editMode == .freeform {
                urls = try Exporter.exportSequential(
                    cgImage: cgImage, rects: freeformBoxes, to: dirURL, baseName: "export",
                    format: exportFormat, quality: exportJpegQuality, maxWidth: effectiveMaxWidth)
            } else {
                urls = try Exporter.export(
                    cgImage: cgImage, tiles: buildTileExports(), to: dirURL, baseName: "export",
                    format: exportFormat, quality: exportJpegQuality, maxWidth: effectiveMaxWidth)
            }
            exportCompleteMessage = "已导出 \(urls.count) 块到 \(dirURL.path)"
            NSWorkspace.shared.open(dirURL)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func buildTileExports() -> [Exporter.TileExport] {
        let rows: Int
        let cols: Int
        switch params.mode {
        case .rowCol(let r, let c):
            rows = r
            cols = c
        case .pixelSize:
            if cropRects.isEmpty { return [] }
            let uniqueY = Set(cropRects.map { $0.y }).sorted()
            rows = uniqueY.count
            cols = cropRects.count / max(rows, 1)
        }

        var tiles: [Exporter.TileExport] = []
        for (index, rect) in cropRects.enumerated() {
            let row = index / max(cols, 1)
            let col = index % max(cols, 1)
            tiles.append(Exporter.TileExport(rect: rect, row: row, col: col))
        }
        return tiles
    }
}
