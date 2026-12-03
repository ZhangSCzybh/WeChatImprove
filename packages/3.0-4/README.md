# WeChatImprove 3.0-4

正式完整版包含原生液态玻璃底栏和其他既有模块。发布前清理未使用状态、可恢复分支的调试日志及群成员调试快照写入。生产包已核验测试专用入口和嵌入的 DWARF 段均已排除。

| 文件 | 用途 |
| --- | --- |
| `com.wechat.improve_3.0-4_iphoneos-arm64.deb` | Rootless 完整安装包 |
| `com.wechat.improve_3.0-4_iphoneos-arm.deb` | Rootful 完整安装包 |
| `WeChatImprove.dylib` | 与 Rootful 包内文件一致的重签动态库 |
| `symbols.zip` | 独立调试符号，UUID 已与两套动态库核验 |
| `SHA256SUMS` | 发布文件校验清单 |

两套安装包均含 arm64 和 arm64e，最低编译目标为 iOS 15.0。主机回归包含一项与清理前一致的群聊管理后台断言失败，详见核验记录。[回归与发布核验](../../docs/audits/3.0-4/README.md) · [WCTabBarGlass MIT 许可](WCTabBarGlass-LICENSE.txt)
