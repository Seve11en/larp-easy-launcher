# LARP 1.3.0-rc.1 小键盘右摇杆补丁

上游源码来自 [larpcity/larp](https://github.com/larpcity/larp)，基准提交 `a6a5cf9279acb4074f829c5f505d0dfc183cb930`。上游许可为 GPL-3.0-or-later，许可证收录于源码归档根目录的 `LICENSE`。

本补丁修改 `crates/larp-hle/src/modules/gameinput/mouse.rs`。保留原有 I／J／K／L，加入小键盘 8／4／2／6。当飞行按键已占用这些方向键时，飞行控制优先。对角线归一化保持与上游一致。

2026 年 12 月 9 日，本地使用 Rust `1.98.1-x86_64-pc-windows-msvc` 和 Windows MSVC 工具链构建。在解压后含 `Cargo.toml` 的源码目录中执行：

```powershell
cargo build --locked --release -p larp
cargo test --locked --release -p larp-hle --lib modules::gameinput::mouse::tests::
```

构建结果位于 `target\release\larp.exe`，应结合上游官方 FULL 安装的 Windows NVIDIA 运行文件使用。发布包内重新编译的二进制 SHA-256 为 `E9F233E37870910C6BD2AF8F2E75EE8F5F4C14122116C8778869C6D5BED647A3`。
