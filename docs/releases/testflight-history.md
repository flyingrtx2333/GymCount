# GymCount TestFlight 与 App Store 发布历史

本文件完整归档自 `AGENTS.md`，记录历史内部 TestFlight 与 App Store 提交凭证、验证边界与构建说明。
仅在回溯历史构建、核对历史交付 UUID 或对比旧版本行为时按需查阅。

## 内部 TestFlight 2026-12-18（149）

- 1.1.12（149）归档自 `d943ee0abf942ab355e516fccb59021a69f7db2e`，含 `df39987` 的 Siri 语音启动设置，以及健身伴侣亲密度、共同训练天数和手势调整。
- 核验 1,125 个 Git 文件和 634 个签名目录文件，架构与 14 项快速检查通过。开发期间 Watch 模拟器通过 16 项 Siri 测试，大小屏 iPhone 各通过 3 项界面测试。未验收真机语音唤起和双端实际启动。
- 已验证 iPhone、Watch、实时活动三包签名、版本、二进制 UUID 和两端 10 个动作的四语短口令。 `ARTIFACT_MATCH 63425406 AA4EDA72DA4A33FE02D478F15871AACC`。
- Delivery UUID `335f8543-ecc3-486a-b577-a0ee0cc73159`，`BUILD-STATUS: VALID`，`INTERNAL_ONLY`，`IN_BETA_TESTING`。已回读 flyingrtx 内部组、四语测试说明，商店版本及关联构建未变。产物在 `build/TestFlight-1.1.12-149/`。

## 内部 TestFlight 2026-12-16（148）

- 1.1.12（148）归档自 `8e2f2eae946b94c31f51f373c1caebd1a017eb19`，包含 `e891690`。健身伴侣自动记住训练，星澜和绯羽共享经历，按六个关系阶段回应。移除手动约定和日记页面，修正矩形区域中的角色比例。
- 核对 1,123 个 Git 文件与签名目录中的 632 个文件。发布快照通过架构及 14 项快速检查。功能开发期间大小屏模拟器共执行 16 次界面测试，含复测。未做真机联动验收。
- `GymCount Internal TestFlight` 已核对 iPhone、Watch、实时活动的签名、版本和二进制 UUID，四语各 60 个伴侣台词条目与源码一致。`ARTIFACT_MATCH 63299150 7D5D1334DE44E3E578B146B02B29C4BC`。
- Delivery UUID `6a93e4e6-dddd-483c-a605-18d3f20e4525`，`BUILD-STATUS: VALID`，`INTERNAL_ONLY`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`。简中、繁中、英文和韩文测试说明已回读。商店版本与关联构建未变。产物在 `build/TestFlight-1.1.12-148/`。

## 内部 TestFlight 2026-12-16（147）

- 1.1.12（147）归档自 `88efd01c9c8ecb407580cc6d2146b2fa771002be`，包含 `b7dfd8d`。星澜和绯羽的腕表采用 watchOS 整场训练计数界面，跟练时读取 iPhone 已有训练状态。表屏按内容和分钟缓存，设置页镜像时保留数字方向。
- 核对 1,111 个 Git 文件及签名目录中的 621 个文件，架构和 13 项快速检查通过。配套和独立 iPhone 工程的 Release 编译通过。隔离模拟器用演示数据和测试特写核对本组 5 → 6 次、累计 13 → 14 次。未做真机联动及耗电验收。
- `GymCount Internal TestFlight` 在 Aqua 签名并导出内部专用 IPA。已验证 iPhone、Watch 和实时活动的版本、签名及二进制 UUID，并核对表屏着色器和四语资源。Apple 接收文件与本地 IPA 一致，`ARTIFACT_MATCH 63165240 C98F686714DAED228A6F844EEBF8A862`。
- Delivery UUID `35743cf3-305d-4bdd-a1c2-492721685392`，`BUILD-STATUS: VALID`，`INTERNAL_ONLY`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`。简中、繁中、英文和韩文测试说明已回读。商店版本与关联构建未变，1.1.11（145）为 `READY_FOR_SALE`。产物在 `build/TestFlight-1.1.12-147/`。

## 内部 TestFlight 2026-12-16（146）

- 1.1.12（146）归档自 `67233ba3e4a8e57d6cff5c67fea22a27c6ee6252`，包含 `37dcabc`。健身伴侣提供星澜和绯羽。原先选择栗栗的用户转为星澜，保留显示开关。按两种发型和服装分别计算回弹、抬臂张力和下摆，复用纹理，分离半透明接触阴影，按电量和热状态调节帧率。
- 提交快照核对 1,110 个 Git 文件，架构和 13 项快速检查通过。Metal 回读两位角色的头发、布料及口型，模拟器通过 3 项角色库测试及 1 项内测配置旋转测试。配套和独立 iPhone 工程的 Release 编译通过。伴侣资源按归档 `Assets.car` 统计，由 145 的 12,423,734 字节降至 9,593,023 字节。未做 iPhone 真机耗电、发热及手表联动验收。
- `GymCount Internal TestFlight` 在 Aqua 签名并导出内部专用 IPA。核验 iPhone、Watch 和实时活动的版本、签名和二进制 UUID。苹果接收文件与本地 IPA 的大小及 MD5 一致，`ARTIFACT_MATCH 63143314 D0731C81DA9DA1B120F425B058074997`。
- Delivery UUID `5aad7309-5ef3-47ad-9491-d4bf2b5f5a7e`，`BUILD-STATUS: VALID`，`INTERNAL_ONLY`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`。简中、繁中、英文和韩文说明均已回读。商店版本与关联构建未变，1.1.11（145）为 `READY_FOR_SALE`。产物在 `build/TestFlight-1.1.12-146/`。

## TestFlight 与 App Store 2026-12-16（145）

- 1.1.11（145）归档自 `52616ea4da230615bc0bd8a74b0ffabe57141adb`。哑铃跟练页报数时完整显示训练状态、重量与单位。iPhone SE 和 16 Pro Max 模拟器共检查 14 个画面，覆盖四语、小数重量与辅助功能字号，未做真机佩戴验收。
- 使用 `GymCount Capture` 的 Release 配置在 Aqua 归档，618 个源文件与 Git 一致。架构和 13 项快速检查通过。已验证手机、手表和实时活动的签名、版本、UUID 与权限，正式包未启用开发者录像。归档与验证记录在 `build/TestFlight-1.1.11-145/`。
- Delivery UUID 为 `36f2582d-e7db-478e-8ace-817ada2c08a1`。Apple 返回 `BUILD-STATUS: VALID`、`APP_STORE_ELIGIBLE`，上传文件与本地 IPA 匹配。已确认 `IN_BETA_TESTING`、内部组 `flyingrtx` 及简中、繁中、英文和韩文测试说明。
- 1.1.11 已关联 145，核验了四语共 32 张 iPhone 竖版海报、四语更新说明与审核备注。首次遇到 `ICP_NUMBER_MIIT_PROVIDER_NAME_MISMATCH`，在 App 合规页面按所有者授权确认原备案号后通过校验。未调整销售地区。
- 北京时间 2026-12-16 01:34 提交 App Review。审核单 `a6ed4bd0-1ffe-4c02-a85c-98a546b3c4d4` 仅含 iOS 1.1.11（145），审核单与版本均回读为 `WAITING_FOR_REVIEW`，沿用 `AFTER_APPROVAL` 自动发布。提交回执在上述目录的 `review-confirmation.json`。

## 内部 TestFlight 2026-12-16（144）

- 1.1.11（144）归档自 `52ba077060e92ca517f3ba394a14431c42432630`。调整星澜的头颈比例，改善低头、侧转时的脸颊和下颌弧线、嘴角与眼睛投影，更新 5 张静态图。仓库同步收录 `anime-character-3d` 技能和星澜低头视角校准样例。
- Delivery UUID 为 `75e30c2b-c971-45ea-9503-46bbc3a22ab4`。12 月 15 日上传，16 日确认组内可用。已核实 `BUILD-STATUS: VALID`、`ARTIFACT_MATCH`、`INTERNAL_ONLY`、`IN_BETA_TESTING` 和内部组 `flyingrtx`。简中、繁中、英文及韩文测试说明回读一致，正式版关联未变。归档和回执在 `build/TestFlight-1.1.11-144/`。
- 1,047 个归档源文件与提交一致。架构和 13 项快速检查通过，包含 4,202 个口型姿态的边缘检查。已核验 iPhone、Watch 和实时活动的版本、签名及可执行文件 UUID。未做真机佩戴验收。

## 内部 TestFlight 2026-12-15（143）

- 1.1.11（143）归档自 `c3e61f6e65ed0fbe5803ff3697e741c24cafca2b`。iPhone 的 6 个哑铃动作在开启健身伴侣后显示全身跟练，下方整合本组次数、累计次数、休息计时和心率。保留 142 的角色资产。
- Delivery UUID 为 `00c4e695-436a-4f42-a348-f157973d8028`。已核实 `BUILD-STATUS: VALID`、`ARTIFACT_MATCH`、`INTERNAL_ONLY`、`IN_BETA_TESTING`、内部组 `flyingrtx`、简中、繁中、英文及韩文测试说明。正式版关联未变。归档和回执在 `build/TestFlight-1.1.11-143/`。
- 1,033 个归档源文件与提交一致。架构和 13 项快速检查通过，iPhone、Watch 和实时活动的版本、签名及可执行文件 UUID 已核验。改版前后比对使用隔离演示数据，两种尺寸的 iPhone 模拟器共通过 9 次界面测试。未做真机佩戴验收。

## 内部 TestFlight 2026-12-15（142）

- 1.1.11（142）归档自 `173da000e7b22cc6083ec43b6ed6ee15be1b39ed`。更新健身伴侣星澜模型、表情、光影和动作，新增上一个及下一个动作控件，保留 141 的存储功能。归档后的工作区修改未纳入。
- Delivery UUID 为 `dccaba48-631c-44d2-80cc-bcb71135fe92`。已核实 `BUILD-STATUS: VALID`、`ARTIFACT_MATCH`、`INTERNAL_ONLY`、`IN_BETA_TESTING`、内部组 `flyingrtx`、四语说明及正式版关联未变。凭证在 `build/TestFlight-1.1.11-142/`。
- 1,031 个源文件与提交一致。架构及 13 项快速检查通过，含伴侣 3D、口型和播放。已核验三端签名、版本、UUID 和资源。未做真机验收。

## 内部 TestFlight 2026-12-15（141）

- 1.1.11（141）归档自 `0b1c5816b489444583bda7281694926c1863f2df`。新增存储空间管理、已完整上传的本机采集清理、传感器无损压缩和大备份分段恢复。旧版无法读取压缩曲线及 v5 备份。包含已提交的健身伴侣、Watch 计数和训练同步重构，未纳入并行开发中的伴侣改动。
- Delivery UUID 为 `1eb18d48-250b-46be-ad8d-3272437d6f57`。已核实 `BUILD-STATUS: VALID`、`ARTIFACT_MATCH`、`INTERNAL_ONLY`、`IN_BETA_TESTING`、内部组 `flyingrtx`、简中、繁中、英文、韩文说明和正式版关联未变。产物在 `build/TestFlight-1.1.11-141/`。
- 归档源文件 1,025 个与 Git 一致。架构检查及 12 项快速验证通过。核验了三端签名、版本、可执行文件 UUID、资源和存储功能。编译仍有 HealthKit 弃用及 Swift 闭包捕获警告。未在用户真机上清理数据或验证升级。

## 内部 TestFlight 2026-12-14（140）

- 1.1.11（140）归档自 `1f8335abb709552f15fe802a41dd6bf8ca46f272`。自由训练、记录与设置页加入栗栗的问候、书写和看表动作，支持按周历选日、编辑每日目标与提醒时间、中文声线试听、四项播报偏好和恢复训练语音。未纳入独立开发中的手表计数、实时传输时序、训练计划提醒联动、记录编辑和备份变更。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY` 和 `ARTIFACT_MATCH`。已回读 `flyingrtx` 内测组包含本版、`IN_BETA_TESTING` 状态及简中、繁中、英文、韩文测试说明。正式版关联未变。Delivery UUID 为 `cb869503-12ca-4b6e-aa61-66bc32c60a90`。归档、安装包、验证凭证及本地预览在 `build/TestFlight-1.1.11-140/`。
- 862 个源文件与 Git 一致。三端签名、可执行文件 UUID、3D 资源与四语文案已核验。独立 iPhone 工程 Release 编译通过。检查了 1,773 段音频的读取与时长、5,760 帧动作及 5,184 组姿势。归档仍有 HealthKit 弃用及 Swift 闭包捕获警告。
- iPhone SE 模拟器内测配置 10 项、Apple Watch Series 9 模拟器 Debug 配置 40 项测试通过。缺少真实训练恢复草稿，未运行 `WholeWorkoutPersistenceTests`。未实测真机佩戴、熄屏计数及手机扬声器联动。

## 内部 TestFlight 2026-12-14（139）

- 1.1.11（139）归档自 `90ab6c81791c1d69c4a023de5c84746a44ddb2f3`。「今日训练」改用晨光训练室，浅色和深色模式分别显示晨光与灯光。保留 3D 栗栗的问候和点按回应，调整训练入口并排布局和动作清单底部留白。未纳入另行开发的「手动计数」标识等改动。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`ARTIFACT_MATCH`。已回读 `flyingrtx` 内测组包含本版、`IN_BETA_TESTING` 状态和简中、繁中、英文、韩文测试说明。正式版关联未变。Delivery UUID 为 `228b9d05-1041-457f-8972-132c15d21953`。归档、安装包、验证凭证和改版预览在 `build/TestFlight-1.1.11-139/`。
- 850 个归档源文件与 Git 一致。三端签名、可执行文件 UUID、明暗背景、3D 和四语资源核验通过。独立 iPhone 工程 Release 编译、问候时序、5,760 帧动作及 5,184 组姿势检查通过。
- iPhone SE 模拟器内测配置 9 项、Apple Watch Series 9 模拟器 Debug 配置 40 项测试通过。Watch 保存诊断测试依赖仅 Debug 编译的 `flushForTesting`。缺少真实训练恢复草稿，未运行 `WholeWorkoutPersistenceTests`。真机表现待实测。

## 内部 TestFlight 2026-12-14（138）

- 1.1.11（138）归档自 `0bc77301a5c11bd080193b26283bd19998d1e453`。趋势页 3D 肌群图重建头颈和五官，调整侧面光影。与 137 版对比，23 个体表肌肉分区和 92 个标注锚点未变。未纳入其他开发中的改动。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`ARTIFACT_MATCH`，已回读 `flyingrtx` 组包含本版、`IN_BETA_TESTING` 状态及四语测试说明。正式版关联未变。Delivery UUID 为 `a0b22477-de26-4a16-bf17-e98597e97af9`，归档和凭证在 `build/TestFlight-1.1.11-138/`。
- 847 个源码文件与 Git 一致，已核对三端签名、可执行文件 UUID、模型、贴图和授权说明。改版时 iPhone 16 Pro Max 模拟器 5 项界面检查及单独的旋转复测通过，真机效果待验证。旋转预览和本地短片分别在 `preview/orbit.mp4` 和 `preview/GymCount-Portrait.mp4`。

## 内部 TestFlight 2026-12-13（137）

- 1.1.11（137）归档自 `c15f1cfc2b733d37c023132bfc60011428f03aee`。趋势页更新 3D 肌肉侧面、选中高亮、计划进度卡与分动作训练详情。其他开发改动未纳入。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`ARTIFACT_MATCH`。已回读 flyingrtx 内测组、IN_BETA_TESTING 状态及四语测试说明，正式版关联未变。Delivery UUID 为 `65134e6d-c19d-40b1-b0f9-6dc104ba619a`。归档与凭证在 `build/TestFlight-1.1.11-137/`，本地短片在 `preview/Film/GymCount-Card.mp4`。
- 847 个发布文件与 Git 一致，三端签名、可执行文件 UUID、肌肉模型、贴图和四语资源已核对。改版阶段两种尺寸模拟器 16 项界面检查通过，小屏扩展启动异常后整组重测通过。真机体验待验证。

## 内部 TestFlight 2026-12-13（136）

