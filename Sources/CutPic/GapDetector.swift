import CoreGraphics

struct GapDetector {

    /// 自动检测图片中的分隔线,返回 margin/spacing/行列数
    /// 检测失败(找不到规律)时返回 nil
    static func detect(cgImage: CGImage, tolerance: UInt8 = 8) -> GapDetectionResult? {
        let fullW = cgImage.width
        let fullH = cgImage.height

        // 大图降采样到最长边 ≤ 1024
        let maxDim = max(fullW, fullH)
        let scale = maxDim > 1024 ? Double(1024) / Double(maxDim) : 1.0
        let sampleW = max(1, Int(Double(fullW) * scale))
        let sampleH = max(1, Int(Double(fullH) * scale))

        guard let pixels = readPixels(cgImage: cgImage, targetWidth: sampleW, targetHeight: sampleH) else {
            return nil
        }

        // 确定背景色(取四角像素众数)
        let bg = detectBackgroundColor(pixels: pixels, width: sampleW, height: sampleH, tolerance: tolerance)

        // 行列扫描
        let colIsBlank = scanColumns(pixels: pixels, width: sampleW, height: sampleH, bg: bg, tolerance: tolerance)
        let rowIsBlank = scanRows(pixels: pixels, width: sampleW, height: sampleH, bg: bg, tolerance: tolerance)

        // 从 blank 段推断参数(还原到原图坐标)
        guard let colResult = inferFromBlankSegments(
            blankArray: colIsBlank,
            length: sampleW,
            scale: scale,
            fullLength: fullW
        ) else { return nil }

        guard let rowResult = inferFromBlankSegments(
            blankArray: rowIsBlank,
            length: sampleH,
            scale: scale,
            fullLength: fullH
        ) else { return nil }

        // margin 取行列中较小的,spacing 取行列中较大的
        let margin = min(colResult.margin, rowResult.margin)
        let spacing = max(colResult.spacing, rowResult.spacing)

        return GapDetectionResult(
            margin: margin,
            spacing: spacing,
            rows: rowResult.segmentCount,
            cols: colResult.segmentCount
        )
    }
}

// MARK: - 内部类型

private struct SegmentInfo {
    let margin: Int
    let spacing: Int
    let segmentCount: Int
}

// MARK: - 像素读取

private func readPixels(cgImage: CGImage, targetWidth: Int, targetHeight: Int) -> [UInt8]? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bytesPerPixel = 4
    let bytesPerRow = bytesPerPixel * targetWidth
    var pixels = [UInt8](repeating: 0, count: targetWidth * targetHeight * bytesPerPixel)

    guard let context = CGContext(
        data: &pixels,
        width: targetWidth,
        height: targetHeight,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let rect = CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight)
    context.draw(cgImage, in: rect)
    return pixels
}

// MARK: - 背景色检测

private func detectBackgroundColor(
    pixels: [UInt8],
    width: Int,
    height: Int,
    tolerance: UInt8
) -> (r: UInt8, g: UInt8, b: UInt8) {
    let corners = [
        (0, 0),
        (width - 3, 0),
        (0, height - 3),
        (width - 3, height - 3)
    ]
    var colorCounts: [String: Int] = [:]

    for (cx, cy) in corners {
        let sx = max(0, cx)
        let sy = max(0, cy)
        for y in sy..<min(height, sy + 3) {
            for x in sx..<min(width, sx + 3) {
                let idx = (y * width + x) * 4
                let key = "\(pixels[idx])_\(pixels[idx+1])_\(pixels[idx+2])"
                colorCounts[key, default: 0] += 1
            }
        }
    }

    if let dominant = colorCounts.max(by: { $0.value < $1.value }) {
        let parts = dominant.key.split(separator: "_").compactMap { UInt8($0) }
        if parts.count == 3 {
            return (parts[0], parts[1], parts[2])
        }
    }
    return (255, 255, 255)
}

// MARK: - 行列扫描

