# Siri 训练入口

四种语言的口令、个人快捷指令和器械重量说明见[用 Siri 开始力量训练](../如何使用Siri控制.md)。

配套 iPhone 和 Apple Watch 共用 `Managers/ShortCutsManager.swift` 中的 `StartWorkoutIntent`。动作参数使用已保存快捷指令原有的 ID。系统建议与名称匹配只列出支持计数的动作。未指定动作时，Siri 会询问。

手表通过 `DataManager.startWholeWorkout` 建立整场训练。iPhone 通过 App 现有的 `PhoneCaptureStore` 启动配对手表，收到手表的训练状态后才回应成功。手表已在训练、等待恢复或保存、正在采集，或需要确认器械重量时，会给出对应反馈。若在手机上显式指定了重量，手表也须支持接收这个参数。

`StopWorkoutIntent`、`AddRepIntent` 和 `GetWorkoutStatusIntent` 在手表执行。结束时按当前会话选择整场结束或旧单组保存，并采用保存后的次数。会话数据见[整场训练报告](../docs/whole-workout-20261028.md)。

`AppShortcuts.strings` 和动作名称分别覆盖简体中文、繁体中文、英语和韩语。系统预置短语包含应用名，个人快捷指令可以按用户命名调用。[Apple App Shortcuts 设计说明](https://developer.apple.com/videos/play/wwdc2022/10169/)