- 1.1.11（136）归档自 `04dff199dcf74d74148ecfd3b185e131be19052c`。「今日训练」首页加入 3D 栗栗，未设计划时全身挥手，训练日显示在进度卡内，休息日坐在长凳上。点按可回应，问候随训练进度变化，不自动播音。仅发布本次首页相关改动，保留工作区中其他手表、语音、记录和趋势开发内容。
- Apple 已返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY` 和 `ARTIFACT_MATCH`。已回读 `flyingrtx` 内测组包含本版、`IN_BETA_TESTING` 状态及简中、繁中、英文、韩文测试说明，正式版关联未变。Delivery UUID 为 `b33b1888-633c-4805-844c-81d866d761d2`。归档、安装包、验证凭证和首页预览在 `build/TestFlight-1.1.11-136/`。
- 847 个发布文件与 Git 一致。已核对 iPhone、Watch、实时活动扩展签名、版本与可执行文件 UUID，以及站姿和坐姿首帧、表情贴图、四语文案。独立 iPhone 工程 Release 编译通过。首页问候时序、5,760 帧动作回放与 5,184 组姿势及视角检查通过。
- 内测配置 iPhone 模拟器 9 项、Watch 模拟器 40 项测试通过。缺少外部真实训练恢复草稿，未运行 `WholeWorkoutPersistenceTests`。真机表现待实测。

## 内部 TestFlight 2026-12-13（135）

- 1.1.11（135）归档自 `041f4b75b2381b49e9da0d6bc6228bddcf93ce9c`。训练页的栗栗改用 Metal 实时 3D 渲染，支持 10 项跟练、放大旋转、挥手和抬腕看表。肩、腰、腕、手指和前脚掌分别参与动作。未纳入工作区中另行开发的语音教练、休息提醒、手表同步和趋势页改动。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY` 和 `ARTIFACT_MATCH`。内测组 `flyingrtx` 包含此构建，状态为 `IN_BETA_TESTING`。简中、繁中、英文和韩文测试说明已回读，正式版关联未变。Delivery UUID 为 `64e9c670-0a5c-4104-a06a-0f701a03fad3`，归档与凭证在 `build/TestFlight-1.1.11-135/`。
- 846 个发布文件与 Git 一致。已核对 iPhone、Watch 和实时活动扩展的签名、版本、可执行文件 UUID，以及 Metal 渲染代码、表情贴图和 720 像素首帧。动作检查通过 5,760 帧连续回放和 5,184 组姿势与视角。独立 iPhone 工程 Release 编译通过。
- Watch 模拟器测试 40 项通过。恢复测试需要外部训练草稿，未运行。手机首次运行缺少趋势测试样本，向独立副本的 `insights-real82` 目录放入原有 82 条历史测试快照后，原测试包重跑全部 9 项通过。真机流畅度与佩戴跟练待实测。
- 本地官网短片预览在 `build/TestFlight-1.1.11-135/film-preview/GymCount-135.mp4`。开场训练卡片使用新版栗栗，保留 134 版的记录与趋势片尾，未替换线上视频。

## 内部 TestFlight 2026-12-13（134）

- 1.1.11（134）归档自 `91572e84f4bd1d3df0b8328f61f0a4cf18ff37b5`。iPhone 趋势页提供 23 个体表分区、9 个深层分区和单块肌肉查看。圆点随视角避开肌肉边缘。详情按动作列出发力角色、次数、组数、最高负重和计划完成组数。颜色反映所选指标下的关联训练量。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY` 和 `ARTIFACT_MATCH`。内测组 `flyingrtx` 包含此构建，状态为 `IN_BETA_TESTING`。已回读简中、繁中、英文和韩文测试说明，正式版关联未变。Delivery UUID 为 `97326dbc-d3f1-422f-aec2-2a492b9bd66e`，归档与凭证在 `build/TestFlight-1.1.11-134/`。
- 867 个源码文件与 Git 一致。已核对三端签名、版本、可执行文件 UUID、两份肌肉模型、贴图及四语资源。Watch 40 项、iPhone 8 项模拟器测试和独立 iPhone 工程 Release 编译通过。恢复测试缺外部草稿，未运行。真机操作待验证。
- 官网短片本地预览在 `build/TestFlight-1.1.11-134/film-preview/GymCount-134.mp4`。保留高马尾栗栗版开场，用同组演示数据重录了训练记录、切换至趋势和滑动查看全身标注的片尾，未替换线上视频。

## 内部 TestFlight 2026-12-12（133）

- 1.1.11（133）归档自 `52d0d0583c5d3a59e72bb391f4f50c3b1169cd7e`。Watch 卷腹启用 `crunch-gravity-20261212-v1` 自动计数，按双手放在耳侧的姿势校准，卷起稳定后计一次，回落后准备下一次。俄罗斯转体仍手动计数。
- 实采 #47 至 #50 的 Swift 回放分别为 8、10、10、8 次，36 次均与标注逐次匹配，31 次偏差在 0.5 秒内。四组采集包均通过现网格式校验。卷腹上传次数和触发点，震动事件保留在本地，现网接口暂不接收卷腹震动字段。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY` 和 `ARTIFACT_MATCH`。内测组 `flyingrtx` 已包含此构建，状态为 `IN_BETA_TESTING`。简中、繁中、英文和韩文测试说明均已回读，正式版关联未变。Delivery UUID 为 `2f2483b8-c77a-49dd-86f4-da17fcd9a3c1`。归档及凭证位于 `build/TestFlight-1.1.11-133/`。
- 已核对 864 个 Git 文件和 iPhone、Watch、实时活动的签名、版本与可执行文件 UUID。Watch 40 项、iPhone 3 项测试及独立 iPhone 工程 Release 编译通过。恢复测试缺外部草稿，未运行。实佩时的熄屏计数、震动和手机播报联动待验证。

## 内部 TestFlight 2026-12-12（132）

- 1.1.11（132）归档自 `c8b76d7f90f354ee749f154d90b7d142a7b42a18`，功能提交为 `0b4c1f9`。卷腹和俄罗斯转体支持 Watch 手动加减次数、徒手训练计划、补记、腹部筛选和肌肉图。栗栗循环示范这两个动作，动画不写入次数。原有 8 项自动计数动作的校准状态未变。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY` 和 `ARTIFACT_MATCH`。内测组 `flyingrtx` 已包含此构建，状态为 `IN_BETA_TESTING`。简中、繁中、英文和韩文测试说明均已回读，正式版关联未变。Delivery UUID 为 `7e6ac5fa-c3f6-431d-94b6-ace7dde0b5ec`。归档及凭证位于 `build/TestFlight-1.1.11-132/`。
- 864 个文件与 Git 一致，已核对三端签名、版本、可执行文件 UUID、动作图标、肌肉模型和 14 份动画资源。Watch 40 项、iPhone 3 项测试及训练计划、器械重量脚本通过，独立 iPhone 工程 Release 编译通过。恢复测试缺外部草稿，未运行。模拟器验证了徒手补记、动作示范与手动计数，真机联动待实练。

## 内部 TestFlight 2026-12-12（131）

- 1.1.11（131）归档自 `f75ea54454b5a8844c9d68c2e2155cc60df6f99a`。iPhone 训练页换用高马尾、运动短裤的人形栗栗，支持 8 项跟练以及待机、组间休息。跟练姿势随手表动作进度更新，马尾回摆、眨眼和计次表情独立播放。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`ARTIFACT_MATCH`。内测组 `flyingrtx` 已包含该构建，状态为 `IN_BETA_TESTING`。简中、繁中、英文和韩文测试说明均已回读，正式版关联未变。Delivery UUID 为 `5077e108-a791-46b6-b896-6eaf042069b6`。归档及凭证位于 `build/TestFlight-1.1.11-131/`。
- 844 个文件与 Git 一致。手机、手表和实时活动扩展的签名、版本及归档可执行文件 UUID 已核对。导出的 IPA 内 11 张图集及动作数据与源码逐字节匹配。Watch 38 项单元测试、1 项筛选页测试和 iPhone 无手表开练测试通过，独立 iPhone 工程 Release 编译通过。恢复测试缺外部草稿，未运行。跟练画面使用隔离模拟器和模拟进度检查，真机联动待实练。

## 内部 TestFlight 2026-12-12（130）

- 1.1.11（130）归档自 `ca9652b5d9f3225bd2df6ad6b8e244970f969f4f`。月兔栗栗的站姿和坐姿回正，图集在后台解码并缓存，动作平滑过渡。iPhone 对两路到达的实时次数去重并过滤过期提示。Watch 历史改为按需加载列表，调整首页筛选位置和排行榜等页面的底部显示。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`ARTIFACT_MATCH`。已确认内测组 `flyingrtx` 包含此构建，状态为 `IN_BETA_TESTING`，简中、繁中、英文和韩文测试说明均已回读，正式版关联未变。Delivery UUID 为 `061798c7-af11-4e0a-ab62-db7c8f4c6db1`。归档及凭证位于 `build/TestFlight-1.1.11-130/`。
- 840 个源码文件与 Git 一致，手机、手表和实时活动扩展的签名、版本与归档可执行文件 UUID 已核对。Watch 39 项、iPhone 开练 1 项和播报逻辑回放 12 项通过，独立 iPhone 工程 Release 编译通过。未运行需要外部草稿的恢复测试。熄屏传输、播报和动画表现待真机实练。

## 内部 TestFlight 2026-12-11（129）

- 1.1.11（129）使用源码 `4f8d5290b475423b4dbe0d4899245b964045d717`。iPhone 实时训练增加心率曲线，「栗栗」随 Watch 检测的动作进度播放动画。Watch 历史默认显示全部动作，并支持按动作与时间范围筛选。更新小 Y 的两段训练语音。
- Apple 返回 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`，接收文件与本地 IPA 核验一致（`ARTIFACT_MATCH`）。四语测试说明已回读。Delivery UUID 为 `7f5c8def-0643-42d9-b72a-37d81972ccb1`。归档及凭证位于 `build/TestFlight-1.1.11-129/`。
- App Store Connect 当前显示 `READY_FOR_BETA_TESTING`。`flyingrtx` 已开启自动分发，129 的测试组可用状态待 Apple 同步。
- Watch 的 37 项单测、中英文历史筛选与 iPhone 开练流程通过。Watch 恢复测试需要外部训练回放样本，旧版设置入口与语音数量断言未通过。两段更新的打包语音均可解码。佩戴真机实练待验收。

## 内部 TestFlight 2026-12-10（128）

- 1.1.11（128），归档源码 `620c2f8199c2db0e403db9e972f815e315daae3d`。Watch 哑铃弯举使用 `curl-gravity-arc-20261210-v3`，结合向上位移、制动和姿态弧线识别举到顶。5 组真实录像 44 次逐次匹配，#45 和 #46 均回放为 8 次。佩戴真机实练待复验。
- Apple 返回 `BUILD-STATUS: VALID` 和 `ARTIFACT_MATCH`。`INTERNAL_ONLY` 构建在 `flyingrtx` 组为 `IN_BETA_TESTING`，四语测试说明已回读。Delivery UUID 为 `bf94e4d6-0bd1-440b-af88-ba00667b5ba5`。归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.11-128/`。

## 最新 TestFlight 2026-12-05（111）

- 1.1.10（111），发布源码 `b9a9223`，推举触发修复 `4c30060`。哑铃推举到顶后的小幅加速度波动不再反复重置确认。
- 真实样本 39 回放 10/10，触发点平均偏差从 0.323 秒降至 0.117 秒。历史样本 32 回放 8/8，Watch 模拟器 26 项回归通过，佩戴真机实练待验收。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与 IPA 校验一致，`flyingrtx` 内部组为 `IN_BETA_TESTING`，四语测试说明已回读。Delivery UUID 为 `eda0d4dc-0878-496c-8ee1-6cf44c0a86ec`，凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-111/`。

## 内部 TestFlight 2026-12-06（114）

1.1.10（114）按每组实际次数判定计划达标，在 iPhone 展示手表实时心率并支持结束训练。源码提交 `3a1e772`。Apple 返回 `BUILD-STATUS: VALID` 和 `ARTIFACT_MATCH`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`，四语说明已回读。Delivery UUID 为 `27bcb8c2-fa11-4dff-bb89-0e66209a8bed`。归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-114/`。

## 内部 TestFlight 2026-12-06（113）

1.1.10（113）支持点选首页动作开练，放大自由训练按钮和详情动作图。源码提交 `5734a0a`。Apple 返回 `BUILD-STATUS: VALID` 和 `ARTIFACT_MATCH`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`，四语说明已回读。Delivery UUID 为 `42dab862-f000-420f-839d-7c4c6520ab13`。归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-113/`。

## 内部 TestFlight 2026-12-06（112）

1.1.10（112）包含 iPhone 周计划、推荐方案和今日达标进度，源码提交 `4d04fa6`。Apple 已返回 `BUILD-STATUS: VALID`、`ARTIFACT_MATCH`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`，四语说明已回读。Delivery UUID 为 `deff486d-91eb-48db-b92c-158d9e0769bc`，归档与凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-112/`。

## 历史 TestFlight 2026-12-05（110）

- 1.1.10（110），发布源码 `ec29c00`，前平举计数提交 `815c086`。Apple Watch 训练和采集已启用哑铃前平举计数。
- 真实录像记录 37 核对为 10 次，回放 10/10，平均触发点偏差 0.109 秒。拿取和放回哑铃未额外计数。iPhone 模拟器训练选择验证和 Watch 模拟器 26 项回归通过，配对真机实练待验收。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与 IPA 校验一致，`flyingrtx` 内部组为 `IN_BETA_TESTING`，四语测试说明已回读。Delivery UUID 为 `af3fe4c9-fa88-46c9-a477-300ccb5b88de`，凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-110/`。

## 历史 TestFlight 2026-12-05（109）

- 1.1.10（109），源码 `bb27151`，包含趋势柱状图和肌群热力图调整 `22e6b48`。iPhone 和 Watch 的签名归档通过，界面改动已通过两种尺寸的 iPhone 模拟器验证。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与 IPA 校验一致。`flyingrtx` 内部组为 `IN_BETA_TESTING`，四语测试说明已回读。Delivery UUID 为 `45db0016-7fb8-4e97-be36-43dccacd5617`，归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-109/`。

## 历史 TestFlight 2026-12-05（108）

- 1.1.10（108），发布源码 `259b910`，包含肌群热力图提交 `7ab413f`。训练时长从蓝到红显示，未训练区域保留灰色。
- iPhone 和 Watch 的签名归档及 IPA 版本核对通过。热力图改动已通过 iPhone 模拟器明暗模式界面验证。108 待配对真机实练验收。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与 IPA 校验一致。受众为 `INTERNAL_ONLY`，`flyingrtx` 内部组已进入 `IN_BETA_TESTING`，简中、繁中、英文和韩文测试说明均已回读。Delivery UUID 为 `a5542868-8d9f-4128-bb65-2eab2e1c4fa5`，归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-108/`。

## 历史 TestFlight 2026-12-04（102）

- 1.1.10（102），发布源码 `f31f950`。iPhone 打开训练页时，优先通过手表的体能训练镜像接收运动波形。结束页展示总次数、各动作次数、最近六组次数及已收到的末段波形，记录同步后自动打开详情。
- iPhone 模拟器 7 项界面测试和 Apple Watch 模拟器 16 项测试通过。已回放侧平举采样并覆盖即时连接不可用时的镜像传输。配对真机熄屏后的连续性待实练验证。
- Apple 返回 `BUILD-STATUS: VALID`，已核对签名安装包与接收文件一致。受众为 `INTERNAL_ONLY`，`flyingrtx` 内部组已进入 `IN_BETA_TESTING`，简中、繁中、英文、韩文测试说明均已回读。Delivery UUID 为 `4e2f6b60-bcb3-405a-b644-ff6bb22f2048`，归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.10-102/`。

## 历史 TestFlight 2026-12-02（95）

- 1.1.8（95），发布源码 `d508a33`。趋势柱状图常显，两侧留出点选空间。训练页在手表连接就绪后重新请求波形，结束保存时保留实际组号，手机可在连接重置后继续播完动作和次数。声线试听页移除了训练结束提示。
- 小屏 iPhone 模拟器的图表边缘点选测试、Watch 模拟器的结束保存测试，以及默认女声与小Y的完成播报回放均通过。波形首帧延迟和结束播报的配对真机表现待复验。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与签名 IPA 校验一致。内部组 `flyingrtx` 为 `IN_BETA_TESTING`，简中、繁中、英文、韩文测试说明已回读。Delivery UUID 为 `28512d64-0ae2-4b24-8fa4-5ba094ef9225`。归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-95/`。

## 历史 TestFlight 2026-12-02（94）

- 1.1.8（94），发布源码 `4c72da3`。iPhone 和 Apple Watch 设置新增独立使用帮助页，iPhone 可从指引打开手表同步。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与签名 IPA 校验一致。内部组 `flyingrtx` 已进入 `IN_BETA_TESTING`，四语说明已回读。Delivery UUID 为 `46387fad-5a83-43e8-b356-fc0943ca7ea6`，归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-94/`。

## 历史 TestFlight 2026-12-02（93）

