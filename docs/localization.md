# 手机与手表名称、界面语言

iPhone 与 Apple Watch 根据系统的 App 语言选择资源。两端图标名保持一致。商店名称可以包含用途说明，与安装后的短名称分别维护。

| 语言 | 资源 | 安装后名称 | iPhone 训练播报 |
| --- | --- | --- | --- |
| 简体中文 | zh-Hans | 健身计数器 | 中文录音 |
| 繁体中文 | zh-Hant | 健身計數器 | 中文录音 |
| 英语 | en | PowerReps | 英语录音 |
| 韩语 | ko | 운동 카운터 | 韩语录音 |
| 日语 | ja | 筋トレカウンター | 系统日语语音 ja-JP |

日语由 `TrainingPromptFactory` 提供报数读音，字幕保留数字和「回」。`TrainingVoice` 直接使用系统语音合成，跳过英语录音。动作和休息建议来自 `TrainingCoach.json` 的 `ja` 字段。星澜（シンラン）与绯羽（フェイユー）的日语互动台词位于 `Companion.strings`。角色独立配音仍限中文。修改台词时须保留分隔符、轮换数量以及 `{e}`、`{n}`、`{a}`、`{b}` 等动态字段。

训练、历史、设置、休息提醒、手表补传、开发者采集/录像核对的文案和无障碍标签使用原生本地化。保留中文原文作为翻译键；动态 String、条件按钮、状态与错误提示显式使用 `String(localized:)`，SwiftUI 数字插值使用编译器提取的格式键。手机记录日期不再强制 `zh_CN`。手表已有的翻译、原始记录、数据字段与计数算法保留。

先执行 `./scripts/check.sh voice` 和 `./scripts/check.sh companion` 核对报数、提示、互动和手势。配套工程用 `SWIFT_EMIT_LOC_STRINGS=YES` 编译，验证使用编译器实际生成的 `.stringsdata` 和编译后 `.app` 内的资源。`scripts/verify-localization.swift` 检查两端语言匹配、桌面名称、所有提取出的中文界面键、原生 Bundle 查找与格式占位符。该检查不等同于在用户手机上验收桌面名称、页面排版或 Siri 识别。

```sh
xcrun swiftc -parse-as-library scripts/verify-localization.swift -o /tmp/verify-gymcount-localization
/tmp/verify-gymcount-localization /path/to/GymCount.app /path/to/DerivedData
```

提取界面键时构建需传入 `SWIFT_EMIT_LOC_STRINGS=YES`。两个工程均需编译，发布包还需签名与资源核验。

平台说明：[Apple 本地化文档](https://developer.apple.com/documentation/xcode/localization)。

## 2026-10-19 发布

1.1.3 (30) 已通过苹果处理，状态 VALID / IN_BETA_TESTING，内部组 flyingrtx 可用。Delivery UUID：`caa47e53-b166-4cd8-8561-a01065f92317`；发布应用源码 `e696632`。两个工程编译通过，签名归档、导出与最终 IPA 的名称、语言资源、签名、HealthKit 和配套关系核验通过。

实际编译资源检查覆盖手机 200 项、Watch 136 项中文界面键的双语翻译与占位符。Release 优化可能将共享函数的翻译键放入其他源文件的提取结果，因此脚本按 `.build` 目标目录归属校验，不按源码路径推断应用归属。发布证据、编译器提取文件和实际运行的校验器保存在 `build/TestFlight-1.1.3-30/`。

手机当前不可连接，尚未进行新版真机桌面名称、排版、Siri 或双端同步交互验收；用户需更新两端后确认。没有覆盖安装或删除原应用来做验证。
