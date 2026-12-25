# 爪印伙伴 · PawMate 🐾

把鼠标慢慢挪过桌面，小伙伴会迈着小步跟上。加快速度，它会甩着尾巴跑起来。停下来打字，它会悄悄让开。

**PawMate** is a native desktop companion for macOS and Windows. Pick one of 14 looks, preview its moves and apply it to your desktop. Your pointer stays usable. The app runs offline without an account.

### 下载内测版 · Download 0.18.0

**[Windows 10 / 11 · x64 下载安装包](https://github.com/jiaqi0817/PawMate/releases/download/v0.18.0/PawMate-0.18.0-Windows-x64-Setup.exe)**　｜　**[macOS 14+ · Apple 芯片下载 DMG](https://github.com/jiaqi0817/PawMate/releases/download/v0.18.0/PawMate-0.18.0-macOS-arm64.dmg)**

[安装说明与测试范围](https://github.com/jiaqi0817/PawMate/releases/tag/v0.18.0) · [SHA-256 校验值](https://github.com/jiaqi0817/PawMate/releases/download/v0.18.0/SHA256SUMS.txt)

Windows 版尚未签名，Mac 版采用本地签名、尚未公证。系统可能提示或阻止打开，请保留系统安全保护。

![伙伴中心中的小熊猫和八张可选伙伴卡片](artwork/gallery.png)

## 和它互动

| 你的操作 | 小伙伴的动作 |
| --- | --- |
| 轻移、加速、掉头 | 慢走、追跑、转身，尾巴随速度摆动 |
| 单击、双击 | 立即伸爪，双击时接上双爪扑拍 |
| 按住拖动文件 | 跟着图标移动，换方向时收爪换边 |
| 滚动、静止片刻 | 打个滚，闲下来会趴着打盹 |
| 键盘输入 | 暂时隐藏，明显移动鼠标后回来 |

在菜单栏或通知区域点爪印，打开伙伴中心。选一张卡片，左右拖动模型看不同角度，试播动作后点「应用到桌面」。经典猫咪和小狗各有四种毛色，还能选三花猫、比熊犬、小熊猫、垂耳兔、雪狐和大熊猫。

## Build

此仓库提供 **0.18.0 内测版源码**。以下命令从仓库根目录开始，使用 Apple 芯片 Mac、Xcode 命令行工具和 Python 3。构建工具首次下载依赖时需要联网。

### [macOS](macOS/README.md) · Swift & Metal

Apple Silicon, macOS 14 or later. Build the app, then optionally package it as a DMG.

```zsh
cd macOS
./build.command
# Optional
zsh Packaging/制作内测包.command
```

生成的应用位于 `macOS/爪印伙伴.app`，内测包在 `macOS/安装包/`。本地签名，尚未经过 Apple 公证。

### [Windows](Windows/README.md) · C++ & OpenGL

Windows 10/11 x64. Cross-compile with LLVM-MinGW and package with NSIS on an Apple Silicon Mac.

```zsh
cd Windows
zsh tools/bootstrap.zsh
zsh tools/build.zsh
zsh tools/pack.zsh
```

安装包输出到 `Windows/release/`。当前版本未使用 Authenticode 签名。已在 Wine 环境测试安装与卸载，真实 Windows 设备上的显卡、触控板与多屏表现仍需验证。

### 验证 / Checks

从仓库根目录运行以下命令，检查 Windows 着色器是否与 Metal 源码一致，并用模拟输入对比两端的动作。部分 macOS 历史版本对照测试需要单独的旧版工程，正常构建不依赖这些旧版。

```zsh
cd Windows
python3 tools/gpu_shaders.py --check
python3 tests/motion_compare.py
```

## License

项目自有源码采用 [MIT License](LICENSE)。第三方组件沿用各自的许可，见 [libwebp](Windows/assets/libwebp.txt)。Windows 打包时也会附上所用 LLVM 工具链的许可文件。
