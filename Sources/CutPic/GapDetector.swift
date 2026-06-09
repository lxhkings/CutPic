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

        // 用均匀度检测间隙: 每一列/行独立判断色彩是否均匀
        let colIsBlank = scanColumnsForUniformity(
            pixels: pixels, width: sampleW, height: sampleH, tolerance: tolerance
        )
        let rowIsBlank = scanRowsForUniformity(
            pixels: pixels, width: sampleW, height: sampleH, tolerance: tolerance
        )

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

        let spacing = max(colResult.spacing, rowResult.spacing)

        return GapDetectionResult(
            marginTop: rowResult.marginStart,
            marginBottom: rowResult.marginEnd,
            marginLeft: colResult.marginStart,
            marginRight: colResult.marginEnd,
            spacing: spacing,
            rows: rowResult.segmentCount,
            cols: colResult.segmentCount
        )
    }
}

// MARK: - 内部类型

private struct SegmentInfo {
    let marginStart: Int
    let marginEnd: Int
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

// MARK: - 均匀度扫描(替代背景色匹配)

/// 判断每列是否色彩均匀(间隙列)。不依赖全局背景色,每列独立计算
private func scanColumnsForUniformity(
    pixels: [UInt8],
    width: Int,
    height: Int,
    tolerance: UInt8
) -> [Bool] {
    var result = [Bool](repeating: false, count: width)
    for x in 0..<width {
        result[x] = isColumnUniform(pixels: pixels, width: width, height: height, x: x, tolerance: tolerance)
    }
    return result
}

private func scanRowsForUniformity(
    pixels: [UInt8],
    width: Int,
    height: Int,
    tolerance: UInt8
) -> [Bool] {
    var result = [Bool](repeating: false, count: height)
    for y in 0..<height {
        result[y] = isRowUniform(pixels: pixels, width: width, height: height, y: y, tolerance: tolerance)
    }
    return result
}

/// 列均匀度: 计算该列均值,统计在容差内的像素占比,>95% 即均匀(间隙)
private func isColumnUniform(
    pixels: [UInt8],
    width: Int,
    height: Int,
    x: Int,
    tolerance: UInt8
) -> Bool {
    var sumR: Int = 0, sumG: Int = 0, sumB: Int = 0
    var opaqueCount = 0

    for y in 0..<height {
        let idx = (y * width + x) * 4
        let a = pixels[idx + 3]
        if a == 0 { continue }  // 透明像素单独处理
        sumR += Int(pixels[idx])
        sumG += Int(pixels[idx + 1])
        sumB += Int(pixels[idx + 2])
        opaqueCount += 1
    }

    if opaqueCount == 0 { return true }  // 全透明列 = 间隙
    let meanR = UInt8(sumR / opaqueCount)
    let meanG = UInt8(sumG / opaqueCount)
    let meanB = UInt8(sumB / opaqueCount)

    // 统计接近均值的像素
    var matchCount = 0
    for y in 0..<height {
        let idx = (y * width + x) * 4
        let a = pixels[idx + 3]
        if a == 0 {
            matchCount += 1  // 透明像素算匹配
            continue
        }
        let dr = abs(Int(pixels[idx]) - Int(meanR))
        let dg = abs(Int(pixels[idx + 1]) - Int(meanG))
        let db = abs(Int(pixels[idx + 2]) - Int(meanB))
        if dr <= Int(tolerance) && dg <= Int(tolerance) && db <= Int(tolerance) {
            matchCount += 1
        }
    }
    return Double(matchCount) / Double(height) > 0.95
}

/// 行均匀度
private func isRowUniform(
    pixels: [UInt8],
    width: Int,
    height: Int,
    y: Int,
    tolerance: UInt8
) -> Bool {
    var sumR: Int = 0, sumG: Int = 0, sumB: Int = 0
    var opaqueCount = 0

    for x in 0..<width {
        let idx = (y * width + x) * 4
        let a = pixels[idx + 3]
        if a == 0 { continue }
        sumR += Int(pixels[idx])
        sumG += Int(pixels[idx + 1])
        sumB += Int(pixels[idx + 2])
        opaqueCount += 1
    }

    if opaqueCount == 0 { return true }
    let meanR = UInt8(sumR / opaqueCount)
    let meanG = UInt8(sumG / opaqueCount)
    let meanB = UInt8(sumB / opaqueCount)

    var matchCount = 0
    for x in 0..<width {
        let idx = (y * width + x) * 4
        let a = pixels[idx + 3]
        if a == 0 {
            matchCount += 1
            continue
        }
        let dr = abs(Int(pixels[idx]) - Int(meanR))
        let dg = abs(Int(pixels[idx + 1]) - Int(meanG))
        let db = abs(Int(pixels[idx + 2]) - Int(meanB))
        if dr <= Int(tolerance) && dg <= Int(tolerance) && db <= Int(tolerance) {
            matchCount += 1
        }
    }
    return Double(matchCount) / Double(width) > 0.95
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

    // 首尾 blank 段 → marginStart / marginEnd
    let firstBlankLen = segments.first?.start == 0 ? segments.first!.len : 0
    let lastBlankLen = (segments.last.map { $0.start + $0.len == length ? $0.len : 0 }) ?? 0
    let marginStart = Int(Double(firstBlankLen) * scaleFactor + 0.5)
    let marginEnd = Int(Double(lastBlankLen) * scaleFactor + 0.5)

    // 内部 blank 段 → spacing(取平均)
    let innerBlanks = segments.filter { $0.start != 0 && $0.start + $0.len != length }
    let spacing: Int
    if innerBlanks.isEmpty {
        spacing = 0
    } else {
        let avgLen = Double(innerBlanks.reduce(0) { $0 + $1.len }) / Double(innerBlanks.count)
        spacing = Int(avgLen * scaleFactor + 0.5)
    }

    return SegmentInfo(marginStart: marginStart, marginEnd: marginEnd, spacing: spacing, segmentCount: segmentCount)
}
