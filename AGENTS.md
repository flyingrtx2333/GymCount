# GymCount 工作约定

@/Users/xiangjunsheng/.codex/RTK.md

## 文档导航（按需读取，避免全量扫描）

- [模块定位索引](docs/module-index.md) — 先运行 `./scripts/check.sh locate 关键词`，只读相关文件。新增或移动入口后同步更新索引，运行 `./scripts/check.sh architecture`。
- [按问题定位代码与测试](docs/training-data-flow.md)
- **文档总索引**：[docs/INDEX.md](docs/INDEX.md)
- **各模块行为不变量**（同步、算法、反馈、整场报告、Duo/Watch 布局、Siri、提醒）：[docs/architecture-invariants.md](docs/architecture-invariants.md)
- **历史 TestFlight / App Store 发布归档**（Build 27–148）见 [docs/releases/testflight-history.md](docs/releases/testflight-history.md)
- **最新已验证内部 TestFlight** 为 `1.1.12 (161)`（2026-12-21，`52ad0cf`，`BUILD-STATUS: VALID` / `INTERNAL_ONLY` / `IN_BETA_TESTING`，Delivery UUID `f06166fa-e98a-45ce-b745-fc641b23ecec`，产物在 `build/TestFlight-1.1.12-161/`）。正式候选为 `1.1.12 (162)`（2026-12-22，`6a0af73`，`APP_STORE_ELIGIBLE`，已关联商店草稿，ICP 主体校验阻塞送审）。新发布记录追加到 `docs/releases/testflight-history.md`，此处仅更新一行基准。

## 代码拓扑地图

三个 `.xcodeproj` 均已启用 `PBXFileSystemSynchronizedRootGroup`，在同步目录内新增或拆分 `.swift` 文件无需修改 `.pbxproj`。

### iOS 端（`GymCount iOS/`，按垂直切片组织）
- `App/` — 入口与根导航（`GymCountApp.swift`, `PhoneContentView.swift`）
- `DesignSystem/` — 统一视觉规范（`RecordStyle.swift`, `RecordPalette.swift`, `ExerciseMotionImage.swift`），与 [docs/ios-design-system.md](docs/ios-design-system.md) 保持单一事实源
- `Features/Records/` — 训练记录模型、存储、备份导出、详情、编辑与时间轴（`PhoneWorkoutModels.swift`, `PhoneWorkoutStore.swift`, `PhoneWorkoutStore+BackupExport.swift`, `RecordDetailView.swift`, `RecordEditorView.swift`, `RecordWholeWorkoutReport.swift`, `RecordWorkoutTimeline.swift`, `RecordWeekOverview.swift`, `RecordDateSheet.swift`）
- `Features/Trends/` — 趋势、洞察、热力图、3D 肌肉解剖与周榜（`RecordTrendsView.swift`, `RecordInsightsView.swift`, `RecordTrainingInsights.swift`, `RecordTrendChartSection.swift`, `RecordTimeChart.swift`, `RecordTrainingHeatmap.swift`, `RecordSessionHeatmap.swift`, `RecordMuscleHeatmap.swift`, `RecordMuscleHeatmapView.swift`, `MuscleAnatomyView.swift`, `WeeklyLeaderboard.swift`）
- `Features/LiveTraining/` — 实时训练、波形、语音教练（`PhoneLiveTraining.swift`, `PhoneLiveTrainingView.swift`, `PhoneLiveTrainingSummary.swift`, `PhoneLiveMotion.swift`, `PhoneLiveWaveform.swift`, `TrainingVoice.swift`, `TrainingCoach.swift`, `MandarinVoiceLibraryView.swift`, `WorkoutLiveActivity.swift`）
- `Features/TrainingPlan/` — 周计划与训练提醒（`TrainingPlan.swift`, `TrainingPlanHome.swift`, `TrainingPlanEditor.swift`, `TrainingPlanGreeting.swift`, `PhoneTrainingReminder.swift`）
- `Features/CaptureSync/` — Watch 通信、采集与同步收件箱（`PhoneCaptureStore.swift`, `PhoneCaptureStore+Capture.swift`, `PhoneCaptureStore+WCSession.swift`, `PhoneCaptureView.swift`, `PhoneDeveloperToolsView.swift`, `VideoCaptureManifest.swift`, `WatchAppPresence.swift`, `WorkoutMessageInbox.swift`, `WorkoutSyncActivity.swift`）
- `Features/Settings/` — 设置、外观、声线配置与帮助（`RecordSettingsView.swift`, `RecordAppearanceView.swift`, `SettingsTrainingVoice.swift`, `RecordHelpView.swift`）
- `Features/FitnessCompanion/` — [健身伴侣定位表](docs/fitness-companion.md)，按改动读取对应文件，用 `./scripts/check.sh companion` 验证
- 根目录资源（保持原路径）：`*.lproj/`, `*.xcassets/`, `ExerciseAnimations/`, `MandarinClipTitles.json`, `TrainingAudio-*.json`, `TrainingCoach*.json`（`GymCount.xcodeproj` 例外清单与音频脚本直接引用）

