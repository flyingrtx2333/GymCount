# 健身伴侣

根目录为 [Features/FitnessCompanion](../GymCount%20iOS/Features/FitnessCompanion)。下表省略 `.swift`。

[二次元角色制作技能](../.agents/skills/anime-character-3d/SKILL.md) 随仓库提供。调整星澜的脸型时，先看[同角度校准和回归案例](../.agents/skills/anime-character-3d/references/gymcount.md)。

| 要改的行为 | 先看这里 |
|---|---|
| 本地记忆、启用时段、备份、重试 | `Journey/CompanionMemoryStore`、`../Settings/RecordSettingsView` |
| 训练日、同重量末组对比、赴约和里程碑 | `Journey/CompanionTrainingInsights`、`Journey/CompanionAppointmentStore` |
| 角色口吻、问候、复盘优先级 | `Journey/CompanionDialogueEngine`、四个 `Companion.strings` |
| 日记、训练详情、下次约定和互动偏好 | `Views/CompanionJourneyBar`、`Views/CompanionJourneyView` |
| 约定日提醒 | `Journey/CompanionReminder`、`../TrainingPlan/PhoneTrainingReminder` |
| 角色名、开关、恢复上次选择 | `Views/CompanionPreferences`，设置入口在 `../Settings/RecordSettingsView` |
| 切换、预览、拖动 | `Views/CompanionLibrary`、`Views/CompanionStage`、`Animation/CompanionPose+Preview` |
| 问候、记笔记、看表 | `Views/CompanionGreetingModel`、`Animation/CompanionGreetingClock`、`Animation/CompanionPose` |
| 跟练卡片、放大、鼓励 | `Views/FitnessCompanionView`、`Views/CompanionPortrait` |
| 延迟、丢包、动作切换 | `Playback/CompanionMotion`、`Playback/CompanionPlayback` |
| 两人腕表上的 watchOS 计数屏 | `Rendering/CompanionWatchFace`、`Mesh/CompanionMesh+Arms`、`Rendering/CompanionViewport` 和 `Rendering/CompanionShaders` 的材质 25 |
| 表情、手指、四肢 | `Animation/CompanionPose+` 后接 `Expression`、`Hands`、`Arms` 或 `Legs` |
| 绯羽的羽状短发、发夹、夹克与配色 | [绯羽设定与重建](../design/training-companion/Feiyu/README.md)、`Mesh/CompanionMesh+Feiyu`、`Mesh/CompanionMesh+TrackJacket`、`Rendering/CompanionFeiyuMaterials` |
| 星澜转头时的刘海、鬓发、眼窝、眼睑、耳廓与下颌 | `Rendering/CompanionAngleShapes`、`Rendering/CompanionRenderer`、`Animation/CompanionDynamics.Deformation.orient` |
| 星澜的脸型、唇部和颈部衔接 | `Rendering/CompanionAngleShapes` 的 `portraitForm`、`jawCurve`，`Rendering/CompanionPortraitMaterials` 的 `closedLip`、`smileLip`、`mouthColor`、`neckTone` 和 `sideThroat` |
| 星澜口腔、虹膜取色、睫毛权重、鬓发与设定图机位 | `Rendering/CompanionPortraitMaterials`、`Rendering/CompanionShaders`、`design/training-companion/Xinglan/` 的 `export.py`、`face_sculpt.py` 和 `scripts/render-companion-poster.swift --xinglan-reference` |
| 两位角色的袖口张力、发束和布料惯性 | `Animation/CompanionDynamics`、`Rendering/CompanionViewport` 和 `Rendering/CompanionShaders` |
| 角色资源与骨骼 | `Core/CompanionCharacter`、`Core/CompanionSkeleton` |
| 星澜装备与共用短裤网格 | `Mesh/CompanionMesh+XinglanCostume`，另见[星澜源模型](../design/training-companion/Xinglan/README.md) |
| 缓存、帧率、GPU 绘制、材质 | `Rendering/` 下的 `CompanionAssets`、`CompanionViewport`、`CompanionRenderer`、`CompanionShaders` 和 `CompanionPortraitMaterials` |