- 1.1.8（93），发布源码 `ad06fd5`。iPhone「设置 → 通用 → 中文播报声线」可切换默认女声和小Y。两条声线各有 228 段可搜索、试听的录音，含 24 句训练鼓励语。小Y补录了 0 至 60 次的 61 句完整结束提示。
- 61 个新录音经打乱顺序转写，次数逐条匹配，原有 167 段小Y音频的校验值一致。大、小屏 iPhone 模拟器均通过简繁中文试听、搜索和声线记忆测试，两条声线的训练回放也已通过。
- Apple 返回 `BUILD-STATUS: VALID`，接收文件与签名 IPA 校验一致。内部组 `flyingrtx` 为 `IN_BETA_TESTING`，简中、繁中、英文和韩文测试说明已回读。Delivery UUID 为 `3a370f74-3787-43bf-bb8a-a16b64e39986`。归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-93/`。正式商店 1.1.8 关联构建 92，发布时为 `WAITING_FOR_REVIEW`。

## 历史 TestFlight 2026-12-02（91）

- 1.1.8（91），源码 `9a2f2d9`。手表遇到未设置的哑铃重量时，先确认单只重量，再开始训练。41 毫米手表模拟器通过 11 项回归测试。
- Apple 返回 `BUILD-STATUS: VALID`，签名 IPA 与接收文件一致。内部组 `flyingrtx` 已进入 `IN_BETA_TESTING`，四语说明已回读。Delivery UUID 为 `0e3a9073-12d6-4ab7-9cc4-8a5ed400610b`。归档及凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-91/`。

## 历史 TestFlight 2026-12-02（90）

- iPhone、Apple Watch 及灵动岛组件均为 1.1.8（90），发布源码为 `f4856d6`。训练页突出当前组次数和休息计时，补记保留记录筛选，趋势可单独清除动作。详情页可展开传感器波形，录像播放中标记次数会继续播放。手表在零次结束训练时会先确认。
- iPhone SE 模拟器的 4 项界面测试通过。41 毫米 Apple Watch Series 9 模拟器通过 29 项模型与恢复测试及 2 项界面测试，含真实卧推采集的 5 个完成时刻恢复保存。iPhone 编辑每日目标、弹出数字键盘时记录到一条布局警告，保存并重启后回读数值通过。双端配对实机训练留给本轮内测。
- Apple 返回 `BUILD-STATUS: VALID`。接收包与签名 IPA 校验一致，受众为 `INTERNAL_ONLY`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`。已回读简中、繁中、英文、韩文测试说明。Delivery UUID 为 `1e368cd4-1ef5-4671-8847-2896b842fe43`。归档、双端测试结果及分发凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-90/`。

## 历史 TestFlight 2026-12-01（89）

- 1.1.8（89），发布源码 `4f5cc51`。包含 iPhone 训练灵动岛与锁屏实况、手表训练镜像、随机语音鼓励和动作筛选改进。先锁屏再从手表开练仍待配对真机验证。
- Apple 返回 `BUILD-STATUS: VALID`，已核对签名安装包、Apple 接收文件和四语测试说明。Delivery UUID 为 `4ed145b9-5b31-41b0-b382-3133212f5cdf`。内部组分发状态见 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-89/asc-verification.json`。

## 历史 TestFlight 2026-12-01（88）

- iPhone 和 Apple Watch 均为 1.1.8（88），发布源码为 `3c76aaa`。iPhone 的训练、记录、趋势和同步采集共用动作搜索及肌群、器械筛选。Watch 分别保存杠铃重量和单只哑铃重量。iPhone 训练时同步显示语音播报字幕。
- 已在 iPhone SE、iPhone 16 Pro Max 和 Apple Watch Series 9 模拟器验证。用同一批 82 条历史记录筛选「胸部＋杠铃」，记录和趋势均返回 78 条。
- Apple 返回 `BUILD-STATUS: VALID`，接收包与签名 IPA 的大小和校验值一致。已核对内部测试组 `flyingrtx` 为 `IN_BETA_TESTING` 并回读简中、繁中、英文和韩文测试说明。Delivery UUID 为 `5c56fa55-e883-472f-ba8d-0af3a48a7c41`。发布凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-88/`。

## 历史 TestFlight：2026-11-30（86）

- iPhone 和 Apple Watch 均为 1.1.8 (86)，发布源码为 `0afaf29`。训练首页新增表盘 App 图标，下移连接状态。在训练页收到结束事件及对应记录后自动打开详情；调整了详情页排版与图表间距。
- iPhone 16 Pro Max 模拟器验证了训练结束后打开详情。Apple 返回 `BUILD-STATUS: VALID`，接收包与本地 IPA 匹配。已核对内部组 `flyingrtx` 的 `IN_BETA_TESTING` 状态及四语测试说明。尚未进行本版双端真机训练验收。
- Delivery UUID 为 `019e0224-e1a5-4569-958f-fde559933cc6`。发布凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-86/`。

## 历史 TestFlight：2026-11-30（85）

- iPhone 和 Apple Watch 均为 1.1.8 (85)，源码提交 `c4f349d`。iPhone 趋势页分开指标和时间按钮，移除柱状图累计统计行。设置首页减少分隔线，新增默认五分钟的每日动作时长目标和晚八点未达标提醒。
- 已验证设置导航、筛选、日期点选和取消，以及目标边界、跨日重置和提醒计划。苹果返回 `BUILD-STATUS: VALID`，接收包与本地 IPA 匹配，内部组 `flyingrtx` 为 `IN_BETA_TESTING`，四语测试说明已核对。
- Delivery UUID 为 `557f8c78-58d2-4c8d-a5af-a6383364bc38`。发布凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-85/`。

## 历史 TestFlight：2026-11-29（84）

- iPhone 和配套 Apple Watch 均为 1.1.8 (84)，源码提交 `5f080e8`。已经用过手表的用户在手表暂时离线时看到等待连接提示。趋势页日历始终使用顶部筛选范围，点选柱状图日期继续联动动作占比、重量分布和肌群热力图。
- 手表安装引导、升级、重启、断连和配对状态回归检查通过。iPhone SE 模拟器用 82 条记录验证了趋势页点选、取消和日历全局筛选。尚待用户设备更新后验证首页。
- Apple 返回 `BUILD-STATUS: VALID` 和 `ARTIFACT_MATCH`。已确认内部测试组 `flyingrtx` 的 `IN_BETA_TESTING` 状态和四种语言的测试说明。Delivery UUID 为 `e9625c73-7b74-4b78-beb4-026e080e8f04`，凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-84/`。

## 历史 TestFlight：2026-11-29（83）

- iPhone 和配套 Apple Watch 均为 1.1.8 (83)，源码提交 `c6edb29`。趋势页点选柱状图中的一天，动作占比、日历、重量分布和肌群热力图随之更新。再次点选同一天恢复原筛选范围。
- 用同一批 82 条记录在 iPhone SE 模拟器复测，两项界面测试通过，覆盖日期切换、筛选和零次记录的肌群显示。已核对安装包内的十层肌群图资源。
- 苹果返回 `BUILD-STATUS: VALID`，接收包核对结果为 `ARTIFACT_MATCH`。已确认内部组 `flyingrtx` 可安装，四语测试说明已回读。
- Delivery UUID 为 `86c365b6-cc6a-4aa3-920d-94b38c1142c0`。发布凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-83/`。

## 历史 TestFlight：2026-11-29（82）

- iPhone 和配套 Apple Watch 均为 1.1.8 (82)，源码提交 `c63da27`。趋势页右上角统一设置指标、时间和动作。日历保留每日记录条数，着色跟随指标。训练结束支持播报动作和次数，整场训练详情新增训练与休息时间热力图。
- 已通过两项趋势页模拟器测试和一项训练详情模拟器测试。双端签名、四种语言资源、中英文语音及安装包校验通过。尚待佩戴手表实练验证。
- 苹果返回 `BUILD-STATUS: VALID`，上传文件与本地 IPA 匹配。已确认 `INTERNAL_ONLY`、`IN_BETA_TESTING`、内部组 `flyingrtx` 和四种语言测试说明。
- Delivery UUID 为 `ac0e3b9f-194f-4468-9a19-3ef48d58c709`。完整产物位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-82/`。

## 历史 TestFlight：2026-11-29（81）

- iPhone 和配套 Apple Watch 均为 1.1.8 (81)，源码提交 `4c1058a`。趋势页将动作圆环紧接在柱状图下方，只有一种重量时压成一行。周、月日历增加日期参照，格内数字显示当天记录条数。
- iPhone SE 模拟器两项界面测试通过，独立 iPhone Release 构建通过。Apple 接收包核对结果为 `ARTIFACT_MATCH`，构建为 `VALID`、`INTERNAL_ONLY`，内部组 `flyingrtx` 已进入 `IN_BETA_TESTING`，四语测试说明已回读。
- Apple 交付 ID `b3de726c-c60b-41ca-9ff1-cea534dd85ac`。凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-81`。

## 历史 TestFlight：2026-11-29（80）

- iPhone 和配套 Apple Watch 均为 1.1.8 (80)，源码提交 `e5579b2`。iPhone 训练首页按最近训练时间显示问候，趋势日历按时间范围调整格子大小，近 7 天和近 30 天显示每日训练记录条数。
- 模拟器已检查四种问候、趋势页和日期选择，独立 iPhone Release 构建通过。已核对双端签名、四语资源、Apple 接收包 `ARTIFACT_MATCH`、`BUILD-STATUS: VALID`、`INTERNAL_ONLY`、内部组 `flyingrtx` 的 `IN_BETA_TESTING` 和四语测试说明。
- Apple 交付 ID `8ac29c7e-be34-4150-86ed-4dd508b22566`。凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-80`。

## 历史 TestFlight：2026-11-29（79）

- iPhone 和配套 Apple Watch 均为 1.1.8 (79)，源码提交 `5b6c55e`。修复实时训练查询与推送竞态漏报次数，以及成功通信后被安装状态覆盖的问题。两组卧推的计数消息顺序回放和手表安装状态回归检查通过，真机训练与外放待复测。
- Apple 交付 ID `18bd7d76-2bd1-4e69-a9b8-c7f88e444612`。已核对 `ARTIFACT_MATCH`、`BUILD-STATUS: VALID`、`INTERNAL_ONLY`、内部测试组 `flyingrtx` 的 `IN_BETA_TESTING` 和四种语言的测试说明。凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-79`。

## 历史 TestFlight：2026-11-29（78）

- iPhone 与 Apple Watch 均为 1.1.8 (78)，源码提交 `34b6ec6`。记录页显示近七天累计次数，更多菜单提供选择和手表同步，日期可直接定位。大字号页头交互模拟器用例与独立 iPhone Release 构建通过。
- Apple 交付 ID `121d9b58-f74c-4a00-91d2-1b08208711e9`，已确认 `ARTIFACT_MATCH`、`BUILD-STATUS: VALID`、`INTERNAL_ONLY`、内部组 `flyingrtx` 的 `IN_BETA_TESTING` 及四种语言的测试说明。凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-78`。

## 历史 TestFlight：2026-11-29（77）

- iPhone 与 Apple Watch 均为 1.1.8 (77)，源码提交 `e9d1933`。趋势页的次数和训练时长按动作分色堆叠，指标与数值同排。
- 交付 ID `5f29a3aa-9e5a-456c-8802-8cb693a65c74`。已确认 `ARTIFACT_MATCH`、`BUILD-STATUS: VALID`、`INTERNAL_ONLY`、内部组 `flyingrtx` 的 `IN_BETA_TESTING` 和四种语言的测试说明。凭证位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-77`。

## 历史 TestFlight：2026-11-28（76）

- iPhone 与配套 Apple Watch 均为 `1.1.8 (76)`。本次包含原生训练结束页和报告入口，已通过报告入口、连续训练及英文大字号三个模拟器用例。
- Apple 交付 ID `a21e4410-a4e2-45ab-bdf1-cec541668f02`，`BUILD-STATUS: VALID`，`INTERNAL_ONLY`。内部组 `flyingrtx` 已回读 `IN_BETA_TESTING`，英、简中、繁中、韩四份测试说明均已回读。
- 343 个源码与资源输入及发布凭证归档于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-76`。Apple 接收包与本地 IPA 匹配，SHA-256 为 `fef25e015a65a6f220e884e71c84055d032071b9909627a0d4cfbe9bd0a33231`。真机安装待验证。

## 历史 TestFlight：2026-11-26（75）

- iPhone 和 Apple Watch 1.1.8 (75)。发布源码 `11418bf`，归档前核对 561 个 Git 文件。包含 iPhone MiniMax 普通话女声、趋势按日选点、Watch 哑铃侧平举调整，以及双端繁体中文与韩文。韩文报数使用系统韩语语音。
- Apple 回读 `BUILD-STATUS: VALID`。受众为 `INTERNAL_ONLY`，`flyingrtx` 内测组为 `IN_BETA_TESTING`。英文、简体中文、繁体中文和韩文测试说明均已回读。Delivery UUID `ac79f567-e7b9-4563-8955-7d9fdfb43938`。
- 通过双端签名及资源校验。每种语言核对 iPhone 605 个、Watch 485 个条目，含 Siri 词条和参数格式。iPhone 模拟器通过英文、韩文、繁体中文训练页、记录筛选、趋势和设置检查，以及多组补记、重启读回和筛选回归。41 mm Watch 模拟器核对三个语言的首页。真机验收待完成。
- Apple 回读的 IPA 大小及 MD5 与本地一致。IPA SHA-256 `06b3dfa0f8df29aed9be1fdcf22afa50d9dc1e496c860c05de38a5bf2c069a44`。签名包和验证证据在 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-75/`。

## 历史 TestFlight：2026-11-22（74）

- iPhone 和 Apple Watch 1.1.8 (74)。基于已验证的 73 版发布 iPhone 训练待机页 C 方案。手表连接后显示「在手表上开始训练」，断连时可从同一页面检查连接。
- Apple 已回读 `BUILD-STATUS: VALID`，受众为 `INTERNAL_ONLY`，`flyingrtx` 内测组为 `IN_BETA_TESTING`，中英文测试说明核对通过。Delivery UUID `cc93f41e-04b1-48ea-92bd-32c62bd8ebbb`。
- 544 个文件的源码快照已核验，双端签名、包内刻画素材及本地化通过。隔离 iPhone SE 模拟器通过中文已连接、英文已连接及等待连接三项测试。真机连接待实测。
- Apple 回读的 IPA 大小及 MD5 与本地一致，正式 App Store 版本及关联构建回读一致。IPA SHA-256 `55004411b35fcb4794aa64ae04444343de641a4966e0f43a34b6402946f40355`。发布凭证、原生截图和 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-74/`。

## 历史 TestFlight：2026-11-22（73）

- iPhone 和 Apple Watch 1.1.8 (73)。基于已验证的 72 版加入实时训练、语音提示和 A 版「次数优先」无卡片布局。双端签名、配套关系、训练页标记及实时采样协议检查通过。
- Apple 的 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`flyingrtx` 组 `IN_BETA_TESTING` 及中英文测试说明均已回读。Delivery UUID `faa2b361-2286-4cc6-bca5-dc4c08b18455`。正式 App Store 版本关联核对一致。
- 541 个文件的发布源码快照已核验。训练页和波形源码与两项已通过的原生模拟器测试对应。真机佩戴及实时传输待实测。
- Apple 回读的 IPA 大小和 MD5 与本地一致。IPA SHA-256 `2c716e6cb8decf410389415f02a6968d187e1c1486a78c12a244777aaf98f4ac`。发布凭证和 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-73/`。

## 历史 TestFlight：2026-11-22（72）

