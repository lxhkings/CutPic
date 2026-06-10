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
