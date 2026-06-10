import Foundation
import CoreGraphics

enum Corner {
    case topLeft, topRight, bottomLeft, bottomRight
}

/// 自由框的纯几何运算 — 无 UI 依赖, 全部可独测。
enum FreeformModel {
    static let minSize = 8

    /// 把矩形限制在 [0,W]×[0,H] 内; 宽高至少 minSize 且不超过图像。
    static func clamp(_ rect: CropRect, imageWidth: Int, imageHeight: Int) -> CropRect {
        let w = min(max(minSize, rect.width), imageWidth)
        let h = min(max(minSize, rect.height), imageHeight)
        let x = max(0, min(rect.x, imageWidth - w))
        let y = max(0, min(rect.y, imageHeight - h))
        return CropRect(x: x, y: y, width: w, height: h)
    }

    /// 平移; 宽高不变, 位置贴边即停。
    static func move(_ rect: CropRect, dx: Int, dy: Int, imageWidth: Int, imageHeight: Int) -> CropRect {
        let x = max(0, min(rect.x + dx, imageWidth - rect.width))
        let y = max(0, min(rect.y + dy, imageHeight - rect.height))
        return CropRect(x: x, y: y, width: rect.width, height: rect.height)
    }

    /// 拖某角, 对角点固定; 宽高不小于 minSize; 边界 clamp。
    static func resize(_ rect: CropRect, corner: Corner, dx: Int, dy: Int,
                       imageWidth: Int, imageHeight: Int) -> CropRect {
        var left = rect.x
        var top = rect.y
        var right = rect.x + rect.width
        var bottom = rect.y + rect.height

        switch corner {
        case .topLeft:     left += dx;  top += dy
        case .topRight:    right += dx; top += dy
        case .bottomLeft:  left += dx;  bottom += dy
        case .bottomRight: right += dx; bottom += dy
        }

        // 边界 clamp
        left = max(0, min(left, imageWidth))
        right = max(0, min(right, imageWidth))
        top = max(0, min(top, imageHeight))
        bottom = max(0, min(bottom, imageHeight))

        // 最小尺寸: 推回被拖动的那条边
        if right - left < minSize {
            switch corner {
            case .topLeft, .bottomLeft:   left = max(0, right - minSize)
            case .topRight, .bottomRight: right = min(imageWidth, left + minSize)
            }
        }
        if bottom - top < minSize {
            switch corner {
            case .topLeft, .topRight:       top = max(0, bottom - minSize)
            case .bottomLeft, .bottomRight: bottom = min(imageHeight, top + minSize)
            }
        }

        return CropRect(x: left, y: top,
                        width: max(minSize, right - left),
                        height: max(minSize, bottom - top))
    }

    /// 两个拖拽端点 → 规范化矩形 (处理反向拖拽); 面积过小返回 nil。
    static func makeRect(from a: CGPoint, to b: CGPoint,
                         imageWidth: Int, imageHeight: Int) -> CropRect? {
        let x0 = Int(min(a.x, b.x).rounded())
        let y0 = Int(min(a.y, b.y).rounded())
        let x1 = Int(max(a.x, b.x).rounded())
        let y1 = Int(max(a.y, b.y).rounded())
        let w = x1 - x0
        let h = y1 - y0
        if w < minSize || h < minSize { return nil }
        return clamp(CropRect(x: x0, y: y0, width: w, height: h),
                     imageWidth: imageWidth, imageHeight: imageHeight)
    }
}
