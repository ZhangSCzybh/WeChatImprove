# WeChatImprove 3.0-8

## 本版更新

- **消息统计**。开启功能后，在单聊或群聊发送 `/zybh xxtj d1` 统计今天的本机消息。`d2`、`d3`、`d4` 分别对应昨天、近 7 天和近 30 天。也可用 `/zybh xxtj 3` 指定含今天在内的天数。摘要包含消息类型、数量和群聊发言排行。
- **AI 总结**。在消息统计设置中选择当前账号已配置的模型和提示词。发送 `/zybh aifx` 总结今天，或发送 `/zybh aifx 3` 总结含今天在内的近 3 个自然日。符合权限的可见文字、会话统计信息和提示词会发送至所选模型。正文上限为 100,000 字符，请求最多等待 180 秒。
- **他人触发与关键词自动回复**。在「消息统计 → 允许他人触发」分别为群聊和私聊开启统计或 AI 总结。群聊的 AI 总结需先保存获准成员。关键词自动回复的回复内容也可设置为 `/zybh xxtj` 或 `/zybh aifx`。开启对应功能总开关后，结果会发回触发指令或命中关键词的会话。
- **会话列表与界面**。完善微信 8.0.81 的置顶与普通会话间距兼容，优化首屏布局和账号切换，修复输入栏自定义背景色偏浅。首页快捷面板显示在底栏前方。

## 安装文件

| 文件 | 用途 |
| --- | --- |
| [Rootless DEB](com.wechat.improve_3.0-8_iphoneos-arm64.deb) | `/var/jb/Library/MobileSubstrate/DynamicLibraries/` |
| [Rootful DEB](com.wechat.improve_3.0-8_iphoneos-arm.deb) | `/Library/MobileSubstrate/DynamicLibraries/` |
| [WeChatImprove.dylib](WeChatImprove.dylib) | 独立动态库，与 Rootful 包内载荷一致 |

两个安装包都包含 `arm64` 和 `arm64e`，最低 iOS 15.0。Debian 包版本规则会将 `3.0-8` 排在 `3.0-8-beta10-v13` 之前。已装测试版时，请在包管理器中手动选择 `3.0-8`，按提示确认指定版本或降级安装。

14 组本机回归通过，覆盖三种指令入口、历史读取、统计范围、原生选择器、AI 请求、会话间距、分组更新、快捷面板、密友页面和手势。包内版本、安装路径和调试符号 UUID 均已核对。真机安装、原生页面和实际模型往返待验证。[文件校验](SHA256SUMS) · [构建信息](BUILD-INFO.json) · [构建日志](build-logs.zip) · [调试符号](symbols.zip)
