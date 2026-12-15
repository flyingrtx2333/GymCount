# GymCount 文档索引

按需查阅；日常开发先看根目录 [AGENTS.md](../AGENTS.md) 与 [模块架构与行为不变量](architecture-invariants.md)。

## 1. 核心架构、同步与存储
- [module-index.md](module-index.md) — 用中文任务或 Swift 文件名定位源码和验证命令
- [training-data-flow.md](training-data-flow.md) — 双端计数、播报、采集、同步与回归入口
- [architecture-invariants.md](architecture-invariants.md) — 各功能模块的行为不变量与不可破坏边界（原 `AGENTS.md` 专题规则）
- [ios-records.md](ios-records.md) — iOS 训练记录快照、备份恢复与 CSV 导出
- [watch-workout-sync.md](watch-workout-sync.md) — Watch 训练历史同步与回执
- [watch-sync-flicker-20261104.md](watch-sync-flicker-20261104.md) — 手表同步状态跳变修复
- [whole-workout-20261028.md](whole-workout-20261028.md) — 整场训练与报告（协议、草稿与快照 v4）
- [report-sensors-20261028.md](report-sensors-20261028.md) — 整场报告分段传感器采样与收件箱
- [watch-only-action-time.md](watch-only-action-time.md) — 动作时长（估计）与总用时边界
- [action-duration-20261027.md](action-duration-20261027.md) — 动作时长修复记录
- [workout-save-diagnostics-20261117.md](workout-save-diagnostics-20261117.md) — Watch 保存分步诊断
- [development-capture-boundary-20261103.md](development-capture-boundary-20261103.md) — 正式构建与内部采集边界

## 2. 动作计数算法与传感器反馈
- [bench-watch-ios-v8.md](bench-watch-ios-v8.md) — Watch / iPhone 卧推计数 v8 适配与回放证据
- [bench-completion-sync-20261031.md](bench-completion-sync-20261031.md) — 卧推实时次数与完成反馈同步
- [bench-live-feedback-timing.md](bench-live-feedback-timing.md) — 卧推实时完成反馈与标注时间核对
- [cloud-bench-node-analysis-20261018.md](cloud-bench-node-analysis-20261018.md) — 云端卧推完成节点实录诊断
- [squat-v1.md](squat-v1.md) — 杠铃深蹲站起完成算法 v1
- [additional-exercises-20261104.md](additional-exercises-20261104.md) — 新增上肢动作（推举/划船/弯举）与 `UpperBodyDetector`
- [rep-feedback-refactor-20261031.md](rep-feedback-refactor-20261031.md) — 统一 `DetectedRepetition` 与 `RepCompletionFeedback`
- [sampling-stop-fix-20261109.md](sampling-stop-fix-20261109.md) — 卧推结束时采样中断误报修复
- [watch-workout-feedback.md](watch-workout-feedback.md) — Watch 完成提示与计数反馈

## 3. iOS 界面、视觉规范与性能
- [ios-design-system.md](ios-design-system.md) — iOS 视觉规范（单一事实源，对应 `RecordStyle.swift`）
- [ios-design-system-20261027.md](ios-design-system-20261027.md) — 视觉规范落地记录
- [ios-appearance-20261114.md](ios-appearance-20261114.md) — iOS 日夜配色规范
- [ios-duo-20261103.md](ios-duo-20261103.md) — iPhone Duo 折叠/分栏原生适配
- [ios-records-performance-20261113.md](ios-records-performance-20261113.md) — 记录与趋势性能修复
- [performance-repair-20261027.md](performance-repair-20261027.md) — iOS / watchOS 性能与冗余修复
- [fitness-companion.md](fitness-companion.md) — 健身伴侣代码与验证入口
- [phone-training-flow.md](phone-training-flow.md) — iPhone 多组训练与记录流程
- [training-insights.md](training-insights.md) — 趋势统计与环图
- [training-streak-20261027.md](training-streak-20261027.md) — 连续训练天数与晚间提醒
- [record-timeline.md](record-timeline.md) — 训练详情时间轴
- [set-regions-20261029.md](set-regions-20261029.md) — 分组入口与时间轴区间
- [report-layout-20261028.md](report-layout-20261028.md) — 训练报告布局精修
- [detail-trends-repair-20261027.md](detail-trends-repair-20261027.md) — 训练详情与趋势页修复
- [trends-header-20261027.md](trends-header-20261027.md) / [trends-performance-20261027.md](trends-performance-20261027.md) / [trend-summary-compact-20261026.md](trend-summary-compact-20261026.md) — 趋势页标题、性能与摘要精简
- [records-trends-separation-20261026.md](records-trends-separation-20261026.md) / [unified-page-headers-20261027.md](unified-page-headers-20261027.md) / [style-consistency-audit.md](style-consistency-audit.md) — 首页标题栏、分工与样式巡检
- [commercial-app-repairs-20261026.md](commercial-app-repairs-20261026.md) / [existing-layout-polish-20261026.md](existing-layout-polish-20261026.md) / [frontend-refinement-20261026.md](frontend-refinement-20261026.md) / [full-ui-audit-20261103.md](full-ui-audit-20261103.md) / [remaining-ui-refinement-20261103.md](remaining-ui-refinement-20261103.md) / [ui-cleanup-audit-20261024.md](ui-cleanup-audit-20261024.md) — 历史 UI 精修与巡检记录

