import Testing
@testable import CutPic

struct GridModelTests {

    @Test("N×M 模式 3×2 无边距无间隙")
    func rowColNoMarginNoSpacing() {
        let params = GridParams(
            mode: .rowCol(rows: 2, cols: 3),
            margin: 0,
            spacing: 0
        )
        let rects = GridModel.compute(imageWidth: 900, imageHeight: 600, params: params)

        #expect(rects.count == 6)

        // 每块应为 300×300
        for rect in rects {
            #expect(rect.width == 300)
            #expect(rect.height == 300)
        }

        // 校验每块 origin
        #expect(rects[0] == CropRect(x: 0, y: 0, width: 300, height: 300))
        #expect(rects[1] == CropRect(x: 300, y: 0, width: 300, height: 300))
        #expect(rects[2] == CropRect(x: 600, y: 0, width: 300, height: 300))
        #expect(rects[3] == CropRect(x: 0, y: 300, width: 300, height: 300))
        #expect(rects[4] == CropRect(x: 300, y: 300, width: 300, height: 300))
        #expect(rects[5] == CropRect(x: 600, y: 300, width: 300, height: 300))
    }

    @Test("像素尺寸模式 tile=256 spacing=8")
    func pixelSizeWithSpacing() {
        let params = GridParams(
            mode: .pixelSize(tileW: 256, tileH: 256),
            margin: 0,
            spacing: 8
        )
        let rects = GridModel.compute(imageWidth: 1000, imageHeight: 1000, params: params)

        // 1000 / (256+8) = 3.78 → 3 列, 3 行 → 9 块
        #expect(rects.count == 9)

        for rect in rects {
            #expect(rect.width == 256)
            #expect(rect.height == 256)
        }

        // 第一块 origin = (0,0)
        #expect(rects[0] == CropRect(x: 0, y: 0, width: 256, height: 256))
        // 第二块 origin = (264,0)  → 0 + 1*(256+8)
        #expect(rects[1] == CropRect(x: 264, y: 0, width: 256, height: 256))
    }

    @Test("含 margin 和 spacing 的 N×M")
    func rowColWithMarginAndSpacing() {
        let params = GridParams(
            mode: .rowCol(rows: 2, cols: 2),
            margin: 10,
            spacing: 4
        )
        let rects = GridModel.compute(imageWidth: 400, imageHeight: 300, params: params)

        #expect(rects.count == 4)
        #expect(rects[0] == CropRect(x: 10, y: 10, width: 188, height: 138))
        #expect(rects[1] == CropRect(x: 202, y: 10, width: 188, height: 138))
        #expect(rects[2] == CropRect(x: 10, y: 152, width: 188, height: 138))
        #expect(rects[3] == CropRect(x: 202, y: 152, width: 188, height: 138))
    }
}
