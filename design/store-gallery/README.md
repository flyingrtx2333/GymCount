# GymCount 商店海报

基于构建 144 的 iPhone 竖版素材分简体中文、繁体中文、英文和韩文四组，各 8 张。打开成品目录里的 `index.html` 即可离线切换语言、查看原图、播放双端演示和下载海报。

## 编排与取材

1. 星澜做哑铃弯举，搭配训练中的次数、累计次数和心率。封面使用 App 的 Metal 渲染器和白天训练室背景。星澜的姿势为 `.curl`，动作进度 1，水平角 −0.44，俯仰角 −0.045，单位为弧度。
2. 沿用上一版的真人训练照片，将手机与手表画面换成同一组训练的第 5 次弯举。
3. 用侧平举训练界面展示支持跟练的 6 个哑铃动作。
4. 构建 144 的搭档选择页展示星澜和栗栗。后续版本的角色库已改为星澜和绯羽，制作新版海报时需要重拍此页。
5. 后四张依次展示单次动作时间轴、肌群分布、训练日历和训练记录。

训练界面来自隔离的 iPhone 和 Apple Watch 模拟器，使用演示数据。双端视频按计数变化对齐，供预览页演示，不用于评估真机同步延迟。视频不包含在商店截图 ZIP 内。

## 离线重建

素材位于 `inputs/`，包括角色渲染图、背景、原照片、各语言屏幕截图、图标和已合成的演示视频。在装有 Xcode 命令行工具和 Python 3 的 Mac 上，从项目根目录运行以下命令。输出目录须为空或尚未创建。

```sh
python3 design/store-gallery/render.py design/store-gallery/inputs build/store-gallery-144
open build/store-gallery-144/index.html
```

单独使用同批次素材源包时，在压缩包所在目录运行以下命令。

```sh
unzip GymCount-144-source.zip -d store-144
cd store-144
python3 render.py inputs preview
open preview/index.html
```

重新取景时请保留原始屏幕比例。在大小屏上检查侧平举的“5 公斤”和韩语弯举的“10 kg”，尤其注意报数出现和消失时，状态、数值与单位是否都留在角色背景上方。用带两位小数的重量、长动作名和辅助功能字号复查换行。

`Gallery.swift` 负责排版与渲染。`render.py` 生成 1320 × 2868 的 RGB PNG、缩略图、各语言压缩包、四语合包和 `sha256.json`。渲染过程不访问 App Store Connect。
