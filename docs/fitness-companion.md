# 健身伴侣

根目录为 [Features/FitnessCompanion](../GymCount%20iOS/Features/FitnessCompanion)。下表省略 `.swift`。

[二次元角色制作技能](../.agents/skills/anime-character-3d/SKILL.md) 随仓库提供。调整星澜的脸型时，先看[同角度校准和回归案例](../.agents/skills/anime-character-3d/references/gymcount.md)。

| 要改的行为 | 先看这里 |
|---|---|
| 中文声线、手动选择、互动发声 | `Playback/CompanionSpeaker`、`Journey/CompanionPersonality`、`../LiveTraining/TrainingVoiceLibrary`、`../LiveTraining/TrainingVoice` |
| 主动问候、报数让路、嘴形与神态 | `Journey/CompanionHomeVoice`、`Playback/CompanionSpeaker`、`Animation/CompanionSpeech`、`Rendering/CompanionViewport` |
| 自动记忆、启用时段、备份 | `Journey/CompanionMemoryStore`、`../Settings/RecordSettingsView` |
| 训练日、同重量末组对比、节奏和里程碑 | `Journey/CompanionTrainingInsights` |
| 训练情绪、自然待机和触摸 | `Core/CompanionEmotion`、`Animation/CompanionSocialClock`、`Animation/CompanionPose+Social`、`Animation/CompanionTouchMap` |
| 问候、回忆、复盘优先级 | `Journey/CompanionDialogueEngine` |
| 关系阶段、角色口吻、场景反应 | `Core/CompanionBond`、`Journey/CompanionPersonality`、四个 `Companion.strings` |
| 点头、抚胸、击掌、握拳、胜利手势 | `Animation/CompanionPose+Reaction`、`Animation/CompanionPose+Greeting`、`Animation/CompanionGreetingClock` |
| 计划动作、自由训练选项、记录里的反馈 | `../TrainingPlan/TrainingPlanGreeting`、`../LiveTraining/TrainingWelcome`、`../Records/RecordDetailView` |
| 计划日提醒 | `../../App/GymCountApp`、`../TrainingPlan/PhoneTrainingReminder` |
| 角色名、开关、恢复上次选择 | `Views/CompanionPreferences`，设置入口在 `../Settings/RecordSettingsView` |
| 切换、预览、拖动 | `Views/CompanionLibrary`、`Views/CompanionStage`、`Animation/CompanionPose+Preview` |
| 问候、记笔记、看表 | `Views/CompanionGreetingModel`、`Animation/CompanionGreetingClock`、`Animation/CompanionPose` |
| 跟练表情、节奏、计划进度和单组纪录 | `Playback/CompanionTraining`、`Animation/CompanionTrainingMotion`、`Journey/CompanionTrainingInsights`、`../LiveTraining/TrainingVoice` |
| 组间休息、擦汗、舒展、喝水、举手击掌 | `Playback/CompanionRest`、`Animation/CompanionRestMotion`、`Rendering/CompanionPalmLight`、`Mesh/CompanionMesh+Equipment`、`Views/FitnessCompanionView` |
| 跟练卡片、旋转、鼓励 | `Views/FitnessCompanionView`、`Views/CompanionPortrait` |
| 延迟、丢包、动作切换 | `Playback/CompanionMotion`、`Playback/CompanionPlayback` |
| 两人腕表上的 watchOS 计数屏 | `Rendering/CompanionWatchFace`、`Mesh/CompanionMesh+Arms`、`Rendering/CompanionViewport` 和 `Rendering/CompanionShaders` 的材质 25 |
| 表情、手指、四肢 | `Animation/CompanionPose+` 后接 `Expression`、`Hands`、`Arms` 或 `Legs` |
| 绯羽自然垂手、肩线和抬臂时的袖根 | `Animation/CompanionPose+Arms`、`Mesh/CompanionMesh+Arms`、`Mesh/CompanionMesh+TrackJacket`、`Core/CompanionSkeleton` |
| 绯羽的羽状短发、发夹、夹克与配色 | [绯羽设定与重建](../design/training-companion/Feiyu/README.md)、`Mesh/CompanionMesh+Feiyu`、`Mesh/CompanionMesh+TrackJacket`、`Rendering/CompanionFeiyuMaterials` |
| 星澜转头时的刘海、鬓发、眼窝、眼睑、耳廓与下颌 | `Rendering/CompanionAngleShapes`、`Rendering/CompanionRenderer`、`Animation/CompanionDynamics.Deformation.orient` |
| 星澜的脸型、唇部和颈部衔接 | `Rendering/CompanionAngleShapes` 的 `portraitForm`、`jawCurve`，`Rendering/CompanionPortraitMaterials` 的 `closedLip`、`smileLip`、`mouthColor`、`neckTone` 和 `sideThroat` |
| 星澜口腔、虹膜取色、睫毛权重、鬓发与设定图机位 | `Rendering/CompanionPortraitMaterials`、`Rendering/CompanionShaders`、`design/training-companion/Xinglan/` 的 `export.py`、`face_sculpt.py` 和 `scripts/render-companion-poster.swift --xinglan-reference` |
| 两位角色的袖口张力、发束和布料惯性 | `Animation/CompanionDynamics`、`Rendering/CompanionViewport` 和 `Rendering/CompanionShaders` |
| 星澜后摆、腿部避让和凳沿垂坠 | `Mesh/CompanionMesh+XinglanCostume` 的腰带与裙片、`Animation/CompanionDynamics`、`Mesh/CompanionMesh+Equipment` 的凳面尺寸、`Rendering/CompanionShaders` 的 `drape` 和 `onSupport` |
| 角色资源与骨骼 | `Core/CompanionCharacter`、`Core/CompanionSkeleton` |
| 星澜装备与共用短裤网格 | `Mesh/CompanionMesh+XinglanCostume`，另见[星澜源模型](../design/training-companion/Xinglan/README.md) |
| 缓存、帧率、GPU 绘制、材质 | `Rendering/` 下的 `CompanionAssets`、`CompanionViewport`、`CompanionRenderer`、`CompanionShaders` 和 `CompanionPortraitMaterials` |

