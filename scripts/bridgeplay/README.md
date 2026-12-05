# 在 Whisky 里按游戏启用 Bridgeplay 2× 插帧

这是实验性移植，基于 frankea/Whisky 3.10.5 和 WhiskyWine 4.8.11，适用于 Apple 芯片的 Mac 和使用 Metal 呈现画面的游戏。只接入了 Bridgeplay 的进程内光流插帧，默认关闭。保留原版 Whisky 和 Windows Steam 也能用。无需安装完整的 Bridgeplay、授权录屏、修改 Steam.app 或重新导入 GPTK。

## 安装与使用

1. 从 [Whisky with Bridgeplay 的成功构建](https://github.com/SHD-ISAC/Whisky/actions/workflows/Bridgeplay.yml) 下载 **Whisky-Bridgeplay**。解压后保留整个目录，以下命令假定它位于下载文件夹。此包采用本地签名，未经 Apple 公证。

   想先验证插帧，可以运行下面的预览。它会在一个小窗口中先播放原始动画，然后启用 2×，最后输出未开启插帧时的呈现计数。此步骤不修改 Whisky、驱动或游戏。

   ```sh
   "$HOME/Downloads/Whisky-Bridgeplay/preview"
   ```

   如果预览中 `generated` 大于零，但 `presented` 始终为零，尚不能确认插帧已显示。对照末行 `Reference without FG`，检查原始动画是否有呈现时间戳。

2. 保存进度并退出所有 Whisky 容器里的程序和 Whisky。执行下面的命令。安装器核对原驱动的 SHA-256，备份后替换共享运行时的 winemac.so，并添加配套模块。所有使用该运行时的容器都会加载新版驱动。只有主动启用的游戏会加载插帧模块。

```sh
cd "$HOME/Downloads/Whisky-Bridgeplay"
/bin/bash runtime.sh install
```

3. **保留原版 Whisky** 时，运行下面的命令，在弹出的窗口选择实际绘制游戏的 .exe。比如《上古卷轴 IV：湮灭 重制版》选 OblivionRemastered-Win64-Shipping.exe。外置游戏库还需选择包含 drive_c 和 dosdevices 的容器根目录。

```sh
/bin/bash game.sh on
```

如果游戏安装在隐藏的资源库里，可以在 Whisky 打开容器的 C 盘，找到游戏文件后把它拖进选择窗口。也可以按 ⇧⌘G 输入完整路径。运行 `/bin/bash game.sh check` 可查看该游戏的开关状态。

也可使用同一次构建的 **Whisky-Test-App**，在「程序 → 游戏 .exe → 配置」打开「Bridgeplay 帧生成（2×）」。测试版与原版共用容器、运行时和首选项，请分开运行。不要为 Steam.exe 或启动器打开开关。

4. 在容器和游戏中关闭其他帧生成，DLSS 超分辨率可以保留。先测试离线单人游戏。正常从 Windows Steam 点「开始游戏」即可。每次修改开关只需重启游戏。将游戏移到另一个目录后，请重新选择。

## 验证与恢复

在终端运行下面的命令，再启动游戏。在移动镜头的场景观察几秒。按 Control-C 结束读取。

```sh
/usr/bin/log stream --level info --style compact --predicate 'subsystem == "com.franke.Whisky.Bridgeplay"'
```

出现 enabled 只证明模块已加载。查看 NP framegen stats 的 real、generated、presented 和 dropped。generated 持续大于零才表示实际生成了帧，同时要检查呈现和丢帧。游戏内帧数无法证明插帧。游戏与后端可能不兼容，遇到拖影、卡顿或闪退可关闭。请勿在禁止第三方模块的游戏中使用。

```sh
cd "$HOME/Downloads/Whisky-Bridgeplay"
/bin/bash game.sh off
/bin/bash runtime.sh status
```

要完全还原驱动，请先退出所有 Whisky 程序，再使用安装时的同一个包。

```sh
/bin/bash runtime.sh restore
```

此命令保留每个容器 .whisky-bridgeplay-2x 中的游戏偏好。重新安装后这些偏好会再次生效。升级 WhiskyWine 或更换测试包之前，建议先还原。安装器拒绝覆盖无法识别的文件。测试包只接受与 4.8.11 完全一致的原版 winemac.so。

## 源码与验证范围

- [Whisky](https://github.com/SHD-ISAC/Whisky)，GPL。构建内的 src/Whisky.txt 标明准确提交。src 内有源代码补丁、构建脚本、共用的游戏选择逻辑和测试。
- [Bridgeplay 0.7.74](https://github.com/raymondchins/Bridgeplay/tree/b88a8edb2967fa67de16ae33aed2a3ec8dd0df1f)，源自 NotProton，GPL。framegen.patch 将 overlay-shim 改为显式启动，保留 Metal 呈现路径和光流 2×。不启用完整 Steam 集成。随包提供原项目的许可与声明。
- [WineCX 11.19](https://github.com/dappermint/winecx/tree/9f3f6447844add700bc0dde650e4f398fd5f69ab)，LGPL-2.1-or-later。wine-driver.patch 在 Mac 图形驱动初始化时把当前 Windows 进程路径映射到容器中的实际文件，再检查该游戏是否启用。
- [构建流程](https://github.com/SHD-ISAC/Whisky/blob/feat/bridgeplay-frame-generation/.github/workflows/Bridgeplay.yml) 使用 macOS、Xcode、bison 和 mingw-w64。运行成品无需安装这些构建工具。自动测试覆盖路径隔离、安装和还原、启动器运行期间改变子程序的设置。有 Metal 设备时还会用合成画面测试生成帧，并在有显示器时记录窗口的呈现计数。这些测试未覆盖 Steam、GPTK、实际游戏和屏幕显示效果。
