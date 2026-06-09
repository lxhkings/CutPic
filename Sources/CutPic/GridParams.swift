import Foundation

enum GridMode: Equatable, Hashable {
    case rowCol(rows: Int, cols: Int)
    case pixelSize(tileW: Int, tileH: Int)
}

struct GridParams: Equatable {
    var mode: GridMode = .rowCol(rows: 1, cols: 1)
    var marginTop: Int = 0
    var marginBottom: Int = 0
    var marginLeft: Int = 0
    var marginRight: Int = 0
    var spacing: Int = 0
}

struct CropRect: Equatable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int
}

struct GapDetectionResult: Equatable {
    let marginTop: Int
    let marginBottom: Int
    let marginLeft: Int
    let marginRight: Int
    let spacing: Int
    let rows: Int
    let cols: Int
}

enum DragTarget {
    case marginTop, marginBottom, marginLeft, marginRight
    case hSpacing(index: Int)
    case vSpacing(index: Int)
}
