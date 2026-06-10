# CutPic 自由框模式设计文档

**日期:** 2026-06-10
**类型:** 现有 macOS 应用(SwiftUI)新增功能

## 1. 目标

在现有网格切割之外,新增独立的「自由框」模式:用户在图片上任意拖出矩形框,可选中、移动、缩放、删除、数值精调,每个框导出为一张 PNG。用于网格无法表达的不规则切割(有些边框不需要裁出来)。

## 2. 需求汇总

| 项 | 决定 |
|----|------|
| 模式关系 | 独立第 3 模式,空白开始,所有框手画 |
| 编辑操作 | 拖画新框 / 选中后移动 / 缩放 / 删除 / 坐标尺寸数值编辑 |
| 缩放手柄 | 仅 4 角(不做边中点) |
| 网格模式 | 完全不动,与自由框互不干扰 |
| 输出 | PNG,按创建顺序序号命名 |

## 3. 数据模型与模式集成

在 `AppState` 新增:

```swift
enum EditMode { case grid, freeform }
var editMode: EditMode = .grid
var freeformBoxes: [CropRect] = []      // 自由框 = 裁剪矩形
var selectedBoxIndex: Int? = nil
```

**cropRects 来源按模式分叉(单一数据源原则不变):**

| 模式 | `cropRects` 来源 |
|------|-----------------|
| grid (rowCol / pixelSize) | `GridModel.compute(...)`(现有,不改) |
| freeform | 直接 = `freeformBoxes`,不经 GridModel |

- 网格那套(`GridParams`、margin/spacing、拖线 `handleLineDrag`、`isCustomMode`)在 freeform 下全部旁路。
- 切换模式保留各自数据:freeform 切回 grid,`freeformBoxes` 保留;切走时清空 `selectedBoxIndex`。
- `ParameterPanel` 的模式 `Picker` 由 2 段扩为 3 段:`N×M 行列 / 像素尺寸 / 自由框`。freeform 时隐藏 margin/spacing/显示线组,改显示「选中框 x/y/宽/高 + 删除按钮」。

**新增纯逻辑文件 `FreeformModel.swift`**(无 UI 依赖,可独测):框的 clamp / 移动 / 缩放数学。`PreviewView` 只渲染 + 转发手势,不含业务。

## 4. Canvas 交互(freeform 模式)

`PreviewView` 增加 freeform 分支;grid 的拖线逻辑原样保留,按 `editMode` 切。所有手势用图像坐标(经现有 `makeTransform` 换算)。

**鼠标按下命中优先级:**
```
1. 选中框的 4 角手柄(hitRadius 内) → resize
2. 某框内部                        → 选中 + move
3. 空白处                          → 画新框
```

| 操作 | 手势 | 行为 |
|------|------|------|
| 画新框 | 空白拖 | start→current 成矩形实时画;松手面积 < 8×8px 丢弃,否则加入 `freeformBoxes` 并选中 |
| 选中 | 点框内 | `selectedBoxIndex` = 该框;高亮 + 画 4 角手柄 |
| 移动 | 选中框内拖 | 整框平移 `FreeformModel.move` |
| 缩放 | 拖 4 角手柄 | 对角固定 `FreeformModel.resize`,最小 8px |
| 删除 | 选中 + Delete 键 | 删 `selectedBoxIndex` 对应框,清选中 |

Delete 键:`ContentView` 加 `.onDeleteCommand { appState.deleteSelectedBox() }`(仅 freeform 有框选中时生效)。

**约束(全在 `FreeformModel` 纯函数内):**
- 所有框 clamp 在图像边界内。
- 最小尺寸 8px,resize 不缩到更小。
- 允许多框重叠。

**渲染:**
- 未选中框:细蓝边框。
- 选中框:高亮边框 + 4 个小方块角手柄。
- 画框中:虚线实时预览。

## 5. FreeformModel 接口

