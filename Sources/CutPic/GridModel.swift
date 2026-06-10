import Foundation

struct GridModel {

    static func compute(imageWidth: Int, imageHeight: Int, params: GridParams,
                        isCustomMode: Bool = false,
                        marginLineWidth: Double = 1.5, innerLineWidth: Double = 1.5) -> [CropRect] {
        let rects: [CropRect]
        let rows: Int, cols: Int

        if isCustomMode && !params.customColLines.isEmpty && !params.customRowLines.isEmpty {
            cols = params.customColLines.count - 1
            rows = params.customRowLines.count - 1
            rects = computeCustom(params: params, cols: cols, rows: rows)
        } else {
            (rects, rows, cols) = computeUniform(imageWidth: imageWidth, imageHeight: imageHeight, params: params)
        }

        guard rows > 0, cols > 0 else { return rects }
        return shrink(rects, rows: rows, cols: cols,
                      marginLineWidth: marginLineWidth, innerLineWidth: innerLineWidth)
    }

    /// 统一网格模式
    private static func computeUniform(imageWidth: Int, imageHeight: Int, params: GridParams) -> ([CropRect], Int, Int) {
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
        return (rects, rows, cols)
    }

    /// 自定义线坐标模式: 每根线独立
    private static func computeCustom(params: GridParams, cols: Int, rows: Int) -> [CropRect] {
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

    // MARK: - 线条收缩

    /// 根据线宽向内收缩每个切块。边缘线用 marginLineWidth，内部线用 innerLineWidth。
    /// 每条线中心在边界上，向两侧各占一半线宽 — 相邻两块各退让 lineWidth/2。
    private static func shrink(_ rects: [CropRect], rows: Int, cols: Int,
                               marginLineWidth: Double, innerLineWidth: Double) -> [CropRect] {
        let mw2 = Int((marginLineWidth / 2).rounded(.down))
        let iw2 = Int((innerLineWidth / 2).rounded(.down))

        var shrunk: [CropRect] = []
        for (i, rect) in rects.enumerated() {
            let r = i / cols
            let c = i % cols
            let topTrim = (r == 0) ? mw2 : iw2
            let botTrim = (r == rows - 1) ? mw2 : iw2
            let leftTrim = (c == 0) ? mw2 : iw2
            let rightTrim = (c == cols - 1) ? mw2 : iw2

            let nx = rect.x + leftTrim
            let ny = rect.y + topTrim
            let nw = max(1, rect.width - leftTrim - rightTrim)
            let nh = max(1, rect.height - topTrim - botTrim)
            shrunk.append(CropRect(x: nx, y: ny, width: nw, height: nh))
        }
        return shrunk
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
