# LARP1.3.0 懒人启动器

面向 Windows NVIDIA 用户的中文启动面板，适配 **LarpCity `v1.3.0-rc.1`**。它会识别电脑配置，为 Xbox Series S 配置档搭配分辨率、DLSS、纹理和流送预算。也可以手动编辑画质、基础帧率、内存和显存设置。

## 项目来源

- **上游启动器**来自 LarpCity 的 [官方 1.3.0-rc.1 Windows NVIDIA 发布](https://github.com/larpcity/larp/releases/tag/v1.3.0-rc.1)，对应提交 `a6a5cf9279acb4074f829c5f505d0dfc183cb930`。LARP 的许可证和说明见[上游仓库](https://github.com/larpcity/larp)。
- **这个项目**提供独立的中文 PowerShell/WPF 面板、无控制台 Windows 入口，以及基于维护者 LARP 1.2.4 配置调整的 `controls.ini`。v1.0.2 增加了基于上游同一提交重新编译的 LARP 小键盘右摇杆补丁。
- **存档识别**依据 Xbox 剧情存档的手动槽编号 `SARC0000`–`SARC0014`。参见 [GTA VI 存档格式说明](https://github.com/Cuebert/gta6-save-editor)。
- **F5** 是可选的 Kerosene 修改器快捷键。安装和键位说明见 [Kerosene 原始项目](https://github.com/ACDevkit/Kerosene)。实际快捷键由你安装的修改器决定。

安装包包含启动面板、启动入口、键鼠配置及修改后的 `bin\larp.exe`。使用者需自行准备官方 LarpCity 发行包和自己有权使用的游戏文件。适配范围为 Windows NVIDIA `1.3.0-rc.1`。

## 安装和启动

1. 从[上游发布页](https://github.com/larpcity/larp/releases/tag/v1.3.0-rc.1)解压 `larp-v1.3.0-rc.1-windows-FULL.zip`。运行上游的 `configure.cmd`，指向包含 `game_scarlett_master.exe` 的游戏目录。新安装请先用上游 `series-s.cmd` 启动至主菜单并退出，让 LARP 生成 `data\7952987A\settings.ini`。
2. 退出游戏。备份现有 `bin\larp.exe` 和 `controls.ini`，再把本项目发布 ZIP 解压到同一个 `Larp` 目录，使 `LARP1.3.0懒人启动器.exe` 与 `series-s.cmd` 同层。允许替换 `bin\larp.exe` 才能启用小键盘右摇杆。若保留已有键鼠文件，手动加入 `right_stick_drag = MOUSE5` 可以使用鼠标侧键解谜。
3. 双击 `LARP1.3.0懒人启动器.exe`，点击「一键启动」。想保留固定配置，就在「画面」或「内存与显存」调整后点「保存手动设置」。

基础帧率上限有 30／40／60 FPS 三挡。建议先在「画面」确认选择 **30 FPS**。面板会读取上游现有的 `options.ini`，原版全量包在该文件里预设的是 60 FPS。基础帧率上限和帧生成倍率可以独立调整。

## 键鼠配置

以下为维护者实测正常的 LARP 1.2.4 键鼠方案。v1.0.2 沿用其原有键位，并增加右摇杆的补充输入。`controls.ini` 中的动作名称沿用 LARP 的旧命名。游戏内切换手柄布局时，同一个按键的实际动作可能随之变化。

| 操作 | 键位 |
|---|---|
| 移动 | W／A／S／D |
| 右摇杆上／左／下／右 | 开启 Num Lock 后按小键盘 8／4／2／6，也可用 I／J／K／L |
| 解谜时连续拖动右摇杆 | 按住鼠标侧键 5，再移动鼠标 |
| 上下车 | E |
| 地图快捷键 | M／V（通过 `View` 绑定） |
| 冲刺／确认 | 左 Shift／Enter |
| 跳跃 | 空格 |
| 装弹／返回 | R／C 或 Backspace |
| 互动 | → |
| 武器轮盘／掩体／蹲伏 | Tab／Q／Ctrl |
| 瞄准／射击 | 鼠标右键／左键 |
| 暂停／帧率面板／设置 | Esc／F9／F10 |

## 游戏存档并退出

游玩时切回启动面板，点「游戏存档并退出」，再回到游戏，在自由活动时通过 **暂停 → 游戏 → 保存游戏** 自己选择一个存档槽。面板检测到一份新的完整手动存档后，才会向同一套 LARP 的游戏窗口发出正常关闭请求。如果任务中暂时无法手动存档，可以取消监测。

## 发布范围

当前是本地启动器版本。后续版本请从本仓库的 Releases 手动下载。首次切换到 LARP 1.3.0-rc.1 时，着色器缓存会按上游说明重建一次。面板中的硬件档位是起始推荐，实际帧率取决于显卡型号、游戏场景和驱动。

## LARP 补丁源码和许可证

修改后的 `larp.exe` 按 LarpCity 上游的 **GPL-3.0-or-later** 分发。Release 中的 `larp-v1.3.0-rc.1-numpad-source.tar.gz` 包含对应的完整修改源码、依赖锁定文件、构建文件及原许可证。具体改动在 `crates/larp-hle/src/modules/gameinput/mouse.rs`。Windows 构建和测试步骤见 `LARP-NUMPAD-BUILD.md`。本地编译和 60 项键鼠单元测试已通过，具体游戏任务中的操作手感仍需实测。
