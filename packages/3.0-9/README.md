# WeChatImprove 3.0-9

- **消息统计与 AI 总结**支持统一选择昵称或备注，并可按会话配置他人触发权限。添加私聊或群聊时使用微信原生保存控件，统计和 AI 指令集中在设置页底部。
- **模型连接**在「设置 → 其他设置」集中管理，可添加、编辑、删除和测试多个模型。人工智能与消息统计可以分别选择模型，选择器采用居中的系统弹窗。
- **会话列表圆角**在界面失活或离开窗口时暂停卡片修复，回到前台后恢复，并避免重复写入同一视图的颜色。
- **插件主页与快捷面板**底部显示版权信息，年份按设备本地日期更新。

| 文件 | 默认安装目录 |
| --- | --- |
| [Rootless DEB](com.wechat.improve_3.0-9_iphoneos-arm64.deb) | `/var/jb/Library/MobileSubstrate/DynamicLibraries/` |
| [Rootful DEB](com.wechat.improve_3.0-9_iphoneos-arm.deb) | `/Library/MobileSubstrate/DynamicLibraries/` |
| [WeChatImprove.dylib](WeChatImprove.dylib) | 独立动态库，与 Rootful 包内载荷一致 |

两个安装包均包含 `arm64` 和 `arm64e`，最低支持 iOS 15.0。已核对包版本、安装目录、调试符号 UUID 和 SHA-256。[文件校验](SHA256SUMS) · [构建信息](BUILD-INFO.json) · [构建日志](build-logs.zip) · [调试符号](symbols.zip)

宿主机回归结果见构建信息。微信 8.0.81 真机上的启动、前后台切换及界面交互待验收。
