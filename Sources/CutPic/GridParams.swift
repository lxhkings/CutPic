import Foundation

enum GridMode: Equatable, Hashable {
    case rowCol(rows: Int, cols: Int)
    case pixelSize(tileW: Int, tileH: Int)
}

struct GridParams: Equatable {
    var mode: GridMode = .rowCol(rows: 1, cols: 1)
    var margin: Int = 0
    var spacing: Int = 0
}

struct CropRect: Equatable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int
}

struct GapDetectionResult: Equatable {
    let margin: Int
    let spacing: Int
    let rows: Int
    let cols: Int
}
