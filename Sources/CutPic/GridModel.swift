import Foundation

struct GridModel {

    static func compute(imageWidth: Int, imageHeight: Int, params: GridParams) -> [CropRect] {
        if params.isCustomMode && !params.customColLines.isEmpty && !params.customRowLines.isEmpty {
            return computeCustom(params: params)
        }
        return computeUniform(imageWidth: imageWidth, imageHeight: imageHeight, params: params)
    }

    /// 统一网格模式
    private static func computeUniform(imageWidth: Int, imageHeight: Int, params: GridParams) -> [CropRect] {
        let ml = params.marginLeft
        let mr = params.marginRight
        let mt = params.marginTop
        let mb = params.marginBottom
        let spacing = params.spacing

        let tileW: Int, tileH: Int, cols: Int, rows: Int

        switch params.mode {
        case .rowCol(let r, let c):
            rows = r
            cols = c
            let availableW = imageWidth - ml - mr - (cols - 1) * spacing
            let availableH = imageHeight - mt - mb - (rows - 1) * spacing
            tileW = max(1, availableW / cols)
            tileH = max(1, availableH / rows)

        case .pixelSize(let w, let h):
            tileW = w
            tileH = h
            cols = max(1, (imageWidth - ml - mr + spacing) / (tileW + spacing))
            rows = max(1, (imageHeight - mt - mb + spacing) / (tileH + spacing))
        }

        var rects: [CropRect] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let x = ml + c * (tileW + spacing)
                let y = mt + r * (tileH + spacing)
                rects.append(CropRect(x: x, y: y, width: tileW, height: tileH))
            }
        }
        return rects
    }

    /// 自定义线坐标模式: 每根线独立
    private static func computeCustom(params: GridParams) -> [CropRect] {
        let cols = params.customColLines.count - 1
        let rows = params.customRowLines.count - 1
        guard cols > 0, rows > 0 else { return [] }

        var rects: [CropRect] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let x = params.customColLines[c]
                let y = params.customRowLines[r]
                let w = max(1, params.customColLines[c + 1] - x)
                let h = max(1, params.customRowLines[r + 1] - y)
                rects.append(CropRect(x: x, y: y, width: w, height: h))
            }
        }
        return rects
    }

    /// 从 params 生成当前网格线的坐标(供切换自定义模式时快照)
    static func snapshotLines(imageWidth: Int, imageHeight: Int, params: GridParams) -> (colLines: [Int], rowLines: [Int]) {
        let ml = params.marginLeft, mr = params.marginRight
        let mt = params.marginTop, mb = params.marginBottom
        let spacing = params.spacing

        let tileW: Int, tileH: Int, cols: Int, rows: Int
        switch params.mode {
        case .rowCol(let r, let c):
            rows = r; cols = c
            let availableW = imageWidth - ml - mr - (cols - 1) * spacing
            let availableH = imageHeight - mt - mb - (rows - 1) * spacing
            tileW = max(1, availableW / cols)
            tileH = max(1, availableH / rows)
        case .pixelSize(let w, let h):
            tileW = w; tileH = h
            cols = max(1, (imageWidth - ml - mr + spacing) / (tileW + spacing))
            rows = max(1, (imageHeight - mt - mb + spacing) / (tileH + spacing))
        }

        var colLines: [Int] = []
        for c in 0...cols {
            colLines.append(ml + c * (tileW + spacing) - (c == cols ? spacing : 0))
        }
        var rowLines: [Int] = []
        for r in 0...rows {
            rowLines.append(mt + r * (tileH + spacing) - (r == rows ? spacing : 0))
        }
        return (colLines, rowLines)
    }
}