- `training.companion.character` 和 `training.companion.visible` 独立保存。默认角色为星澜。启动时 `CompanionCharacter.migrateSelection(in:)` 将旧值 `lili` 换成 `xinglan`，保留显示开关以及已选择的星澜或绯羽。
- 腕表参考 `GymCount Watch App/Views/WholeWorkoutView.swift` 与 [41 毫米界面截图](../design/store-gallery/inputs/native/zh-Hans/watch.png)。跟练时从 `FitnessCompanionView` 传入同一份动作、组号、重量、本组次数、累计次数和暂停状态。各视图单独缓存 176 × 215 纹理，显示内容或分钟变化时才更新，不启动额外的计时器或手表请求。首页、设置和静态首帧采用示例计数。改造型时验证镜像设置页、手指点按和低动态模式。
- `CompanionDynamics` 与 Metal 的 `Deformation` 使用同样顺序的 21 个四维向量。只为当前显示的角色计算。星澜用 18 个弹簧控制三段马尾、脸侧发束、发带、肩披、衣摆、泡袖和腰链。抬腿时同侧腰带让位，马尾避开左臂。绯羽用 14 个弹簧控制短发、发夹羽片、运动外套、耳环和拉链头。后三个金属挂件各用一个四元数绕连接点旋转。阴影、描边和主绘制共用同一形变。
- `CompanionAssets` 按需建立渲染器。缓存只保留最近使用的一套，其他正在显示的渲染器按弱引用查找。系统可在内存紧张时清理缓存。同一 Metal 设备上的角色使用相同模型资源时共享三张纹理和多级缩略图。设定图和验收视频留在应用外。
- `CompanionRenderTargets` 以实际 drawable 尺寸创建深度和多重采样颜色附件，尺寸和采样数不变时复用。Apple GPU 优先使用 memoryless，模拟器及不支持时使用 private。保持原有 4× MSAA 和 32 位深度。阴影贴图需要跨 pass 采样，保留 private。页面不可见时暂停绘制并释放临时附件和表盘缓存。减弱动态效果时仍按需更新视角和计数。
- `CompanionRenderer` 将网格开头的 `floorIndices` 单独绘制为半透明接触阴影。人物和描边保持不透明，阴影贴图跳过地面。`equipmentStarts` 标记每件刚性器材的三角形起点。骨骼线性部分为零时，阴影、主体和轮廓三个通道都跳过该段。新增透明材质时需要单独处理，不要对整个角色开启混合。
- `CompanionCadence` 只限制绘制频率。正常训练和组间休息的目标均为 60 帧，等待连接为 30 帧，自然待机为 20 帧。低电量模式或系统热状态为 serious 时分别为 30、20、15 帧，critical 时上限为 15 帧。暂停时关闭连续绘制，静态视角改变后仍可重绘。
- 跟练只读 `../LiveTraining/PhoneLiveMotion` 的当前训练帧。训练和组间休息时可直接横拖旋转，竖滑滚动页面，轻触原地互动。连续播放时，渲染器逐帧读取拖动角度，松手时才写回 SwiftUI。减弱动态效果下按手势请求静态重绘。切换训练和休息时复用同一个 Metal 视图和表盘缓存，重置衣物和头发的弹簧状态。预览独立运行，不触发计数、震动或播报。
- 设置中的「跟练」从 `CompanionPose.Move` 取除待机和休息外的动作，按动作原始值复用本地化名称。动作和旋转角度仅在当前页面内保留，切换角色时可从同一角度对比。
- 执行 `./scripts/check.sh companion` 验证网格、姿态和播放。在支持 Metal 的 Mac 上，`scripts/verify-companion-lips.swift` 同时检查唇缘与口腔接缝、饰品连接点、腰链与抬腿间距和后摆与训练凳的接触，详细结果见 `build/logs/fast-companion-lips.log`。更改眼睑或睫毛时，另看斜侧面微笑、半闭眼和闭眼的连续帧，确认眼尾没有分叉。检查界面时使用 `CompanionLibraryTests` 和 `AllPhonePagesTests/testCompanionModelRotationAndReturn`。特写转到左右 52°–64° 检查刘海与眼尾，75°–100° 检查耳廓与后颈。真机另验帧率、发热与手表跟练。