### Watch 端（`GymCount Watch App/`）
- 跨端共享文件（手机目标显式引用，Watch 目标按目录同步，**保持原路径**）：
  `Models.swift`, `WorkoutSession.swift`, `WatchWorkoutDraft.swift`, `AppSettings.swift`, `WorkoutReport.swift`, `WorkoutSync.swift`, `WorkoutTimeline.swift`, `WorkoutSensorArchives.swift`, `LiveWorkoutState.swift`, `LiveMotionPacket.swift`, `TrainingActivity.swift`, `ActionTiming.swift`, `Detectors/BenchPressAnalysis.swift`, `Detectors/SquatAnalysis.swift`, `Managers/ShortCutsManager.swift`
- `Detectors/` — 各动作计数检测器（`BenchPress.swift`, `BenchPressAnalysis.swift`, `Squat.swift`, `SquatAnalysis.swift`, `Deadlift.swift`, `UpperBodyDetector.swift`）
- `Managers/` — 数据与会话管理，拆分入口见[训练与同步](docs/training-data-flow.md)（`DataManager.swift`, `DataManager+HealthKit.swift`, `DataManager+WholeWorkout.swift`, `WorkoutSessionDelegate.swift`, `WatchCaptureLink.swift`, `WatchCaptureLink+WorkoutSync.swift`, `WatchCaptureLink+Capture.swift`, `HealthKitManager.swift`, `LiveWorkoutMetrics.swift`, `NotificationManager.swift`, `WorkoutFeedback.swift`）
- `Capture/` — 传感器、记录格式、草稿与上传队列，界面在 `Views/CollectionView.swift` 和 `CollectionPanel.swift`
- `Views/` — watchOS SwiftUI 视图，首页在 `MainMenuView`，历史统计在 `WatchHistorySummary.swift`

### 架构维护原则
- 新增功能优先放入对应 `Features/<Domain>/` 切片；单个 Swift 文件尽量控制在 **500 行以内**，避免重新堆成千行巨石类。
- 修改已有核心模块（同步、检测、整场报告、UI 布局、Siri、提醒）前，先查阅 [docs/architecture-invariants.md](docs/architecture-invariants.md) 对应章节。

## 快速验证与精简构建（优先使用，节省日志 Token）

```bash
./scripts/check.sh counting              # 可选 counting、voice、companion、charts、history、sync、records、trends
./scripts/check.sh fast                  # 架构和 macOS 独立逻辑校验，无模拟器
./scripts/check.sh build sync            # GymCountSync Release 无签名编译（仅输出错误与摘要，完整日志落 build/logs/）
./scripts/check.sh build internal        # GymCount Internal TestFlight 无签名编译
./scripts/check.sh build standalone      # 独立 iPhone 工程 GymCount.xcodeproj Release 无签名编译
./scripts/check.sh build all             # 依次编译以上三项，采集工程另用 build capture
./scripts/check.sh watch-tests           # 在指定复用 Watch 模拟器运行 GymCount Watch Tests（非并行）
```

## 模拟器复用与内置盘空间

