import Foundation

struct GridModel {

    /// 根据图片尺寸和网格参数计算所有裁剪矩形,行优先(r=0..N-1, c=0..M-1)
    static func compute(imageWidth: Int, imageHeight: Int, params: GridParams) -> [CropRect] {
        let margin = params.margin
        let spacing = params.spacing

        let tileW: Int
        let tileH: Int
        let cols: Int
        let rows: Int

        switch params.mode {
        case .rowCol(let r, let c):
            rows = r
            cols = c
            let availableW = imageWidth - 2 * margin - (cols - 1) * spacing
            let availableH = imageHeight - 2 * margin - (rows - 1) * spacing
            tileW = max(1, availableW / cols)
            tileH = max(1, availableH / rows)

        case .pixelSize(let w, let h):
            tileW = w
            tileH = h
            cols = max(1, (imageWidth - 2 * margin + spacing) / (tileW + spacing))
            rows = max(1, (imageHeight - 2 * margin + spacing) / (tileH + spacing))
        }

        var rects: [CropRect] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let x = margin + c * (tileW + spacing)
                let y = margin + r * (tileH + spacing)
                rects.append(CropRect(x: x, y: y, width: tileW, height: tileH))
            }
        }
        return rects
    }
}
