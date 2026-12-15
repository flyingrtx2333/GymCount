# 星澜与栗栗的实作经验

这里是一个实时角色项目的案例。涉及文件、比例和数值时先核对手头版本。迁移到其他项目时保留检查方法，重新确定角色的审美目标、拓扑和引擎契约。

## 这次反复修改留下的结论

- **参考必须有对应机位**。星澜起始工程有正面头像、斜侧微笑、全身转面三张图。它们覆盖不了低头再转脸。后来从角色库转头轨迹取第 659、651 帧，按相同构图补画闭嘴、浅笑。新角色应在定脸前就补这些组合，尤其要有从下方看颏部的角度。
- **不要边加装饰边判断脸**。先冻结用户喜欢的发型、服装和表情。正脸建立识别度，左右正侧定前后深度，斜侧检验空间过渡。鼻子、嘴和下巴独立调得好看仍可能在转头时连不起来。重点看远颊遮挡、颏唇沟、鼻梁内线、颧骨截面和眼裂两端。
- **不能把局部通过当成整体通过**。一次调整测过 56 帧，唇缝顶点都没变。低头帧中嘴到颏底的投影距离约从 47 变到 43 像素，中间位置的宽度从约 73 变到 97 像素。用户仍然指出嘴歪。那版属于失败示例。复查脸颊留白、鼻底到唇峰的对应、唇色和颏部转向。不要把这组数字或后画的参考图当成用户认可的标准。
- **低头是一个过程**。看表后抬头时眼珠可能仍在下看，投影压缩同时发生，容易像眼球被切掉。先用原动作时钟逐帧还原，再独立锁定视线、睫毛和刘海。检查虹膜能否自然露出、下眼皮是否成直线、闭眼是否还有亮线。不能把低头改成始终看相机。
- **回到全身再判断比例**。用户喜欢修长而不粗壮、关节可读的人形。早期全身显头小、脖子细，后来把头、颈围、领口和转轴一起核对。该版约 6.32 头身，颏部为头部缩放原点，实际旋转枢轴靠耳后。戴发饰量头身会高估头部大小。
- **动作要能迁移**。栗栗与星澜复用动作，不同身体分别解算握持和接触。问候、看表、写记录、休息坐姿和跟练都有各自的重心与目光。先对齐掌面再调手指，预览切换角色时保留动作相位和镜头，检查是否出现腕部反折、歪头和暂停后跳帧。

## 星澜低头对照案例

从仓库根目录执行 `python3 .agents/skills/anime-character-3d/scripts/compare_jaw.py .agents/skills/anime-character-3d/references/xinglan-glance.json` 可复算这次校准的两个截面组。样本保留原画锚点和当时模型的投影轮廓。检查新版模型时重新投影并替换输入副本的 `meshPath`，同时复核眼位和唇位。

看表特写的浅笑参考为 `References/Xinglan-glance-soft-smile.png`。先按 60 Hz 的原预览轨迹回放第 659 和 651 帧，不能把帧号直接当成游戏中的固定触发条件。左右转头都检查。旧版在 8 个斜转视角的最大局部内凹只有约 0.017 cm，但在这两张参考的唇线高度仍分别窄约 9% 和 16%。主要缺口在近颊，第二张的颏底也偏向画面左侧。单靠平滑网格、扩下巴或挪嘴角都无法同时改好两张。

本次让 `cheekArc` 管局部曲率，`cheekVolume` 沿下颌斜向补近颊，轻调远颊和颏底，避开唇缝。抬眼时退出。下眼睑减小低头的额外张开量。第一版近颊吞掉了发尖，最后让贴颊发束和脸共享 `cheekTurn`，用沿发束的权重限定末梢。平视和正侧作对照组。测试还在无相机滚转的四组俯仰与偏航下，分别检查嘴到左右轮廓的距离和镜像。原画叠合与固定角度回归测量的坐标系不同，数值不可混用。

若本地保留 `evidence/xinglan-fit-20261215.iYumcO/`，查看 `Comparison.png` 与 `Contour.mp4`，用技能内的 `scripts/compare_jaw.py` 分别读取 `prior.json`、`landmarks.json`。两次只替换模型轮廓，锚点和参考不变。修形后两帧唇线高度误差约 0.2% 和 0.9%，但第一张靠近颏底的截面仍约宽 4%。这些是这次投影的观测记录。更换角色或相机后重新标定，不能把它们当成通用阈值或用户验收。

## 项目内查找

从 GymCount 仓库根目录开始。优先读 `docs/fitness-companion.md` 和 `design/training-companion/Xinglan/README.md`。

| 阶段 | 源文件及要点 |
| --- | --- |
| 原画与半身源模 | `design/training-companion/Xinglan/Xinglan.blend` 打包三张原创图。若存在 `References/Xinglan-glance-neutral.png` 和 `References/Xinglan-glance-soft-smile.png`，对照低头时的口鼻与颏部。用前先看原图 |
| 导出 | 同目录 `face_sculpt.py` 的纵向轮廓、横截面与眼窝，`fringe.py` 的发束，`export.py` 的颈部截面、口腔、眼睑与打包。导出脚本会写入 App 资产，只做检查时避免运行写入步骤 |
| 实时组装 | `GymCount iOS/Features/FitnessCompanion/` 下的 `Core/CompanionSkeleton.swift`、`Mesh/` 和 `Animation/CompanionPose*.swift` 补齐四肢、服装、骨架、动作。单独打开 Blender 看不到最终全身 |
| 视角修正 | `Animation/CompanionDynamics.swift` 的观察轴，`Rendering/CompanionAngleShapes.swift` 的 `portraitForm`、`tiltedJaw`、`cheekArc` 和 `cheekVolume`，`CompanionShaders.swift` 的 `sculpt`，`CompanionPortraitMaterials.swift` 的唇色和虹膜。材质 10 与 20 的唇缘及口腔边界成对处理。修改形变接口时同步检查阴影、主绘制、描边和 GPU 测试 |
| 动作与物理 | 各预览独立保存动态历史。项目曾采用最长 1/120 秒的子步和超过 120 毫秒时重设，按当前实现核对。拖镜头时骨骼与弹簧历史不变。角色预览不触发计数、震动或播报 |

## 复查顺序

1. 用项目 README 中的编译命令生成海报工具。先带 `--xinglan-reference` 与独立输出目录，核对三张设定图。再带 `--xinglan-angles` 与另一目录，核对平视和双向看表特写。不带参数会覆盖静态海报。
2. 在支持 Metal 的环境运行 `./scripts/check.sh companion` 并确认 GPU 检查实际执行。核对 `scripts/verify-companion-3d.swift`、`verify-companion-lips.swift`、`verify-companion-playback.swift` 涉及的几何、唇缝和播放。测试数量随版本变化。即便无缝也要按 [面部诊断](face.md) 看成图。
3. 从角色库检查问候、特写、跟练、切换、隐藏和恢复，回到首页及实际训练卡片验证小尺寸。涉及可见页面改动时查仓库 `AGENTS.md` 与官网短片要求。纯参考图或技能任务不改应用、海报或短片。