- 内置盘空间有限。日常开发与界面验证固定复用现有模拟器，不为每轮修改、截图、语言、主题或字号检查新建设备；隔离测试通过独立 App 标识和存储目录实现。
- 默认复用：
  - 大屏 iPhone：`GymCount Records Large`（`CD183797-B641-447D-A898-1CB5DEDD99DA`）
  - 小屏 iPhone：`GymCount Records Compact`（`B77E5BAE-AD6A-4EC0-82F3-FCAD00DD5C3D`）
  - Watch：`PowerReps Saved Motion 41`（`F5D4F639-C91D-409A-BD9D-F0AC291A6D31`）
  使用前先核对设备仍存在；测试关闭并行执行（`-parallel-testing-enabled NO`），避免无谓的模拟器克隆。
- Watch 日常仅保留并复用上述 41mm 一台；中英文、配色、字号及不同页面验证均用同一设备，不额外创建或启动其他 Watch 模拟器（除非用户明确要求）；无法覆盖的尺寸验收如实注明。
- iPhone 仅在现有设备无法覆盖必要的系统版本、尺寸或配对条件时新增，新增前说明原因并检查空间，验证后及时清理。
- 清理前核对设备状态、使用情况及数据；保留正在使用的设备、其他项目设备、真实训练资料和验证证据；不得重置或删除用户真机 App 数据。

## Xcode 签名构建的执行会话

- 签名构建前检查 `launchctl managername`。若为 `Background` 会话，签名可能返回 `errSecInternalComponent`（2026-10-18 已实测 Aqua 桌面登录会话中同一证书签名正常），不可据此误判证书失效或要求放宽私钥权限。
- 使用桌面登录用户的 Aqua 会话执行签名构建：可通过临时 LaunchAgent 在 `gui/$(id -u)` 中启动，确认桌面已登录，任务结束后 `bootout`；不安装常驻服务。
- 禁止整体输出 `launchctl print` 或完整环境变量，避免泄露凭据；检查 LaunchAgent 状态仅在内存中过滤 `state`、`pid`、`last exit code`。不导出私钥、不索要或保存密码。
- GUI 任务若在以外置卷为工作目录时卡在目录读取，可将工程与源码复制到本机临时目录并逐文件校验一致后构建，保留原工作区与未提交改动。
- 原始构建日志保存在本机文件，查看时仅筛选错误、CodeSign 与最终结果。

## 工程与验证边界

- **三工程分工**：
  - `GymCountSync.xcodeproj`：手机与手表配套主力工程；App Store 使用 `GymCount Capture` scheme（`Release`），内部 TestFlight 使用 `GymCount Internal TestFlight` scheme（`InternalTestFlight`），UI 测试使用 `GymCount Phone UI Tests`。
  - `GymCount.xcodeproj`：独立 iPhone 工程。
  - `GymCountCapture.xcodeproj`：旧 Watch-only 打包工程，不用于配套发布，仅作历史保留。
  共用源码修改后需核查受影响工程。
- **宏与发布隔离**：
  - 开发者录像、相机用途、采集记录与标注，以及 Watch 高级采集和远程采集指令仅在 `DEBUG` 或 `GYMCOUNT_INTERNAL_CAPTURE` 启用。
  - 内部 TestFlight 导出须设置 `testFlightInternalTestingOnly=true`，并核查 App Store Connect 受众为 `INTERNAL_ONLY`。
  - `GYMCOUNT_CAPTURE` 承载普通训练记录、报告和传感器同步，两个发布配置均保留；隐藏入口时保留已有采集文件。
- **视觉统一**：iOS 视觉以 [docs/ios-design-system.md](docs/ios-design-system.md) 和 `GymCount iOS/DesignSystem/RecordStyle.swift` 为准；同级字体、16pt 正文边线、44pt 触控高度、指标数字／单位、分区、按钮、局部空状态及按压反馈均复用共享入口，不得另设相同角色的独立规格。
- **验收口径**：无签名编译、签名构建、UI 测试实际执行、真机功能验收、TestFlight 发布必须分别如实报告。`build-for-testing` 成功不代表测试执行通过；模拟器或离线回放不冒充真机佩戴、传感器精度、HealthKit 或双端传输验收。真机测试使用独立安装副本与隔离存储，保留用户现有数据；未经发布指令不把构建成功表述为已发布。
- **官网短片同步**：watchOS 训练计数、iPhone 实时训练、训练记录、趋势或这些页面的标签栏有可见改动时，同步刷新官网短片对应真实界面（步骤见 [docs/homepage-film.md](docs/homepage-film.md)）。