private func scanColumns(
    pixels: [UInt8],
    width: Int,
    height: Int,
    bg: (r: UInt8, g: UInt8, b: UInt8),
    tolerance: UInt8
) -> [Bool] {
    var result = [Bool](repeating: false, count: width)
    for x in 0..<width {
        var blankCount = 0
        for y in 0..<height {
            let idx = (y * width + x) * 4
            let a = pixels[idx + 3]
            if a == 0 {
                blankCount += 1
                continue
            }
            let dr = abs(Int(pixels[idx]) - Int(bg.r))
            let dg = abs(Int(pixels[idx + 1]) - Int(bg.g))
            let db = abs(Int(pixels[idx + 2]) - Int(bg.b))
            if dr <= Int(tolerance) && dg <= Int(tolerance) && db <= Int(tolerance) {
                blankCount += 1
            }
        }
        result[x] = Double(blankCount) / Double(height) > 0.95
    }
    return result
}

private func scanRows(
    pixels: [UInt8],
    width: Int,
    height: Int,
    bg: (r: UInt8, g: UInt8, b: UInt8),
    tolerance: UInt8
) -> [Bool] {
    var result = [Bool](repeating: false, count: height)
    for y in 0..<height {
        var blankCount = 0
        for x in 0..<width {
            let idx = (y * width + x) * 4
            let a = pixels[idx + 3]
            if a == 0 {
                blankCount += 1
                continue
            }
            let dr = abs(Int(pixels[idx]) - Int(bg.r))
            let dg = abs(Int(pixels[idx + 1]) - Int(bg.g))
            let db = abs(Int(pixels[idx + 2]) - Int(bg.b))
            if dr <= Int(tolerance) && dg <= Int(tolerance) && db <= Int(tolerance) {
                blankCount += 1
            }
        }
        result[y] = Double(blankCount) / Double(width) > 0.95
    }
    return result
}

// MARK: - 从 blank 段推断参数

private func inferFromBlankSegments(
    blankArray: [Bool],
    length: Int,
    scale: Double,
    fullLength: Int
) -> SegmentInfo? {
    // 找出连续 blank 段
    var segments: [(start: Int, len: Int)] = []
    var i = 0
    while i < length {
        if blankArray[i] {
            var j = i
            while j < length && blankArray[j] { j += 1 }
            segments.append((i, j - i))
            i = j
        } else {
            i += 1
        }
    }

    // 找非 blank 段数
    var nonBlankRuns: [Int] = []
    i = 0
    while i < length {
        if !blankArray[i] {
            var j = i
            while j < length && !blankArray[j] { j += 1 }
            nonBlankRuns.append(j - i)
            i = j
        } else {
            i += 1
        }
    }

    guard !nonBlankRuns.isEmpty else { return nil }

    // 检查非空白段宽度是否一致(在容差内)
    let avgWidth = Double(nonBlankRuns.reduce(0, +)) / Double(nonBlankRuns.count)
    for w in nonBlankRuns {
        if abs(Double(w) - avgWidth) / avgWidth > 0.2 { return nil }
    }

    let segmentCount = nonBlankRuns.count
    if segmentCount <= 1 { return nil }
    let scaleFactor = Double(fullLength) / Double(length)

    // 首尾 blank 段 → margin
    let firstBlankLen = segments.first?.start == 0 ? segments.first!.len : 0
    let lastBlankLen = (segments.last.map { $0.start + $0.len == length ? $0.len : 0 }) ?? 0
    let margin = Int(Double(max(firstBlankLen, lastBlankLen)) * scaleFactor + 0.5)

    // 内部 blank 段 → spacing(取平均)
    let innerBlanks = segments.filter { $0.start != 0 && $0.start + $0.len != length }
    let spacing: Int
    if innerBlanks.isEmpty {
        spacing = 0
    } else {
        let avgLen = Double(innerBlanks.reduce(0) { $0 + $1.len }) / Double(innerBlanks.count)
        spacing = Int(avgLen * scaleFactor + 0.5)
    }

    return SegmentInfo(margin: margin, spacing: spacing, segmentCount: segmentCount)
}
