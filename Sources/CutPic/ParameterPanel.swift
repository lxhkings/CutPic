import SwiftUI

struct ParameterPanel: View {
    @Bindable var appState: AppState
    @State private var modeType: Int = 0  // 0=rowCol, 1=pixelSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 原图信息
                GroupBox("原图信息") {
                    if appState.cgImage != nil {
                        Text("尺寸: \(appState.imageWidth) × \(appState.imageHeight)")
                            .font(.callout)
                            .monospacedDigit()
                    } else {
                        Text("未导入图片")
                            .foregroundColor(.secondary)
                    }
                }

                // 模式切换
                GroupBox("裁剪模式") {
                    Picker("模式", selection: $modeType) {
                        Text("N × M 行列").tag(0)
                        Text("像素尺寸").tag(1)
                        Text("自由框").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .onChange(of: modeType) { _, newType in
                        switch newType {
                        case 0:
                            appState.setEditMode(.grid)
                            appState.params.mode = .rowCol(rows: appState.savedRowColRows, cols: appState.savedRowColCols)
                        case 1:
                            appState.setEditMode(.grid)
                            appState.params.mode = .pixelSize(tileW: appState.savedPixelTileW, tileH: appState.savedPixelTileH)
                        default:
                            appState.setEditMode(.freeform)
                        }
                    }
                    .onAppear {
                        modeType = appState.editMode == .freeform ? 2 : appState.currentModeType
                    }

                    if appState.editMode == .grid {
                        switch appState.params.mode {
                        case .rowCol:
                            HStack {
                                labeledControl("行", value: rowsBinding, range: 1...50)
                                labeledControl("列", value: colsBinding, range: 1...50)
                            }
                        case .pixelSize:
                            HStack {
                                labeledControl("块宽", value: tileWBinding, range: 1...10000)
                                labeledControl("块高", value: tileHBinding, range: 1...10000)
                            }
                        }
                    }
                }

                if appState.editMode == .grid {
                    // 间隙参数
                    GroupBox("间隙") {
                        Text("边距")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        HStack {
                            labeledControl("上", value: $appState.params.marginTop, range: 0...1000)
                            labeledControl("下", value: $appState.params.marginBottom, range: 0...1000)
                        }
                        HStack {
                            labeledControl("左", value: $appState.params.marginLeft, range: 0...1000)
                            labeledControl("右", value: $appState.params.marginRight, range: 0...1000)
                        }
                        labeledControl("间距", value: $appState.params.spacing, range: 0...100)
                    }

                    // 显示
                    GroupBox("显示") {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Circle().fill(.orange).frame(width: 8, height: 8)
                                Text("边距线")
                                    .font(.callout)
                                Slider(value: $appState.marginLineWidth, in: 0...10, step: 0.5)
                                Text(String(format: "%.1f", appState.marginLineWidth))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .frame(width: 28, alignment: .trailing)
                            }
                            HStack {
                                Circle().fill(.blue).frame(width: 8, height: 8)
                                Text("内部线")
                                    .font(.callout)
                                Slider(value: $appState.innerLineWidth, in: 0...10, step: 0.5)
                                Text(String(format: "%.1f", appState.innerLineWidth))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .frame(width: 28, alignment: .trailing)
                            }
                        }
                    }
                }

                if appState.editMode == .freeform {
                    GroupBox("自由框") {
                        if let i = appState.selectedBoxIndex, appState.freeformBoxes.indices.contains(i) {
                            HStack {
                                labeledControl("X", value: boxXBinding, range: 0...100000)
                                labeledControl("Y", value: boxYBinding, range: 0...100000)
                            }
                            HStack {
                                labeledControl("宽", value: boxWBinding, range: 8...100000)
                                labeledControl("高", value: boxHBinding, range: 8...100000)
                            }
                            Button("删除此框") { appState.deleteSelectedBox() }
                                .padding(.top, 4)
                        } else {
                            Text("在图上拖出一个框,或点选已有框")
                                .font(.callout)
                                .foregroundColor(.secondary)
                        }
                        Text("共 \(appState.freeformBoxes.count) 个框")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                // 裁剪预览
                if !appState.cropRects.isEmpty {
                    GroupBox("裁剪预览") {
                        Text("块数: \(appState.cropRects.count)")
                            .font(.headline)

                        if let first = appState.cropRects.first {
                            Text("每块: \(first.width) × \(first.height)")
                                .font(.callout)
                                .monospacedDigit()
                        }
                    }
                }

                // 校验错误
                if let error = appState.validationError {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.callout)
                }

                Divider()

                // 导出设置
                GroupBox("导出设置") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("格式", selection: $appState.exportFormat) {
                            Text("PNG").tag(ExportFormat.png)
                            Text("JPEG").tag(ExportFormat.jpeg)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        if appState.exportFormat == .jpeg {
                            HStack(spacing: 8) {
                                Text("质量")
                                    .frame(width: 28, alignment: .leading)
                                    .font(.callout)
                                Slider(value: $appState.exportJpegQuality, in: 0.1...1.0)
                                Text("\(Int(appState.exportJpegQuality * 100))%")
                                    .font(.callout)
                                    .monospacedDigit()
                                    .frame(width: 40, alignment: .trailing)
                            }
                        }

                        Toggle("限制最大宽度", isOn: $appState.exportLimitWidth)
                            .font(.callout)

                        if appState.exportLimitWidth {
                            labeledControl("宽", value: $appState.exportMaxWidth, range: 1...20000)
                        }
                    }
                }

                // 导出按钮
                Button {
                    appState.triggerExport()
                } label: {
                    Label(appState.exportFormat == .jpeg ? "导出 JPEG" : "导出 PNG",
                          systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.cgImage == nil || appState.cropRects.isEmpty || appState.validationError != nil)
                .keyboardShortcut("e", modifiers: [.command])

                // 导出完成提示
                if let msg = appState.exportCompleteMessage {
                    Text(msg)
                        .foregroundColor(.green)
                        .font(.callout)
                }
            }
            .padding()
        }
        .frame(minWidth: 260, idealWidth: 280)
    }

    // 自由框选中框的数值绑定
    private func selectedBox() -> CropRect? {
        guard let i = appState.selectedBoxIndex, appState.freeformBoxes.indices.contains(i) else { return nil }
        return appState.freeformBoxes[i]
    }

    private var boxXBinding: Binding<Int> {
        Binding(get: { selectedBox()?.x ?? 0 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: v, y: b.y, width: b.width, height: b.height)) } })
    }
    private var boxYBinding: Binding<Int> {
        Binding(get: { selectedBox()?.y ?? 0 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: b.x, y: v, width: b.width, height: b.height)) } })
    }
    private var boxWBinding: Binding<Int> {
        Binding(get: { selectedBox()?.width ?? 8 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: b.x, y: b.y, width: v, height: b.height)) } })
    }
    private var boxHBinding: Binding<Int> {
        Binding(get: { selectedBox()?.height ?? 8 },
                set: { v in if let b = selectedBox() {
                    appState.updateSelectedBox(CropRect(x: b.x, y: b.y, width: b.width, height: v)) } })
    }

    // MARK: - 绑定辅助

    private func labeledControl(_ label: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .frame(width: 28, alignment: .leading)
                .font(.callout)
            TextField("", value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
            Stepper("", value: value, in: range)
                .labelsHidden()
        }
    }

    // GridMode 绑定 — 修改时同步保存到 AppState
    private var rowsBinding: Binding<Int> {
        Binding(
            get: {
                if case .rowCol(let r, _) = appState.params.mode { return r }
                return appState.savedRowColRows
            },
            set: { newR in
                appState.savedRowColRows = newR
                if case .rowCol(_, let c) = appState.params.mode {
                    appState.params.mode = .rowCol(rows: newR, cols: c)
                }
            }
        )
    }

    private var colsBinding: Binding<Int> {
        Binding(
            get: {
                if case .rowCol(_, let c) = appState.params.mode { return c }
                return appState.savedRowColCols
            },
            set: { newC in
                appState.savedRowColCols = newC
                if case .rowCol(let r, _) = appState.params.mode {
                    appState.params.mode = .rowCol(rows: r, cols: newC)
                }
            }
        )
    }

    private var tileWBinding: Binding<Int> {
        Binding(
            get: {
                if case .pixelSize(let w, _) = appState.params.mode { return w }
                return appState.savedPixelTileW
            },
            set: { newW in
                appState.savedPixelTileW = newW
                if case .pixelSize(_, let h) = appState.params.mode {
                    appState.params.mode = .pixelSize(tileW: newW, tileH: h)
                }
            }
        )
    }

    private var tileHBinding: Binding<Int> {
        Binding(
            get: {
                if case .pixelSize(_, let h) = appState.params.mode { return h }
                return appState.savedPixelTileH
            },
            set: { newH in
                appState.savedPixelTileH = newH
                if case .pixelSize(let w, _) = appState.params.mode {
                    appState.params.mode = .pixelSize(tileW: w, tileH: newH)
                }
            }
        )
    }
}
