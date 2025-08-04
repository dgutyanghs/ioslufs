# VideoLUFSAdjuster - 视频响度调节器

一个iOS应用，用于调节视频文件的LUFS（Loudness Units relative to Full Scale）响度级别。

## 功能特性

- 🎵 支持视频音频LUFS响度分析
- 🎛️ 提供四个预设响度级别：-10dB, -12dB, -16dB, -24dB
- 📱 兼容iOS 14.1+系统
- 🎬 保持视频质量，仅调节音频响度
- 💾 自动保存处理后的视频到相册

## 系统要求

- iOS 14.1 或更高版本
- iPhone/iPad设备
- 相册访问权限

## 技术实现

### 核心技术
- **SwiftUI** - 现代化的用户界面
- **AVFoundation** - 音视频处理框架
- **Accelerate** - 高性能数学计算

### LUFS计算算法
应用实现了简化版的LUFS计算算法，包括：
- 高通滤波器（38Hz截止频率）
- 400ms时间窗口的响度分析
- 积分响度计算（移除最低10%的数据）

### 音频处理流程
1. **分析阶段**：读取视频音频轨道，计算当前LUFS值
2. **计算增益**：根据目标LUFS计算所需的音频增益调整
3. **应用处理**：使用AVFoundation的AudioMix应用音频增益
4. **导出视频**：保持视频质量，仅重新编码音频部分

## 使用方法

1. **选择视频**：点击"选择视频"按钮从相册中选择要处理的视频
2. **选择目标响度**：从四个预设级别中选择目标LUFS值
3. **开始处理**：点击"开始处理"按钮开始音频调节
4. **保存结果**：处理完成后，调节后的视频会自动保存到相册

## 预设响度级别说明

| 级别 | 用途 | 适用场景 |
|------|------|----------|
| -10 LUFS | 高响度 | 音乐制作、俱乐部播放 |
| -12 LUFS | 中高响度 | 流媒体音乐平台 |
| -16 LUFS | 标准响度 | 广播电视标准 |
| -24 LUFS | 低响度 | 电影、纪录片 |

## 项目结构

```
VideoLUFSAdjuster/
├── VideoLUFSAdjusterApp.swift    # 应用入口
├── ContentView.swift              # 主界面
├── AudioProcessor.swift           # 音频处理核心
└── VideoLUFSAdjuster.xcodeproj/   # Xcode项目文件
```

## 开发说明

### 构建要求
- Xcode 12.0+
- Swift 5.0+
- iOS 14.1+ Deployment Target

### 关键组件

#### AudioProcessor
负责音频分析和处理的核心类：
- `adjustVideoLUFS()` - 主要处理方法
- `analyzeLUFSWithAVFoundation()` - LUFS分析
- `calculateLUFS()` - LUFS计算算法
- `applyAudioGainWithAVFoundation()` - 音频增益应用

#### ContentView
SwiftUI界面组件：
- iOS 14兼容的视频选择器
- 响度级别选择界面
- 处理进度显示

## 注意事项

1. **处理时间**：视频处理时间取决于视频长度和设备性能
2. **存储空间**：确保设备有足够空间存储处理后的视频
3. **音质影响**：大幅度的响度调整可能影响音频质量
4. **增益限制**：系统自动限制增益调整范围在-30dB到+20dB之间

## 许可证

本项目仅供学习和研究使用。

## 贡献

欢迎提交Issue和Pull Request来改进这个项目。

---

**注意**：这是一个简化版的LUFS实现。在专业音频制作中，建议使用专业的音频处理软件进行精确的LUFS调节。