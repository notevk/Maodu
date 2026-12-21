<img src="docs/peek.png" width="108" align="right" alt="毛肚 · Maodu">

# Maodu · 毛肚 🐾

毛肚是一只住在 Mac 桌面上的虎斑斑。拖动他，他会跟着跑。把他藏到屏幕边缘，再把鼠标挪近一点，看看谁会先探出头来。

Maodu is a little silver tabby, American short for your Mac. Drag him to a screen edge for a game of peekaboo, or let him nap while you work. Built with Swift and AppKit. Runs offline without an account, microphone, or ChatGPT.

![Belly up and Happy dance · 露肚皮和跳舞](docs/motion.gif)

[下载 Maodu 2.0.0 · Download for macOS](https://github.com/notevk/Maodu/releases/download/v2.0/Maodu-macOS-2.0.0.zip) · [所有版本 · Releases](https://github.com/notevk/Maodu/releases)

## 安装 · Install

> **毛肚是菜单栏应用。** 启动后，请在屏幕顶部的菜单栏找爪印图标。点击爪印可以调整设置、暂停或退出。即使把毛肚固定在 Dock（程序坞）中，图标下方没有运行小圆点也属正常。
>
> **Maodu is a menu bar app.** After launch, look for the paw icon in the menu bar at the top of your screen. Click it to change settings, pause, or quit. Even if you pin Maodu to the Dock, it’s normal for the icon to have no running indicator dot.

支持 macOS 13 及以上，适用于 Apple 芯片和 Intel Mac。

1. 在右侧 **Releases** 下载 `Maodu-macOS-2.0.0.zip`，解压后将 Maodu.app 拖到「应用程序」。更新前请先从菜单栏爪印退出旧版。
2. 打开 Maodu.app。菜单栏的爪印可以调整大小、置顶、登录时启动，也可以暂停或退出。
3. 此版本使用本地临时签名，未经 Apple 公证。若 macOS 阻止启动，可检查源码后按下方步骤自行构建。

Requires macOS 13 or later. Download the app ZIP from **Releases**, unzip it, and drag Maodu.app to Applications. Quit any previous copy first. Use the paw in the menu bar for settings and Quit. The universal build is ad-hoc signed and not notarized. If macOS blocks it, review the code and build locally.

## 陪伴设置 · Companion Settings

点击菜单栏爪印，选择 **陪伴设置**。在「慵懒、自然、活泼」之间切换，改变毛肚出门散步的频率和偏爱的小游戏。「自然」沿用熟悉的节奏。

需要专心时，开启 **25、50 或 90 分钟**的安静陪伴。毛肚会暂停自主活动，依然会眨眼，也会回应你的抚摸。时间到了自动恢复，随时可以提前结束。

毛肚的生日是 **2019 年 2 月 18 日**。陪伴天数从首次运行 2.0 算起。老朋友可以点「相遇日」旁的「修改」，选好日期再点「确认」。生日与相遇日分开记录。

Open **Companion Settings** from the menu bar paw. Choose Mellow, Natural or Lively to change how often Maodu explores and which games he prefers. Quiet time pauses automatic activities for 25, 50 or 90 minutes while keeping touch reactions and blinking. To count your days together from an earlier date, choose **First met → Edit → Save**. Settings stay on your Mac.

<img src="docs/settings.png" width="350" alt="毛肚的陪伴设置"> <img src="docs/quiet.png" width="350" alt="Quiet time with Maodu">

## 试试看 · Try it

- 在 **Size** 选择 Small（120 点）或 Regular（180 点）。Regular 在 Retina 屏幕上使用 360 × 390 像素画面。[查看同尺寸对比](docs/retina.png)
- Choose Small or Regular under **Size**. Regular uses 2× rendering with local contrast enhancement.

- 拖到屏幕边缘，再靠近毛肚。Drag to an edge and hover to bring him back.
- 在 **Maodu’s day** 打开 **Touch reactions**，摸摸头或肚子。Enable touch reactions for head pats and belly rubs.
- 打开 **Secret Life**，试试 **Happy dance** 或 **Big Mac box**. Pick a dance or a surprise visit from inside a burger box.
- 偏好设置保存在本机。Preferences stay on your Mac. No analytics or network requests.

![Idle, wave, look up, turn, and sit · 毛肚的五种姿势](docs/poses.png)

## 从源码构建 · Build from source

在装有 Xcode 命令行工具的 Mac 上，从仓库根目录运行以下命令。Run from the repository root on macOS with Apple's Command Line Tools installed.

```sh
./Tests/test.sh
./build.sh
```

脚本会输出生成的 Maodu.app 路径。The build prints the app path. No third-party packages are needed. Both arm64 and x86_64 are built. Version 2.0.0 was run on Apple silicon. Intel runtime testing remains open.

## 参与开发 · Contributing

欢迎提交问题和改进。动画问题请附上系统版本、毛肚尺寸和复现步骤，截图前请遮挡私人内容。

For animation bugs, please include your macOS version, pet size and steps to reproduce. Crop private information from screenshots. Run the tests before submitting a pull request.

## 许可 · License

代码和文档文字采用 [MIT](LICENSE) 许可。插画可随项目免费分享，详见[插画使用说明](ARTWORK.md)。

Code and documentation text are licensed under [MIT](LICENSE). Artwork is free to share with the project under the [artwork terms](ARTWORK.md).

## 致谢 · Acknowledgments

感谢 OpenAI 的 ChatGPT 和 Codex 陪我一起把毛肚带到 Mac 桌面。从反复琢磨他躲在汉堡盒里偷偷看人的眼神，到编写 Swift 代码、测试每个动作，它们一路都在帮忙。

也谢谢毛肚本人，负责提供灵感，偶尔配合拍照。🐾

Thank you to OpenAI’s ChatGPT and Codex for helping me bring Maodu to the Mac desktop, from getting that little peek out of the burger box just right to writing Swift and testing the animations.

And thanks to Maodu himself for the inspiration and the occasional willingness to pose. 🐾