- iPhone 和 Apple Watch 1.1.8 (72)。基于 71 版纳入同步采集布局、共用动作选择、灰色动作样式、哑铃推举和锤式弯举计数调优。
- Apple 返回 `BUILD-STATUS: VALID`，内部组 `flyingrtx` 为 `IN_BETA_TESTING`，构建受众为 `INTERNAL_ONLY`，中英文测试说明已回读。Delivery UUID `33402f65-72cb-4a98-afd4-729ea4f8ccab`。
- 537 个文件的源码快照、双端签名、配套关系及 Apple 安装包回读核验通过。IPA SHA-256 `0dcb0b3ec8023770e593625d962bf1e6103ef9cec8ce16b6dc8d22bec5da014b`。正式 App Store 版本和关联构建已回读一致。
- 两组标注各 8 次，手表回放各识别 8 次。推举和锤式弯举的最大时间差分别为 0.193 秒和 0.098 秒。真机佩戴和震动待复核，云端候选算法本轮未部署。
- 发布凭证和 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-72/`。

## 历史 TestFlight：2026-11-22（71）

- iPhone 和 Watch 1.1.8 (71)。基于 70 版发布哑铃推举、哑铃侧平举和哑铃锤式弯举，以及 iPhone 筛选、日期、同步、补记、拆组和备份恢复界面。旧杠铃推举历史继续使用原动作 ID。
- 苹果处理结果为 BUILD-STATUS: VALID。内部组 flyingrtx 可安装，分发范围为 INTERNAL_ONLY，中英文测试说明已回读。Delivery UUID 14269483-b521-4bce-9f92-9d51dbc81616。Apple 读回的 IPA 大小与 MD5 均和本地一致，IPA SHA-256 6c0181dc9d894b1ab71ff94cf624602dc70d88b2bcb5ef5008664eed2f1ccd75。
- 后端和采集看板均已部署 896aa5123cd1443925a2119f11033d979eb81be5。生产容器通过三个新动作的采集和震动时间校验，侧平举和锤式弯举通过构造信号复测，哑铃推举云端标为待核对。看板入口资源和动作过滤模块与部署文件一致。
- 发布源码隔离复测了 iPhone 筛选、日期和中英文手表同步弹窗，也检验了三项 Watch 计数的构造信号。真实佩戴的计数和震动时机待采样复测。
- 发布凭证和 IPA 位于 /Volumes/江波龙/GymCount-TestFlight-1.1.8-71/。

## 历史 TestFlight：2026-11-21（70）

- iPhone 和 Watch 1.1.8 (70)。基于 69 版，训练记录和趋势支持按器械与多个肌群组合筛选，训练详情显示动作标签。手表同步入口共用紧凑居中弹窗。
- 苹果处理结果为 \`BUILD-STATUS: VALID\`。内部组 \`flyingrtx\` 为 \`IN_BETA_TESTING\`，分发范围为 \`INTERNAL_ONLY\`，中英文测试说明已回读。正式 App Store 版本和关联构建一致。
- Delivery UUID \`734553d1-8e4d-4229-8949-af377cadba06\`。IPA SHA-256 \`de6c251b4b5db4581e331972dd5f41d7d571fb3f9165cedbe3b751ee5cf91d5b\`。
- 537 个源码文件的发布范围、双端签名和配套关系均通过核对。现有 iPhone 模拟器用固定记录验证器械筛选、肌群多选、趋势次数与弹窗关闭，中英文安装引导通过。真机同步待实测。
- 发布凭证与 IPA 位于 \`/Volumes/江波龙/GymCount-TestFlight-1.1.8-70/\`。

## 历史 TestFlight：2026-11-21（69）

- iPhone 和 Watch 1.1.8 (69)。以 68 版为基线，仅纳入 Watch 哑铃弯举算法和构建号。手表和云端共用 `curl-gravity-arc-20261121-v1` 的顶部完成判定，回到底部后重新判定下一次。
- Delivery UUID `93dae390-9278-41e3-9686-8ca5d21bd513`。苹果 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`，`flyingrtx` 内测组为 `IN_BETA_TESTING`，中英文测试说明已回读。正式 App Store 版本及关联构建一致。
- 后端 `3ab7c536` 已上线。27 项后端回归通过，首轮拉取因磁盘空间不足，验证远端可恢复后移除了两份停用的本地旧镜像缓存，现行和最近回滚版本保留。
- 发布用 Watch 源码和生产云端分别回放同一组 8 个视频标注，两端均识别 8 次，平均绝对时间差 0.101 秒，最大 0.191 秒。准备和放下片段无误计。真实佩戴的计数和震动时机待 69 版复验。
- 发布凭证与 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-69/`。

## 历史 TestFlight：2026-11-21（68）

- iPhone 和 Watch 1.1.8 (68)。以 67 版为基线，录像核对页按原比例放大竖版播放区域，标记操作、上传按钮及进度与结果面板居中。检测到无线数据权限关闭时，在上传确认前提示并提供系统设置入口。
- Delivery UUID `0967cb1e-9cee-414e-8237-ad0fe9a66170`。苹果 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`；内部组 `flyingrtx` 为 `IN_BETA_TESTING`，中英文测试说明已回读。正式 App Store 版本及关联构建一致。
- 537 个基线文件的范围核对、双端签名及配套关系通过；大小屏模拟器验证了权限提示、设置跳转和上传重试。生产后端 `e5c301353` 接受三种新增动作的合法震动反馈数据，用户已确认原哑铃弯举记录上传成功。
- 发布凭证与 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-68/`。

## 历史 TestFlight：2026-11-21（67）

- iPhone 和 Watch 1.1.8 (67)。以 66 版为基线，纳入录像核对页紧凑布局、居中上传确认、短暂网络中断重试和分阶段报错。云端确认中断后的重试先检查原录像。
- Delivery UUID `bf005f32-cbaf-4a53-b286-3e7c07f37c9b`。苹果 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`，已确认 `flyingrtx` 内测组的 `IN_BETA_TESTING` 状态并回读中英文测试说明。正式 App Store 版本及关联构建核验一致。
- 双端签名、版本、HealthKit 及配套关系核验通过。纳入的采集源码与大小屏模拟器回归一致，覆盖采样断网、手动重试、云端确认中断及恢复后仅一次录像传输。原哑铃弯举记录待用 67 版真机复验。
- 发布凭证与 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-67/`。

## 历史 TestFlight：2026-11-21（66）

- iPhone 和 Watch 1.1.8 (66) 恢复内部测试采集。iPhone 从「设置 → 开发者工具」打开「同步录像与采样」「采集记录与标注」，Watch 提供配套采集入口与通信。
- Delivery UUID `d3d8a425-2fff-4250-81dd-852b2aa18ae2`。苹果 `BUILD-STATUS: VALID`、`INTERNAL_ONLY`，已回读内部组 `flyingrtx` 的 `IN_BETA_TESTING` 状态与中英文测试说明。正式 App Store 版本及关联构建核验一致。
- 双端签名与配套关系通过。内部配置的入口导航、采集启动超时、取消与迟到响应保护在 iPhone 模拟器通过。正式 Release 隐藏入口，安装包无相机用途声明。真机拍摄与跨设备采样待验。构建从 65 版发布基线纳入本轮采集改动。
- 发布凭证与 IPA 位于 `/Volumes/江波龙/GymCount-TestFlight-1.1.8-66/`。

## 历史 TestFlight：2026-11-19（65）

- iPhone 和 Watch 1.1.8 (65)，发布源码 `7b2a875ea3bd41ade9c468e336239da0bb2b1e03`。Delivery UUID `c45d16f9-9fb1-410e-a205-10907d836718`，苹果 `BUILD-STATUS: VALID`，内部组 flyingrtx 为 `IN_BETA_TESTING`，中英文测试说明已回读。
- 卧推实时检测以完整下降、推起、顶部姿态和新鲜采样触发反馈。两场真机采样回放由 7、4 次变为 6＋5、5 次；另两份旧手表记录均为 4 次。11 份旧采集的实时及 V8 完成时间与 64 版逐项相同，5 份有视频的共 25 次中 19 次在标注 ±0.5 秒内。手表时间轴回放使用采样时钟，不能替代实际佩戴的回调和震动验收。
- 当前训练独立保存，复用已验证并持久化的历史 JSON 和预编码采样块，原子写入成功后显示报告。复用 Watch 模拟器载入 139 条历史，6 项测试通过，含保存后重新解码及真实波形完整／裁剪往返。在同步文件队列繁忙、关闭 HealthKit 的测试中报告耗时约 35 ms，实际佩戴的完整耗时待 65 版分步日志验证。
- 发布及验证产物位于 `/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-65/`。

## 历史 TestFlight：2026-11-17（64）

- iPhone 与 Watch：1.1.8 (64)，发布源码 `065fb245f94e89465e1e97fce6db6457ccb0406e` 已推送，535 个文件快照核验。仅增加 Watch 保存分步诊断，另包含此前授权移除的 iOS 图表“有时长”提示；计数算法、模型、分组、保存顺序、文件队列及 HealthKit 等待／超时策略保持，不修改保存中的状态文案。
- Delivery UUID／ASC Build ID：`4ac4e95a-7828-42f5-8bba-a77ad574b30a`。苹果 `BUILD-STATUS: VALID`，`INTERNAL_ONLY`，内部组 `flyingrtx` 包含本构建且为 `IN_BETA_TESTING`；中英文说明逐项回读一致。正式商店版本状态及选中构建未变。
- 4 项隔离 Watch 原生测试通过，覆盖队列等待区分、返回值／错误保持、有界轮换、不可写日志目录、实际整场保存与文件读取，以及停止采样不等待无关文件队列。两套 iPhone 工程、配套 Watch 签名归档／导出和包内版本、签名、权限及配套关系检查通过。9 份检测器／模型／时间计算文件与 63 版一致，保存相关异步调用和次序核对保持。
- 诊断位于 Watch App 的 `Library/Application Support/Diagnostics/`，两份 JSONL 各限 256 KiB，独立队列最多积压 512 条；日志失败不改变保存结果。后续通过普通 App 文件复制读取，不再依赖系统日志导出；读取方法与解释边界见 [保存诊断](../workout-save-diagnostics-20261117.md)。本轮未覆盖用户安装／资料，尚未新增真机佩戴和 HealthKit 收尾验证，不将诊断发布描述为已修复慢保存或漏计。
- IPA SHA-256：`6be99e1c019db197354129e74ebcf69abb3841112cc41f3e41c023b282ac9dfd`。产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-64/`，详见 [发布记录](testflight-1.1.8-64.md)。

## 历史 TestFlight：2026-11-15（63）

- iPhone 与 Watch：1.1.8 (63)，发布源码 `36e67c1323a825edcd401f7cc2b492707ef1b758` 已推送。iOS 新增白金、曜黑、雾蓝、松绿、暮紫、玫瑰六套成对日夜配色，设置 → 外观可选跟随系统／浅色／深色，选择保留；Watch 首页标题改为“选择动作”，历史／趋势与设置图标靠右，保留 44 点点击区域。计数、保存与同步逻辑未改。
- Delivery UUID／ASC Build ID：`342f4ffa-0640-4abf-8356-d4d80d0b493a`。苹果 `BUILD-STATUS: VALID`，`INTERNAL_ONLY`，内部组 `flyingrtx` 已包含本构建，状态 `IN_BETA_TESTING`；中英文更新说明逐项回读一致，正式商店版本状态和选中构建未变。
- 531 个提交文件生成发布快照并核对 SHA-256；29 个 iOS 源码／本地化文件与已执行的原生配色验证一致。12 个日夜方案、跨页面颜色、重启保留、跟随系统、英文最大辅助字号和 SE 3 选择操作通过；两套 iPhone 工程、配套 Watch 构建与签名归档／导出、IPA 严格签名、权限和配套关系检查通过。未重新执行 Watch 原生 UI 测试或真机佩戴验收，未覆盖安装用户应用和数据。
- IPA SHA-256：`88455d2a04dc0f64372b6c2616bba814669ea9d4fa5a56b13079e8f60dbf97e9`。产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-63/`。实现与验证见 [iOS 日夜配色](../ios-appearance-20261114.md)、[Watch 首页](../watch-home-20261115.md)。

## 历史 TestFlight：2026-11-13（62）

- iPhone 与 Watch：1.1.8 (62)，发布源码 `f2b2ca4f482fc5dbbe3f9bf2ef1bf295e6f71708` 已推送。修复重复训练报告积压，保存后及时回执；优化记录／趋势刷新与日历绘制，保持时长图表高度和横向滑动纵轴稳定。Watch 业务代码未改，随配套包更新构建号；后台无需变更。
- Delivery UUID / ASC Build ID：`d19a0561-9fa9-499f-8530-2bfec8e5ab6e`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 和中英文说明已回读确认，正式商店版本／构建关系未改动。
- 1500 份真实待收文件合并为 15 份报告，隔离恢复 122 → 127 条；重复收件无通知／不重写、手机修正／删除保留、缺失快照重建及保存失败保留通过。5 类原生检查通过；同数据图表滑动 CPU 均值降低约 38%，不当作真机帧率结论。
- 525 个提交文件生成源码快照；257 个应用／测试文件与验证源码对应，3 个仅为 Git 换行规范化。双端签名归档／导出、严格签名、版本／配套关系、HealthKit／Watch Siri、资源本地化和独立 iPhone 62 Release 构建通过。IPA SHA-256：`5dedee31aff16a4ae803d1b51f8af6e43ad74e476e76c9be93c89df5bf2739d9`。
- 未覆盖用户设备安装和数据，实际补齐与真机帧率待更新后复验。产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-62/`；详见 [62 版发布记录](testflight-1.1.8-62.md)。

## 历史 TestFlight：2026-11-12（61）

- iPhone 与 Watch：1.1.8 (61)，发布源码 `9213147c137de567712bbc3db44b1a3c0794cb95` 已推送。记录、详情、整场报告、趋势、概览和 CSV 统一显示“训练时长”，采用动作时长数据；移除总用时选项，缺失值保持未知，手动补记沿用用户填写的时长。
- Delivery UUID / ASC Build ID：`cced0ed3-eadf-4ddd-8af6-1fa2f4f26f05`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 与中英文说明已回读确认。
- 82 条真实历史及 19 份采样的数据口径、CSV、持久化和兼容回归通过；两个 iPhone 工程与配套 Watch Release 构建通过。双端签名归档／导出、严格签名、版本／配套关系、HealthKit／Watch Siri 权限和实际资源本地化核验通过。
- 519 个提交文件生成源码快照，244 个应用文件与验证副本对应，其中 3 个仅为 Git 的 CRLF/LF 规范化。IPA SHA-256：`f8dfdf8cb616baa33ea5a4dd6264c90f7fa0e8ddb87ffbe753022dbf0c8fec0a`。本轮没有新增原生 UI 执行或真机界面复验。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-61/`；详见 [61 版发布记录](testflight-1.1.8-61.md)。

## 历史 TestFlight：2026-11-11（60）

- iPhone 与 Watch：1.1.8 (60)，发布源码 `95159c44edf0f6d4a735ac389720bc147ea87bc5` 已推送。移除结束训练后重复读取整段心率的查询，沿用实时采集点与 HealthKit 统计；采样收尾移出共享文件队列，保留停止时刻与代次保护。新增 `WorkoutSave` 分步耗时诊断。
- Delivery UUID / ASC Build ID：`13700bc9-4945-4f91-89c4-962a6befad4d`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 和中英文说明已回读确认。
- 3 项隔离原生检查通过，包含文件队列阻塞回归及自动结束流程；配套 Release 构建、双端签名归档／导出与严格签名、权限、版本核验通过，独立 iPhone 60 Release 构建通过。518 个提交文件生成源码快照，244 个应用文件与验证副本对应，其中 3 个仅为 Git 的 CRLF/LF 规范化。
- IPA SHA-256：`86124ba5b818a17057ec6420b1617f426b8682a868856efefe49700150d51faf`。真表连接读取仍超时，总保存耗时与实际健康写入待复验。用户安装与训练数据保留。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-60/`；详见 [60 版发布记录](testflight-1.1.8-60.md)。

## 历史 TestFlight：2026-11-11（59）

- iPhone 与 Watch：1.1.8 (59)，发布源码 `e1f2377aeb217cb099c707f7ee5ba78daa928168` 已推送。整场训练 5 分钟无新次数提醒、10 分钟自动保存，继续训练重新计时，手动暂停不触发；保留已完成组、裁掉末段空等及对应尾部采样，空训练不入历史。
- Delivery UUID / ASC Build ID：`650f59f8-d7d2-4310-9903-8aa918413da0`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 与中英文测试说明已回读确认。
- 两项隔离原生生命周期测试通过，配套双端归档／导出、严格签名、版本／配套关系、HealthKit 与 Watch Siri 权限核验通过，独立 iPhone 59 Release 构建通过。516 个提交文件生成快照；244 个应用文件与验证源码对应，其中 3 个仅为 Git 的 CRLF/LF 规范化。
- IPA SHA-256：`ed060d9398cf800a5cba8c1d69af2a3a65d2845e30554e68873a0be0f75cb774`。实际佩戴、熄屏超时与 HealthKit 写入仍待真表确认；此次未覆盖用户正式安装。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-59/`；详见 [59 版发布记录](testflight-1.1.8-59.md)。

## 历史 TestFlight：2026-11-09（58）

- iPhone 与 Watch：1.1.8 (58)，发布源码 `5cf428004f3ca45589050280453010890bec5388` 已推送 `codex/gymcount-cleanup-20261011`。修复正常停止后收尾等待被误算成断流，以及关闭／旧代次回调污染当前采样状态的问题；动作识别门限、存储与同步协议及后台不变。
- Delivery UUID / ASC Build ID：`25c24341-3504-442c-90e8-434d6819b921`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 和中英文说明均已回读确认。
- 514 个提交文件生成发布快照，244 个应用文件与刚完成的真实回放和配套构建副本逐文件一致。双端签名归档／导出、严格签名、版本／配套关系、HealthKit 与 Watch Siri 权限通过；实际手表包存在 `MotionLifecycle` 诊断代码，开发者采集 UI 与相机权限继续排除。独立 iPhone 58 Release 构建通过。
- IPA SHA-256：`017df7d0dabb13ac0e0f471dcedc1a077235b3df84aba88e6c22f26f1b3ba6e3`。沿用 11 条真实录制回放与实际等待验证结果；未做 CoreMotion 实机停止回调验收，没有注入运动信号、上传反馈或操作用户正式安装。3 个临时桌面发布任务已移除，正式商店不作更新。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-58/`；详见 [58 版发布记录](testflight-1.1.8-58.md)。

## 历史 TestFlight：2026-11-04（57）

