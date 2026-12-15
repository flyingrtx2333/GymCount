# 训练数据流与回归入口

先用 `./scripts/check.sh locate 关键词` 查[模块定位索引](module-index.md)。手机文件位于 `GymCount iOS/Features/`，手表文件位于 `GymCount Watch App/`。从仓库根目录运行 `./scripts/check.sh` 加下表中的命令。

| 问题 | 调用路径 | 首选检查 |
|---|---|---|
| 计数、震动 | Watch 的 `MotionDetector` → `Detectors/` → `DataManager+Counting` → `RepCompletionFeedback` | `counting`，再用 `watch-tests` 检查实时反馈 |
| 手表震动、手机漏报 | `WatchCaptureLink` → `CaptureSync/PhoneCaptureStore+WCSession` 的消息与 HealthKit 镜像 → `PhoneCaptureStore+LiveWorkout` → `LiveTraining/PhoneLiveTraining.receive` → `TrainingVoice.speak` | `voice` 测数字拼接与教练提示，锁屏、真机连接和实际出声需配对设备 |
| 录像与采样 | `PhoneCaptureStore+Capture` 协调 `CaptureCamera` 和 `WatchCommandClient`。上传时 `CaptureSampleUpload` 先确认样本，`CaptureCloudUpload.uploadVideo` 后传录像 | `sync` 测校时、清单和同步状态，内部构建验证超时取消 |
| 健身伴侣动作不同步 | `LiveMotionPacket` → `PhoneLiveMotion` → `CompanionMotion` → `CompanionPlayback`，见[健身伴侣](fitness-companion.md) | `companion` |
| 手表记录未到达 | `WatchCaptureLink+WorkoutSync` → `PhoneCaptureStore+WCSession` → `PhoneCaptureStore+WorkoutSync` → `Records/PhoneWorkoutStore` → 回执 | `records`，私有备份回放见 [同步验证](watch-workout-sync.md) |
| 统计或筛选异常 | `RecordFilter` → `RecordTrendMetrics` → `Trends/RecordTrainingInsights` | `trends` 和 records 共用记录与统计用例 |

## 训练与同步

| 任务 | 先读 | 验证 |
|---|---|---|
| Watch 启动与恢复 | `Views/ContentView` 路由到 `MainMenuView` 或 `WorkoutRecoveryView`，`Managers/DataManager` 持有状态，`DataManager+Checkpoint` 比对并写草稿 | `watch-tests` |
| 结束与保存 | 单动作看 `DataManager+History`，整场看 `DataManager+WholeWorkout`。历史落盘后才清草稿，保留原有失败路径 | `watch-tests`、[历史导入](watch-workout-sync.md) |
| Watch 重发与回执 | `WatchCaptureLink+Session` 收发回调，`+WorkoutSync` 发批次和时间线，`+ReportSensors` 发送整场采样，`+WorkoutReceipts` 处理回执 | `sync`、`watch-tests`，断线重连另验真机 |
| 双端共享格式 | `WorkoutSync` 管历史批次和本机日志，`WorkoutTimeline` 管样本校验，`WorkoutSensorArchives` 管文件。实时播报与预览分别在 `LiveWorkoutState`、`LiveMotionPacket` | `sync`、`voice`、`companion`，改字段时还需验证旧版本读取 |
| Watch 历史 | `WatchHistorySummary` 汇总时间区间，`Views/HistoryView` 显示结果，`HistoryTrendChart` 绘图 | `history`、`CommercialRepairWatchTests/testHistoryDensityAndDisclosure` |
| 手机记录与整场报告 | `Records/PhoneHistoryPresentation` 分组，`RecordRow` 展示。整场对比、心率、拆组分别看 `WholeWorkoutComparison`、`ReportHeartRateSeries`、`ReportSplitSheet` | `records`、`WholeWorkoutReportPhoneTests` |
| 实时训练 | `LiveTraining/PhoneLiveTrainingView` 协调启动与连接，`TrainingWelcome`、`LiveHeartRate` 独立展示；`TrainingPromptFactory` 组装语句，`TrainingVoice` 控制抢占和播放 | `voice`、`PhoneNavigationTests` |

## 修改边界

- 弯举、锤式弯举与平举共用 `GravityArcStream`，哑铃推举使用 `DumbbellPressStream`，卷腹使用 `CrunchStream`。动作路由、采样中断及重置留在 `UpperBodyDetector`。最终次数和实时反馈分开验证。
- `TrainingSpeechFragments` 拼接数字，`TrainingVoiceLibrary` 加载音频，`TrainingCoach` 抽选提示。优先级、抢占、音频会话和中断恢复由 `TrainingVoice` 统一处理。
- 训练状态、采集状态和历史版本由各自的 Store 或 Manager 写入。跨文件操作调用状态转换方法，保留 @Published 通知顺序。确认采样后重试沿用已上传的字节。记录持久化完成后才能确认接收。
- 手表单元测试默认跳过依赖外部草稿的 `WholeWorkoutPersistenceTests`。有关宏、发布与真机验收，见 [工作约定](../AGENTS.md)。


## 按任务查找文件

下表省略 `.swift`。公共组件在 `GymCount iOS/DesignSystem/`，业务页面在 `GymCount iOS/Features/`。

| 任务 | 先读 | 验证 |
|---|---|---|
| 筛选或选择动作 | `DesignSystem/RecordExerciseFilter` → `ExerciseSelectionSheet`，选项布局用 `RecordChoiceGrid` | `NewExercisesTests/testFilterPanelDraftAndApply` |
| 公共样式 | `RecordStyle` 管字体与交互，标题在 `RecordPageHeader`，指标在 `RecordMetrics`，弹窗在 `RecordDialogs` | 检查辅助字号和窄屏 |
| Watch 采集漏样或上传失败 | Watch 的 `Capture/RawCapture` → `CollectionStore` → `CaptureUploadQueue`，传输字段在 `CaptureRecord` | `watch-tests`。保留传感器独立时间，只有 201 确认后自动移除队列文件 |
| 标注、选中与光照 | `Trends/MuscleSceneView` 控制相机与选中，`MuscleProjection` 判断标注能否放下，`MuscleCalloutOverlay` 排字。模型加载、光照与材质分别在 `MuscleSceneModel`、`MuscleSceneLighting`、`MuscleSceneShaders` | `charts` 检查几何，`TrainingInsightsTests` 检查模型命中与旋转 |
| 目标、提醒或手表状态 | `Settings/TrainingPreferences`、`DailyGoalRow`、`RecordSyncDialog`。导入导出仍由 `RecordSettingsView` 协调 | `TrainingReminderTests` |
| 时间线峰值、断点与分组 | `Records/WorkoutSensorChannel` → `WorkoutCurve` → `RecordWorkoutTimeline`。分组背景和整场加载在 `RecordSetRegion`、`RecordReportSensors` | `charts`、`WorkoutTimelinePhoneTests`，禁止跨采样缺口补点 |
