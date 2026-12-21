# 模块定位索引

用 `./scripts/check.sh locate 播报` 或 `./scripts/check.sh locate RecordFilter` 查找入口。文件名省略 .swift，命令会输出完整相对路径。验证列是 `./scripts/check.sh` 的参数。跨端传输、健康权限和传感器仍需真机验收。

| 任务 | 入口与关联文件 | 验证 |
|---|---|---|
| 动作、器械、筛选标签 | Models | counting |
| 训练会话、单次记录、历史 | WorkoutSession DataManager+History | history |
| 草稿恢复、检查点 | WatchWorkoutDraft DataManager+Checkpoint WorkoutRecoveryView | watch-tests |
| 重量、偏好、设置兼容 | AppSettings WeightRow SettingsView | records |
| Watch 计数、震动 | MotionDetector DataManager+Counting UpperBodyDetector | counting |
| Watch 首页、历史统计 | MainMenuView HistoryView WatchHistorySummary | history |
| Watch 整场训练、暂停、切换动作、总结 | WholeWorkoutView WholeWorkoutExercisePicker WholeWorkoutSummaryView DataManager+WholeWorkout | watch-tests |
| Watch 权限、隐私、高级设置 | SettingsView WatchPermissionStatus WatchSettingsDestinations | build internal |
| Watch 连接、激活、回调 | WatchCaptureLink WatchCaptureLink+Session | watch-tests |
| 实时同步、重试、播报延迟 | WatchCaptureLink+LiveWorkout LiveWorkoutState PhoneCaptureStore+LiveWorkout LiveWorkoutLink | sync、voice、watch-tests |
| 健康训练镜像、消息 | WatchCaptureLink+Mirroring WorkoutSessionDelegate | watch-tests |
| 运动预览、波形、订阅 | WatchCaptureLink+MotionPreview LiveMotionPacket PhoneLiveMotion | watch-tests |
| 历史同步、收件箱、回执 | WatchCaptureLink+WorkoutSync WorkoutMessageInbox WatchCaptureLink+WorkoutReceipts | sync |
| 整场传感器归档、分片 | WorkoutSensorArchives WatchCaptureLink+ReportSensors | sync |
| 训练入口、连接 | PhoneContentView PhoneLiveTrainingView PhoneLiveTraining | build sync |
| 实时训练、跟练与心率 | PhoneLiveTrainingView LiveTrainingStage FitnessCompanionView CompanionPortrait LiveSetMetrics LiveHeartRate | build sync |
| 手机语音播报、鼓励 | TrainingVoice TrainingPromptFactory TrainingEncouragement | voice |
| 训练计划、提醒 | TrainingPlan TrainingPlanHome PhoneTrainingReminder | fast |
| 训练详情、动作节奏、逐次时间轴 | RecordDetailView RecordWholeWorkoutReport RecordTempoTimeline RepTempo RecordWorkoutTimeline | charts |
| 记录模型、分组、存储 | PhoneWorkoutModels PhoneWorkoutStore RecordWholeWorkoutReport | records |
| 记录筛选、时间范围、趋势统计 | RecordFilter RecordTrendMetrics PhoneHistoryPresentation | trends |
| 编辑草稿、手动训练 | RecordEditorDraft RecordEditorView | records |
| 快照、备份、恢复、导出 | RecordBackup PackedRecordBackup PhoneWorkoutStore+BackupExport | storage |
| 存储空间管理、无损压缩、清理录像 | StorageManagementView TrainingStorage WorkoutSensorArchives UploadedCaptureCleanup | storage |
| 录像采集、相机、历史 | PhoneCaptureView CaptureCamera VideoCaptureHistoryView | build internal |
| 采集详情、标注、上传进度 | VideoCaptureDetailView CaptureUploadProgressView CaptureSampleUpload | build internal |
| 手机设置、语音选项 | RecordSettingsView SettingsTrainingVoice | build sync |
| 趋势、热力图、肌肉选择、3D | RecordTrendsView RecordMuscleHeatmap MuscleAnatomyView MuscleProjection | charts |
| 伴侣记忆、训练节奏、情绪、性格、亲密度、关系阶段、情境对话 | CompanionEmotion CompanionMemoryStore CompanionTrainingInsights CompanionBond CompanionPersonality CompanionDialogueEngine TrainingPlanGreeting RecordDetailView | journey |
| 伴侣配音、跟随伴侣、中文播报声线、主动问候 | CompanionHomeVoice CompanionSpeaker CompanionPersonality TrainingVoiceLibrary TrainingVoice SettingsTrainingVoice MandarinVoiceLibraryView | voice |
| 健身伴侣、嘴形同步、自然待机、触摸互动、击掌、看表 | CompanionSpeech CompanionSocialClock CompanionPose+Social CompanionTouchMap CompanionViewport CompanionLibrary CompanionStage | companion |
| 跟练表情、节奏放慢、剩余两次、超过上组、破纪录庆祝 | CompanionTraining CompanionTrainingMotion CompanionTrainingInsights CompanionRestMotion PhoneLiveTraining TrainingVoice | companion |
| 组间休息、击掌邀请、擦汗、伸展、喝水、看表 | CompanionRest CompanionRestMotion CompanionPlayback CompanionTouchMap CompanionPalmLight CompanionMesh+Equipment FitnessCompanionView CompanionPortrait | companion |
| 健身伴侣、骨骼、手势、渲染 | CompanionSkeleton CompanionPose+Reaction CompanionRenderer CompanionAngleShapes CompanionCharacter CompanionMesh+Feiyu CompanionFeiyuMaterials CompanionWatchFace | companion |
| 星澜与绯羽的发梢、袖口、腰链、耳环、发夹及拉链 | CompanionDynamics CompanionSkeleton CompanionShaders CompanionFeiyuMaterials CompanionMesh+Feiyu CompanionMesh+TrackJacket CompanionMesh+XinglanCostume | companion |
| 星澜裙摆、布料摆动、训练凳接触 | CompanionMesh+XinglanCostume CompanionMesh+Equipment CompanionDynamics CompanionShaders | companion |
| Siri 快捷指令、语音启动 | ShortCutsManager SiriWorkoutSettingsView RecordHelpView | watch-tests |

新增入口时在表中补一行，优先列最先需要读的文件。运行 `./scripts/check.sh architecture` 校验索引、共享模型编译归属和内部采集界面的条件编译。超过 500 行仅提示。详细行为见[训练数据流](training-data-flow.md)和[架构约束](architecture-invariants.md)。