## 自动记忆

星澜和绯羽共享已保存的训练。打开训练页就能看到问候，计划页优先回顾尚未完成的下一项，自由训练随动作切换。训练结束后沿用原来的记录详情。无需填写偏好、约定日期或确认回忆。

- `companion-v1.json` 只保存版本与启用时段。升级前与隐藏期间的记录可作表现对比，只有启用时段内开始的有效训练计入共同天数。可选备份字段 `companionMemory` 保留时段，恢复时默认保留本机记忆。读取旧版文件会忽略旧约定。
- 共同天数按训练开始时间的本地自然日去重。手动补记、手表独立训练都计入。首次、3、7、15、30、60、100、365 天在当天首条有效训练标记。更正、删除、导入或补传后从已合并记录重算。
- 上次末组取同一动作的最近一次可靠明细。比较进步还要求前后组数相同、各组重量统一且前后相同。缺失、混合重量和不一致的汇总更正中断比较。只有单动作记录才可用整场总次数代替回顾，文案明确写总次数。
- 近 28 个自然日内最近四个训练日的三段间隔完全相同且均为 1 至 7 天，才在相同间隔的无计划日提及习惯。未来动作只来自现有计划。记录不足或不规律时使用普通问候。所有计算都在本机，不增加通知。
- 两位角色的台词按情境从本地 `Companion.strings` 读取，数字引用真实记录。设备端语言模型只用于点按实时鼓励。
- `CompanionViewport.sizeThatFits` 让 Metal 画面在父级矩形内保持正方形。验收时覆盖 130 × 148 和 112 × 124 两种尺寸、两个角色与减弱动态效果模式。

用 `./scripts/check.sh journey` 检查历史、节奏、动作、四语资源和备份。用 `CompanionJourneyTests` 和 `TrainingPlanTests` 验证自动记忆、重启、动作切换与记录详情。真机另测手表离线训练、后台同步、跨日重连和系统通知。

## 性格与关系

两人共享一段训练经历。亲密度由共同训练的自然日数推导，不单独存分数。间隔多久都保留，修改训练记录时跟着重算。记录详情使用那次训练所属的阶段。下面的名称只用于开发定位。

| 共同训练日 | 阶段 | 典型变化 |
|---|---|---|
| 0–2 | 初识 | 初次一起练，星澜轻点头，绯羽伸手击掌。 |
| 3–6 | 熟悉 | 日常问候偶尔提起常练动作。统计近 28 天有可归属次数的动作，至少练过 3 个不同日期。 |
| 7–14 | 默契 | 有可比较的进步时，能提起第一次一起练该动作的末组。 |
| 15–29 | 亲近 | 未指定动作时，点按可回顾首次一起训练的动作与总次数。那次记录必须能明确归属到一个动作。 |
| 30–59 | 信赖 | 日常问候偶尔主动提起这次初遇。 |
| 60 及以上 | 陪伴 | 两人有各自的老搭档用语。点按时星澜也会眨眼比耶，绯羽会伸手击掌。 |

