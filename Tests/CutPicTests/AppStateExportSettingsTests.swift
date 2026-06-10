import Testing
@testable import CutPic

@MainActor
struct AppStateExportSettingsTests {

    @Test("默认导出设置")
    func defaults() {
        let s = AppState()
        #expect(s.exportFormat == .jpeg)
        #expect(s.exportJpegQuality == 0.8)
        #expect(s.exportLimitWidth == true)
        #expect(s.exportMaxWidth == 1080)
    }

    @Test("限宽开启 → effectiveMaxWidth = 设定值")
    func limitOn() {
        let s = AppState()
        s.exportLimitWidth = true
        s.exportMaxWidth = 900
        #expect(s.effectiveMaxWidth == 900)
    }

    @Test("限宽关闭 → effectiveMaxWidth = nil")
    func limitOff() {
        let s = AppState()
        s.exportLimitWidth = false
        #expect(s.effectiveMaxWidth == nil)
    }
}
