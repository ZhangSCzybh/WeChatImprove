# WeChatImprove 3.1-5 正式版

本版沿用 beta02 的会话首页滚动修正，包含 3.1-4 的全部功能。最低编译目标为 iOS 15.0，两个安装包均含 `arm64` 和 `arm64e`，依赖 `mobilesubstrate >= 0.9.5000`。

## 本版更新

会话首页的图片、两周日历和天气事项卡片可以随列表自然减速，松手后可只露出一部分。卡片放在聊天分组上方、下方或单独显示时均可使用，无需额外开启开关。快速滑动、顶部下拉和原生搜索栏仍由系统与微信处理。

在「美化 → 日历图片」中可选择卡片内容、排列位置和上下间距。日历与天气事项二选一，图片可与其中任意一项组合。详见[日历图片与天气事项](../../README.md#日历图片与天气事项)。

## 安装

| 设备环境 | 选择一个安装包 | 安装目录 |
| --- | --- | --- |
| Rootless 无根 | [iphoneos-arm64.deb](com.wechat.improve_3.1-5_iphoneos-arm64.deb) | `/var/jb/Library/MobileSubstrate/DynamicLibraries/` |
| Rootful 有根 | [iphoneos-arm.deb](com.wechat.improve_3.1-5_iphoneos-arm.deb) | `/Library/MobileSubstrate/DynamicLibraries/` |

使用独立注入工具时可选 [WeChatImprove.dylib](WeChatImprove.dylib)，与 Rootful 包内动态库一致。

**从 beta01 或 beta02 切换到正式版**时，包管理器会按 Debian 版本规则把 `3.1-5` 识别为较低版本。建议先在「设置 → 备份配置」手动备份，需要保留备忘录时选择「包含当前账号备忘录并保存」。再通过本地安装或降级选项覆盖同一包 ID `com.wechat.improve`，无需卸载测试版。完全退出并重新打开微信后，可在插件「版本信息」中核对 `3.1-5`。

## 验证和调试

在本目录执行 `shasum -a 256 -c SHA256SUMS` 可校验其余七个文件。两个安装包均已核对版本、依赖、安装目录、加载目标及双架构，每个架构的动态库与对应 dSYM 的 UUID 均相符。

本版通过 46 组本地回归。Mac Catalyst 的 UIKit 列表对照测试中，自然目标为 147 pt 时，修正前上滑和下滑分别停在 299 pt 和 0 pt，修正后均停在 147 pt。此项修正依赖系统提供匹配的表头处理接口。微信内的实际手感及不同 iOS 版本的兼容性仍需真机确认。

[SHA-256 清单](SHA256SUMS) · [调试符号](symbols.zip) · [构建与测试日志](build-logs.zip) · [构建信息](BUILD-INFO.json)