- iPhone 与 Watch：1.1.8 (57)，发布源码 `eef466cc52084808603a61d5e3104439f2e5a2f2` 已推送 `codex/gymcount-cleanup-20261011`。包含 iOS 六种动作圆环配色，以及 Watch 首页／历史／设置／帮助、重量输入、训练／恢复／报告和反馈布局整理；没有改计数算法、存储格式、通信协议或后台。
- Delivery UUID / ASC Build ID：`06ea38b8-f862-4190-8403-a754629787cc`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 与中英文测试说明均已写入并回读确认。
- 511 个提交文件生成发布快照并核验，244 个应用文件与最终验证一致（3 个既有文件仅有 Git 换行归一化）。57 版独立 iPhone Release 构建、配套双端签名归档、导出、严格签名、版本／配套关系、HealthKit 与 Watch Siri 权限通过；正式包继续排除采集 UI 与相机权限，56 版同步修复保留。
- IPA SHA-256：`90891b351d396ea6aa64797fb6b320a119b852e8973d4f159a0eecbb4145f40b`。沿用同源码的 8 类原生流程通过证据，保留早期失败记录及历史整场报告、真实上传与真机验证边界；82 条原始历史及预览资料保留，未操作用户正式安装。3 个临时桌面发布任务已移除，正式商店不作更新。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-57/`；详见 [57 版发布记录](testflight-1.1.8-57.md)。

## 历史 TestFlight：2026-11-04（56）

- iPhone 与 Watch：1.1.8 (56)，发布源码 `110f9e20320297b372ab96cfa687f133d2f6bcf6` 已推送 `codex/gymcount-cleanup-20261011`。同步状态跳变热修复，Watch 业务源码与 55 相同，仅随包更新构建号；本次不需要后台变更。
- Delivery UUID / ASC Build ID：`04590ee6-ffc5-472e-9859-e846fccc1996`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 与中英文测试说明均已写入并回读确认。
- 506 个提交源文件摘要核验，244 个应用文件与刚完成的针对性验证副本一致；双端签名归档、导出、严格签名、版本／配套关系、HealthKit 与 Watch Siri 权限通过。实际 IPA 中存在同步修复模块，开发者采集 UI 与相机权限继续排除。
- IPA SHA-256：`2949df5e7b3e674aa393580ac1f4e188894c8abb4030dd6da49b8e0f7fe74b79`。手机与手表当前不可连接，未完成本次真机同步复验；没有把时钟／Task 检查描述为真实双端传输。用户安装与训练数据保留，3 个临时发布任务已移除，正式商店保持 1.1.7。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-56/`；详见 [56 版发布记录](testflight-1.1.8-56.md)。

## 历史 TestFlight：2026-11-04（55）

- iPhone 与 Watch：1.1.8 (55)，发布源码 `a55cfa333326be1789dd86e3bb2f07bcaa747e71` 已推送 `codex/gymcount-cleanup-20261011`；后台／看板源码 `bc294b5679d9733d5f2fd88942c2f2ea5f9bb0e4` 已推送并上线。
- Delivery UUID / ASC Build ID：`47b707b7-ef0b-4066-b4ad-a480eb39e14e`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 与中英文测试说明已写入并回读确认。
- 502 个提交源文件摘要核验，243 个应用文件与最终原生验证一致；双端签名归档、导出、严格签名、版本／配套关系、HealthKit 与 Watch Siri 权限通过。Duo 中文、SE 英文最大字号及 41mm Watch 中英文最终 3 项原生检查通过，82 条历史回归保持。新动作尚无对应实测标注，未新增真机精度、触感／声音或双端物理传输验收。
- IPA SHA-256：`41103df1f3e5a51574a9f059e40faf63c33bf0d0b30d328fba86cbc8dd318ecd`。正式商店保持 1.1.7，3 个临时发布任务已移除，用户安装与资料保留。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-55/`；详见 [55 版发布记录](testflight-1.1.8-55.md)。

## 历史 TestFlight：2026-11-03（54）

- iPhone 与 Watch：1.1.8 (54)。代码提交 `82f02b30bcf84e4b739338399b395d0fedaef047`，已推送 `codex/gymcount-cleanup-20261011`；集中提交此前积累的 136 个源码、测试与文档文件。
- Delivery UUID / ASC Build ID：`7eeaccd6-e3dc-47a3-9095-34b7e9a15e26`。Apple `BUILD-STATUS: VALID`、`INTERNAL_ONLY`、`IN_BETA_TESTING`；内部组 `flyingrtx` 已确认包含本构建，中英文测试说明已写入并回读。
- 包含 Duo 原生分栏／折叠布局、记录／趋势／补记与备份恢复完善、Watch 页面统一和实时完成反馈修复；Release 移除开发者采集页面、远程采集入口与相机权限，正常记录、报告及传感器同步保留。
- 从提交生成 497 个文件的发布快照并核验；242 个应用源码／资源与本次最终原生验收副本一致。双端签名归档、导出、严格签名、版本／配套关系、HealthKit 与 Watch Siri 权限通过；沿用同源码的独立 iPhone Release 构建及真实历史和原生检查结果。
- IPA SHA-256：`54bac783d72c747342caeaaac0f42bf07dd0cdac2cc595bd1c95ccfe202a4c3a`。82 条原始历史保持；未新增真机佩戴、触感／声音、HealthKit、Siri 口语或双端物理传输验收。正式商店 1.1.7 未改，三个临时发布任务已移除。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.8-54/`；详见 [54 版发布记录](testflight-1.1.8-54.md)。

## 历史 TestFlight：2026-10-29（51）

- 版本：1.1.6 (51)，iPhone 与 Watch 一致；478 个发布源文件摘要核验，243 个应用源码／资源／权限文件与已验收副本一致。
- Delivery UUID / ASC Build ID：`8702bb6b-ebd2-4e03-a7ec-4d3bc2afb025`。Apple `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`；内部组 `flyingrtx` 包含本构建，中英文测试说明已写入并回读。
- Watch 手动分组收进更多菜单；iPhone 整场与传感器时间轴增加淡金分组区域、首末完成点虚线及组名，使用手机调整后的有效分组。未改计数算法、自动分组或同步格式。
- Aqua 双端签名归档、导出、版本／严格签名／HealthKit／配套关系和 Watch Siri 权限／Intent 元数据通过。沿用相同应用源码的三个工程构建及 4 项原生页面检查，82 条真实隔离历史保持；无新增编译警告。
- IPA SHA-256：`d50c3c5abb05a20ae6c52b68956893186ed64a27ec6f6c90312643fe63f29213`。正式商店 1.1.5 及构建关联未改，未提交 Git 或推送，未覆盖用户安装和资料。没有新增真机佩戴、震动、健康数据或双端传输验收。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.6-51/`；详见 [发布记录](testflight-1.1.6-51.md)。

## 历史 TestFlight：2026-10-28（50）

- 版本：1.1.6 (50)，iPhone 与 Watch 一致。原计划 1.1.5 (50) 被 Apple 以 90062 拒收：1.1.5 已获批，需要更高版本号；因此递增到 1.1.6，应用源码不变，拒收凭证保留。
- Delivery UUID / ASC Build ID：`a8ae6848-98fc-4208-8d90-134d6f9a75e9`。Apple `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`；内部组 `flyingrtx` 包含本构建，中英文测试说明写入并回读。
- 包含整场训练与报告、逐次时间轴和分段传感器同步／备份、报告布局、手表 Siri、连续训练日数与晚间提醒。247 个应用源码／资源文件与最近验证副本一致，476 个发布源文件摘要核验；未提交 Git、未推送。
- Aqua 签名归档与导出、双端版本／严格签名／HealthKit／配套关系通过，Watch Siri 实际签名及 profile 权限与 Intent 元数据核验通过。沿用相同应用源码通过的双工程构建、5 项原生 UI 和真实采样存储／报告回归；不把构建与回放描述为真表 Siri、健康采集、佩戴计数或双端真实传输验收。
- IPA SHA-256：`95de34aef448459988ee30257ea55d7a3b36e3a6fb79279419720c605b9f6aa0`。仅发内部 TestFlight；正式商店 1.1.5 及构建关联保持原状，用户现有安装与记录保留。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.6-50/`；详见 [发布记录](testflight-1.1.6-50.md)。

## 历史 TestFlight：2026-10-27（49）

- 版本：1.1.5 (49)，iPhone 与 Watch 一致。当前授权工作区快照归档，451 个文件 SHA-256 核验；232 个应用源码／资源与本轮性能修复最终原生验收副本一致，未声称工作区已提交。
- Delivery UUID / ASC Build ID：`0d169403-7242-4fe1-ad36-5a72b0cabcb5`。苹果 `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`；内部组 `flyingrtx` 已确认包含本构建，中英文说明写入并回读。
- 优化趋势筛选和图表切换、时间轴选点；双端重文件操作后台顺序处理、备份逐条写出、同步收件保留及确认顺序；减少 Watch 重复统计、扫描与检查点写入，移除旧调试通道与页面。卧推／深蹲／硬拉算法和分析文件与性能修改前字节一致。
- 配套签名归档、导出、双端版本／签名／HealthKit／配套关系和独立 iPhone Release 构建通过。源码一致后沿用 82 条真实历史、16 份时间轴回归及 5 项 iOS、1 项 Watch 独立原生流程通过结果；首轮测试操作失败及修正后通过的结果均保留，不将全部历史结果包标成通过。详见 [性能修复](../performance-repair-20261027.md)。
- 未新增真机同步、长期训练耗电／峰值内存、佩戴触感和人工 VoiceOver 验收。保留用户安装与资料，三个临时 Aqua 任务及约 0.51 GiB 本轮空闲缓存已清理；既有编译提示保留。仅发 TestFlight，正式商店关联仍为构建 45。
- IPA SHA-256：`e5ab22e8ac420e626a9e2ae087d45f8d1ac9e5d15efd103163abc5acf67a3fa0`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-49/`；隔离发布源码：`/private/tmp/GymCount-TestFlight-1.1.5-49-20261027/source`。详见 [发布记录](testflight-1.1.5-49.md)。

## 历史 TestFlight：2026-10-27（48）

- 版本：1.1.5 (48)，iPhone 与配套 Watch 一致。授权工作区快照归档，447 个文件 SHA-256 核验；233 个应用源码／资源与本轮原生验收副本一致。
- Delivery UUID / ASC Build ID：`260dcfd8-138e-48f1-b8c8-72cfe24b64af`。苹果 `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`；内部组 `flyingrtx` 已确认包含本构建，中英文测试说明已写入并回读。
- iOS 落地统一白金视觉规范：三页标题、同级字号、16 点正文边线、指标数字／单位、按钮层级与按压反馈、分区及局部空状态共享。设置改为紧凑列表；详情、补记、时间轴、采集和上传统一样式。规范见 [iOS 视觉规范](../ios-design-system.md)。Watch 内容与 47 版一致，仅配套构建号更新。
- 配套双端 Aqua 签名归档、导出、版本／签名／HealthKit／配套关系核验通过；独立 iPhone Release 构建通过。源码比对后沿用本轮大屏 3 项、小屏 2 项原生通过结果，另有静态截图补截用例通过，0 失败、0 运行时告警；覆盖中英文、大小屏、最大辅助字号、导航、补记键盘、文件面板取消、真实时间轴及趋势末尾记录点击。未重复制造训练数据。
- 未新增真机同步、实际上传、佩戴触感及人工 VoiceOver 验收；未覆盖用户安装与记录，没有新建设备。既有 HealthKit 弃用、采集闭包引用和 AppIntents 编译提示保留。三个临时 Aqua 任务及约 0.51 GiB 本轮空闲构建缓存已清理，归档与证据保留。
- IPA SHA-256：`927ab40f01c7a2d3dddf8624c39f9f91498aab9adf988c70b25477cd46005d62`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-48/`；隔离发布源码：`/private/tmp/GymCount-TestFlight-1.1.5-48-20261027/source`。详见 [发布记录](testflight-1.1.5-48.md)。仅发布 TestFlight；正式商店仍关联构建 45，未替换或重新提交。

## 历史 TestFlight：2026-10-27（47）

- 版本：1.1.5 (47)，iPhone 与 Watch 一致。当前授权工作区快照归档，441 个文件 SHA-256 核验；233 个应用源码／资源与原生验收副本一致。
- Delivery UUID / ASC Build ID：`96808889-a99e-44ca-b0ab-8660ec6fd9ea`。苹果 `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`，内部组 `flyingrtx` 已确认包含本构建。
- 记录、趋势及概览使用已知动作时长；整段计时只在详情或主动选择总用时时显示。Watch 深蹲累加已识别动作区间，准备与区间外空闲不计入；旧采样只有在次数及完成节点匹配时补算。缺少依据留空，手机次数修正不沿用不匹配的动作时长。未改计数阈值和完成震动条件。
- 包含详情采样状态／定向补传、趋势原生横滑、底栏高度及汇总最后一行点击修复。原生检查另发现切换动作时 Charts 环图 NaN 崩溃，已关闭扇区插值并重建变化的数据集合，零总量显示底环。
- 配套双端签名归档、导出及独立 iPhone Release 构建通过；真实 82 条历史统计、16 份传感器时间轴及真实卧推存储回归通过。大屏 4 项、小屏 1 项原生检查通过，0 失败、无运行时告警。旧时间轴与当前完成节点不一致时没有强行补入时长，不将重放当成独立视频精度验证。
- 没有新建模拟器或覆盖用户安装／资料；真机当前不可连接，未新增佩戴、触感与 WatchConnectivity 实测。三个临时 Aqua 任务已移除，本轮空闲构建缓存约 1.03 GB 已清理。既有编译警告保留。
- IPA SHA-256：`8ddede7eb3d88a3540994980d3a299424179cd49bab7126d37fe24b093a50849`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-47/`；隔离发布源码：`/private/tmp/GymCount-TestFlight-1.1.5-47-20261027/source`。详见 [发布记录](testflight-1.1.5-47.md) 与 [动作时长修复](../action-duration-20261027.md)。仅发布 TestFlight，正式审核构建未替换。

## 历史 TestFlight：2026-10-27（46）

- 版本：1.1.5 (46)，iPhone 与 Watch 一致。发布当前已授权工作区快照，438 个文件 SHA-256 已核验；未把未提交工作区标成干净 Git 提交。
- Delivery UUID / ASC Build ID：`6e7e6ef9-5d0f-48a0-9c12-c3f4fa522181`。苹果 `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`，内部测试组 `flyingrtx` 已确认包含本构建，中英文测试说明已写入。
- Watch 训练、历史、设置、采集及反馈统一白金配色；器械重量和体重共用可直接输入小数的原生页面，优化加减、顶部保存和返回，非法输入拒绝保存，取消保留原值。iOS 沿用 45 版记录、趋势、时间轴及备份功能；未改计数算法和同步协议。
- 双端 Aqua 签名归档、导出、版本／签名／HealthKit／配套关系核验通过。233 个应用源码与已有原生验收输入逐文件一致：iOS 沿用 45 版真实 82 条历史与原生检查，Watch 沿用中文 1 项、英文及设置 2 项、恢复回归 1 项通过的结果；本次未重复执行原生用例，未新增真机键盘、佩戴、同步及触感验收。既有编译警告保留。
- 仅发布 TestFlight；正式审核仍使用 45 版。用户安装和记录保留；本次没有新建模拟器，Watch 仍只保留 41mm 一台。临时 Aqua 发布任务及本次独立编译缓存已移除，归档、IPA、源码与证据保留。
- IPA SHA-256：`8b5a45f2e98d8e3e45702d6f39854b5e44bc136be68de08a57706d5c1ac1c2a0`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-46/`；隔离发布源码：`/private/tmp/GymCount-TestFlight-1.1.5-46-20261027/source`。详见 [发布记录](testflight-1.1.5-46.md)。

## 最新 App Store 提交：2026-10-31（53）