- 初次、上次和本次的同一动作须有可靠明细、同重量和相同组数，末组次数依次上升，才从初次说到现在。初次明细缺失时不拿后一次替代。补传更早的记录后重新确定初次。
- 先确定训练事实，再由角色选择话语与动作。每个 `bondN` 有阶段到达、日常、回应、开练、组间、休息日和重逢七句，随情境和普通台词轮换。计划、已选动作和休息日保留各自的优先级。
- 手势在训练首页、自由训练准备页、伴侣库问候和特写中播放。动作途中变更手势时先收手，再播放最后一次回应。实时训练的肢体仍由跟练帧控制。启用减弱动态效果时仅更新文字。
- `./scripts/check.sh journey` 核对六个阶段、四语台词、首次记录和重算。`./scripts/check.sh companion` 还检查两位角色的逐帧姿态、手腕轨迹和静态回退。按 `scripts/render-companion-poster.swift` 文件头编译后，用 `--reactions <目录>` 看关键帧，或 `--reaction-frames <目录>` 输出每个动作 72 帧的 30 fps 序列。

## V1.2.1 情绪、待机与触摸

训练情绪在本机推导。平时平静，重逢或休息日温柔，继续未完成的计划时专注。过去 28 天中，至少 3 天且不少于一半的训练日都在同一小时开始，当天未一起训练时可表现出期待。共同训练结束后开心，进步或达成里程碑时兴奋。结束后第一分钟保留强度，第五分钟淡出。亲近后触碰星澜的头部或连点会让她害羞。绯羽喜欢眨眼，达到信赖后，偶尔会在眨眼后害羞地移开视线。

| 互动 | 星澜 | 绯羽 |
|---|---|---|
| 点头部 | 歪头、轻轻闭眼 | 侧头眨眼、轻耸肩 |
| 点手掌、腕表 | 轻声回应，击掌或看表 | 主动鼓劲，击掌或看表 |
| 点衣服 | 理袖口 | 理袖口 |
| 快速点三次 | 拨开头发 | 比耶 |
| 自然待机 | 整理头发、理袖口、歪头 | 转肩、叉腰、踮脚 |

- 两人还会挥手、看表、抬眼。每隔 12–30 秒选择动作，避开上一次待机动作。坐姿保持落座。点按后只保留最后一个待响应动作，面部反应淡回当时的训练情绪。
- 触点来自当前帧骨骼的正交投影，跟随旋转、特写、裁切和手腕移动。相邻有效点击间隔小于 0.65 秒时累计。训练首页点衣服保留训练问答，点文字也能继续原有问候。触摸不产生训练记录、提醒或亲密度。
- 训练页按当前帧投影区分头、手掌、手表和肩袖，复用对应角色的本地化触摸台词。击掌邀请期间只接受举起的手掌或气泡。眼神跟随使用头部坐标系中的相机方向，在侧脸、低头和击掌特写时减弱或退出。
- 提前结束休息且尚未收到新动作时，从最近的坐姿沿原来的腿部和手臂轨迹起身，星澜最长 0.86 秒，绯羽最长 0.67 秒。新动作数据、计次和减弱动态效果优先。镜头过渡跟随实际绘制姿势。
- 运行 `./scripts/check.sh companion` 验证情绪衰减、可见性、时钟、投影与骨骼连续性。渲染脚本的 `--emotions <目录>` 输出同一机位的七种情绪，`--social <目录>` 输出关键帧，`--social-frames <目录>` 按每秒 30 帧输出对比序列。界面用例见 `CompanionLibraryTests.testTouchAndRotate` 和 `TrainingPlanTests.testTouchCompanionOnToday`。

## 中文伴侣声线

- iPhone 配套版默认跟随当前显示的伴侣。星澜用小 Y，绯羽用 F2 轻柔版。训练设置里的固定声线保留在原偏好中，隐藏伴侣时仍可使用。手动选择只影响训练播报。
- 选择角色、触摸和主动请求回应使用 `CompanionVoice-zh.json`。录音键由角色、场景和台词序号组成。调整简繁中文台词或顺序时，同步更新音频并运行 `./scripts/check.sh companion`。动态历史数据保留文字展示。
- 互动遵循训练语音总开关、鼓励开关及系统静音，训练播报和手动试听优先。独立版只需互动录音。Watch 的触觉和提示音保持原有行为。
- 中文训练库每种声线按 `MandarinClipTitles.json` 与 `TrainingCoach.json` 提供相同的播报和指导条目。配套版模拟器验证使用 `scripts/verify-training-encouragement.swift`。该脚本在隔离副本中替代 App 入口，检查解码、切换、静音和队列优先级。

