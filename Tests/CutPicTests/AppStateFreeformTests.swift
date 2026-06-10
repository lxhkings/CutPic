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
