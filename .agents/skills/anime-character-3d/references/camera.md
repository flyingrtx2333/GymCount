# Blender 同机位检查

脚本用同一份 `plan.json` 固定 B 全身与 H 头颈的静态正交相机。角色保持原姿势。表情 E、结构 D 与精确动作 M 依赖角色控制器、图层和真实镜头，单独制作。场景没有完整骨骼或依赖导出后重塑时，最终对照必须从实际消费资产的程序抓帧。

## 取景

- 世界 +Z 朝上，默认角色面向 −Y，正偏航把相机转向 +X。角色面向 +X 时传 `--front 90`。先验证一张正脸和单侧饰物。极点固定相机横轴，避免画面翻转。
- `--center X Y Z` 用世界坐标。全身取脚底和最高饰物之间的中心，头部用颅骨中心附近。把正面、背面、侧面、俯仰中的最远端留在画内。`--span` 是正方画幅的世界宽度，先取最大跨度约 1.15 倍。检查鞋底、后脑和马尾尖，再锁定整组。每组只用一套参数。
- 只在独立后台进程中运行。脚本不保存原工程。先用小图探测，正式检查换新目录。使用可信的本地工程副本，保留 `--disable-autoexec`。依赖驱动器、模拟缓存或外部资源时确认它们已求值，必要时使用烘焙副本。

## 用法

先按 [参考清单](turnaround.md) 初始化。下面的坐标为示例，在角色项目根目录执行，按实际场景替换。

```sh
S="$PWD/.agents/skills/anime-character-3d"
[ -f "$S/SKILL.md" ] || S="${CODEX_HOME:-$HOME/.codex}/skills/anime-character-3d"
BLENDER="/Applications/Blender.app/Contents/MacOS/Blender"
python3 "$S/scripts/views.py" init camera-probe --character "试机位" --scope head body

"$BLENDER" --background --factory-startup --disable-autoexec character.blend \
  --python-exit-code 1 --python "$S/scripts/render_views.py" -- camera-probe \
  --scope head --center 0 0 1.58 --span 0.42 --size 384 --ids H01-2 H04-1 H04-2 H06-3

"$BLENDER" --background --factory-startup --disable-autoexec character.blend \
  --python-exit-code 1 --python "$S/scripts/render_views.py" -- camera-probe \
  --scope body --center 0 0 0.91 --span 2.12 --size 512 --all
```

- 用 `--ids` 选择核对表里的独立格号，或 `--all` 跑该组所有机位。默认 `--mode clay` 使用 CPU Cycles、灰色覆盖材质和统一灯光，写入 `clay/`。细薄透明发片、贴图眼睛或描边壳会被灰模实体化，须分层看。可用 `--hide 'Coat*' 'Torso' 'Outline*'` 按场景对象名临时隐藏，仅在本次进程有效。连体网格需另做隔离副本。底视单独检查遮挡，保留完整颈部版和去躯干版。
- `--mode scene` 沿用工程材质、灯光与渲染器，写入 `render/`。先确认费用、渲染时间和输出节点，尤其是合成器另写文件的情况。最终程序有着色、蒙皮或相机差异时，将程序截图放在正式对照目录，Blender 预览单列。每张图配套 `.camera.json` 记录镜头和隐藏项。禁止覆盖已有帧，重做用新版本。
- `--frame` 可指定已烘焙的帧。转台不会自动跟踪已经转动的头部，不会替代真实表情和惯性。动作帧要保留镜头投影、焦距或正交宽度、画幅、头骨和颈骨变换、视线、表情值、动作时间及预热历史。统一仿真初态，依次回放至目标时刻，不能直接跳进弹簧中段。
- 重跑 `views.py check` 查看本地对照页。相机参数正确仅说明几何条件可复现。还要检查每帧非空、主体未截断、左右方向、真实可见的层次和剪影。