## V1.2.2 语音调度与嘴形

- 训练首页的角色加载后，卡片可见并在前台停留 650 毫秒才问候。自动语音仅在当地 7 点至 22 点前播放。每天一次，两位角色共用。首次共同训练、进步、计划完成或里程碑在结束后五分钟内可额外庆祝一次。成功起播才写入日期。当天先听到庆祝时不再补普通问候。
- 新增的中文短句使用 `角色.home.场景`，作为卡片内容的回应。休息日直接朗读当日休息台词。开关沿用伴侣显示、训练语音和鼓励。训练中报数、计划达成与结束提示继续由 `TrainingVoice` 管理。连续两个动作间隔均小于一秒时，报数后省略可选指导与鼓励。
- 首次触摸立即回应，连点只保留最后一次，连续相同录音在 1.25 秒内不重复。遇到正在播报的数字最多等 900 毫秒。新的训练提示、试听、离开页面或进入后台取消待回应的内容。
- `CompanionSpeech.json` 每秒 50 个采样点，每点用三个字节表示下颌开度、圆唇和横向展开。依据最终 AAC 的能量和频谱估算，不做逐音素识别。每段组合数字使用各自的播放器进度。系统合成兜底、设置试听、减弱动态效果下不驱动说话嘴形。跟练中仅改面部，保留传感器动作时钟。
- 更换录音后执行 `uv run scripts/generate-companion-speech.py`，加 `--check` 可核对资源。运行 `./scripts/check.sh companion` 和 `./scripts/check.sh voice`。模拟器回放见 `scripts/verify-training-encouragement.swift`，覆盖音频长度、角色隔离、打断与真实播放进度。按 `scripts/render-companion-poster.swift` 文件头编译后，以 `--speech <目录>` 输出两位角色各 120 帧的特写及原录音，30 fps，第 18 帧开始播放。

| 首页场景 | 星澜 | 绯羽 |
|---|---|---|
| morning | 早呀，今天也一起练吧。 | 早上好！今天也一起练吧！ |
| day | 你来啦，今天想练点什么？ | 嘿，今天你来带队，我帮你数！ |
| evening | 晚上好，按你的节奏来。 | 晚上好呀！计数员就位！ |
| return | 又见面啦，按今天的状态来。 | 欢迎回来，又能一起练啦！ |
| long | 好久不见，笔记还在这里。 | 好久不见，搭档！咱们慢慢来！ |
| rhythm | 又到我们常练的时间啦。 | 这个点儿，咱俩真有默契！ |
| plan | 今天的计划翻好啦。 | 计划就位，搭档！ |
| resume | 前面练的都记着呢，慢慢来。 | 练过的都算数，搭档！ |
| progress | 这次比上次多了，我记下来啦。 | 比上次又多了，漂亮！ |
| first | 第一次一起练，记好啦。 | 第一天，击掌！ |
| milestone | 又一起走过了一段，真好。 | 又一个里程碑，真棒！ |
| done | 辛苦啦，今天的训练记好了。 | 好样的，今天的训练记好啦！ |
| complete | 今天的计划都完成了。 | 计划全拿下！ |
| memory | 上次练的，我还记得呢。 | 上次的记录，我可没忘！ |
| ready | 我在，按你的节奏来。 | 我来帮你数，随时开练！ |

## V1.2.3 组间休息

