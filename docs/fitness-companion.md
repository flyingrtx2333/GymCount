# 健身伴侣

根目录为 [Features/FitnessCompanion](../GymCount%20iOS/Features/FitnessCompanion)。下表省略 `.swift`。

| 要改的行为 | 先看这里 |
|---|---|
| 角色名、开关、恢复上次选择 | `Views/CompanionPreferences`，设置入口在 `../Settings/RecordSettingsView` |
| 切换、预览、拖动 | `Views/CompanionLibrary`、`Views/CompanionStage`、`Animation/CompanionPose+Preview` |
| 问候、记笔记、看表 | `Views/CompanionGreetingModel`、`Animation/CompanionGreetingClock`、`Animation/CompanionPose` |
| 跟练卡片、放大、鼓励 | `Views/FitnessCompanionView`、`Views/CompanionPortrait` |
| 延迟、丢包、动作切换 | `Playback/CompanionMotion`、`Playback/CompanionPlayback` |
| 表情、手指、四肢 | `Animation/CompanionPose+` 后接 `Expression`、`Hands`、`Arms` 或 `Legs` |
| 角色资源与骨骼 | `Core/CompanionCharacter`、`Core/CompanionSkeleton` |
| 栗栗五官和服装、星澜装备 | `Mesh/CompanionMesh+` 后接 `LiliPortrait`、`LiliCostume` 或 `XinglanCostume`，另见[星澜源模型](../design/training-companion/Xinglan/README.md) |
| 缓存、帧率、GPU 绘制、材质 | `Rendering/` 下的 `CompanionAssets`、`CompanionViewport`、`CompanionRenderer`、`CompanionShaders` |

- `training.companion.character` 和 `training.companion.visible` 独立保存。隐藏时保留角色。资源前缀、角色原始值与 Watch 数据字段保持兼容。
- 跟练只读 `../LiveTraining/PhoneLiveMotion` 的当前训练帧。卡片和放大视图共享播放时钟。预览独立运行，不触发计数、震动或播报。
- 执行 `./scripts/check.sh companion` 验证网格、姿态和播放。检查界面时使用 `CompanionLibraryTests` 和 `AllPhonePagesTests/testCompanionModelRotationAndReturn`。真机另验帧率、发热与手表跟练。
