import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var appState = AppState()
    @State private var showFileImporter = false

    var body: some View {
        HSplitView {
            // 左侧:预览
            PreviewView(
                cgImage: appState.cgImage,
                imageWidth: appState.imageWidth,
                imageHeight: appState.imageHeight,
                cropRects: appState.cropRects,
                rows: appState.gridRows,
                cols: appState.gridCols,
                marginLineWidth: appState.marginLineWidth,
                innerLineWidth: appState.innerLineWidth,
                onLineDrag: { target, delta in
                    appState.handleLineDrag(target, delta)
                },
                editMode: appState.editMode,
                selectedBoxIndex: appState.selectedBoxIndex,
                onBoxDraw: { start, end in appState.addFreeformBox(from: start, to: end) },
                onBoxSelect: { idx in appState.selectFreeformBox(at: idx) },
                onBoxMove: { dx, dy in appState.moveSelectedBox(dx: dx, dy: dy) },
                onBoxResize: { corner, dx, dy in appState.resizeSelectedBox(corner: corner, dx: dx, dy: dy) }
            )
            .frame(minWidth: 400)
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers)
                return true
            }

            // 右侧:参数面板
            ParameterPanel(appState: appState)
        }
        .frame(minWidth: 800, minHeight: 500)
        .onDeleteCommand { appState.deleteSelectedBox() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("导入图片", systemImage: "photo.badge.plus")
                }
                .keyboardShortcut("o", modifiers: [.command])
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.png, .jpeg, .tiff, .bmp, .gif]
        ) { result in
            switch result {
            case .success(let url):
                appState.loadImage(from: url)
            case .failure(let error):
                appState.errorMessage = error.localizedDescription
            }
        }
        .alert("错误", isPresented: Binding(
            get: { appState.errorMessage != nil },
            set: { if !$0 { appState.errorMessage = nil } }
        )) {
            Button("确定") { appState.errorMessage = nil }
        } message: {
            Text(appState.errorMessage ?? "")
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        guard let provider = providers.first else { return }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
            DispatchQueue.main.async {
                appState.loadImage(from: url)
            }
        }
    }
}
