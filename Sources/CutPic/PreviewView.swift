import SwiftUI

struct PreviewView: View {
    let cgImage: CGImage?
    let imageWidth: Int
    let imageHeight: Int
    let cropRects: [CropRect]
    let rows: Int
    let cols: Int
    let marginLineWidth: Double
    let innerLineWidth: Double
    var onLineDrag: ((DragTarget, CGFloat) -> Void)?

    @State private var activeTarget: DragTarget? = nil
    @State private var lastDragDelta: CGFloat = 0
    @State private var candidates: [(target: DragTarget, dist: CGFloat)] = []

    private let hitRadius: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let canvasSize = geo.size

            ZStack {
                Canvas { context, size in
                    guard let cgImage, imageWidth > 0, imageHeight > 0 else { return }

                    let t = makeTransform(canvasSize: size)

                    let imageRect = CGRect(x: t.ox, y: t.oy,
                                           width: CGFloat(imageWidth) * t.scale,
                                           height: CGFloat(imageHeight) * t.scale)
                    context.draw(Image(decorative: cgImage, scale: 1.0), in: imageRect)

                    for line in makeGridLines(transform: t) {
                        var path = Path()
                        path.move(to: line.start)
                        path.addLine(to: line.end)
                        let color: Color = line.isMargin ? .orange : .blue
                        let lw: CGFloat = line.isMargin ? marginLineWidth : innerLineWidth
                        context.stroke(path, with: .color(color), lineWidth: lw)
                    }
                }
                .background(Color(NSColor.controlBackgroundColor))

                // 空状态覆盖层
                if cgImage == nil {
                    VStack(spacing: 12) {
                        Image(systemName: "photo")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)
                        Text("拖拽图片到此处或点击导入")
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(NSColor.controlBackgroundColor))
                }
            }
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        handleDrag(value, canvasSize: canvasSize)
                    }
                    .onEnded { _ in
                        activeTarget = nil
                        lastDragDelta = 0
                        candidates = []
                    }
            )
        }
    }

    // MARK: - 变换

    private func makeTransform(canvasSize: CGSize) -> (scale: CGFloat, ox: CGFloat, oy: CGFloat) {
        let s = min(
            canvasSize.width / CGFloat(max(imageWidth, 1)),
            canvasSize.height / CGFloat(max(imageHeight, 1))
        )
        let ox = (canvasSize.width - CGFloat(imageWidth) * s) / 2
        let oy = (canvasSize.height - CGFloat(imageHeight) * s) / 2
        return (s, ox, oy)
    }

    // MARK: - 网格线

    private struct GLine {
        let start: CGPoint
        let end: CGPoint
        let isMargin: Bool
        let target: DragTarget
    }

    private func makeGridLines(transform t: (scale: CGFloat, ox: CGFloat, oy: CGFloat)) -> [GLine] {
        guard !cropRects.isEmpty else { return [] }
        let s = t.scale
        let ox = t.ox
        let oy = t.oy

        let uniqueX = Array(Set(cropRects.map { $0.x })).sorted()   // tile 左边界
        let uniqueY = Array(Set(cropRects.map { $0.y })).sorted()
        let rightEdge = (cropRects.map { $0.x + $0.width }).max() ?? imageWidth
        let bottomEdge = (cropRects.map { $0.y + $0.height }).max() ?? imageHeight

        var lines: [GLine] = []

        // 垂直线 — 每列 tile 左边界; 最右额外一条
        let vx = uniqueX + [rightEdge]
        for (i, x) in vx.enumerated() {
            let sx = ox + CGFloat(x) * s
            let isMargin: Bool
            let target: DragTarget
            if uniqueX.count <= 1 {
                // 只有 1 列 → 两条线都是 margin
                isMargin = true
                target = (i == 0) ? .marginLeft : .marginRight
            } else if i == 0 {
                isMargin = true
                target = .marginLeft
            } else if i == vx.count - 1 {
                isMargin = true
                target = .marginRight
            } else {
                isMargin = false
                target = .vSpacing(index: i - 1)
            }
            lines.append(GLine(
                start: CGPoint(x: sx, y: oy),
                end: CGPoint(x: sx, y: oy + CGFloat(imageHeight) * s),
                isMargin: isMargin,
                target: target
            ))
        }

        // 水平线
        let hy = uniqueY + [bottomEdge]
        for (i, y) in hy.enumerated() {
            let sy = oy + CGFloat(y) * s
            let isMargin: Bool
            let target: DragTarget
            if uniqueY.count <= 1 {
                isMargin = true
                target = (i == 0) ? .marginTop : .marginBottom
            } else if i == 0 {
                isMargin = true
                target = .marginTop
            } else if i == hy.count - 1 {
                isMargin = true
                target = .marginBottom
            } else {
                isMargin = false
                target = .hSpacing(index: i - 1)
            }
            lines.append(GLine(
                start: CGPoint(x: ox, y: sy),
                end: CGPoint(x: ox + CGFloat(imageWidth) * s, y: sy),
                isMargin: isMargin,
                target: target
            ))
        }

        return lines
    }

    // MARK: - 拖拽处理

    private func handleDrag(_ value: DragGesture.Value, canvasSize: CGSize) {
        guard cgImage != nil, imageWidth > 0, imageHeight > 0, let onLineDrag else { return }
        let t = makeTransform(canvasSize: canvasSize)

        if activeTarget == nil {
            // 首次: 收集所有候选线
            if candidates.isEmpty {
                let lines = makeGridLines(transform: t)
                candidates = allCandidates(point: value.startLocation, lines: lines)
                lastDragDelta = 0
            }

            // 累积拖拽量,等方向信号足够时选线
            let dx = abs(value.translation.width)
            let dy = abs(value.translation.height)
            if dx < 3 && dy < 3 { return }  // 还没定方向

            let preferHorizontal = dy >= dx
            let hCandidates = candidates.filter { isHorizontalTarget($0.target) }
            let vCandidates = candidates.filter { !isHorizontalTarget($0.target) }

            activeTarget = preferHorizontal
                ? (hCandidates.first?.target ?? vCandidates.first?.target)
                : (vCandidates.first?.target ?? hCandidates.first?.target)
        }

        guard let target = activeTarget else { return }

        let isH = isHorizontalTarget(target)
        let rawDelta = isH
            ? value.translation.height / t.scale
            : value.translation.width / t.scale

        let step = rawDelta - lastDragDelta
        if abs(step) >= 0.5 {
            onLineDrag(target, step)
            lastDragDelta = rawDelta
        }
    }

    private func allCandidates(point: CGPoint, lines: [GLine]) -> [(target: DragTarget, dist: CGFloat)] {
        lines
            .map { (target: $0.target, dist: distToLine(point: point, a: $0.start, b: $0.end)) }
            .filter { $0.dist < hitRadius }
            .sorted { $0.dist < $1.dist }
    }

    private func isHorizontalTarget(_ t: DragTarget) -> Bool {
        switch t {
        case .marginTop, .marginBottom, .hSpacing: return true
        case .marginLeft, .marginRight, .vSpacing: return false
        }
    }

    private func distToLine(point: CGPoint, a: CGPoint, b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq < 0.001 {
            return hypot(point.x - a.x, point.y - a.y)
        }
        var t = ((point.x - a.x) * dx + (point.y - a.y) * dy) / lenSq
        t = max(0, min(1, t))
        let px = a.x + t * dx
        let py = a.y + t * dy
        return hypot(point.x - px, point.y - py)
    }
}
