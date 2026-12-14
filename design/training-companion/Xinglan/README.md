# 星澜 3D 资产

`Xinglan.blend` 是带三张原创设定图的半身源工程，包含脸、发束、发饰、上衣和眼睑的闭合形态。App 内的全身由这个工程与 `Core/CompanionSkeleton.swift` 的骨架及 `Mesh/` 的四肢、装备和下装共同构成。导出只读取原始网格坐标和表情形态，不烘焙演示镜头的运动。

从仓库根目录运行以下命令。使用 Blender 4.5.14，输出为 iPhone 资源目录中的 `StarCompanion-model.dataset/Xinglan.bin`。

```sh
model=design/training-companion/Xinglan
/Applications/Blender.app/Contents/MacOS/Blender -b "$model/Xinglan.blend" --python-exit-code 1 -P "$model/export.py"
./scripts/check.sh companion
xcrun swiftc -parse-as-library "GymCount iOS/Features/FitnessCompanion"/{Core,Mesh,Animation}/*.swift "GymCount iOS/Features/FitnessCompanion"/Rendering/{CompanionRenderer,CompanionShaders}.swift scripts/render-companion-poster.swift -o /tmp/companion-poster
/tmp/companion-poster
```

## 文件与绑定

- XLS1 使用小端序，四字节标识后跟五个 UInt32，分别是顶点数、索引数和三段 PNG 长度。顶点后是 UInt16 三角形索引，再依次写入脸部、服装、三视图贴图。
- 每个顶点占 28 字节。局部坐标为 3 个 Int16，单位 1/512 厘米。接下来依次为 3 个有符号归一化法线分量、材质号、2 个 UInt16 纹理坐标、3 个 Int16 闭眼位移分量（1/2048 厘米）、RGB 和遮罩、主骨骼与副骨骼编号、副骨骼权重、保留字节。
- 导出器中的 `bones` 顺序与 Swift 的 `importAtelier` 一致。头部相对下巴，侧马尾相对发根，衣服从锁骨到腰椎混合，袖子绕肩轴抬起。共用动作驱动眼睑、视线、眉毛、嘴型和头发。保留脸部与睫毛的深度，双面发片在移动端只导出一层。
- 调整源模型后，重点查看正面、侧面和背面，检查设置看表手势、坐姿、卷腹、卧推及深蹲。健身伴侣的「特写」围绕头部旋转，「跟练」按预览时钟弯举，两者均不写入训练。
