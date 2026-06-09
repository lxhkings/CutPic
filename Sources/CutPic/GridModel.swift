import Foundation

struct GridModel {

    /// 根据图片尺寸和网格参数计算所有裁剪矩形,行优先(r=0..N-1, c=0..M-1)
    static func compute(imageWidth: Int, imageHeight: Int, params: GridParams) -> [CropRect] {
        let ml = params.marginLeft
        let mr = params.marginRight
        let mt = params.marginTop
        let mb = params.marginBottom
        let spacing = params.spacing

        let tileW: Int
        let tileH: Int
        let cols: Int
        let rows: Int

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
}