- 版本：1.1.7 (53)，iPhone 与 Watch 一致。本次为用户选定的白金精简海报更新；从已上线 52 的精确发布副本归档，480 文件核验仅两个工程的营销版本／构建号变化，应用代码、资源、权限、算法及数据格式一致。
- Delivery UUID / ASC Build ID：`ac85b5a8-1144-4600-8b31-afa3c3bb3b5d`。Apple `BUILD-STATUS: VALID`，ASC `VALID / APP_STORE_ELIGIBLE`；TestFlight `IN_BETA_TESTING`，`flyingrtx` 组及中英文说明已回读确认。
- App Store Version ID：`4ca2c31b-c641-4233-b5ec-b824d96de594`；Review Submission ID：`8457f91d-3b57-432e-bdd5-b6ec7fc65d80`。提交后版本及审核均 `WAITING_FOR_REVIEW`，`AFTER_APPROVAL`；当前公开 1.1.6，不把已提交海报描述为已公开展示。
- 中英文各 5 张精简 iPhone 海报全部 COMPLETE，顺序和源校验和回读通过；仅留主标题及原生界面，移除装饰英文、小字、编号与页脚。Watch 各 3 张截图沿用 52 并核对一致；审核说明披露营销示例、示意波形及生成摄影。
- Aqua 双端正式签名归档、导出、版本、配套关系、严格签名、HealthKit、Watch Siri/profile 与 Intent 资源检查通过。IPA SHA-256：`81d4776030b429a40b8bd8ca1a90c3a0e6fe2c478e96fff76f446fec02cba4e4`。两个工作区工程文件经摘要保护同步至上传版本；未提交 Git 或推送，未覆盖用户安装／资料。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/AppStore-1.1.7-53/`；详见 [商店海报更新](appstore-1.1.7-53.md)。

## 历史 App Store / TestFlight 提交：2026-10-29（52）

- 版本：1.1.6 (52)，iPhone 与 Watch 一致；应用源码与 TestFlight 51 相同，两个有效工程 18 处构建号递增，正式导出允许 App Store 分发。
- Delivery UUID / ASC Build ID：`066492c3-4229-4793-b468-23e997d23220`。Apple `BUILD-STATUS: VALID` / `APP_STORE_ELIGIBLE`，内部 TestFlight 为 `IN_BETA_TESTING`，`flyingrtx` 组和中英文说明已回读确认。
- App Store Version ID：`35cb7342-bd78-4d54-a0e4-f9b48c988c59`；Review Submission ID：`5c26b8b6-2b6c-41b9-abc0-90dad8675eb1`。提交时版本 `WAITING_FOR_REVIEW`、审核 `WAITING_FOR_REVIEW`，`AFTER_APPROVAL`。本轮开始时实查 1.1.5 (45) 已公开；新版仍需等待审核，不把已上传素材描述为已公开展示。
- 手机与手表商店素材统一白金风格；简体中文、英语各 5 张手机图和 3 张 Watch 图，全部 COMPLETE，顺序与校验和回读通过。手机重点展示整场报告、分组传感器时间轴、记录、趋势和补记；Watch 展示首页、报告与重量输入。
- 中英文介绍、关键词、推广文案、更新说明、副标题和审核说明更新；保留名称、审核联系人和原有分级。真实原生界面使用隔离营销示例，含明确的示例传感器波形；没有使用私人历史，不作为算法精度或健康指标验收。
- 双端签名归档、正式导出、严格签名、配套关系、HealthKit 与 Watch Siri 权限通过；479 个发布源文件核验。原生营销流程手机 2 项、Watch 2 项通过，242 个手机及 129 个 Watch 源码／资源与生产一致；未新建模拟器、未覆盖真机安装。
- IPA SHA-256：`1a913031c1ad5a5676bc45f2f1565960a0375e82ecb0d1818cb06c4305520cf9`。没有新增真机佩戴、Siri 口语、健康数据或双端同步验收；未提交 Git 或推送。
- 产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/AppStore-1.1.6-52/`；详见 [商店更新记录](appstore-1.1.6-52.md)。

## 历史 App Store 提交：2026-10-27（45）

- 版本：1.1.5 (45)，iPhone 与 Watch 一致。发布当前已授权工作区快照，434 个文件 SHA-256 已核验；未把未提交工作区标成干净 Git 提交。
- Delivery UUID / ASC Build ID：`01509c3d-5c7c-4734-89ae-a003611a6273`；苹果 `BUILD-STATUS: VALID` / `APP_STORE_ELIGIBLE`。内部 TestFlight 为 `IN_BETA_TESTING`，组 `flyingrtx` 包含本构建，中英文更新说明已核验。
- App Store Version ID：`54507e01-9396-4f32-a45a-57adc52a43dd`；Review Submission ID：`08c4ca4f-425e-42ed-b20b-b3ee88494b2e`。版本及审核状态均为 `WAITING_FOR_REVIEW`，发布方式 `AFTER_APPROVAL`；尚未宣称已公开上架，当前正式版仍为 1.1.4。
- 包含训练详情传感器时间轴与逐次动作打点、累计趋势概览、训练日历、动作环图与重量统计，以及此前记录／补记／同步恢复和 Watch 保存反馈改进。本轮未改计数算法。
- 更新简体中文与英语商店介绍、关键词、推广文案、更新说明及审核操作说明；英语商店名称 PowerReps。每种语言 5 张白金 iPhone 截图与 3 张当前 Watch 原生截图，全部 `COMPLETE`，顺序、来源及校验和已核验。公开截图只使用独立标注的营销示例，不含真实训练资料；示例不作为算法准确率证据。
- 首次提交发现苹果新要求的 `socialMedia` 分级字段为空；按本应用不含社交功能补为 false，保留其他分级答案，再提交成功。保留既有审核联系人。
- 双端 Aqua 签名归档、正式导出、版本／签名／HealthKit／配套关系核验通过。发布源码重新执行 82 条真实历史的手机持久化、趋势统计与 Watch 兼容检查，通过；实际营销原生流程手机 2 项、Watch 2 项通过，无运行时告警。109 个 iOS 与 124 个 Watch 源码／资源文件与原生展示副本一致。
- 尚未新增真机 WatchConnectivity、HealthKit、触感及人工 VoiceOver 验收。此前时间轴与中英文小屏／大字体原生证据按源码一致性沿用；营销截图不冒充真机验收。用户安装与资料保留，7 个临时 GUI 任务已移除，复用的 46mm 模拟器恢复关机。
- IPA SHA-256：`ce67e42133b6369773d584b9b0b02b9a9354d52ea3d742bc321489420425482b`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/AppStore-1.1.5-45/`；隔离归档源码：`/private/tmp/GymCount-AppStore-1.1.5-45-20261027/source`。详见 [发布记录](appstore-1.1.5-45.md)。

## 历史 TestFlight 发布：2026-10-27（44）

- 版本：1.1.5 (44)，iPhone 与 Watch 一致。发布当前已授权工作区快照，424 个文件 SHA-256 已核验；54 项原生验证输入与发布源码一致，构建号单独更新。
- Delivery UUID / ASC Build ID：`00963cfa-6478-47e2-a116-b0df7867374d`。苹果 `BUILD-STATUS: VALID` / `IN_BETA_TESTING` / `INTERNAL_ONLY`；已确认内部组 `flyingrtx` 包含本构建，中英文更新说明已写入。
- iPhone 精简记录与趋势布局、图表摘要及单位，完善补记、编辑、备份恢复、旧汇总同步修正保留与采集接收反馈。Watch 完善中断恢复、保存失败重试、历史及健康数据重复写入处理、提醒设置和反馈。计数算法未改。
- Aqua 签名归档与导出通过，双端版本、签名、HealthKit 及配套关系核验通过；既有三个工程构建及原生页面证据随包保存。发布源码重新执行 82 条真实历史的手机持久化和 Watch 兼容检查，通过迁移、重复导入、修正保留、删除不复现、重启、备份恢复及损坏数据保留检查。
- 尚未新增真机 WatchConnectivity、HealthKit 权限及部分重试、震动触感和人工 VoiceOver 验收；保留用户安装与记录。沿用 HealthKit 弃用、采集闭包引用及 AppIntents 编译警告。
- IPA SHA-256：`853eeaabc9635a8cf8207f9ceadf66d6a929c2599a6ccbe7ff9db5566e60b562`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-44/`；隔离归档源码：`/private/tmp/GymCount-TestFlight-1.1.5-44-20261027/source`。

## 历史 TestFlight 发布：2026-10-26（43）

- 版本：1.1.5 (43)，iPhone 与 Watch 一致；发布源码提交 `54d364737e1117d12a565048df543064f7d3c1b1`，418 个源码文件 SHA-256 已核验。工作区与 Git 有 8 个仅 CRLF/LF 的字节差异，均已单独核对并保留清单。
- Delivery UUID / ASC Build ID：`df88b503-c690-46b2-8383-624f2dc0227a`。苹果 `BUILD-STATUS: VALID` / `IN_BETA_TESTING` / `INTERNAL_ONLY`；内部测试组 `flyingrtx` 已确认包含本构建，中英文更新说明已写入并回读。
- Watch 正式整合用户选择的保存提示 A / M2：深灰紧凑结果、小绿勾、独立 44pt 关闭及计数反馈入口、轻浮现及按压反馈；英文和大字号结果可完整换行。五秒退场随记录及视图生命周期取消，VoiceOver 时保留提示；减弱动态效果走短淡入淡出分支。原持久化成功后的单次震动保留，视图不叠加震动。
- iPhone 105 个源码／资源文件与 42 版一致，仅配套版本号更新。计数算法、记录模型、采样、同步和真实反馈上传流程未改；正式商店 1.1.4 状态及内容未修改。
- Aqua 会话签名归档、导出、双端 IPA 签名／版本／HealthKit／配套关系核验通过；独立 iPhone Release 模拟器构建通过。归档中 7 个相关源码与上一轮原生检查逐文件一致；修复后的中文 2 项、英文大字号 1 项原生检查通过，无运行时告警。保存实际截图、动效录像及区域比较证据，未把构建成功当成真机验收。
- 真机震动触感、系统减弱动态效果开关及人工 VoiceOver 尚待实测；没有覆盖用户手机或手表安装，没有代提交训练反馈。原有首页标题在极大字号下截短，已记录为区域外问题。沿用既有编译警告。
- IPA SHA-256：`bda9c6039e8eefe81e5af966a626750728e292c05020f98e9d08012aaac30b39`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-43/`；隔离归档源码：`/private/tmp/GymCount-TestFlight-1.1.5-43-20261026/source`。本次三个临时发布 LaunchAgent 已移除。

## 历史 TestFlight 发布：2026-10-25（42）

- 版本：1.1.5 (42)，iPhone 与 Watch 一致；发布源码提交 `8f791fd114b55fd54ee1ee93b4ef8f68c4781b3c`，418 个源码文件 SHA-256 已核验。苹果端已确认 1.1.4 正式上架，因此启用 1.1.5 测试版本；未改正式商店提交。
- Delivery UUID / ASC Build ID：`9c9f21cd-e05e-4a6d-a342-275c39fc4c77`。苹果 `BUILD-STATUS: VALID` / `IN_BETA_TESTING` / `INTERNAL_ONLY`；已确认内部测试组 `flyingrtx` 包含本构建，中英文测试说明写入及回读一致。
- iPhone 包含近期记录、趋势和补记布局精修：日／周／月汇总、图表收起、查看偏好保留、首错定位、返回原筛选范围、清除图表选中、真实备份成功时间及 CSV 范围反馈。
- Watch 仅清理未使用的 UI 参数、状态、导入及透明装饰，并升版本号；计数算法、通信协议及训练快照格式不变。重复旧运动图片已清理，继续使用现有共享运动图标。
- 双端 Aqua 签名归档、导出及 IPA 签名／版本／HealthKit／配套关系核验通过。12 个相关源码文件与最近完成的原生验证摘要一致；三个工程构建通过，最近一轮大屏 7 项、小屏 3 项原生检查通过，无运行时告警，历史验证证据随发布保存。
- 独立真机预览安装及 82 条记录回读一致性通过；手机再次锁屏导致实际真机用例执行 0 项。真机交互、双端同步及人工 VoiceOver 仍待补验，用户现有正式安装及数据未覆盖。沿用既有 HealthKit、捕获引用及 AppIntents 编译警告。
- IPA SHA-256：`427411f3d2ff06ea315d042a27048ca9efa8b8f174393cb76bc62eee31ad98f3`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.5-42/`；隔离归档源码：`/private/tmp/GymCount-TestFlight-1.1.5-42-20261025/source`。三个临时发布 LaunchAgent 已移除。

## 历史 TestFlight 发布：2026-10-24（41）

- 版本：1.1.4 (41)，iPhone 与 Watch 一致；发布源码提交 `cf279071f7c51104e23a8050ab5b187370331f80`，423 个源码文件 SHA-256 已核验。
- Delivery UUID / ASC Build ID：`aca1df33-7b5d-4dca-85d6-af9e342dc3ec`。苹果 `BUILD-STATUS: VALID` / `IN_BETA_TESTING` / `INTERNAL_ONLY`；已确认内部测试组 `flyingrtx` 包含本构建，中英文测试说明已更新。
- 记录页新增每日运动时长图表，随动作、日期范围和日历筛选；支持总用时／动作时长切换、点选与定位当天记录，缺失时长不计为零。保留顶部筛选与底栏修复。
- Watch 功能内容与 40 版一致，仅配套构建号升至 41；四个 Watch 源文件的字节差异仅为 CRLF/LF 换行，已核对。计数算法和通信协议未改，保留保存提示、震动与反馈上传。
- 双端 Aqua 签名归档、导出、IPA 签名／版本／HealthKit／配套关系核验通过。图表相关源码与已完成原生验证逐文件匹配；三个工程构建通过，原生大屏 4 项、小屏 1 项通过，0 失败、无运行时告警。82 条真实历史的时长汇总及既有存储验证通过。
- 真机图表触控、人工 VoiceOver、双端同步等仍待补验；用户设备安装和数据未覆盖。沿用既有 HealthKit 弃用、捕获引用和 AppIntents 编译警告。本次仅发布 TestFlight，正在审核的 1.1.4 (40) 未替换。
- IPA SHA-256：`8258799dd3ca0d272cab966e512dc6f93cd94d27909b65e43196393c4ea9ea11`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.4-41/`；隔离归档源码：`/private/tmp/GymCount-TestFlight-1.1.4-41-20261024/source`。临时发布 LaunchAgent 已移除。

## 历史 TestFlight 发布：2026-10-24（38）

- 版本：1.1.4 (38)，iPhone 与 Watch 一致；源码以 37 版为基线，使用当前工作区逐文件核验的快照，421 个文件 SHA-256 已保存。
- Delivery UUID / ASC Build ID：`9bfdfd35-51f1-4a28-9bac-708d5a286306`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING` / `INTERNAL_ONLY`；已确认内部测试组 `flyingrtx` 包含本构建，中英文测试说明已更新。
- iPhone 正式整合 F 布局与 M2 动效：紧凑记录、底部筛选及操作、趋势和多组补记布局；使用随键盘移动的原生安全区控件修复布局警告。记录、详情、趋势、补记及采集入口使用与 Watch 相同的运动图标，最终 IPA 已核对三种运动资源。
- Watch 功能源代码与 37 版一致，配套构建号升至 38；保留保存成功提示与震动、失败重试及计数反馈。没有新增计数算法修改。
- 双端 Aqua 签名归档、导出、IPA 签名/版本/HealthKit/配套关系核验通过。5 个 iOS 改动文件与此前原生验证的摘要一致；三个工程构建通过，原生记录/趋势与多组补记/键盘两项检查各 1 项通过、0 失败、无运行时布局警告。证据随发布保存。
- 真机同步、文件导出恢复、VoiceOver/减弱动态效果、Watch 震动及反馈上传仍待补验；用户现有安装和数据未覆盖。沿用既有编译警告。本次仅发布 TestFlight，未提交正式版审核。
- IPA SHA-256：`639985a44840d14ff5df25c65482b822de7b13229d4857cd4e217a4f61c512f9`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.4-38/`；隔离构建源码：`/private/tmp/GymCount-TestFlight-1.1.4-38-20261024/source`。无关设计和原工作区改动保留。

## 历史 TestFlight 发布：2026-10-23（37）

- 版本：1.1.4 (37)，iPhone 与 Watch 一致；发布应用源码：`be102aff09af4015c00de55dc58dd0c74ed1d39c`，功能提交 `a7b3f52`。
- Delivery UUID / ASC Build ID：`15c3f407-f46c-47cb-b064-c7eeb801fa6a`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING` / `INTERNAL_ONLY`；已确认内部测试组 `flyingrtx` 包含本构建，中英文测试说明已更新。
- iPhone 白金记录界面：记录、趋势、设置，多组补记与编辑、日期及动作筛选、草稿、备份合并恢复、CSV 导出。手机修正和删除标记在重复同步后保留。
- Watch 保存成功后返回首页、绿色提示与一次成功震动；保存失败保留训练并重试。支持核对真实次数后主动上传本次采样反馈，保留原自动计数与训练记录。
- 双端 Aqua 签名归档、导出、IPA 版本/签名/HealthKit/配套关系通过。420 个构建源码文件摘要通过；其中 4 个与 Git 提交仅 CRLF/LF 规范化不同，明细保存在预上传核验中。
- 发布源码复查 82 条真实历史的迁移、重复同步、修正/删除保留、重启、备份冲突及写入失败通过。此前原生 iPhone/Watch 界面、文件导出恢复、保存失败重试检查与两个 iPhone 工程构建通过，证据随发布保存。
- 真机双端同步、文件导出恢复、VoiceOver/减弱动态效果、完成震动及反馈上传仍待补验；用户现有安装和数据未覆盖。沿用既有 HealthKit、捕获引用及 AppIntents 编译警告。
- IPA SHA-256：`785b6277c37523aa6f3abb9fb7810d9798514bcc6afa33cfce92b22f7e306ba2`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.4-37/`。隔离发布源码位于 `/tmp/GymCount-TestFlight-1.1.4-37-20261023/source`，原工作区及无关设计改动保留。
- 最初 1.1.3 (37) 上传被苹果拒绝（90062/90186）：1.1.3 已获批准并关闭追加构建。只升营销版本到 1.1.4 后重新归档上传成功，失败证据保留在 `TestFlight-1.1.3-37/`。本次没有提交正式版审核或修改已上架版本。

## 历史已上架 App Store 正式版：2026-10-24（40）

- 版本：1.1.4 (40)，iPhone 与 Watch 一致；归档源码提交 `b15e0e2f63cf9c0c593a6b1621a360b859370344`，422 个源码文件 SHA-256 已核验。
- Delivery UUID / ASC Build ID：`d293db2c-6be2-47d9-b164-4976bf49011c`；苹果 `BUILD-STATUS: VALID` / `APP_STORE_ELIGIBLE`。
- App Store Version ID：`2ad53749-061c-4fd6-8cc8-055aa01d57aa`；Review Submission ID：`f02d30e2-5696-4f32-9cd5-064d59841525`。提交时版本及审核状态均为 `WAITING_FOR_REVIEW`，发布方式 `AFTER_APPROVAL`；2026-10-25 通过 ASC 核实为 `READY_FOR_SALE`，当前公开版本为 1.1.4。
- 简体中文商店副标题改为“手表自动计数，手机专注记录”，更新介绍、关键词、推广文本及更新说明，覆盖记录、趋势、多组补记、草稿、备份恢复和 CSV 导出；保留既有审核联系人并更新操作说明。
- iPhone 替换为 4 张白金风格截图，分别展示记录、趋势、补记与备份设置；5 张 Watch 截图保留。所有图片均为 `COMPLETE`，iPhone 图片顺序与来源校验和通过。截图来自当前生产界面和独立、明确标注的展示示例，不含用户真实训练资料。补记 PNG 处理停滞后换用 JPEG，最终已处理完成，原图保留。
- 包含顶部筛选和右上角补记入口；修复退出补记后系统底栏重新出现、遮挡自定义导航的问题。39 版未提交审核，40 版包含此修复。没有新增 Watch 算法改动，沿用保存成功提示、震动及计数反馈。
- 双端 Aqua 签名归档、导出、IPA 签名/版本/HealthKit/配套关系验证通过；两个独立 iPhone 工程 Release 构建通过。真实82条历史的记录/趋势检查、多组录入/键盘/草稿/重启检查共2项通过，最终截图及取消编辑后导航检查1项通过，均无运行时布局告警。生产源码与归档、原生预览逐文件匹配；截图脚本后续只修正了预填重量的录入方式，未改动生产源码。
- IPA SHA-256：`54b0cd831f337baf3908fb23b3f8316f54ebcab0b6b63e2b68d2576a6f6b9168`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/AppStore-1.1.4-40/`。用户真机安装和记录未覆盖；实际佩戴、双端同步、真机文件导出恢复及人工 VoiceOver 仍待补验。临时发布 LaunchAgent 已移除。