```swift
enum Corner { case topLeft, topRight, bottomLeft, bottomRight }

enum FreeformModel {
    static let minSize = 8

    /// 把矩形限制在 [0,W]×[0,H] 内;尺寸不足 minSize 时保证至少 minSize(在界内)
    static func clamp(_ rect: CropRect, imageWidth: Int, imageHeight: Int) -> CropRect

    /// 平移后 clamp 回界内(不改宽高,贴边即停)
    static func move(_ rect: CropRect, dx: Int, dy: Int, imageWidth: Int, imageHeight: Int) -> CropRect

    /// 拖某角,对角点固定;宽高不小于 minSize;clamp 在界内
    static func resize(_ rect: CropRect, corner: Corner, dx: Int, dy: Int, imageWidth: Int, imageHeight: Int) -> CropRect

    /// 从两个拖拽端点构造规范化矩形(处理反向拖拽)
    static func makeRect(from a: CGPoint, to b: CGPoint, imageWidth: Int, imageHeight: Int) -> CropRect?
    // 面积 < minSize×minSize 返回 nil
}
```

`CropRect` 复用现有定义(`x/y/width/height: Int`,见 `GridParams.swift`)。

## 6. 导出

现有 `Exporter.export` 用 row/col 命名。freeform 走顺序号:

- 命名 `<base>_<n>.png`,n 从 1 起,按创建顺序(即 `freeformBoxes` 数组顺序)。
- `AppState.triggerExport` 按 `editMode` 分叉:
  - grid:走现有 row/col 命名。
  - freeform:每个 box 包成导出项,走序号命名。
- `Exporter` 增加序号命名路径,不破坏现有 grid 命名(grid 测试须仍通过)。

## 7. 数值编辑面板(freeform 选中框时)

- 显示选中框 x/y/宽/高 四个 `labeledControl`(复用 `ParameterPanel` 现成辅助)。
- 改值 → `FreeformModel.clamp` 后写回 `freeformBoxes[idx]`。
- 无选中 → 显示提示「点选或拖画一个框」。

## 8. 错误处理 / 边界

| 场景 | 处理 |
|------|------|
| 画框面积 < 8×8 | 丢弃,不加入 |
| 框拖出图像 | clamp 回边界内 |
| resize 缩到 < 8px | 卡 8px |
| freeform 无框就导出 | 导出按钮禁用 |
| 删除后无选中 | 数值面板回提示态 |
| 切 grid↔freeform | 各自数据保留,`selectedBoxIndex` 切走时清空 |
| 未导入图片 | freeform 画框禁用(无图无坐标系) |

## 9. 测试

`FreeformModel` 纯函数全覆盖 + freeform 导出命名,SwiftPM `swift test`。UI 手势层不强测。

| 测什么 | 用例 |
|--------|------|
| clamp | x=-10 → clamp 到 0;超右边 → 卡 W |
| move | +dx/+dy 平移;贴边再移 → 不出界 |
| resize 角 | 拖右下角 +10 → 宽高 +10,左上角不动 |
| resize 最小 | 缩到 < 8 → 卡 8px |
| makeRect 丢弃 | 5×5 端点 → nil;20×20 → 有效框 |
| makeRect 反向 | 终点在起点左上 → 仍得正向规范矩形 |
| freeform 导出命名 | 3 框 → `export_1/2/3.png`,读回校验尺寸 |
| grid 导出未回归 | 现有 row/col 命名测试仍通过 |

## 10. 涉及文件

| 文件 | 改动 |
|------|------|
| `Sources/CutPic/FreeformModel.swift` | 新建,纯几何逻辑 |
| `Sources/CutPic/AppState.swift` | 加 editMode/freeformBoxes/selectedBoxIndex + 增删改框方法 + triggerExport 分叉 |
| `Sources/CutPic/PreviewView.swift` | 加 freeform 渲染 + 手势分支 |
| `Sources/CutPic/ParameterPanel.swift` | Picker 扩 3 段;freeform 数值面板 |
| `Sources/CutPic/ContentView.swift` | `.onDeleteCommand` 删框 |
| `Sources/CutPic/Exporter.swift` | 序号命名路径 |
| `Tests/CutPicTests/FreeformModelTests.swift` | 新建 |
| `Tests/CutPicTests/ExporterTests.swift` | 加 freeform 命名用例 |