- `training.companion.character` 和 `training.companion.visible` 独立保存。默认角色为星澜。启动时 `CompanionCharacter.migrateSelection(in:)` 将旧值 `lili` 换成 `xinglan`，保留显示开关以及已选择的星澜或绯羽。
- 腕表参考 `GymCount Watch App/Views/WholeWorkoutView.swift` 与 [41 毫米界面截图](../design/store-gallery/inputs/native/zh-Hans/watch.png)。跟练时从 `FitnessCompanionView` 传入同一份动作、组号、重量、本组次数、累计次数和暂停状态。各视图单独缓存 176 × 215 纹理，显示内容或分钟变化时才更新，不启动额外的计时器或手表请求。首页、设置和静态首帧采用示例计数。改造型时验证镜像设置页、手指点按和低动态模式。
- `CompanionDynamics` 与 Metal 的 `Deformation` 使用同样顺序的 16 个四维向量。袖子张力由各自上臂与胸廓的夹角驱动。星澜有 13 个弹簧，泡袖固定两端，右肩带动肩披，长马尾在世界空间避开左臂。绯羽有 9 个弹簧，袖口自由，发梢和运动外套在落下时收拢回弹。两人都只为当前显示的角色计算。阴影、描边和主绘制共用同一形变。
- `CompanionAssets` 按需建立渲染器。同一 Metal 设备上的角色使用相同模型资源时共享三张纹理和多级缩略图。设定图和验收视频留在应用外。
- `CompanionRenderer` 将网格开头的 `floorIndices` 单独绘制为半透明接触阴影。人物和描边保持不透明，阴影贴图跳过地面。新增透明材质时需要单独处理，不要对整个角色开启混合。
- `CompanionCadence` 只限制绘制频率。正常动作为 60 帧，问候收尾与训练休息为 30 帧，问候结束后的表情为 20 帧。低电量模式或系统热状态为 serious 时分别为 30、20、15 帧，critical 时上限为 15 帧。暂停时关闭连续绘制，静态视角改变后仍可重绘。
- 跟练只读 `../LiveTraining/PhoneLiveMotion` 的当前训练帧。卡片和放大视图共享播放时钟。预览独立运行，不触发计数、震动或播报。
- 设置中的「跟练」从 `CompanionPose.Move` 取除待机和休息外的动作，按动作原始值复用本地化名称。动作和旋转角度仅在当前页面内保留，切换角色时可从同一角度对比。
- 执行 `./scripts/check.sh companion` 验证网格、姿态和播放。在支持 Metal 的 Mac 上，`scripts/verify-companion-lips.swift` 同时检查唇缘与口腔接缝，详细结果见 `build/logs/fast-companion-lips.log`。更改眼睑或睫毛时，另看斜侧面微笑、半闭眼和闭眼的连续帧，确认眼尾没有分叉。检查界面时使用 `CompanionLibraryTests` 和 `AllPhonePagesTests/testCompanionModelRotationAndReturn`。特写转到左右 52°–64° 检查刘海与眼尾，75°–100° 检查耳廓与后颈。真机另验帧率、发热与手表跟练。

## 共同日记与约定

星澜与绯羽共用一本日记。训练首页和完成页都可打开。训练记录仍归手机记录库管理，日记条目使用原记录 ID，点按后跳到原训练详情。开启伴侣时，手表训练结束后保留复盘页；隐藏伴侣时保留原先的自动跳转。

- `companion-v1.json` 与训练计划存放在同一受保护的目录，保存可见时段、称呼、鼓励方式和约定历史。升级前与隐藏期间的训练可用于回顾个人表现，只有开始于启用时段内的已保存正次数训练计入共同经历。看不到的记录不以零次替代。
- 共同天数按训练开始时间的本地自然日去重。手动补记也计入。首次、3、7、15、30、60、100、365 天在当天首条有效训练标记。每次更正、删除、重新导入或手表补传后，从已合并记录重新生成日记。跨午夜用训练开始日。
- 末组比较以同动作的前一场为基准，两边都需要可靠的逐组明细、组数相同、该动作各组重量一致且前后重量相同。缺失、混合重量与不一致的汇总更正中断比较。只能说明末组次数变化。
- 日期约定与计划达标独立。约定日任一共同训练即可兑现。改约和取消会关闭原约定，过期的未取消约定可以被晚到的训练记录兑现。近期习惯使用包含今天的 28 个自然日。
- 新导出的训练备份中 `companionMemory` 是可选字段。恢复默认保留本机经历，勾选替换后使用备份时段和约定，并按本机显示开关续接。合并后依照实际保留的训练重算。备份含个人称呼和训练计划，只在用户主动导出时写出。
- 角色台词使用本地的 `Companion.strings`，键为角色与情境，五条变体以竖线分隔。以相遇天数、互动次数或组序号轮换。数字由训练记录提供。设备端模型只用于点按实时鼓励，简短回应跳过此步骤。

`./scripts/check.sh journey` 检查数据校准、提醒、四语资源、旧备份和恢复。用 `CompanionJourneyTests` 验证交互。真机另测手表离线训练、后台送达、跨日重连和系统通知。长期使用时按已有记录核对 7 日内回训、过期约定兑现比例、计划达标和中断后回归；本版不采集远端行为数据。
