# 训练数据流与回归入口

手机文件位于 `GymCount iOS/Features/`，手表文件位于 `GymCount Watch App/`。从仓库根目录运行 `./scripts/check.sh` 加下表中的命令。

| 问题 | 调用路径 | 首选检查 |
|---|---|---|
| 计数、震动 | Watch 的 `MotionDetector` → `Detectors/` → `DataManager` → `RepCompletionFeedback` | `counting`，再用 `watch-tests` 检查实时反馈 |
| 手表震动、手机漏报 | `WatchCaptureLink` → `CaptureSync/PhoneCaptureStore+WCSession` 的消息与 HealthKit 镜像 → `PhoneCaptureStore+LiveWorkout` → `LiveTraining/PhoneLiveTraining.receive` → `TrainingVoice.speak` | `voice` 测数字拼接与教练提示，锁屏、真机连接和实际出声需配对设备 |
| 录像与采样 | `PhoneCaptureStore+Capture` 协调 `CaptureCamera` 和 `WatchCommandClient`。上传时 `CaptureSampleUpload` 先确认样本，`CaptureCloudUpload.uploadVideo` 后传录像 | `sync` 测校时、清单和同步状态，内部构建验证超时取消 |
| 健身伴侣动作不同步 | `LiveMotionPacket` → `PhoneLiveMotion` → `CompanionMotion` → `CompanionPlayback`，见[健身伴侣](fitness-companion.md) | `companion` |
| 手表记录未到达 | `WatchCaptureLink+WorkoutSync` → `PhoneCaptureStore+WCSession` → `PhoneCaptureStore+WorkoutSync` → `Records/PhoneWorkoutStore` → 回执 | `records`，私有备份回放见 [同步验证](watch-workout-sync.md) |
| 统计或筛选异常 | `PhoneWorkoutModels` → `Trends/RecordTrainingInsights` | `trends` 和 records 共用记录与统计用例 |

## 修改边界

- 弯举、锤式弯举与平举共用 `GravityArcStream`，哑铃推举使用 `DumbbellPressStream`，卷腹使用 `CrunchStream`。动作路由、采样中断及重置留在 `UpperBodyDetector`。最终次数和实时反馈分开验证。
- `TrainingSpeechFragments` 拼接数字，`TrainingVoiceLibrary` 加载音频，`TrainingCoach` 抽选提示。优先级、抢占、音频会话和中断恢复由 `TrainingVoice` 统一处理。
- 训练状态、采集状态和历史版本由各自的 Store 或 Manager 写入。跨文件操作调用状态转换方法，保留 @Published 通知顺序。确认采样后重试沿用已上传的字节。记录持久化完成后才能确认接收。
- 手表单元测试默认跳过依赖外部草稿的 `WholeWorkoutPersistenceTests`。有关宏、发布与真机验收，见 [工作约定](../AGENTS.md)。