- iPhone 只在手表已连接、明确进入 `resting`、有休息时钟且本组有次数时开始互动。时间从末次动作后 15 秒算起。心率更新、拖动模型和重新进入训练页沿用原时间。暂停、闲置、断连、换动作和继续训练都会结束互动。Watch 计数、休息提醒和保存逻辑保持原样。
- 星澜会拢头发，绯羽会舒展肩臂。两人按组别轮换擦汗、喝水和放松动作，在准备提醒前看表再抬头。水瓶放在长凳上，拿起和放下时由同一只手握住，饮水时瓶嘴跟随头部。减弱动态效果下沿用静态坐姿，不发起击掌。
- 休息开始 6.5 秒后，角色用现有气泡回应一次。有上一组同动作的可靠次数、上一组至少 3 次且本组持平或更多时，才比较次数。其他情况沿用角色的休息台词或邀请。中文使用小 Y 和轻柔版 F2，五种界面语言均显示对应文字。自动语音沿用训练语音、休息和鼓励开关，前台可见时才尝试起播，错过时机或遇到报数就跳过。
- 邀请时训练页的镜头靠近脸和手掌，光弧与点击区域共用手掌投影。点偏时保留邀请。轻触后星澜闭眼点头，绯羽眨眼回弹，闪光停在碰掌处。短音效 `CompanionPalm.wav` 遵循语音、鼓励和休息开关，遇到训练播报时跳过。
- 本组至少 3 次时，星澜从第 2 组起每隔 3 组、绯羽从第 2 组起每隔 2 组邀请一次。举手后约 6.5 秒内可以点手掌或对话气泡。击掌只回应一次，没回应就收手。互动不改变训练记录、共同天数或亲密度。
- 内部版可在「开发者工具 → 预览角色 → 训练状态 → 组间休息」查看模拟的第 2 组。默认上组 8 次、本组 10 次。用 `AllPhonePagesTests/testRestHighFiveAndReturnToTraining` 验证点击手掌和切回训练，`./scripts/check.sh companion` 回放两人动作、碰触、时间窗和恢复。原生渲染器脚本 `scripts/render-companion-poster.swift --rest <目录>` 输出关键帧。

## V1.2.4 训练动作与衔接

- 两位角色在肘膝附近增加截面，随弯曲角度调整轮廓。持械手的四指沿握把收拢，拇指对握。自然垂手、挥手、看表、喝水和击掌仍使用原有分指动作。
- 卧推提高机位和推起高度，前平举保留斜侧面，分腿蹲偏向侧面，卷腹和俄罗斯转体更容易看清躯干动作。
- 以手表的休息时钟为准。星澜用 1.32 秒坐下、1.52 秒起身，绯羽分别用 1.06 秒和 1.18 秒。准备提醒后 0.32 秒开始起身。中途进入直接显示当时的动作。暂停时安静站立，减弱动态效果时不播放过渡。
- 训练和休息切换时只淡化模型。下一组立即接收实时动作，计数和存档沿用原逻辑。开发预览缺少传感器时，同一条消息中的新次数可触发一次示范，重复消息不会再触发。
- `./scripts/check.sh companion` 检查双脚着地、肢体长度、握持位置、卧推伸展和多角度构图，同时回放暂停、首个动作和重复消息。

## V1.2.5 跟练中的性格与反馈

- 绯羽保留原来的上臂、前臂长度和握把位置。收臂时，戴表的手随转身避开大腿，另一只手在挥手结束时留出回落空间。短袖从袖口向肩部逐渐跟随袖根，抬臂角度相对胸腔计算，卧推时也适用。
- 每侧服装占用三个髋部位置和一个袖根位置，保持渲染器的骨骼数据小于 4 KB。双手指尖与腿部的间隙检查覆盖 50 轮待机，包含不同呼吸相位下的挥手和收手。精修前后同机位对比在 `evidence/feiyu-proportions/Feiyu.mp4`。

- 开练时星澜轻轻点头，绯羽握拳。手表首次传来动作后立即跟练。举起器械时视线跟随动作，报数后看向用户。两人用不同的眉眼、点头幅度、呼吸和声音回应节奏变化。节奏放慢只描述速度变化，不判断身体状态。
- 根据最近三个有效间隔判断节奏，同组每类事件只触发一次。只有当天未完成的计划组有明确目标时才提示还差两次。超过上一组和刷新纪录分别判断，纪录优先。用同动作、同重量的有效历史单组作比较，当前训练先前各组次数也必须超过。没有基准、组内换重、跳号或中途重连时保守处理。
- 刷新纪录时只改变神态，放下器械进入休息后再庆祝。星澜轻拍两次手，绯羽屈膝小跳、落地，坐下后主动邀请击掌。减弱动态效果时跳过庆祝。没有新增页面、通知或需要确认的操作。
- 两人各有五条中文短句。沿用训练语音、鼓励、伴侣显示开关，占用报数后的鼓励时段，使用实际播放时钟同步嘴形。遇到计划里程碑、连续快速报数或前一句角色鼓励间隔过短时跳过。新计数可打断鼓励。
- `./scripts/check.sh companion` 检查两人十种跟练动作的关节连接、表情差异、重复消息、重连、换重量和庆祝连续性。预览位于 `evidence/companion-1.2.5/`，`Voices.mp4` 将两人的录音错开以便试听，`App.mp4` 为同一模拟训练数据在两次独立运行中的并排录屏。
