import Testing
@testable import CutPic

struct GapDetectorTests {

    @Test("检测白间隙合成网格图")
    func detectGridImage() {
        let image = createGridImage(
            tileW: 100, tileH: 80,
            gapW: 8, gapH: 8,
            margin: 10,
            cols: 3, rows: 2
        )

        let result = GapDetector.detect(cgImage: image, tolerance: 20)

        #expect(result != nil)
        let r = result!
        #expect(r.rows == 2)
        #expect(r.cols == 3)
        #expect(r.marginTop == 10)
        #expect(r.marginBottom == 10)
        #expect(r.marginLeft == 10)
        #expect(r.marginRight == 10)
        #expect(r.spacing == 8)
    }

    @Test("单张图(无间隙)返回 nil")
    func detectNoGaps() {
        let image = createTestImage(width: 100, height: 100)
        let result = GapDetector.detect(cgImage: image, tolerance: 8)
        #expect(result == nil)
    }

    @Test("检测黑色间隙网格图")
    func detectBlackGaps() {
        let image = createGridImage(
            tileW: 100, tileH: 80,
            gapW: 8, gapH: 8,
            margin: 10,
            cols: 3, rows: 2,
            gapColor: (0, 0, 0)
        )

        let result = GapDetector.detect(cgImage: image, tolerance: 20)

        #expect(result != nil)
        let r = result!
        #expect(r.rows == 2)
        #expect(r.cols == 3)
        #expect(r.marginTop == 10)
        #expect(r.marginBottom == 10)
        #expect(r.marginLeft == 10)
        #expect(r.marginRight == 10)
        #expect(r.spacing == 8)
    }
}
