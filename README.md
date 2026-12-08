# Orca-智乃皮肤优化

给 Stably Orca 桌面版的香风智乃同人主题。冰蓝、紫罗兰与香槟金的弧线绕过面部，沿发丝外缘和杯沿掠过。多彩线稿随扫光点亮，杯沿的柔光接入彩色的雪夜咖啡馆。内置开屏完整播放 7.60 秒，配有立体声风铃和日中文问候字幕。开屏动画目标为 60 fps，macOS 14 及以上使用显示同步回调。底部进度条显示本次开屏的播放进度，点击画面即可跳过，移到右下角胶囊会亮起边框。开屏窗口取得键盘焦点时，也可按 Esc、空格或 Enter 跳过。淡出后，Q 版智乃和提比出现在 Orca 窗口的右下角。

![Orca · 雪夜咖啡馆启动界面](docs/startup-preview.png)

![Q 版香风智乃与提比桌宠及双语气泡](docs/pet-preview.png)

## 在 macOS 上使用

需要 macOS 13.4 或更高版本，以及已安装的 Orca 桌面版。macOS 通用包同时支持 Apple 芯片和 Intel Mac。解压后，将 `Orca Chino.app` 拖进「应用程序」并双击打开即可。预编译版无需安装编译工具、Python 或额外素材，也无需 API Key。[下载主题助手](https://github.com/MoonPostman1/Orca-Chino-Skin/releases/latest/download/Orca-Chino-macOS-Universal.zip) · [安装 Orca](https://orca.dev/docs/install)

发布包使用本地签名。首次打开时，如果 macOS 拦截，可以在确认来源后到「系统设置 → 隐私与安全性」选择「仍要打开」。[Apple 的说明](https://support.apple.com/zh-cn/102445)

### 从源码构建

安装带 macOS 14 或更新 SDK 的 Apple Command Line Tools（`xcode-select --install`），在项目目录运行以下命令。源码已包含全部运行素材。

```bash
./build.sh
open "build/Orca Chino.app"
```

菜单栏会出现咖啡杯图标。在 Orca 前台点「预览主题」，可在当前 Orca 窗口内看完整场景，也可以点「打开 Orca」进入应用。主题运行期间，下次 Orca 从退出状态打开时会播放开屏。Orca 已在运行时，切到它的窗口即可看到所选的陪伴模式。

咖啡杯菜单的「主界面陪伴」提供 Q 版桌宠、柔和水印和关闭。桌宠默认允许点击穿透，鼠标移到角色区域便会淡开。按住 `Option` 点击角色，或启用「直接点击桌宠互动」，即可看到日中文气泡并听到一条不重复洗牌随机播放的 48 kHz 原声（内置 25 条）。桌宠显示时也可通过「和智乃打招呼」触发。「主题声音」同时控制开屏和桌宠语音。柔和水印使用原来的右侧渐变背景，默认浓度为 24%，可在「水印浓度」中选择 8% 至 48%。

全屏时，按住 `Option` 右键点击桌宠即可打开完整设置菜单，也可以加按 `Control` 左键点击。按住 `Option` 左键拖动角色可调整位置，松手后会记住位置。开启「直接点击桌宠互动」后，可以省去 `Option`。「主界面陪伴 → 重置桌宠位置」可恢复默认位置。主题已运行时，在访达重新打开 `Orca Chino.app` 也会在鼠标附近弹出设置菜单。

拖动或缩放 Orca 时，陪伴面板会在窗口停稳后跟进。切到别的应用时面板会隐藏。主题随前台 Orca 窗口切换普通窗口和 macOS 原生全屏空间，全屏开屏以直角贴合窗口边缘。主题通过独立的透明窗口显示，保留 Orca 的 App 签名和更新流程。开启 macOS「减少动态效果」后，开屏跳过闪光和光迹，水印使用静态画面，桌宠停用呼吸、热气和弹跳。

想让它随登录启动，可以把 `Orca Chino.app` 加到「系统设置 → 通用 → 登录项与扩展」。停用时点击「退出主题」。若已添加登录项，可在系统设置移除。编译产物保存在项目的 `build/` 里。

## Windows、macOS 和 Linux 的「奶油雾蓝」配色

应用和终端配色可作为独立插件安装，需要 Orca 1.4.246 或更新版本。解压后，在 `cream-mist-blue` 目录运行 `orca plugin install . --json`，再于「设置 → 外观」选择应用和终端的浅色主题。开屏动画、配音和桌宠由 macOS 主题助手提供。[下载配色插件](https://github.com/MoonPostman1/Orca-Chino-Skin/releases/latest/download/Orca-Cream-Mist-Blue-Theme.zip) · [安装说明](themes/cream-mist-blue/README.md)

## 项目文件

- `Sources/` 包含 AppKit 菜单栏程序、Orca 窗口跟踪和 Core Animation 场景。
- `assets/` 包含夜景原画、眨眼与多彩发光线稿图层、开屏与风铃音轨、Q 版桌宠图像和 `voices/` 下的 25 条 48 kHz 桌宠语音。夜景原画也可单独设为静态壁纸。
- `docs/` 保留由应用直接渲染的开屏、水印背景和桌宠预览。[桌宠预览](docs/pet-preview.png)
- `build.sh` 编译本机架构的应用包并进行本地签名。源码构建无需第三方依赖。
- `scripts/verify.sh` 用于本地验证签名、素材加载和预览渲染，桌宠预览输出到 `build/pet-preview.png`。也可用 `build/Orca\ Chino.app/Contents/MacOS/OrcaChino --render-pet 路径` 单独渲染桌宠和双语气泡。

## 生成 GitHub 发布包

在项目目录运行 `./scripts/package-release.sh`。脚本会在 `build/release/` 生成 macOS 通用包和跨平台配色插件包，并解包检查应用签名、两种处理器架构、素材和预览。GitHub Release 的这两个附件可以直接下载。GitHub 自动生成的 `Source code (zip)` 用于从源码构建。[GitHub Releases 文档](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases)

## 配音与素材

咖啡杯菜单里可以分别通过「开屏视频 → 更换视频…」和「背景视频 → 更换视频…」选择本地 MP4 或 MOV。开屏使用视频自带的声音，背景视频在柔和水印模式下于右侧静音循环。开屏的播放时长跟随所选视频。选择会保存在本机，可以通过对应子菜单恢复内置素材。推荐在选择开屏视频后点「预览主题」检查效果。

内置动画使用 7.50 秒、48 kHz 的立体声玻璃风铃音轨，AAC 编码目标为 160 kbps。风铃在 0.32 和 1.28 秒呼应流光，3.00 秒的 D-add9 琶音贴合杯沿闪光，4.34 秒的轻泛音跟随睁眼。

通过咖啡杯菜单的「开屏配音 → 选择配音…」可选择本地 WAV、MP3 或 M4A。选好后点「预览主题」即可试听，当前文件名显示在子菜单中，选择会保存在本机。「恢复内置音轨」切回应用自带音轨。使用自定义开屏视频时播放视频音轨。

也可以用 `./scripts/make-intro-audio.sh 录音文件` 离线混音并重新构建，支持 WAV、MP3、M4A、AIFF、MP4 和 MOV。两种方式都会裁掉首尾静音，将有效时长最长 2.85 秒的配音从 4.65 秒叠到风铃上。混音为人声保留峰值余量，并轻压同期风铃尾音。音轨重建脚本需要 Python 3。无参数运行脚本可重新生成纯风铃版 `assets/chino-intro.m4a`。

开屏的外围流光弧线与杯沿柔光参数在 `Sources/IntroEffects.swift` 中；多彩发光线稿可通过 `scripts/make-outline.swift` 从合眼帧重新生成。

## 参考

黑底亮线、全窗口有声开屏、点击跳过和片尾淡出的节奏参考了 [dsh-video-skin](https://github.com/Something11235/dsh-video-skin) 和 [夏小柚的演示](https://www.douyin.com/video/7700500325454712090)。

独立覆盖层与菜单栏调节方式参考了 AI Boot Animations 的 GPT、Claude 与 Gemini 版本。[上游仓库](https://github.com/wynneceles/ai-boot-animations)

香风智乃与 Rabbit House 来自《请问您今天要来点兔子吗？》。本主题使用重新生成的同人插画，角色权利归原权利方。素材生成方式与提示词见 [assets/ARTWORK.md](assets/ARTWORK.md)。

## 许可

本项目的原创源码、构建脚本和配色插件采用 [MIT 许可证](LICENSE)。角色形象、插画所引用的角色元素和原声片段的权利归各自权利人，传播和再使用应遵循对应授权。[素材说明](assets/ARTWORK.md)
