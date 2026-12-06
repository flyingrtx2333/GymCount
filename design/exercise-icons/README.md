# GymCount 动作线条图标库

43 个独立 SVG：40 个常见训练动作和 3 个采集类别。沿用已选定的 imagegen 人体线稿风格，使用自然人体比例、短颈、圆润关节和真实器械轮廓；卧推采用屈肘姿态，弯举为单手。

## 覆盖范围

| 分类 | 数量 | 动作 |
| --- | --- | --- |
| 杠铃 | 12 | 深蹲、卧推、硬拉、前蹲、罗马尼亚硬拉、相扑硬拉、俯身划船、肩上推举、弓步蹲、臀推、弯举、仰卧臂屈伸 |
| 哑铃 | 10 | 单手弯举、卧推、上斜卧推、飞鸟、肩推、侧平举、前平举、单臂划船、锤式弯举、过顶臂屈伸 |
| 器械与绳索 | 9 | 高位下拉、坐姿绳索划船、夹胸、三头下压、弯举、面拉、腿举、坐姿腿屈伸、俯卧腿弯举 |
| 自重与壶铃 | 9 | 引体向上、俯卧撑、双杠臂屈伸、保加利亚分腿蹲、高脚杯深蹲、壶铃摆动、站姿提踵、平板支撑、仰卧起坐 |
| 采集类别 | 3 | 静止、走动、其他非训练 |

## 文件与使用

- `svg/{id}.svg`：透明背景、64 × 64 viewBox、使用 currentColor 的独立矢量文件。内部全部为贝塞尔路径，不包含 PNG、base64 或外链。线条已展开为闭合轮廓，路径孔洞保持透明；放大不会依赖原始图片分辨率。改变线宽需要编辑轮廓节点，而不是修改 stroke-width。
- `catalog.json`：稳定动作 ID、中文名、分组、资源名以及来源线稿和裁切区域。已有 ID 沿用接口名称。
- `index.html`：离线目录，支持按器械筛选、中文或 ID 搜索、深浅主题、26/32/48 px 预览及单个/整套下载。
- `sprite.svg`：网页 symbol 合集，按 `exercise-{id}` 引用。标识图配合可访问动作名称使用。
- `gymcount-exercise-icons.zip`：完整 SVG、目录、sprite 和离线预览的便携包。
- `overview*.svg`：整套及分类设计总览；`strength-detail.svg`：原有四个训练动作的放大图。
- `concepts/`：已选线稿、四组新增动作的 imagegen 原稿和完整提示词。既有的彩色及旧版设计稿仍保留供追溯。
- `validation/`：规范化的源轮廓和转换报告。验证结果及渲染预览位于项目忽略目录 `build/ExerciseIcons/`。

建议列表图标为 32–48 px，动作详情为 96 px 或以上。26 px 仅作为辅助标识，始终配合动作名称；复杂器械图在较大尺寸下细节更清楚。

```html
<svg width="48" height="48" aria-hidden="true">
  <use href="/icons/exercises/sprite.svg#exercise-single_arm_row"></use>
</svg>
<span>单臂哑铃划船</span>
```

iPhone 和 Apple Watch 共用 `native-poses/{id}.png` 中的 40 张透明底肌群插画。每个动作单独取景，用红色标出主要发力位置。新增插画后运行 `python3 scripts/build-exercise-icons.py --native-only` 同步两端资源。静止、走动和其他非训练使用灰色 SVG。网页下载包提供原有轮廓矢量图。

## 维护与复现

1. 以 `concepts/imagegen-exercises-line-v1.png` 为风格参考生成新动作。每个动作选择能够清楚区分的姿态；人体关节和器械不得粘连。原始图片不作为运行时依赖。
2. 将新增动作的稳定 ID、中文名及原稿登记到 `concepts/expansion-manifest.json`；新增大量动作时用独立分组原稿，不变更已有 ID。转换脚本当前处理 1254 × 1254 的九宫格，已选七个动作使用明确的无标签裁切区域。
3. 安装 Pillow 和 potrace，然后运行 `scripts/vectorize-exercise-icons.py`。脚本沿空白间隔分离图形，统一留白后输出 SVG 路径。转换配置是确定的，不会重新调用 imagegen。
4. 运行 `python3 scripts/build-exercise-icons.py`，同步 Watch/iPhone 资源并生成目录、sprite、总览和 ZIP。
5. 安装 CairoSVG 后运行 `scripts/verify-exercise-icons.py`。检查无图片负载、透明性、独立图形、边界留白、转换前后轮廓一致性和 ZIP 完整性；再目视检查姿态及深浅主题/小尺寸。

当前转换脚本将 43 个的数量作为本轮完整性断言。扩展目录时同步更新数量断言和目录文案。

图标库已接入 Watch 主菜单、采集动作选择和 iPhone 训练预览。新增图标作为资源库提供，并不改变 App 现有动作菜单、计数算法或云端动作支持。2026-10-09 已随 iOS 与 Watch 1.1.3 (10) 发布到内部 TestFlight，Apple 状态为 VALID，现有 flyingrtx 测试组可安装；发布凭证见项目 CAPTURE-TESTFLIGHT.md。

## 动态动作图

40 个动作的真人示范链接与逐项检查要点在 [核对清单](motion/review.json)。37 个动态动作使用 `motion/keyframes/{id}.webp` 中的六个对齐关键姿势；每组六姿共享一个相机视角和画布，按起点、四个中间位、终点排列。导出器保留六个原姿势，补足过渡帧，再按相反次序播放回程。哑铃侧平举和哑铃弯举沿用四姿原画与关节旋转。平板支撑保持原姿势，仅有轻微呼吸起伏。iPhone 使用的 11 张（含历史杠铃推举）放在 `GymCount iOS/ExerciseAnimations/`，其余放在 `design/exercise-icons/motion/gifs/`。系统开启减弱动态效果时显示原来的静态图。

在仓库根目录运行 `uv run --with scipy --with numpy --with opencv-python-headless --with pillow python scripts/animate-exercise-icons.py` 可重建 GIF，并在 `build/exercise-motion/` 输出可单独打开的预览页与全套 ZIP。

侧平举采用略带俯视的机位。上臂从身体正侧面向前约 25° 抬起，肘微屈，接近肩高后放下。GIF 的最高位同时用于原生静态图标。重新出图后运行 `python3 scripts/build-exercise-icons.py --native-only` 同步静态资源。[Ebenezer Samuel 的真人示范](https://www.menshealth.com/fitness/a19531818/lateral-raise/) · [ACE 动作分解](https://www.acefitness.org/resources/everyone/exercise-library/26/lateral-raise/)
