# 在 Whisky 里按游戏启用 Bridgeplay 2× 插帧

这是实验性移植，基于 frankea/Whisky 3.10.5 和 WhiskyWine 4.8.11，适用于 Apple 芯片的 Mac 和使用 Metal 呈现画面的游戏。只接入了 Bridgeplay 的进程内光流插帧，默认关闭。保留原版 Whisky 和 Windows Steam 也能用。无需安装完整的 Bridgeplay、授权录屏、修改 Steam.app 或重新导入 GPTK。

## 安装与使用

1. 从 [PR #5](https://github.com/SHD-ISAC/Whisky/pull/5) 说明中下载已通过还原测试的 **Whisky-Bridgeplay**。完整解压到下载文件夹。此包采用本地签名，未经 Apple 公证。请勿安装旧构建 `850b6ca`。如果已经安装，直接按下文还原。

   想先验证插帧，可以运行下面的预览。它会在一个小窗口中先播放原始动画，然后启用 2×，最后输出未开启插帧时的呈现计数。此步骤不修改 Whisky、驱动或游戏。

   ```sh
   "$HOME/Downloads/Whisky-Bridgeplay/preview"
   ```

   如果预览中 `generated` 大于零，但 `presented` 始终为零，尚不能确认插帧已显示。对照末行 `Reference without FG`，检查原始动画是否有呈现时间戳。

2. 保存进度并退出所有 Whisky 容器里的程序和 Whisky。执行下面的命令。安装器核对原驱动和安装包的 SHA-256，保存原驱动和独立还原脚本，再替换共享运行时的 winemac.so。所有使用该运行时的容器都会加载新版驱动。只有主动启用的游戏会加载插帧模块。驱动在加载前再次核对模块，文件缺失或损坏时跳过插帧。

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

出现 enabled 只证明模块已加载。查看 NP framegen stats 的 real、generated、presented 和 dropped。generated 记录生成帧，presented 合并统计原始帧和生成帧的呈现时间戳。即使两项都大于零，也无法据此确认屏幕显示了生成帧。游戏内帧数同样无法证明插帧。游戏与后端可能不兼容，遇到拖影、卡顿或闪退可关闭。请勿在禁止第三方模块的游戏中使用。

```sh
cd "$HOME/Downloads/Whisky-Bridgeplay"
/bin/bash game.sh off
/bin/bash runtime.sh status
```

**还原原版驱动**前请保存进度，退出所有容器里的程序和 Whisky。新版安装时会在原驱动备份旁保存一份脚本。即使整个下载目录已删除，也可以直接运行下面的命令。自定义运行时请改用该运行时内的脚本。

```sh
/bin/bash "$HOME/Library/Application Support/com.franke.Whisky/Libraries/Wine/lib/wine/x86_64-unix/.whisky-bridgeplay-runtime.sh" restore
```

也可以运行安装时那个构建的 `runtime.sh restore`。

**已装旧构建 `850b6ca`** 时，打开[独立还原脚本](https://github.com/SHD-ISAC/Whisky/blob/8d90392b65f80b3edfeab8da9ddca5219d480170/scripts/bridgeplay/runtime.sh)，点击 **Download raw file** 保存为 `~/Downloads/runtime.sh`，再执行下面的命令。脚本可直接识别这版旧驱动，无需下载新包、重新安装或保留旧包。请确认命令指向刚下载的文件。

```sh
/bin/bash "$HOME/Downloads/runtime.sh" restore
```

脚本只允许替换已识别的驱动，且备份必须与 WhiskyWine 4.8.11 原驱动完全一致。还原后会逐字节比对，再清理备份、匹配的插帧模块、安装记录和独立脚本。出现 `Preserved unrecognized` 时，列出的文件会留在原处，原驱动不会加载它们。重新安装前请核实并移走这些文件。若当前驱动来源不明或备份损坏，脚本会拒绝覆盖。请先确认正在使用的运行时和构建版本。

每个容器的 `.whisky-bridgeplay-2x` 游戏偏好会保留。重新安装后这些偏好会再次生效。升级 WhiskyWine 或更换测试包前请先还原。测试版 Whisky 会校验驱动、模块、备份和还原脚本。文件不完整或仅有旧版安装记录时，仍可关闭已有开关。

## 源码与验证范围

- [Whisky](https://github.com/SHD-ISAC/Whisky)，GPL。构建内的 src/Whisky.txt 标明准确提交。src 内有源代码补丁、构建脚本、共用的游戏选择逻辑和测试。
- [Bridgeplay 0.7.74](https://github.com/raymondchins/Bridgeplay/tree/b88a8edb2967fa67de16ae33aed2a3ec8dd0df1f)，源自 NotProton，GPL。framegen.patch 将 overlay-shim 改为显式启动，保留 Metal 呈现路径和光流 2×。不启用完整 Steam 集成。随包提供原项目的许可与声明。
- [WineCX 11.19](https://github.com/dappermint/winecx/tree/9f3f6447844add700bc0dde650e4f398fd5f69ab)，LGPL-2.1-or-later。wine-driver.patch 在 Mac 图形驱动初始化时把当前 Windows 进程路径映射到容器中的实际文件，再检查该游戏是否启用。
- [构建流程](https://github.com/SHD-ISAC/Whisky/blob/feat/bridgeplay-frame-generation/.github/workflows/Bridgeplay.yml) 使用 macOS、Xcode、bison 和 mingw-w64。运行成品无需安装这些构建工具。自动测试使用临时运行时，覆盖路径隔离、安装包与模块损坏或缺失、驱动逐字节还原，以及启动器运行期间改变子程序设置。Windows 测试程序还会在模块损坏和驱动还原后分别创建窗口。有 Metal 设备时会用合成画面测试生成帧，并在有显示器时记录窗口的呈现计数。这些测试未覆盖 Steam、GPTK、实际游戏和屏幕显示效果。