## 4. Watch 端界面、Siri 与安装引导
- [watch-home-20261115.md](watch-home-20261115.md) — Watch 首页整理
- [watch-compact-home-history-20261104.md](watch-compact-home-history-20261104.md) / [watch-history-ledger-20261104.md](watch-history-ledger-20261104.md) / [watch-history-plain-20261104.md](watch-history-plain-20261104.md) — Watch 紧凑布局与历史页去卡片
- [watch-top-bar-20261102.md](watch-top-bar-20261102.md) / [watch-subpages-20261102.md](watch-subpages-20261102.md) / [watch-ui-review-20261104.md](watch-ui-review-20261104.md) — Watch 顶部栏与子页统一复查
- [watch-platinum-20261027.md](watch-platinum-20261027.md) — watchOS 白金配色
- [watch-weight-entry-20261027.md](watch-weight-entry-20261027.md) — Watch 重量输入页
- [watch-siri-20261028.md](watch-siri-20261028.md) — Apple Watch Siri 入口与短语约束
- [watch-setup-guide-20261031.md](watch-setup-guide-20261031.md) — Apple Watch 安装引导

## 5. 开发者采集（Internal / Debug）
- [full-motion-capture.md](full-motion-capture.md) — 完整运动数据采集（协议 v2）
- [phone-watch-video-capture.md](phone-watch-video-capture.md) — iPhone 与 Watch 同步录像采集
- [capture-cos-video.md](capture-cos-video.md) — 录像上传与网站查看
- [capture-continuity.md](capture-continuity.md) / [capture-start-recovery.md](capture-start-recovery.md) / [capture-upload-recovery.md](capture-upload-recovery.md) — 采样中断、启动与上传恢复
- [capture-automatic-authorization.md](capture-automatic-authorization.md) / [capture-health-authorization.md](capture-health-authorization.md) / [capture-permission-feedback.md](capture-permission-feedback.md) / [capture-permission-guide.md](capture-permission-guide.md) — 采集与健康授权流程
- [capture-compact-header.md](capture-compact-header.md) / [capture-copy-cleanup.md](capture-copy-cleanup.md) / [capture-phone-navigation.md](capture-phone-navigation.md) — 采集页交互与文案

## 6. 本地化、官网短片与发布记录
- [localization.md](localization.md) — 手机与手表名称、多语言界面规范
- [homepage-film.md](homepage-film.md) — 官网短片维护与重录步骤
- [商店海报](../design/store-gallery/README.md) — 四语 iPhone 海报、同步跟练演示与离线重建
- [releases/testflight-history.md](releases/testflight-history.md) — 全部历史 TestFlight（27–140）与 App Store 发布归档
- 历史单版文档：`appstore-1.1.5-45.md`、`appstore-1.1.6-52.md`、`appstore-1.1.7-53.md`、`testflight-1.1.5-46.md` ~ `testflight-1.1.8-64.md`
