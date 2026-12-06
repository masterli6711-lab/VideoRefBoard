# VideoRefBoard

<p align="center">
  <img src="assets/AppIcon.png" width="140" alt="VideoRefBoard Icon" />
</p>

一款面向视频剪辑师、动效师和创作者的 **macOS 原生多视频同屏比对参考板**（类似视频版 PureRef + ComfyUI 无限画布体验）。

基于 **SwiftUI + AVFoundation** 构建，直接调用 Apple Silicon 硬件解码（VideoToolbox），零外部依赖，支持跨全屏始终置顶。

## 核心功能

- **单窗口全媒体参考（视频 + 图片 + 文本）**：
  - **视频**：拖放多个视频文件进画布（或 `⌘O` 多选导入），自由拖动位置、拖右下角自由缩放（默认等比缩放，按住 `Shift` 自由拉伸），支持一键网格整理（`⌘G`）。
  - **图片**：支持 PNG / JPG / WEBP / HEIC / GIF 等高清图片原比例展示，悬停显示文件名与分辨率。
  - **文本直接显示**：拖入 TXT / MD / SRT / JSON / 代码等文本文件后直接渲染正文内容，支持字号缩放（`A-` / `A+`）、文本划词复制、一键复制全文与自由拉伸宽高。
- **ComfyUI 风格无限画布**：
  - 触控板双指捏合 / 鼠标滚轮以光标为中心缩放画布（`15% ～ 400%`）。
  - 触控板双指滑动 / 空白处左键拖动 / 鼠标中键任意处拖动自由平移画布。
  - 动态点阵背景网格实时跟随缩放和平移。
- **自动暂存与参考板库 (`⌘S` / `⌘B`)**：
  - **自动恢复上次未保存画布**：直接关闭软件再重新打开，自动原样恢复上次所有视频/图片/文本及其位置、大小与画布缩放。
  - **内置参考库侧边栏**：可将每次整理的参考命名保存，保存过的参考板直接显示在左侧「参考库」中，支持一键切换、覆盖更新、重命名、删除与新建空白画布（`⌘N`）。
- **始终置顶悬浮模式 (`⌘T`)**：开启后窗口始终叠放在其他应用（含全屏剪辑软件）上方，不会因点击其他窗口而被遮挡，同时支持 **35% ～ 100% 透明度滑块** 方便半透明对位。
- **视频比对专属控制**：
  - 默认静音 + 循环播放，避免多路视频声音打架。
  - 悬停渐隐控制条：单路开声/静音、循环开关、**0.25x ～ 2x 倍速切换**、进度条拖动、逐帧前后步进。
- **纯 SwiftUI 矢量图标**：内置遵循 Apple HIG 连续曲率超椭圆（Continuous Squircle）规范的程序化图标生成脚本 [make_icon.swift](make_icon.swift)。

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘O` | 导入视频（可多选） |
| `⌘T` | 切换始终置顶模式 |
| `Space` | 全部播放 / 暂停 |
| `←` / `→` | 选中视频逐帧步进（未选中时全部同步步进） |
| `⌘M` | 全部静音 / 取消静音 |
| `⌘G` | 一键网格排布 |
| `⌘+` / `⌘-` / `⌘0` | 放大 / 缩小 / 重置 100% 视图 |
| `F` / `⌘F` | 适应全部视频到当前视野 |
| `Delete` | 删除当前选中的视频 |

## 本地构建与打包

需要 macOS 13+ 及 Xcode Command Line Tools：

```bash
# 1. （可选）重新生成纯矢量 macOS 图标
swift make_icon.swift
iconutil -c icns assets/AppIcon.iconset -o assets/AppIcon.icns

# 2. 编译 Release 并打包为 VideoRefBoard.app
chmod +x build_app.sh
./build_app.sh
```

构建完成后，应用包位于 `dist/VideoRefBoard.app`，可直接拖入 `/Applications` 使用。

## 格式说明

原生 `AVFoundation` 完美支持 **MP4 / MOV / M4V / ProRes / HEVC**。如需播放 MKV / WebM 等封装格式，建议使用 `ffmpeg -i input.mkv -c copy output.mp4` 无损秒转封装。
