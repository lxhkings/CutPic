# CutPic 设计文档

**日期:** 2026-06-09
**类型:** macOS 桌面应用(SwiftUI 原生)

## 1. 目标

一个简单的 macOS 应用:导入单张图片,自动识别原图尺寸,按用户设定的网格参数把图片切割成多块,实时预览切割线,导出为 PNG。支持处理图块之间的间隙/分隔线,裁出的小图不含空白缝或分隔线。

## 2. 需求汇总

| 项 | 决定 |
|----|------|
| 核心功能 | 单张图片切割成网格/多块 |
| 网格参数 | 两种模式:① N×M 行列数 ② 每块像素尺寸 |
| 间隙处理 | 自动检测分隔线 + 手动 margin/spacing 覆盖 |
| 预览 | 实时叠加切割线,改参数即更新(所见即所得) |
| 批量 | 单张为主 |
| 输出格式 | PNG(保留 alpha) |

## 3. 技术方案

**SwiftUI 原生应用。**

- 无第三方运行时,包小,原生文件框,Core Graphics / ImageIO 裁图。
- 机器已具备工具链:`swiftc` 6.3.2、Xcode.app、Command Line Tools 均已安装。
- **不使用 Xcode IDE**:用 SwiftPM(`swift build`)命令行编译,脚本组装 `.app` bundle(`Contents/MacOS/二进制` + `Info.plist`)。纯文本/命令行工作流。

**放弃方案:** Tauri(跨平台但装链多,本项目无跨平台需求)、Electron(包体上百 MB,杀鸡用牛刀)。

## 4. 架构

单窗口 SwiftUI 应用,5 个隔离单元:

| 单元 | 职责 | 依赖 |
|------|------|------|
| `ImageLoader` | 加载图片、读宽高、转 CGImage | AppKit |
| `GridModel` | 参数 → 计算每块裁剪矩形(含间隙逻辑) | 无,纯算法 |
| `GapDetector` | 扫纯色行列带,自动找分隔线 | CGImage 像素读取 |
| `PreviewView` | Canvas 叠加网格线 | GridModel |
| `Exporter` | 按矩形裁 CGImage → 写 PNG | ImageIO |

核心是 `GridModel`(纯函数,可独测)与 `GapDetector`。

```
CutPic.app (SwiftUI, 单窗口)
├─ 导入图片 (拖拽 / 文件框)
├─ 读原图尺寸 → 显示
├─ 参数面板:模式切换 (N×M / 像素尺寸) + margin/spacing + 自动检测开关
├─ Canvas 实时预览:原图 + 叠加网格线/间隙带
└─ 导出:切块 → PNG → 选目标文件夹
```

## 5. 数据流

```
导入图片
   │
   ▼
ImageLoader → CGImage + (W,H)          ← 显示原尺寸
   │
   ▼
用户调参数 (ChangeEvent)
   │
   ├─ 自动检测开 → GapDetector(CGImage) → 推断 margin/spacing/线位置
   │                                        填回参数面板(可手动微调覆盖)
   ▼
GridModel.compute(W,H,params) → [CropRect]   ← 纯函数,参数变即重算
   │
   ├──────────────► PreviewView 叠加画 [CropRect] 边框(实时)
   │
   └─(点导出)────► Exporter: 逐 rect 裁 CGImage → PNG → 写盘
```

**关键不变量:** `GridModel.compute` 是单一数据源。预览和导出**使用同一份 `[CropRect]`**,保证所见即所得,无偏差。参数变 → 重算 → 重绘,单向数据流,由 SwiftUI `@Observable` 驱动。

## 6. GridModel 算法

两种模式最终都归一为「每块的 origin + size 列表」。

**N×M 模式:**
- 可用宽 = `W - 2*margin - (M-1)*spacing`,每块宽 `tileW = 可用宽 / M`。
- 可用高 = `H - 2*margin - (N-1)*spacing`,每块高 `tileH = 可用高 / N`。

**像素尺寸模式:**
- 每块固定 `tileW×tileH`,从 `margin` 起,步进 `tileW+spacing`,直到放不下。
- 余料(不整除部分)默认丢弃在右/下边。

**第 (r,c) 块矩形:**
```
x = margin + c*(tileW + spacing)
y = margin + r*(tileH + spacing)
rect = (x, y, tileW, tileH)   // 只含内容,跳过 spacing 带
```

## 7. GapDetector 算法

目标:找出哪些「行带/列带」是纯分隔线(空白或纯色线),推断 margin + spacing。

```
1. 投影法:
   - 列扫描:每一列像素,判断该列是否全为背景色 → 布尔数组 colIsBlank[W]
   - 行扫描同理 → rowIsBlank[H]
2. 背景色判定:取四角像素众数为背景色 bg。
   像素 ≈ bg(容差 tol,默认 8/255)视为背景。
   某列「空白」= 该列 blank 像素占比 > 95%。
3. 连续 blank 段 = 分隔带:
   - 段宽 → spacing
   - 首/尾 blank 段 → margin
   - 非 blank 段数 = 列数 M(行同理得 N)
4. 回填参数面板,用户可手动覆盖。
```

**边界与容差:**
- 透明 PNG:alpha=0 直接算背景,不看颜色。
- 容差 `tol` 暴露成滑杆,复杂背景误判时手动调。
- 检测失败(找不到规律)→ 回退默认 1×1,提示手动设网格。

**性能:** 投影 O(W·H) 单遍。大图先降采样到 ≤1024 边再扫。

## 8. 导出

- 目标文件夹:`NSOpenPanel` 选目录(默认原图同级新建 `<原图名>_tiles/`)。
- 命名:`<原图名>_r<行>_c<列>.png`,行列从 0 起。例:`cat_r0_c0.png`、`cat_r1_c2.png`。
- 格式:PNG(ImageIO `CGImageDestination`),保留 alpha。
- 写盘前查重名,覆盖前提示一次。
- 完成后显示「导出 N 块到 …」+ 按钮在 Finder 打开。

## 9. 错误处理

| 场景 | 处理 |
|------|------|
| 非图片/损坏文件 | 加载失败提示,不崩 |
| 网格参数 ≤0 或超原图 | 面板红字校验,导出禁用 |
| 像素模式块比原图大 | 提示,回退 1 块 |
| 自动检测无规律 | 回退 1×1 + 提示手动 |
| 目标夹无写权限 | 报错提示重选 |

## 10. 测试

核心纯逻辑用 SwiftPM `swift test` 覆盖,UI 层不强测。

| 测什么 | 用例 |
|--------|------|
| `GridModel` N×M | 900×600, 3×2, margin/spacing=0 → 6 块各 300×300;校验 origin |
| `GridModel` 像素 | 1000×1000, tile 256, spacing 8 → 块数 + 余料丢弃 |
| `GridModel` 含间隙 | margin 10 + spacing 5,校验 rect 跳过间隙带 |
| `GapDetector` | 合成图(纯色块+白缝)→ 断言推出正确 N/M/spacing |
| `Exporter` | 裁 1 块写临时 PNG → 读回校验尺寸 |