## 历史已上架 App Store 正式版：1.1.3（36）

- 版本：1.1.3 (36)，iPhone 与 Watch 一致；发布应用源码：`aaf117b3bc3dd82b0d640a591d633fec361f7e0a`。
- Delivery UUID / ASC Build ID：`4fb1984d-82c3-4772-8736-dbcb6ee08d35`。
- 双端 Aqua 签名归档和导出、签名/版本/HealthKit/配套关系核验通过，407 个源码文件 SHA-256 与发布提交一致。正式导出 `testFlightInternalTestingOnly=false`，苹果 `BUILD-STATUS: VALID` / `APP_STORE_ELIGIBLE`。
- App Store Version ID：`839975af-cc43-4c17-9ee9-92b3274df5c4`；Review Submission ID：`fa1b1ee9-ef5b-4cf7-8e42-c4dbb37b9e07`。
- 2026-10-22 提交时为 `WAITING_FOR_REVIEW` / `AFTER_APPROVAL`；2026-10-23 发布 37 版前已通过 ASC 核实版本状态为 `READY_FOR_SALE`（已上架）。
- 功能源码沿用 35 版卧推反馈与深蹲算法，仅增加构建号。已更新简体中文商店介绍、更新说明及审核操作说明；保留既有审核联系人。iPhone 新增一张从本构建源码生成的 1320×2868 训练首页截图，无模拟训练记录；继承 5 张 Watch 截图。截图处理为 COMPLETE。
- IPA SHA-256：`e96c6c58ac4ef5ff57a78984eea4248030c74f83d4ceeb7f70cba55e77b55f60`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/AppStore-1.1.3-36/`，包含归档、IPA、源码快照/哈希、苹果处理和审核提交凭证；排除可重建 DerivedData。
- 用户设备应用和数据未覆盖安装。算法真实记录回放边界沿用 35 版；尚未执行新的实际佩戴验收。应用无需登录，运动自动计数须配对 Watch；既有 HealthKit、AppIntents 等编译警告保留。

## 历史 TestFlight 发布：2026-10-21（35）

- 版本：1.1.3 (35)，iPhone 与 Watch 一致；发布应用源码：`cecce23`。
- Delivery UUID / ASC Build ID：`489fe992-7ec8-41ca-b384-9b74b67653b4`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，已确认内部测试组 `flyingrtx` 包含本构建，中英文测试说明已更新。
- 卧推仅在确认推起顶部后请求震动；准备动作、迟到数据和结束补算不补震。杠铃深蹲训练与采集统一使用融合运动的下降、上升及站立确认规则。
- 新采集保存震动请求时间；后台及看板已上线次数差、逐次时间差、平均/最大绝对时间差。后台代码 `7c7dbab4e69e9e3cdcc52b2ac0281206cc920cdb`；前端线上 `1e4e48f5d0743e0286a69b61eb52804a4a5d8286` 包含该提交。健康版本和登录后的列表/详情已验收。
- 4 条视频深蹲已仅重算 cloud_analysis，结果 8/8/8/9，33/33 次匹配、32/33 在 ±0.5 秒内；原采样、视频、标注、人工次数及其他元数据保持。卧推 5 条视频反馈回放 25/25，19/25 在 ±0.5 秒内，超差保留。历史震动时间没有伪造。
- 双端 Aqua 签名归档、导出和 IPA 版本/签名/HealthKit/配套关系通过；独立 iPhone Release 编译通过。407 个跟踪源码文件 SHA-256 与发布提交一致。未纳入其他未提交的时长、模型、历史和手机训练流程修改。
- IPA SHA-256：`be4bbd153d427564f7ebc7a4954261c25d8d93c4f189e2e4afbd2e933fabd881`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.3-35/`。外置卷已满，发布使用本机隔离副本；原工作区和未提交工作保留。
- 未覆盖安装用户当前应用，未执行新的佩戴验收。请同时更新手机和 Watch 至 35 版；回放结果不能替代实际训练确认，其他姿态及旧无视频深蹲仍待验证。沿用既有编译警告。

## 历史 TestFlight 发布：2026-10-21（34）

- 版本：1.1.3 (34)，iPhone 与 Watch 一致；发布应用源码：`7740691`。
- Delivery UUID / ASC Build ID：`99e52d73-a0de-4519-8ff4-7a63764d4787`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，内部测试组 `flyingrtx` 可用，中英文测试说明已更新。
- 录像核对页调整为录像、次数与标注卡片、可展开的采样对齐控件；分享移至右上角，上传固定底部。辅助按钮改用紧凑样式，移除重复说明、来源与无明细文字。
- 只发布本次布局和文案清理；PhoneContentView 仅选取文案改动，其他未提交训练时长、模型和手机训练流程修改保留，未纳入安装包。没有改变采集、计数、上传协议或数据存储。
- 双端 Aqua 签名归档、导出及 IPA 版本、签名、HealthKit、配套关系核验通过；独立 iPhone 工程无签名编译通过。403 个源码文件与发布提交 SHA-256 一致。
- IPA SHA-256：`d4e425c42dd33df723f886b06438ad359d9aa3004384d5145d3ee07407464e3c`。
- 完整产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.3-34/`。
- 未覆盖安装用户当前应用，新布局尚未真机界面验收；既有录像、采样、标注和训练数据保留。沿用既有 HealthKit、捕获引用及 AppIntents 警告。请同时更新手机与 Watch 至 34 版。

## 历史 TestFlight 发布：2026-10-21（33）

- 版本：1.1.3 (33)，iPhone 与 Watch 一致；发布应用源码：`9955721`。
- Delivery UUID / ASC Build ID：`6772d378-cdbe-4da4-b2c4-c0666428c407`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，内部测试组 `flyingrtx` 已确认可用，中英文测试说明已更新。
- 采集列表增加动作、次数与录像时长；优先显示实际次数，未核对时明确显示手表计数与待核对状态，时长缺失时不伪造数值。删除改为居中确认弹窗，带本组动作及采集时间，保留取消与删除失败提示。
- 只包含这次列表、弹窗及对应本地化修改；其他未提交的训练时长、训练历史等工作保留，未纳入安装包。既有录像、采样、标注、训练记录与云端数据未改写。
- 双端 Aqua 签名归档、导出及 IPA 版本、签名、HealthKit、配套关系核验通过；独立 iPhone 工程无签名编译通过。403 个源码文件与发布提交逐文件 SHA-256 一致。
- IPA SHA-256：`b2ac2fd32f93935380370b776a19132ac9d7697df280dec79c27a04dccdd708e`。
- 完整发布产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.3-33/`。
- 新列表排版及居中弹窗尚未完成真机界面验收；没有覆盖安装或删除用户真实记录来测试。沿用既有 HealthKit、捕获引用及 AppIntents 警告。请同时更新手机与 Watch 至 33 版。

## 历史 TestFlight 发布：2026-10-20（32）

