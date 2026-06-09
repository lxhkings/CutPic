import SwiftUI

struct ParameterPanel: View {
    @Bindable var appState: AppState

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
                GroupBox("网格模式") {
                    Picker("模式", selection: $appState.params.mode) {
                        Text("N × M 行列").tag(GridMode.rowCol(rows: 3, cols: 3))
                        Text("像素尺寸").tag(GridMode.pixelSize(tileW: 256, tileH: 256))
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    switch appState.params.mode {
                    case .rowCol:
                        HStack {
                            labeledStepper("行", value: rowsBinding, range: 1...50)
                            labeledStepper("列", value: colsBinding, range: 1...50)
                        }
                    case .pixelSize:
                        HStack {
                            labeledStepper("块宽", value: tileWBinding, range: 1...10000)
                            labeledStepper("块高", value: tileHBinding, range: 1...10000)
                        }
                    }
                }

                // 间隙参数
                GroupBox("间隙") {
                    HStack {
                        labeledStepper("边距", value: $appState.params.margin, range: 0...1000)
                        labeledStepper("间距", value: $appState.params.spacing, range: 0...100)
                    }

                    HStack {
                        Button("自动检测") {
                            appState.detectGaps()
                        }
                        .disabled(appState.cgImage == nil)

                        Stepper("容差: \(appState.tolerance)", value: $appState.tolerance, in: 0...50)
                            .font(.caption)
                    }

                    if let msg = appState.detectionMessage {
                        Text(msg)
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

                // 导出按钮
                Button {
                    appState.triggerExport()
                } label: {
                    Label("导出 PNG", systemImage: "square.and.arrow.up")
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
        .frame(width: 260)
    }

    // MARK: - 绑定辅助

    private func labeledStepper(_ label: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Stepper(value: value, in: range) {
                Text("\(value.wrappedValue)")
                    .font(.body.monospacedDigit())
            }
        }
    }

    // GridMode 绑定解包
    private var rowsBinding: Binding<Int> {
        Binding(
            get: {
                if case .rowCol(let r, _) = appState.params.mode { return r }
                return 1
            },
            set: { newR in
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
                return 1
            },
            set: { newC in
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
                return 256
            },
            set: { newW in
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
                return 256
            },
            set: { newH in
                if case .pixelSize(let w, _) = appState.params.mode {
                    appState.params.mode = .pixelSize(tileW: w, tileH: newH)
                }
            }
        )
    }
}
