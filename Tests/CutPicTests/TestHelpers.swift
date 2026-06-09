import CoreGraphics

/// 创建纯色测试用 CGImage
func createTestImage(width: Int, height: Int, color: (r: UInt8, g: UInt8, b: UInt8, a: UInt8) = (255, 0, 0, 255)) -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bytesPerPixel = 4
    let bytesPerRow = bytesPerPixel * width
    var pixels = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

    for i in 0..<(width * height) {
        pixels[i * 4 + 0] = color.r
        pixels[i * 4 + 1] = color.g
        pixels[i * 4 + 2] = color.b
        pixels[i * 4 + 3] = color.a
    }

    let context = CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return context.makeImage()!
}

/// 创建合成图:纯色块 + 白色间隙
func createGridImage(
    tileW: Int, tileH: Int,
    gapW: Int, gapH: Int,
    margin: Int,
    cols: Int, rows: Int,
    gapColor: (r: UInt8, g: UInt8, b: UInt8) = (255, 255, 255)
) -> CGImage {
    let imgW = 2 * margin + cols * tileW + (cols - 1) * gapW
    let imgH = 2 * margin + rows * tileH + (rows - 1) * gapH

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bytesPerPixel = 4
    let bytesPerRow = bytesPerPixel * imgW
    var pixels = [UInt8](repeating: 0, count: imgW * imgH * bytesPerPixel)

    // 填充背景(间隙色)
    for i in 0..<(imgW * imgH) {
        pixels[i * 4 + 0] = gapColor.r
        pixels[i * 4 + 1] = gapColor.g
        pixels[i * 4 + 2] = gapColor.b
        pixels[i * 4 + 3] = 255
    }

    // 填充纯色块
    for r in 0..<rows {
        for c in 0..<cols {
            let startX = margin + c * (tileW + gapW)
            let startY = margin + r * (tileH + gapH)
            let blockR = UInt8((r * 60 + 40) % 256)
            let blockG = UInt8((c * 60 + 40) % 256)
            let blockB = UInt8(100)

            for y in startY..<(startY + tileH) {
                for x in startX..<(startX + tileW) {
                    let idx = (y * imgW + x) * 4
                    pixels[idx + 0] = blockR
                    pixels[idx + 1] = blockG
                    pixels[idx + 2] = blockB
                    pixels[idx + 3] = 255
                }
            }
        }
    }

    let context = CGContext(
        data: &pixels,
        width: imgW,
        height: imgH,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return context.makeImage()!
}