- 版本：1.1.3 (32)，iPhone 与 Watch 一致；发布应用源码：`8b5db5c`。
- Delivery UUID / ASC Build ID：`67d0f2c9-dc1d-4dbf-bf65-8b831162f7a1`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，内部测试组 `flyingrtx` 已确认包含本构建，中英文测试说明已更新。
- 同步采集结束后手机自动进入本组录像核对页，手表弹窗说明在手机调整实际次数并确认上传。上传增加阶段弹窗、录像真实传输百分比、云端确认与失败重试；采集记录支持左滑删除及删除前确认，已上传云端记录保留。
- 只发布采集相关改动，未提交的动作时长、训练历史界面等其他修改保留，未纳入本包。沿用 31 版白金图标，计数算法未改。
- 双端 Aqua 签名归档、导出及 IPA 版本、签名、HealthKit、配套关系核验通过；独立 iPhone 工程无签名编译通过。403 个源码文件与发布提交逐文件 SHA-256 一致。
- IPA SHA-256：`f0717eebbaaf36934506d8fe5e93d03d0cf6c8f906d640533957866fec583446`。
- 完整发布产物：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.3-32/`。仅清理旧临时目录中可重建的编译缓存以释放空间，旧发布归档、IPA、源码及用户训练资料均保留。
- 发布前只读核对真机：两端实际安装 30 版；今天 6 条深蹲的录像和采样均已保存在手机，3 条已有 8 处标注，云端无对应记录，6 条均通过生产格式校验。未改写、删除或代上传这些用户记录。
- 未安装覆盖用户当前应用，未执行 32 版真机采集、上传或删除交互验收；保留既有 HealthKit 弃用、捕获引用及 AppIntents 警告。请同时更新手机和手表至 32 版。

## 历史 TestFlight 发布：2026-10-20（31）

- 版本：1.1.3 (31)，iPhone 与 Watch 一致；发布源码：`07a3c8c`。
- Delivery UUID / ASC Build ID：`b84755dc-7bdb-470f-a558-7482b6c88323`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，已核对内部测试组 `flyingrtx` 可用，中英文测试说明已更新。
- 用户选择白金组第一款作为 A（原设计标号 W「流动金线」），已更新两端 AppIcon。使用已提交的 30 版应用源码加两张图标、两个工程构建号打包，工作区未提交的训练逻辑与其他设计文件未混入安装包。
- 双端 Aqua 签名归档、导出、IPA 版本/签名/HealthKit/配套关系核验通过；403 个源码快照文件 SHA-256 核对一致。手机实际打包图标与所选图标的资源编译结果解码后像素完全一致；Watch 图标 rendition 摘要一致。
- 源图 SHA-256：`29d267252ee3f59ac7b51556fe357009b322890e4be0e4e40c4870cf98ec8e5d`；IPA SHA-256：`cb218716dc8d8738053b217c5e308328386982e3023255cfff0e10f13cbad4f0`。
- 外置卷空间不足，完整发布产物保存在本机：`/Users/xiangjunsheng/.codex/visualizations/2026/10/18/01a14cce-f633-7fe0-9fe0-30c6f25ab690/TestFlight-1.1.3-31/`，含归档、IPA、源码归档、范围/签名/图标核验、上传和苹果状态记录。旧发布产物及用户训练记录保留。
- 两端真机均为 unavailable，未执行 31 版桌面或 Watch App 列表图标显示验收；本次仅图标与构建号更新，训练与同步行为沿用 30 版。保留既有 HealthKit 弃用、捕获引用及 AppIntents 警告。

## 历史 TestFlight 发布：2026-10-19（30）

- 版本：1.1.3 (30)，手机与 Watch 一致；发布应用源码：`e696632`，含空历史页开始/继续训练入口 `fe31a44`。
- Delivery UUID / ASC Build ID：`caa47e53-b166-4cd8-8561-a01065f92317`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，已核对内部测试组 `flyingrtx` 可用，中英文测试说明已更新。
- iPhone 与 Watch 的简体中文名称统一为“健身计数器”，英文与默认名称统一为 PowerReps。手机名称与权限说明新增本地化，主要训练、历史、设置、同步、休息、采集文案与无障碍标签补齐英文；手机记录日期不再固定中文。
- 两个有效工程均编译通过。双端 Aqua 签名归档、导出及 IPA 版本、签名、HealthKit、配套关系核验通过。403 个跟踪文件复制并核对 SHA-256，未包含未提交的图标设计。
- 用编译器提取的文案与最终安装包运行原生 Bundle 检查：手机 200 项、Watch 136 项中文界面键在两种语言中均可解析，名称及格式占位符核验通过。Release 优化可能改变提取键的源文件归属，校验器按编译 target 归属区分双端，不能按共享源码路径归属判断。
- 手机仍不可连接，未执行 30 版桌面名称、页面排版、Siri 或双端实际同步验收。不能将资源查找与编译通过描述为真机交互通过。用户应将两端更新到 30 版后检查；已有历史与计数算法未在本轮改动。
- 构建目录：`build/TestFlight-1.1.3-30/`，含归档、IPA、源码 SHA-256、签名、原生本地化校验、苹果状态、内部组归属及发布说明证据。
- [本地化实现与验证](../localization.md)。工程、签名会话与 ASC 配置沿用此前已验证流程。

## 历史 TestFlight 发布：2026-10-19（29）

- 版本：1.1.3 (29)，手机与 Watch 一致；发布源码：`de9c1a0`。
- Delivery UUID / ASC Build ID：`e05a7736-5b4f-4881-943a-1554114eca7b`。
- 苹果状态：`BUILD-STATUS: VALID` / `IN_BETA_TESTING`，已核对内部测试组 `flyingrtx` 可用，中文测试说明已更新。
- 构建目录：`build/TestFlight-1.1.3-29/`，含归档、IPA、249 个源码文件 SHA-256、签名/权限/版本核验、原始上传及苹果状态记录。
- 普通 Watch 训练结束后自动补传历史到手机。复用现有 WCSession delegate，使用独立消息类型及后台队列；手机原子保存后才回执，按原始 UUID 去重，手机删除标记阻止重复导入。已有录像采集通道保留。
- 只读查询发现手表仍为 27 版，并成功备份 82 条真实历史。用发布代码在隔离存储中检查字段保留、去重、重启、原子文件恢复、删除后不恢复，结果通过。完整备份属于私有资料，保存在忽略目录中，不提交。
- 双端签名归档/导出与 IPA 签名核验通过，独立手机工程无签名编译通过。真实手机当前不可连接，未完成 29 版双端传输验收；不能把隔离存储导入验证写成已经在用户手机恢复成功。
- 用户需同时更新手机和手表至 29 版并打开两端应用。手机“训练记录”页可手动同步；后续排查先检查双端实际安装构建号，避免手机更新而手表仍停留旧版。
- 工程、Team、凭据位置、导出与 Aqua 签名流程沿用已验证配置。详细说明见 [普通训练同步](../watch-workout-sync.md)。

## 历史 TestFlight 发布：2026-10-18（28）

- 版本：1.1.3 (28)，手机与 Watch 一致。
- Delivery UUID / ASC Build ID：`8c40044f-e86c-463f-a20b-12587460553a`。
- 苹果状态：`BUILD-STATUS: VALID`；`IN_BETA_TESTING`，已确认内部测试组 `flyingrtx` 可用，中文测试说明已更新。
- 发布源码提交：`978d728`。构建目录：`build/TestFlight-1.1.3-28/`；包含归档、IPA、签名/权限核验、247 个源码文件 SHA-256、上传及苹果状态记录。
- Watch 普通训练及采集改用融合运动数据和传感器时间，前两次一起确认，运行中为延迟估计，结束先核准再保存。iPhone 采集详情使用同一模块做本机复核，保留原始计数与标注。
- 11 条真实卧推回放与云端可计数/需核对结论一致，5 条视频记录总次数全部一致；完成点仍有 4/25 处与视频偏差超过半秒。无视频旧记录的人工次数不改。
- 双端签名归档、导出及签名/权限/版本核验通过，独立 iPhone 工程无签名编译通过。手机与手表离线，未执行新的佩戴或真机交互验收；没有把回放当成独立准确率验证。
- 工程、Team、凭据位置和导出设置沿用下方 27 版已验证流程。详细说明见 [Watch / iPhone 卧推 v8](../bench-watch-ios-v8.md)。

## 历史 TestFlight 发布：2026-10-18（27）

- 版本：1.1.3 (27)，手机与 Watch 一致。
- Delivery UUID / ASC Build ID：`ff39ea86-b9f3-40db-8fdc-979ca74d0b97`。
- 苹果状态：`BUILD-STATUS: VALID`；`IN_BETA_TESTING`，已核对属于内部测试组 `flyingrtx`。
- 构建目录：`build/TestFlight-1.1.3-27/`。包含归档、IPA、签名与权限核验、源码 SHA-256 清单、上传及苹果状态记录。
- 发布工程与 scheme：`GymCountSync.xcodeproj` / `GymCount Capture`；Team：`8BPSC5L74V`；手机 Bundle ID：`com.flyingrtx.GymCount`。
- ASC 凭据从本机 `~/.appstoreconnect/assettimemachine.env` 读取；只确认必需变量和密钥文件存在，不输出值或提交文件。沿用上一版导出设置，`manageAppVersionAndBuildNumber=false`、`method=app-store-connect`、`testFlightInternalTestingOnly=true`。
- 本轮真机 UI 测试已尝试，但手机为 unavailable，无法匹配测试目标；未执行交互验收。发布不代表休息通知、重启恢复等真机功能已验收。

## 2026-12-20 · 1.1.12 (150) 实时训练恢复

- **最新已验证内部 TestFlight 基准**为 `1.1.12 (150)`（`2026-12-20`，归档自 `2401fe683bb2ad99113cd9e1bf8158f58da5efff`，`BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`，Delivery UUID `150ca20d-4621-40aa-bce2-59e3dcd680c6`，产物在 `build/TestFlight-1.1.12-150/`）。
- Apple 文件校验一致，flyingrtx 内部组和四种语言说明已回读。同步、语音回放和 Watch 模拟器 51 项单元测试通过，尚未完成真机配对验收。

## 2026-12-20 · 1.1.12 (151) 伴侣独立声线

- 已验证内部 TestFlight 版本为 `1.1.12 (151)`（`2026-12-20`，归档自 `174afd34bdd2dc6d688e36bb463cd4915ed6345d`，`BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`，Delivery UUID `581d6754-495f-4177-970c-3670f06399d8`，产物在 `build/TestFlight-1.1.12-151/`）。
- 普通话训练可跟随伴侣或手动固定声线。星澜使用小Y，绯羽使用轻柔版 F2。语音和伴侣历程测试通过，已比对包内训练和互动语音资源。
- Apple 文件校验一致，已回读 flyingrtx 内部组和四种语言说明，正式商店版本未变。尚未完成真机听感验收。

## 2026-12-20 · 1.1.12 (152) 逐次动作节奏

- **最新已验证内部 TestFlight 基准**为 `1.1.12 (152)`，归档自 `e80a38277578cdd3012c2619fd3d715e61bc4cc2`，Delivery UUID `11613873-5386-4880-a3fa-59346453edd1`，产物在 `build/TestFlight-1.1.12-152/`。
- 训练详情按组展示逐次节奏、用时和变化摘要。大小屏模拟器 6 项交互测试通过，真机待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。三端签名及 dSYM、Apple 文件校验一致，已回读 flyingrtx 内部组和四种语言说明，正式商店版本未变。

## 2026-12-20 · 1.1.12 (153) 伴侣组间休息互动

- 归档自 `16baa30bbb7fe9039b8bc429a28616cfa4cca8c8`，Delivery UUID `a84b47e4-10d5-4a55-8693-4c53104ac0e0`，产物在 `build/TestFlight-1.1.12-153/`。
- 星澜和绯羽在组间休息时整理头发、伸展、擦汗、喝水和看表。新增 8 句中文回应，可点手掌或气泡击掌，下一组自动恢复跟练。
- 16 项快速检查、四种语言的模拟器语音回放、模型旋转和击掌后恢复训练的界面测试通过。真机佩戴、蓝牙听感与触觉待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。iPhone、Watch、实时活动的签名和 dSYM 均通过校验。Apple 文件与本地 IPA 一致，已回读 flyingrtx 内部组和四种语言的更新说明，正式商店版本未变。

## 2026-12-20 · 1.1.12 (154) 统一实时训练页

- 归档自 `c47fe96c647443c826b70847e4faac7eea7a6662`，Delivery UUID `d10e39e2-0489-439c-8e6b-4d8692ba4500`，产物在 `build/TestFlight-1.1.12-154/`。
- 开启伴侣后，10 个动作共用全身跟练页面。调整坐卧动作的取景和地面位置，区分徒手与手动计数。关闭伴侣后保留纯数据布局。
- 16 项快速检查通过。两台模拟器用模拟训练数据完成 17 项界面测试，覆盖暂停、休息、断连提示和播报文字。真机联表待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。iPhone、Watch 与实时活动的签名及 dSYM 均已核验。Apple 文件与本地 IPA 一致，已回读 flyingrtx 内部组和四种语言的说明，正式商店版本未变。

## 2026-12-20 · 1.1.12 (155) 双角色发梢、衣物和饰品动态

- 归档自 `01388498c70bb23294262a3b5a38e9463d9cb63d`，Delivery UUID `e2aa9ff1-725e-45cd-b5b1-d15d52c99415`，产物在 `build/TestFlight-1.1.12-155/`。
- 星澜的长马尾、发带、肩披和后摆分段回落，腰链避让抬起的大腿。绯羽的短发、袖口、羽饰、耳环与拉链头独立响应动作。
- 16 项快速检查通过，每名角色验证 5,184 个姿态。iPhone 模拟器通过模型旋转和组间击掌返回训练两项测试，真机待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。iPhone、Watch 和实时活动的签名与 dSYM 已验证。Apple 文件与本地 IPA 匹配，已回读 flyingrtx 内部组及四种语言的说明，正式商店版本未变。

## 2026-12-21 · 1.1.12 (156) 双角色关节、握持和组间动作

- 归档自 `aff5d622094f872c32549ddf55f85eed2b073178`，Delivery UUID `9588245d-705a-4a19-85c6-97e7b00d1235`，产物在 `build/TestFlight-1.1.12-156/`。
- 星澜和绯羽的肘膝弯曲、握持手形和五个训练动作的默认机位更新。组间可坐下、起身，提前开练时立即跟随动作，暂停时安静等待。
- 发布快照通过 16 项快速检查，每名角色验证 5,568 个姿势与视角组合。iPhone 模拟器通过模型旋转、组间击掌返回训练两项测试。真机联表待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。iPhone、Watch 和实时活动的签名与 dSYM 已验证。Apple 文件与本地 IPA 匹配，已回读 flyingrtx 内部组及四种语言的说明，正式商店版本未变。

## 2026-12-21 · 1.1.12 (157) 训练详情与组次选择

- 归档自 `fd135b253cd08b5ecc7ee878d46847de2ccf6eb4`，Delivery UUID `f0fcadd2-933e-4fba-b0de-cc76e758f4fc`，产物在 `build/TestFlight-1.1.12-157/`。
- 训练详情集中展示动作和训练指标，多组报告在节奏图下方横滑选组，与动作记录时间轴联动。
- 已核对 1,124 个 Git 文件与 650 个签名目录文件。发布快照通过 16 项快速检查和 2 项模拟器测试，覆盖拆分、选组、合并、重启和节奏图交互。真机待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。iPhone、Watch 和实时活动签名、版本与 dSYM 一致。`ARTIFACT_MATCH 69800460 43BAF4CE6BEAF78651138330B2AB5391`。已回读 flyingrtx 内部组和四语说明，正式商店版本与关联构建未变。

## 2026-12-21 · 1.1.12 (158) 双角色跟练互动与绯羽体态精修

- 归档自 `2dbe0d2def1131ace197117cedc7c9275379bdca`，Delivery UUID `1f994b44-e044-4fcc-9cf5-36932fac10d7`，产物在 `build/TestFlight-1.1.12-158/`。
- 星澜和绯羽根据节奏、计划剩余次数、超过上组和单组纪录做出不同回应。新增 10 条中文语音与对应口型，优化绯羽的肩线、袖根、腰腹比例和手臂轨迹。
- 已核对 1,126 个 Git 文件与 652 个签名目录文件。16 项快速检查和 3 项模拟器测试通过，覆盖两位角色的放大、旋转、复位和组间击掌后继续训练。真机联动待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。iPhone、Watch 和实时活动签名、版本与 dSYM 一致。`ARTIFACT_MATCH 69972539 93E0539C146FEF4773381ECA0E4C0E88`。已回读 flyingrtx 内部组及简中、繁中、英语、韩语测试说明。正式商店版本与关联构建未变。

## 2026-12-21 · 1.1.12 (159) 训练日记

- 归档自 `84e03bd88c99017bbe6dac213a3f34a269973e25`，Delivery UUID `cbb77028-d28c-41c0-873b-3928547a8ae7`，产物在 `build/TestFlight-1.1.12-159/`。
- 按天展示记录和筛选合计，周历增加训练天数，晨光与暮色训练室随外观切换，伴侣回应重量和单组次数新高。
- 核对 1,129 个 Git 文件和 655 个签名目录文件。16 项快速检查、两项模拟器回归通过，覆盖补记恢复、日期切换与合计。真机待验。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。三包签名、版本与 dSYM 已验证。`ARTIFACT_MATCH 70815985 97307E5B7A9FA28B2A09C048E089F61A`。已回读 flyingrtx 内部组和四语说明，正式商店版本与关联构建未变。

## 2026-12-21 · 1.1.12 (160) 五语正式候选

- 签名源码 `472c59478ff6a2275a3aa181ed22a594862666a0`，核对 1,137 个 Git 文件及 663 个签名源文件。配套工程使用 GymCount Capture 的 Release 配置，产物在 `build/TestFlight-1.1.12-160/`。
- `BUILD-STATUS: VALID` / `APP_STORE_ELIGIBLE` / `IN_BETA_TESTING`。Delivery UUID `380eb818-6ed4-4d92-bd65-392b29c17e20`。签名、三包版本及 dSYM 匹配，`ARTIFACT_MATCH 69891585 C8BD79B61A928C6D300C726403F92DB0`。已回读 flyingrtx 内部组及五语说明。
- 1.1.12 草稿已关联 160，状态为 `PREPARE_FOR_SUBMISSION`。未提交审核。1.1.11 仍在售。五语简介、宣传文本、关键词、版本说明和 78 张截图已复核。官网 `4fc0464be12b0185c7450ec5db9a4f9fd32fb2c5`，15 个产品、支持及隐私网址通过两种宽度的线上检查。
- 日语界面、Siri 短语和系统语音报数已打包。韩文主名称统一为 운동 카운터。每语种核对 iPhone 793 个和 Watch 291 个编译提取键，实时活动含五语资源。16 项快速检查、独立及采集工程编译、3 项手机模拟器回归通过，其中五语隐私入口测试含新增的日语断言。真机听感、Siri 识别、手表计次及双端同步待验。

## 2026-12-21 · 1.1.12 (161) 组间击掌精修

- 签名源码 `52ad0cff7669a854097af121a2577ad224d1f672`，核对 1,139 个 Git 文件及 665 个签名源文件。产物在 `build/TestFlight-1.1.12-161/`。
- `BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`。Delivery UUID `f06166fa-e98a-45ce-b745-fc641b23ecec`。三包签名、版本、dSYM 匹配，`ARTIFACT_MATCH 70928918 2D74E529A6BF652C1F001CBFF3A1E08B`。已核实 flyingrtx 内部组和五语测试说明，商店草稿仍关联 160。
- 星澜与绯羽的近景邀请、掌心提示、碰掌回弹、短音效与触感。16 项快速检查及模型旋转、击掌后继续训练两项模拟器测试通过。已核对安装包音效及五语辅助功能标签，真机听感与触感待验。

## App Store 正式候选 2026-12-22（162）

- 1.1.12（162）归档自 `6a0af73372cc1a273543c6b9c31fb5e06fcd22e1`。161 仅限内部测试，162 保留其击掌优化，仅递增构建号。核验 1,139 个 Git 文件、665 个签名目录文件、16 项快速检查及 iPhone、Watch、实时活动签名和版本。
- Delivery UUID `41536286-2d0e-474d-b7fa-6d67f6305c50`，`BUILD-STATUS: VALID`，`APP_STORE_ELIGIBLE`，`ARTIFACT_MATCH 69921325 BA8E72B69AD22E08C7A1281CC75D78D3`。产物在 `build/TestFlight-1.1.12-162/`。
- 已关联 162 并回读审核备注、78 张截图和五语预览，保留手动发布。添加版本时 Apple 返回 `ICP_NUMBER_MIIT_PROVIDER_NAME_MISMATCH`，版本仍为 `PREPARE_FOR_SUBMISSION`。审核草稿 `c68ec177-407a-41f9-a931-6656c9311745` 有 0 项，尚未送审。确认备案后复用该草稿。

## 内部 TestFlight 2026-12-23（163）

- `81106b6` 支持训练和组间休息原地旋转，复用 Metal 视图，优化临时附件、缓存和不可见时的绘制。16 项 fast 和 3 项模拟器 UI 测试通过。真机耗电与帧率待测。
- 商店 `1.1.12 (162)` 已上架，旧审核阻塞记录已过时。Apple 关闭 1.1.12 上传通道后，`8305f74` 仅将 18 处版本号升至 1.1.13。复核 1139 个文件和 665 个签名输入，重新归档验证三组件签名、符号和五语资源。
- `1.1.13 (163)`，Delivery UUID `23514dd8-2a38-46e7-9e16-bafba4a71564`，`BUILD-STATUS: VALID`，`ARTIFACT_MATCH 70898554 F7928CAAC2A7859C9580F425F6799113`。确认 `INTERNAL_ONLY`、`flyingrtx`、`IN_BETA_TESTING`、五语说明一致，商店关联未变。产物在 `build/TestFlight-1.1.13-163/`。

## 内部 TestFlight 2026-12-23（164）

- `1.1.13 (164)` 归档自 `e2ea21f`。卧推统一使用实时 V4，结束时保留已完成动作。8 组真实录制的 43 个结束点回放一致，发布快照的 53 项 Watch 测试通过，真机佩戴待验。
- Delivery UUID `d92887e7-c7c8-4796-9c75-f59eb43057fa`，`BUILD-STATUS: VALID`，`ARTIFACT_MATCH 70764972 BC25E1FAA8C22DC223AE322E0FA27ACD`。已核验三组件签名、符号、双端 V4、`INTERNAL_ONLY`、flyingrtx 组、`IN_BETA_TESTING` 和五语说明，商店版本未变。凭证在 `build/TestFlight-1.1.13-164/`。

## 内部 TestFlight 2026-12-23（165）

- `1.1.13 (165)` 归档自 `fb03f18`。优化伴侣训练动画、贴图加载和渲染调度。模拟器对照与伴侣回归已通过，真机功耗待验。
- Delivery UUID `e6dd4197-e800-43e0-854f-8b303e9d6ed6`，`BUILD-STATUS: VALID`，`ARTIFACT_MATCH 70772748 9FFA9819A353C71F669B32E9ACF1F1BF`。三组件签名、`INTERNAL_ONLY`、flyingrtx 组、`IN_BETA_TESTING` 和五语说明均已核验。商店版本未变。产物在 `build/TestFlight-1.1.13-165/`。

## 内部 TestFlight 2026-12-24（166）

- `1.1.13 (166)` 归档自 `11a3fb0`。Watch 保存页新增「再来一次」，沿用最后的动作和重量开始独立训练。41 毫米模拟器中英文 UI 测试通过，真机待验。
- Delivery UUID `2fc0f330-0553-49bc-9717-24b7d8a0131c`，`BUILD-STATUS: VALID`，`ARTIFACT_MATCH 70786364 2591E04E923648E608C4522A0CF15612`。已核验三组件签名、Watch 五语按钮、`INTERNAL_ONLY`、flyingrtx 组、`IN_BETA_TESTING` 和五语测试说明。商店版本未变。产物在 `build/TestFlight-1.1.13-166/`。

## 内部 TestFlight 2026-12-24（167）

- `1.1.13 (167)` 归档自 `32b6203`。实时动作提前发送，增加收包回执和镜像启动重试。55 项 Watch 单测及 4 项同步检查通过，真机垂腕待验。
- Delivery UUID `4b048c99-f834-4e17-866b-27d2bc87e05c`，`BUILD-STATUS: VALID`，`ARTIFACT_MATCH 70801911 709AD324C02F42BFFA7998827DFF7E7F`。已核验三组件签名、双端回执标记、`INTERNAL_ONLY`、flyingrtx 组、`IN_BETA_TESTING` 和五语测试说明。商店版本未变。产物在 `build/TestFlight-1.1.13-167/`。
