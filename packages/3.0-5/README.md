# WeChatImprove 3.0-5

开启底栏液态玻璃后，iOS 26 及以上的居中和分离功能键使用 UIKit 原生玻璃按钮，设置预览也支持按压。手指在按钮内松开时派发一次动作，拖出松开或取消时结束触摸。旧系统和降低透明度环境沿用兼容材质。

液态玻璃材质下停止绘制功能键的附加描边。实际底栏、设置预览和转场快照采用一致的边缘处理。切回现有材质会恢复已保存的描边粗细。

| 文件 | 用途 |
| --- | --- |
| `com.wechat.improve_3.0-5_iphoneos-arm64.deb` | Rootless 完整安装包 |
| `com.wechat.improve_3.0-5_iphoneos-arm.deb` | Rootful 完整安装包 |
| `WeChatImprove.dylib` | 与 Rootful 包内文件逐字节一致的重签动态库 |
| `symbols.zip` | 已按 UUID 核验的独立调试符号 |
| `SHA256SUMS` | 发布文件校验清单 |

两套安装包均含 arm64 和 arm64e，最低编译目标为 iOS 15.0。六套主机回归通过，其中底栏材质兼容与原生还原通过 1369 项检查，底栏原生玻璃通过 1738 项检查。iPhoneOS 27.2 SDK 双架构严格语法检查和实际打包通过。两套包各有 8 个既有编译警告，0 个错误。实际视觉效果待 iPhone 验收。[WCTabBarGlass MIT 许可](WCTabBarGlass-LICENSE.txt)
