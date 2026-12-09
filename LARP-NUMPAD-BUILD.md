# LARP 1.3.0 正式版小键盘右摇杆补丁

基于 [larpcity/larp 正式版](https://github.com/larpcity/larp/releases/tag/v1.3.0) 的提交 `f2d29fea48a920b608c2e750d25ebfe06e0288c2`。许可证为 GPL-3.0-or-later，随源码归档提供。

补丁修改 `crates/larp-hle/src/modules/gameinput/mouse.rs`，将右摇杆的键盘后备输入从 I／J／K／L 换成小键盘 8／4／2／6。飞行中已被飞行按键占用的输入继续优先用于飞行，对角线继续归一化。

在 Windows x64 MSVC 开发者 PowerShell 中，解压完整源码后进入包含 `Cargo.toml` 的目录。构建使用 Rust 1.98.1 和 Windows SDK 的 DXC。

```powershell
$env:LARP_COMMIT = 'f2d29fea48a9-numpad'
$env:LARP_BUILD = 'v1.3.0'
cargo build --locked --release -p larp
cargo test --locked --release -p larp-hle --lib numpad_replaces_letter_keys_for_right_stick
```

生成的 `target\release\larp.exe` 与上游 Windows NVIDIA FULL 安装的运行文件配合使用。发行包内的补丁二进制 SHA-256 为 `58454C4EAFF21B196BDA62B7CF78CE9BB6ED4C54C967F0E74287289A92209B95`。
