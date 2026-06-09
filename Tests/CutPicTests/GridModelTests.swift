import Testing
@testable import CutPic

struct GridModelTests {

    @Test("N×M 模式 3×2 无边距无间隙")
    func rowColNoMarginNoSpacing() {
        let params = GridParams(
            mode: .rowCol(rows: 2, cols: 3),
            spacing: 0
        )
        let rects = GridModel.compute(imageWidth: 900, imageHeight: 600, params: params)

        #expect(rects.count == 6)

        for rect in rects {
            #expect(rect.width == 300)
            #expect(rect.height == 300)
        }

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
            spacing: 8
        )
        let rects = GridModel.compute(imageWidth: 1000, imageHeight: 1000, params: params)

        #expect(rects.count == 9)

        for rect in rects {
            #expect(rect.width == 256)
            #expect(rect.height == 256)
        }

        #expect(rects[0] == CropRect(x: 0, y: 0, width: 256, height: 256))
        #expect(rects[1] == CropRect(x: 264, y: 0, width: 256, height: 256))
    }

    @Test("含不等边距和 spacing 的 N×M")
    func rowColWithUnevenMargins() {
        let params = GridParams(
            mode: .rowCol(rows: 2, cols: 2),
            marginTop: 5,
            marginBottom: 15,
            marginLeft: 10,
            marginRight: 20,
            spacing: 4
        )
        // 可用宽 = 400 - 10 - 20 - (2-1)*4 = 400 - 30 - 4 = 366, tileW = 183
        // 可用高 = 300 - 5 - 15 - (2-1)*4 = 300 - 20 - 4 = 276, tileH = 138
        let rects = GridModel.compute(imageWidth: 400, imageHeight: 300, params: params)

        #expect(rects.count == 4)
        #expect(rects[0] == CropRect(x: 10, y: 5, width: 183, height: 138))
        #expect(rects[1] == CropRect(x: 197, y: 5, width: 183, height: 138))
        #expect(rects[2] == CropRect(x: 10, y: 147, width: 183, height: 138))
        #expect(rects[3] == CropRect(x: 197, y: 147, width: 183, height: 138))
    }
}
