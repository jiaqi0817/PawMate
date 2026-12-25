# 爪印伙伴 · PawMate 🐾

一款原生桌面鼠标伙伴，拥有 14 种外观。跟随光标、单击伸爪、双击扑拍、滚动打滚、静止打盹。无须账号或网络连接即可运行。

## 下载 / Download

前往本仓库的 Releases 获取 v0.18.0 内测版安装包和 SHA-256 校验值。

- macOS: Apple 芯片，macOS 14 及以上；本地签名，尚未经过 Apple 公证。
- Windows: Windows 10/11 x64；尚未使用 Authenticode 签名。已在 Wine 环境验证，真实 Windows 硬件与驱动兼容性仍需测试。

请核实下载来源，不要关闭操作系统的安全保护。

## 源码 / Source

- [macOS](macOS/README.md)：Swift、Metal、原生窗口。Apple 芯片 Mac 上执行 `cd macOS && ./build.command`。
- [Windows](Windows/README.md)：C++、OpenGL、NSIS；现有构建脚本面向 Apple 芯片 Mac 交叉编译，执行 `cd Windows && zsh tools/bootstrap.zsh && zsh tools/build.zsh && zsh tools/pack.zsh`。

部分历史版本对照测试依赖未包含的参考工程；正常构建不依赖它们。安装程序、开发缓存与历史存档不提交到源码仓库。

## License / 许可

项目自有源码采用 MIT License；第三方组件沿用原许可，例如 [libwebp notice](Windows/assets/libwebp.txt)。第三方工具与依赖不因本项目许可而改变授权。

PawMate is a native desktop cursor companion for macOS and Windows. This is a beta release. Issues and contributions are welcome.
