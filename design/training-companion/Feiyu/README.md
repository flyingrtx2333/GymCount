# 绯羽 · Feiyu

![应用 Metal 渲染，含全身、侧面和眨眼](Metal.png)

## 造型

[全身设定](Reference.png) · [头部转面](Head.png) · [俯仰视角](Elevation.png) · [表情与细节](Expressions.png)

设计稿用于确定轮廓和颜色。个别视角的发夹、手表方向有出入。以模型为准，三片金羽固定在角色右侧，表和腕带按应用中看表动作的左右手绑定。设置目标时会镜像整个人物，让她朝向控件。角色卡采用正向机位。

## 模型和动作

在 `GymCount iOS/Features/FitnessCompanion` 下编辑模型。绯羽采用原生 Swift 网格和 Metal 材质，设定图不打入应用。

- `Mesh/CompanionMesh+AtelierImport.swift` 读取共享的 XLS4。绯羽只保留头部、眼睑、耳、口腔和颈部。发饰、马尾、披肩和原上衣在导入时剔除。改动星澜的基础网格后要回归两个角色。
- `Mesh/CompanionMesh+Feiyu.swift` 以头骨局部厘米坐标定义头发、耳环和三羽发夹。每个发束控制点为位置和半宽。材质 21 的四个参数分别表示横截面位置、沿发束进度、暖色强度和摆动幅度。发根固定，刘海和后颈分配不同的弹性。
- `Mesh/CompanionMesh+TrackJacket.swift` 用连续截面生成下摆到立领的夹克，每行指定高度、半宽、后深和前深，单位为厘米。下摆依次绑定骨盆、腰椎和胸廓，肩部跟随锁骨，立领固定在胸廓上。裤脚和腰部沿用 `CompanionMesh+XinglanCostume.swift` 的大腿与腰椎权重。`Rendering/CompanionFeiyuMaterials.swift` 负责头发、夹克（22）、短裤（23）和袖子（24）的颜色及明暗。
- `Animation/CompanionDynamics.swift` 给绯羽计算 14 个弹簧，分别控制头顶翘发、左右后颈、后颈外层卷梢、左右刘海、两侧袖口与下摆、羽饰、两只耳环和拉链头。每束头发由发梢确定左右侧，靠近发根的部分先随头转动，外层发梢延迟回弹。衣服还根据同侧肩膀与裤腰之间的距离、上臂与胸廓的夹角调整张力，静止保持侧平举时仍有提拉感。落下时后颈的发束微微散开，袖口和下摆在受拉处起褶。拉链齿、滑块、衣领、发根和袖山固定。权重和布料的径向约束存在原有顶点通道里，阴影、描边和表面共用 `animateFeiyu`。
- `CompanionBone` 中的三个局部坐标同时供建模、模拟和渲染使用。头部金属件用负的 `uv.y` 标识耳环，正值控制羽片及镶线的弯曲。夹克上的拉片及珐琅用 `uv.y = 1` 标记。两只耳环和拉片分别绕连接点旋转，转角朝面颊或衣领内侧时受限。
- `Animation/CompanionPose.swift` 的 `relaxedStance` 仅作用于绯羽的普通站立待机。`CompanionPose+Legs.swift` 根据两只脚的位置限制骨盆高度，转移重心时保留屈膝余量。`CompanionPose+Arms.swift` 让看表侧的手沿大腿外侧抬起。复查待机第 4.5 秒的侧影，以及第 8.84 到 11.39 秒的手指间隙。
- `Animation/CompanionPose+Expression.swift` 调整待机笑意、眉毛和开口。跟练、招手及看表沿用共享动作时钟。检查转头时的远侧眼尾、低头时的嘴角、深蹲时的下摆。

## 重建与验收

从仓库根目录，在支持 Metal 的 Mac 上执行。仅重建绯羽的五张静态图。角度命令另外输出左右斜侧、正侧、眨眼、微笑和看表帧。

```sh
xcrun swiftc -D GYMCOUNT_SYNC -parse-as-library "GymCount iOS/Features/FitnessCompanion"/{Core,Mesh,Animation}/*.swift "GymCount iOS/Features/FitnessCompanion"/Rendering/{CompanionRenderer,CompanionShaders,CompanionAngleShapes,CompanionPortraitMaterials,CompanionFeiyuMaterials,CompanionWatchFace}.swift scripts/render-companion-poster.swift -o /tmp/gymcount-poster
/tmp/gymcount-poster --character feiyu
/tmp/gymcount-poster --feiyu-angles evidence/feiyu-angles
./scripts/check.sh companion
```

`CompanionLibraryTests` 验证切换角色时保留动作和角度、重启后首页与自由训练的选择、隐藏与恢复。真机单独检查持续跟练的帧率、温度与 Watch 同步。
