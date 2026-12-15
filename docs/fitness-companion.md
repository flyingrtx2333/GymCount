# 健身伴侣

根目录为 [Features/FitnessCompanion](../GymCount%20iOS/Features/FitnessCompanion)。下表省略 `.swift`。

[二次元角色制作技能](../.agents/skills/anime-character-3d/SKILL.md) 随仓库提供。调整星澜的脸型时，先看[同角度校准和回归案例](../.agents/skills/anime-character-3d/references/gymcount.md)。

| 要改的行为 | 先看这里 |
|---|---|
| 角色名、开关、恢复上次选择 | `Views/CompanionPreferences`，设置入口在 `../Settings/RecordSettingsView` |
| 切换、预览、拖动 | `Views/CompanionLibrary`、`Views/CompanionStage`、`Animation/CompanionPose+Preview` |
| 问候、记笔记、看表 | `Views/CompanionGreetingModel`、`Animation/CompanionGreetingClock`、`Animation/CompanionPose` |
| 跟练卡片、放大、鼓励 | `Views/FitnessCompanionView`、`Views/CompanionPortrait` |
| 延迟、丢包、动作切换 | `Playback/CompanionMotion`、`Playback/CompanionPlayback` |
| 表情、手指、四肢 | `Animation/CompanionPose+` 后接 `Expression`、`Hands`、`Arms` 或 `Legs` |
| 星澜转头时的刘海、鬓发、眼窝、眼睑、耳廓与下颌 | `Rendering/CompanionAngleShapes`、`Rendering/CompanionRenderer`、`Animation/CompanionDynamics.Deformation.orient` |
| 星澜的脸型、唇部和颈部衔接 | `Rendering/CompanionAngleShapes` 的 `portraitForm`、`jawCurve`，`Rendering/CompanionPortraitMaterials` 的 `closedLip`、`smileLip`、`mouthColor`、`neckTone` 和 `sideThroat` |
| 星澜口腔、虹膜取色、睫毛权重、鬓发与设定图机位 | `Rendering/CompanionPortraitMaterials`、`Rendering/CompanionShaders`、`design/training-companion/Xinglan/` 的 `export.py`、`face_sculpt.py` 和 `scripts/render-companion-poster.swift --xinglan-reference` |
| 星澜的发束、肩披和衣摆惯性 | `Animation/CompanionDynamics`、`Rendering/CompanionViewport` 和 `Rendering/CompanionShaders` |
| 角色资源与骨骼 | `Core/CompanionCharacter`、`Core/CompanionSkeleton` |
| 栗栗五官和服装、星澜装备 | `Mesh/CompanionMesh+` 后接 `LiliPortrait`、`LiliCostume` 或 `XinglanCostume`，另见[星澜源模型](../design/training-companion/Xinglan/README.md) |
| 缓存、帧率、GPU 绘制、材质 | `Rendering/` 下的 `CompanionAssets`、`CompanionViewport`、`CompanionRenderer`、`CompanionShaders` 和 `CompanionPortraitMaterials` |

- `training.companion.character` 和 `training.companion.visible` 独立保存。隐藏时保留角色。资源前缀、角色原始值与 Watch 数据字段保持兼容。
- 跟练只读 `../LiveTraining/PhoneLiveMotion` 的当前训练帧。卡片和放大视图共享播放时钟。预览独立运行，不触发计数、震动或播报。
- 设置中的「跟练」从 `CompanionPose.Move` 取除待机和休息外的动作，按动作原始值复用本地化名称。动作和旋转角度仅在当前页面内保留，切换角色时可从同一角度对比。
- 执行 `./scripts/check.sh companion` 验证网格、姿态和播放。在支持 Metal 的 Mac 上，`scripts/verify-companion-lips.swift` 同时检查唇缘与口腔接缝，详细结果见 `build/logs/fast-companion-lips.log`。更改眼睑或睫毛时，另看斜侧面微笑、半闭眼和闭眼的连续帧，确认眼尾没有分叉。检查界面时使用 `CompanionLibraryTests` 和 `AllPhonePagesTests/testCompanionModelRotationAndReturn`。特写转到左右 52°–64° 检查刘海与眼尾，75°–100° 检查耳廓与后颈。真机另验帧率、发热与手表跟练。
