import SwiftUI

struct PreviewView: View {
    let cgImage: CGImage?
    let imageWidth: Int
    let imageHeight: Int
    let cropRects: [CropRect]

    var body: some View {
        Canvas { context, size in
            guard let cgImage, imageWidth > 0, imageHeight > 0 else { return }

            // 等比例缩放图片适配 Canvas
            let scale = min(
                size.width / CGFloat(imageWidth),
                size.height / CGFloat(imageHeight)
            )
            let drawW = CGFloat(imageWidth) * scale
            let drawH = CGFloat(imageHeight) * scale
            let offsetX = (size.width - drawW) / 2
            let offsetY = (size.height - drawH) / 2

            let imageRect = CGRect(x: offsetX, y: offsetY, width: drawW, height: drawH)
            context.draw(Image(decorative: cgImage, scale: 1.0), in: imageRect)

            // 叠加网格线
            for rect in cropRects {
                let x = offsetX + CGFloat(rect.x) * scale
                let y = offsetY + CGFloat(rect.y) * scale
                let w = CGFloat(rect.width) * scale
                let h = CGFloat(rect.height) * scale

                let path = Path(CGRect(x: x, y: y, width: w, height: h))
                context.stroke(path, with: .color(.blue), lineWidth: 1.5)
            }
        }
        .background(Color(NSColor.controlBackgroundColor))
        .overlay {
            if cgImage == nil {
                VStack(spacing: 12) {
                    Image(systemName: "photo")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)
                    Text("拖拽图片到此处或点击导入")
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}
