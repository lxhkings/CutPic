# 导出压缩 / 限宽设计

日期: 2026-06-10

## 目标

导出的切图用于微信公众号文章。当前只导出 PNG(无损、体积大),单图常超公众号上传上限,且像素远大于展示需要。新增导出选项,让用户控制**格式**、**JPEG 质量**、**最大宽度**,显著减小文件体积。

## 范围

- 在导出功能块增加可调控件:格式选择、质量滑块、限宽开关 + 数字输入。
- Exporter 支持 JPEG 输出与等比缩小。
- 不做:配置持久化(仅会话内有效)、多格式批量导出、裁剪逻辑改动。

## 数据模型

在 `GridParams.swift` 新增导出设置(或独立 `ExportSettings` 结构,挂到 `AppState`)。

| 字段 | 类型 | 默认 | 说明 |
|------|------|------|------|
| `format` | enum `ExportFormat { case png, jpeg }` | `.jpeg` | 输出格式 |
| `jpegQuality` | Double (0.0–1.0) | 0.8 | 仅 JPEG 用;UI 滑块可调 |
| `limitWidth` | Bool | true | 是否限制最大宽度 |
| `maxWidth` | Int | 1080 | 每块最大宽度(px);自由数字输入 |

## 限宽语义

- 作用于**每一块导出图**(非整图)。公众号按单图上传,限单块宽最贴合场景。
- 块宽 > `maxWidth` → 等比缩小到宽度 = `maxWidth`(高度按比例)。
- 块宽 ≤ `maxWidth` → 不缩放(**绝不放大**)。
- `limitWidth == false` → 跳过缩放,原尺寸输出。

## UI

位置: `ParameterPanel.swift` 导出按钮上方,新增一组控件(在 `Divider()` 与导出 Button 之间)。

```
格式:  ( PNG | JPEG )          ← Picker (segmented)
质量:  [====O====] 80%         ← Slider(0.1–1.0),仅 format == .jpeg 时显示
限宽:  [✓] 最大宽度 [ 1080 ] px ← Toggle + 数字框(Toggle 关时数字框禁用)
[ 导出 JPEG ]                   ← 按钮文字随格式: "导出 JPEG" / "导出 PNG"
```

## Exporter 改造

`Exporter.swift`:

1. `writePNG(cgImage:rect:to:)` 改造为通用 `writeImage(cgImage:rect:to:format:quality:maxWidth:)`。
   - 裁剪得到 `cropped`(同现逻辑)。
   - 若 `maxWidth != nil && cropped.width > maxWidth` → `cropped = resize(cropped, toWidth: maxWidth)`。
   - 按 `format` 选 `UTType.png` / `UTType.jpeg`。
   - JPEG: `CGImageDestinationAddImage` 时传 `[kCGImageDestinationLossyCompressionQuality: quality]`。
2. `resize(_ image: CGImage, toWidth: Int) -> CGImage`:用 `CGContext` 重绘到目标尺寸,保持宽高比,`interpolationQuality = .high`。
3. `export(...)` / `exportSequential(...)` 透传 `format / quality / maxWidth`。
4. 文件名扩展随格式:`.jpg`(jpeg)/ `.png`(png)。命名规则其余不变:
   - 网格: `export_r<row>_c<col>.<ext>`
   - 自由框: `export_<n>.<ext>`

## 调用链

`AppState.triggerExport()` 读取导出设置,传入 `Exporter.export` / `exportSequential`。完成提示文字按当前格式即可(如 "已导出 N 块")。

## 错误处理

沿用现有 `ExporterError`(创建目标失败 / 写入失败)。`resize` 失败(理论极少)时回退用原 `cropped` 写出,避免整批中断。

## 测试

`Tests/` 加单元测试:

| 用例 | 验证 |
|------|------|
| JPEG 导出 | 输出文件存在、扩展名 `.jpg`、可被 ImageIO 读回 |
| 限宽缩小 | 源块宽 > maxWidth,输出宽 == maxWidth,宽高比保持 |
| 不放大 | 源块宽 < maxWidth,输出宽 == 源宽 |
| 关闭限宽 | 输出宽 == 源块宽 |
| PNG 仍可用 | format == .png 路径回归正常 |
