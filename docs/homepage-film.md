# 健身计数器官网短片

官网首页的短片包含 watchOS 训练计数、iPhone 实时训练与心率，以及训练结束后的 iPhone「记录」和「趋势」。这些页面的布局、文案、图标、图表或标签栏有可见变化时，交付改版时一并刷新短片中对应的画面。

## 素材和剪辑

2026-12-21 训练日记更新。用 GymCount Records Large 模拟器的 Journal21 隔离包和同一批演示数据重录深色记录、趋势和标签切换。从 24 fps 录屏取第 393–448、456–502 和 508–563 帧，重新合成 220 帧片尾。保留 companion-1.2.5 的前 191 帧与原音轨。411 帧本地预览在 `evidence/record-journal/Film/GymCount-Journal.mp4`，未部署。

2026-12-21 跟练表情与视线更新。用 GymCount Records Large 模拟器的 Training125QA 隔离包重录星澜弯举，使用模拟次数和心率。24 fps 取第 203–215 帧和第 221–238 帧。保留记录、趋势及原音轨，411 帧本地预览在 `evidence/companion-1.2.5/Film/GymCount-Xinglan.mp4`，未部署。

2026-12-21 双角色关节和握持更新。用 GymCount Records Large 模拟器的 MotionQA 隔离包重录实时弯举，次数和心率使用模拟数据。24 fps 取 203–215、221–238 帧，保留记录、趋势和原音轨。本地 411 帧预览在 `evidence/companion-1.2.4/Film/GymCount-Xinglan.mp4`，未部署。同目录上一级的 `Compare.mp4` 对比构建 155 与新版的默认训练视角和局部特写，`App.mp4` 并排展示两位角色从训练到休息再开练的模拟器画面，省略中间约 54 秒的休息。

2026-12-20 双角色发梢、服装和饰品动态更新。用 GymCount Records Large 上的 FlexQA 隔离包重录星澜实时弯举，使用模拟次数和心率。24 fps 取第 204–216 帧与第 229–246 帧，保留原记录、趋势画面和音轨。本地 411 帧预览在 `evidence/duo-flex/Film/GymCount-Xinglan.mp4`，未部署。另有 `evidence/duo-flex/App.mp4` 组间休息模拟器录屏、`Duo.mp4` 同机位对照和 `Detail.mp4` 半速特写。

2026-12-20 星澜后摆更新。用 GymCount Records Large 模拟器的 DrapeQA 隔离包重录实时训练，使用模拟弯举、次数和心率。24 fps 取 202–214 和 224–241 帧，保留记录、趋势和原音轨。本地 411 帧预览在 `evidence/xinglan-drape/Film/GymCount-Xinglan.mp4`，未部署。另有同机位离线对比 `evidence/xinglan-drape/Xinglan.mp4`。

2026-12-20 伴侣语音同步更新。复用 GymCount Records Large 模拟器的 SpeechQA 隔离包，模拟弯举、次数和心率，使用实际训练播放器驱动星澜嘴形。24 fps 取 203–215 和 224–241 帧，保留记录、趋势镜头与原音轨。本地预览在 `evidence/companion-1.2.2/Film/GymCount-Xinglan.mp4`，共 411 帧，未部署。

2026-12-16 伴侣性格与关系更新。复用 iPhone 17 模拟器和隔离包 `BondWristFace16`，模拟共同训练 15 天、实时动作、次数与心率。重录星澜说「这组也一起」的实时训练镜头。24 fps 取弯举 194–206 和 221–238 帧，记录、趋势镜头与原音轨保留。本地 411 帧预览在 `evidence/CompanionBond-20261216.dt8Qt3Ch/Film/GymCount-Xinglan.mp4`，未部署。

2026-12-16 伴侣 1.0 更新实时鼓励语。复用 iPhone 17 模拟器，使用隔离包 JourneyWristFace16 和模拟运动、次数、心率，24 fps 取弯举 207–219 与 235–252 帧。沿用上一版记录和趋势镜头及原音轨。411 帧本地预览在 `evidence/Journey-20261216.h8APDYy1/Film/GymCount-Xinglan.mp4`。没有部署到官网。

2026-12-16 两位伴侣腕表改为 watchOS 整场训练计数屏。用包名后缀 `WristFace16` 在原 GymCount Star 15 模拟器重录默认角色星澜，使用隔离演示数据。本地预览在 `evidence/Wrist-20261216.8CUP6bm5/Film/GymCount-Xinglan.mp4`。按 24 fps 取弯举 206–218、234–251 帧，记录页 425..<571，转场 701..<706、742..<754，趋势 844..<900、917..<967，保留音轨，共 411 帧。

2026-12-16 更新了两位伴侣的发束和布料动态。用包名后缀 `DuoMotion146` 在已有的 GymCount Star 15 模拟器重录默认角色星澜，训练数据和记录使用隔离演示样本。本地预览在 `evidence/Duo-20261216.QOSO4lxf/Film/GymCount-Xinglan.mp4`。按 24 fps 取弯举 222–234、250–267 帧，记录页 584..<730 帧，转场 864..<869、910..<922 帧，趋势页 1014..<1070、1089..<1139 帧。沿用上版音轨，导出 411 帧。

2026-12-16 修复哑铃跟练播报期间状态与重量显示后，重录了 iPhone 训练镜头。本地预览在 `evidence/weight-header-20261216.hOWeyiRB/Film/GymCount-Xinglan.mp4`。复用 iPhone 17 模拟器，用独立包名后缀 `Weight16hOWeyi` 和隔离演示数据，以 24 fps 取弯举第 208–220、235–252 帧。沿用上一版的记录、趋势和音轨，成片共 411 帧。复测时检查第 5 和第 6 次播报期间的训练状态、重量及单位。

2026-12-15 星澜低头时的脸型和贴颊发梢更新见 `evidence/xinglan-fit-20261215.iYumcO/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanFit15` 和隔离演示数据，保留原音轨。按 24 fps 取弯举第 226–238、254–271 帧，记录页取 336..<482 帧，记录转趋势取 609..<614 和 642..<654 帧，趋势页取 748..<804 和 823..<873 帧。上一级目录的 `Comparison.png` 对照参考图与两版实拍，`Contour.mp4` 为近景转头慢放。

2026-12-15 星澜脸颊到下巴的弧线更新见 `evidence/xinglan-arc-20261215.J7kRlq/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanArc15` 和隔离演示数据，保留原音轨。按 24 fps 取弯举第 203–215、231–248 帧，记录页取 490..<636 帧，记录转趋势取 778..<783 和 837..<849 帧，趋势页取 964..<1020 和 1047..<1097 帧。上一级目录的 `Jaw.png` 为同机位对照，`Contour.mp4` 为 1/3 速度的近景转头对照。

2026-12-15 星澜低头时的口周、鼻底和下颌更新见 `evidence/xinglan-lips-20261215.28fKLN/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanLip15` 和隔离演示数据，保留原音轨。按 24 fps 取弯举第 206–218、234–251 帧，记录页取 528..<674 帧，记录转趋势取 803..<808 和 840..<852 帧，趋势页取 949..<1005 和 1025..<1075 帧。上一级目录的 `Three.png` 为两组同角度原画与修改前后对照，`Compare.mp4` 为转头慢放。

2026-12-15 星澜低头时的下颌和脸颊调整见 `evidence/xinglan-jaw-20261215.HmYMCE/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanJaw15` 和隔离演示数据，保留原音轨。按 24 fps 取弯举第 321–333、348–365 帧，记录页取 515..<661 帧，记录转趋势取 762..<767 和 807..<819 帧，趋势页取 920..<976 和 992..<1042 帧。

2026-12-15 星澜低头和抬眼调整后的本地预览见 `evidence/xinglan-pitch-20261215.npMM9Z/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanPitch15` 和隔离演示数据，保留原音轨。新版训练页在底部显示本组次数和累计次数。按 24 fps 取弯举第 226–238、253–270 帧，记录页取 741..<887 帧，记录转趋势取 1037..<1042 和 1121..<1133 帧，趋势页取 1224..<1280 和 1299..<1349 帧。

2026-12-15 星澜头身比例和领口更新后的本地预览见 `evidence/xinglan-scale-20261215.DFf4Cm/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanScale15` 和隔离演示数据，保留原音轨。按 24 fps 取弯举第 244–256、269–286 帧，记录页取 618..<764 帧，记录转趋势取 902..<907 和 961..<973 帧，趋势页取 1071..<1127 和 1147..<1197 帧。此版使用调整模型前留存的训练页布局。

2026-12-15 星澜鼻尖、颊面及下巴调整后的本地预览见 `evidence/xinglan-portrait-20261215.EaJvlX/Film/GymCount-Xinglan.mp4`。在 iPhone 17 模拟器上以独立包名后缀 `XinglanPlanes15` 和演示数据录制，保留原音轨。按 24 fps 取弯举第 178–190、204–221 帧，记录页取 599..<745 帧，记录转趋势取 882..<887 和 936..<948 帧，趋势页取 1046..<1102 和 1124..<1174 帧。最后调整的斜侧下颌反光见上一级目录的 `Face.png`。

2026-12-15 星澜侧脸和下颌更新后的本地预览见 `evidence/xinglan-surface-20261215.cu0ewv/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、包名后缀 `XinglanPlane15` 和隔离演示数据录制，沿用原音轨。按 24 fps 取弯举第 213–225、239–256 帧，记录页取 465..<611 帧，记录转趋势取 742..<747 和 783..<795 帧，趋势页取 889..<945 和 967..<1017 帧。

2026-12-15 星澜微笑与颌下阴影调整后的本地短片见 `evidence/xinglan-form-20261215.uu5ppC/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanFace15` 和演示数据录制，沿用原音轨。按 24 fps 取弯举第 176–188、202–219 帧，记录页取 407..<553 帧，记录转趋势取 681..<686 和 724..<736 帧，趋势页取 828..<884 和 903..<953 帧。

2026-12-15 星澜脸型调整后的本地短片见 `evidence/xinglan-contours-20261215.SSE1SU/Film/GymCount-Xinglan.mp4`。在 iPhone 17 模拟器上用独立包名后缀 `XinglanRim15` 和演示数据录制，保留原音轨。按 24 fps 取弯举第 233–245、259–276 帧，记录页取 515..<661 帧，记录转趋势取 794..<799 和 841..<853 帧，趋势页取 944..<1000 和 1018..<1068 帧。短片中的记录页使用正面视角，后续修正远侧鬓发遮挡的转头角度见上一级目录的 `Overlap.png`。

2026-12-15 星澜下颌和唇形调整后的本地预览在 `evidence/xinglan-mandible-20261215.bAi1d9/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanChin15` 和演示数据重录，沿用原音轨。按 24 fps 取弯举第 221–233、246–263 帧，记录页取 368..<514 帧，记录转趋势取 652..<657 和 672..<684 帧，趋势页取 790..<846 和 864..<914 帧。上一级目录的 `Shape.png` 和 `Compare.mp4` 分别展示轮廓对照和转头过程。

2026-12-15 星澜眼睑、睫毛、斜侧笑容和下颌光影调整后的本地预览在 `evidence/xinglan-eyeline-20261215.l76fWe/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、包名后缀 `XinglanEye15` 和隔离演示数据重新录制，保留原音轨。按 24 fps 取弯举第 204–216、230–247 帧，记录页取 502..<648 帧，记录转趋势取 776..<781 和 810..<822 帧，趋势页取 923..<979 和 999..<1049 帧。上一级目录的 `Face.png` 对照原画和两次渲染，`Blink.png` 展示笑着眨眼时的眼尾变化。

2026-12-15 星澜侧面发束、耳廓和眼睛更新后的本地预览在 `evidence/xinglan-sidelocks-20261215.iZEEGO/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanLock15` 和演示记录重新录制，沿用原音轨。按 24 fps 取弯举第 216–228、242–259 帧，记录页取 325..<471 帧，记录转趋势取 599..<604 和 612..<624 帧，趋势页取 729..<785 和 802..<852 帧。上一级目录的 `ProfileStudy.png` 对照正侧面，`Xinglan.png` 同时展示正面和斜侧面。

2026-12-15 星澜嘴角、下颌、眼尾和耳边发束调整后的本地预览在 `evidence/xinglan-jawline-20261215.WBNIg0/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanShape15` 和演示数据重录，保留原音轨。按 24 fps 取弯举第 211–223、234–251 帧，记录页取 593..<739 帧，记录转趋势取 867..<872 和 903..<915 帧，趋势滚动与点按取 1006..<1062 和 1079..<1129 帧。上一级目录的 `Xinglan.png` 对照三张设定图，`Library.mp4` 展示近景动作，`Compare.mp4` 和 `Xinglan.html` 可对比前后版本。

2026-12-15 星澜斜侧面、眼睑和发束调整后的本地预览在 `evidence/xinglan-sweep-20261215/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanSweep15` 和演示数据重新录制，保留原音轨。按 24 fps 取弯举第 219–231、245–262 帧，记录页取 553..<699 帧，记录转趋势取 758..<763 和 805..<817 帧，趋势滚动与点按取 914..<970 和 986..<1036 帧。上一级目录的 `Xinglan.png` 对照三张原画，`Library.mp4` 展示近景动作，`Compare.mp4` 为转头对比，`Xinglan.html` 支持拖动查看。

2026-12-15 星澜侧脸、笑容和鬓发调整后的本地预览在 `evidence/xinglan-contours-20261215/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanContour15` 和演示数据重录，保留原音轨。按 24 fps 取弯举第 226–238、249–266 帧，记录转趋势取 548..<553 和 582..<594 帧，趋势滚动与点按取 694..<750 和 765..<815 帧。上一级目录内的 `Xinglan.png` 和 `Profile.png` 分别对照原画和侧脸轮廓，`Compare.mp4` 为转头对比，`Xinglan.html` 支持旋转和滑动对照。

2026-12-15 星澜对照概念图调整五官、发束和衣领后的本地短片在 `evidence/xinglan-reference-20261215/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器和独立包名后缀 `XinglanPortrait15` 录制演示训练与记录页，保留原音轨。按 24 fps 取弯举第 206–218、232–249 帧，记录页取 460..<606 帧，记录转趋势取 735..<740 和 781..<793 帧，趋势页取 889..<945 和 961..<1011 帧。上一级目录的 `Xinglan.png` 对照原画和前后两版模型，`Compare.mp4` 和 `Xinglan.html` 分别展示连续转头和逐角度预览。

2026-12-15 星澜斜侧脸和描边调整后的本地预览在 `evidence/xinglan-oblique-20261215/Film/GymCount-Xinglan.mp4`。用 iPhone 17 模拟器、独立包名后缀 `XinglanAngles15` 和演示数据重新录制，保留原音轨。按 24 fps 取弯举第 213–225、238–255 帧，记录转趋势取 868..<873 和 920..<932 帧，趋势页滚动和点按取 1028..<1084 和 1102..<1152 帧。上一级目录的 `Matched.png` 和 `NightCompare.png` 展示浅色及深色背景的侧脸变化，`Compare.mp4` 和 `Xinglan.html` 提供转头对比和交互预览。

2026-12-15 星澜鼻唇、下颌和耳饰调整后的本地预览在 `evidence/xinglan-arc-20261215/Film/GymCount-Xinglan.mp4`。使用 iPhone 17 模拟器、独立包名后缀 `XinglanArc15` 和演示数据重新录制。24 fps 弯举取第 193–205、219–236 帧，记录转趋势取 586..<591 和 617..<629 帧，趋势页滚动和点按取 706..<762 和 763..<813 帧，保留原音轨。上一级目录内的 `Profile.png`、`Side.png` 和 `Compare.mp4` 分别为侧脸对比、完整头颈预览和转头对比，`Xinglan.html` 支持拖动查看。

2026-12-15 星澜面部曲面和光影调整后的本地预览在 `evidence/xinglan-relief-20261215/Film/GymCount-Xinglan.mp4`。在 iPhone 17 模拟器使用独立包名后缀 `XinglanRelief15` 和演示数据重新录制。24 fps 弯举取第 210–222、236–253 帧，记录转趋势取 785..<790 和 836..<848 帧，保留原音轨。上一级目录内的 `Volume.png` 和 `Compare.mp4` 分别为面部特写与转头对比，`Xinglan.html` 支持拖动查看左右两侧。

2026-12-15 星澜侧脸、鬓发和耳饰调整后的本地预览在 `evidence/xinglan-jawline-20261215/Film/GymCount-Xinglan.mp4`。在 iPhone 17 模拟器使用独立包名后缀 `XinglanJaw15` 和演示数据重新录制。24 fps 弯举取第 214–226、240–257 帧，记录转趋势取 845..<850 和 894..<906 帧，保留原音轨。上一级目录内的 `Side.png` 和 `Compare.mp4` 分别为平视、低头对照图和动态对比，`Xinglan.html` 可拖动查看双侧。

2026-12-15 星澜头颈、衣领和转体动作更新后的本地短片在 `evidence/xinglan-neck-20261215/Film/GymCount-Xinglan.mp4`。在 iPhone 17 模拟器用独立包名后缀 `XinglanNeck15` 和演示数据重录训练卡片与记录页。24 fps 弯举取第 203–215、229–246 帧，记录转趋势取 762..<767 和 802..<814 帧，保留原音轨。上一级目录内的 `Compare.mp4` 为新旧头颈动态对比，`Xinglan.html` 可旋转查看自然、低头和转体姿势。

2026-12-15 星澜眼睑、鼻唇、头发和颈部光影更新后的本地短片在 `evidence/xinglan-lustre-20261215/Film/GymCount-Xinglan.mp4`。独立模拟器包名后缀为 `XinglanLustre15`，在 iPhone 17 模拟器以同一批演示数据录制。24 fps 弯举取第 204–216、230–247 帧，记录转趋势取 781..<786 和 822..<834 帧，保留原音轨。上一级目录内的 `Xinglan.html` 提供 360° 新旧对照，`Compare.mp4` 为转头对照，`Expressions.mp4` 为三视角表情演示。

2026-12-15 星澜鼻尖、唇形和下颌更新后的本地短片在 `evidence/xinglan-silhouette-20261215/Film/GymCount-Xinglan.mp4`，已同步训练卡片和记录页。沿用下方隔离流程，包名后缀为 `XinglanSilhouette15`。在 iPhone 17 模拟器用演示数据录制弯举，按 24 fps 取第 207–219、233–250 帧。记录转趋势取 910..<915 和 959..<971 帧，剪去中间的加载等待，保留原版音轨。同目录上一级的 `Profile.mp4` 和 `Compare.mp4` 分别为侧面开合口和左右转头的 60 fps 对比，`Xinglan.html` 支持离线拖动和局部放大，默认显示 90° 侧脸。

2026-12-15 星澜 3D 版的本地预览在 `evidence/companion-20261215-star/Film/GymCount-Xinglan.mp4`。手机卡片和记录页使用新版星澜，栗栗仍为默认选项。沿用下方的隔离工程流程，包名后缀为 `StarGallery15`。在 iPhone 17 模拟器用 `seed-curl.py` 提供弯举进度、次数和心率，24 fps 录屏取第 193–205 和 215–232 帧。用 `seed.py`、`Capture.swift` 和 `extract.py` 重录记录和趋势，切换区间为 586..<611。执行 `counted-opening.py` 和 `compose.sh` 输出 411 帧本地预览。旁边的 `Xinglan-Metal.mp4` 是独立渲染的十项跟练与表情检查。

2026-12-14 可选健身伴侣「星澜」预览保存在 `evidence/companion-20261214-star/Film/GymCount-Xinglan.mp4`。在独立模拟器工程用启动参数 `-training.companion.character xinglan` 选择星澜。沿用下方的 `seed.py`、`Capture.swift` 和 `extract.py` 流程刷新记录和趋势，用 `seed-curl.py` 提供模拟弯举和心率。此次 24 fps 录屏分别取第 189–201 和 209–226 帧，依次运行 `counted-opening.py` 和 `compose.sh`。栗栗仍是默认伙伴，两个预览使用同一版音轨。

2026-12-14 栗栗表情和手势的本地预览在 `evidence/companion-20261214-face-hand/Film/GymCount-Lili.mp4`。使用 140 版与新版角色的独立模拟器工程，通过 `seed.py`、`Capture.swift` 和 `extract.py` 重新录制记录、趋势和切换过程。记录段从书写开始，保留第一次抬眼。仅在临时工程运行 `seed-curl.py`，用 `--lili-film` 启动模拟弯举、次数和心率，按 `capture-frame.txt` 从 `curl.mov` 提取 31 帧。运行 `counted-opening.py` 和 `compose.sh`，保留晨光周历版音轨。画面为 24 fps、411 帧，手机次数与字幕在第 129 帧（从 0 起算）切换至 6。

2026-12-14 晨光周历的本地预览保存在仓库的 `evidence/ui-concepts/ios-records-20261214/studio/Film/`。在独立模拟器容器用 `seed.py` 写入演示记录，运行 `Capture.swift` 录制记录与趋势页。用 `extract.py` 提取原生界面和过渡，再运行 `ending.py`。栗栗的书写动作只播放一次。将 138 版 `GymCount-Portrait.mp4` 开场 191 帧与新的 `picture-pair.mp4` 片尾 220 帧拼接，保留原音轨，得到 `GymCount-RecordWeek.mp4`。预览和录屏仅保存在本机。

制作目录位于外置盘的 `/Volumes/江波龙/GymCount-Store-Voice-1.1.8/homepage-film/`。动作原片、分屏和海报版主片在 `three-movements/native-wide/`。片尾可复用的工程在 `ending-review/`。

- 弯举、卧推、深蹲和手表特写使用本地双节点 MiniMax H3 生成的 1920 × 832 原片。保留各镜头的任务、提示词、种子、参考图和原始视频。场景或表演变动才重新生成运动员镜头。
- watchOS 画面和实时训练画面的输入在制作目录的上一级，分别是 `zh-Hans-watch-native.png` 和 `zh-Hans-iphone-native.png`。这些页面改版时，先从新版本重新拍摄，再按新布局核对数字位置、波形区域、设备透视和逐帧跳数，用 `ending-review/source/poster-cut.py` 重出前段。
- 海报版采用三分屏、B 版《Ghost》和清脆女声。报数应对齐表盘的五、手机的六，随后是「加油，保持节奏」。人声原始录音、音乐和合成参数位于片尾工程的 `source/` 与 `score.py`。
- 片尾的人物表演、玻璃四角跟踪和真实 App 页面是独立素材。只更新页面时，沿用拿手机原片和轨迹。

## 独立短片《练后看记录》

练完拿起手机回看记录和趋势是独立短片，时间线从新拍的训练后场景开始。维护入口在制作目录的 `standalone-review/`。新场景、任务参数和几何轨迹分别为 `after-session.mp4`、生成任务 JSON 和 `track.json`。先按下节步骤更新共享的 `ending-review/records.png`、`trends.png` 和 `switch.mp4`，再在 `standalone-review/` 执行 `"$FILM_PYTHON" compose.py`。屏幕扫光、抬起时的透视和金色拖影在 `glass_lift.py` 中随屏幕四角运动。记录和趋势并排居中后一起左移，右侧的官方图标、应用名和「每一次，都算数。」由 `brand_end.py` 合成。当前预览输出为 `健身计数器-练后看记录-双页品牌版.mp4`。

## 更新记录与趋势

1. 在 Mac 启动一台 iPhone 模拟器。确认 GymCount 检出到目标提交，设置 `FILM_PYTHON` 为装有 NumPy、OpenCV 和 Pillow 的 Python。
2. 在 `ending-review/` 运行 `./refresh-pages.sh 模拟器UDID`。脚本从当前 Git 提交创建临时预览副本，安装独立包，写入按当天生成的演示记录，并从实际 App 拍摄简体中文深色界面。产物为 `records.png`、`trends.png`、真实标签切换录屏 `switch.mp4` 以及 `capture-revision.txt`。
3. 运行 `"$FILM_PYTHON" compose-ending.py`，将页面贴回现有原片并重混整段配乐。换拿手机的镜头时，重新标注 `anchors.json`，运行 `track.py` 后再合成。
4. 检查手指和屏幕边缘、记录与趋势的顺序、列表和图表是否为同一组演示数据，以及网站宽屏和手机上的可读性。
5. 官网完整版使用 `full-brand/counted-opening.py` 给弯举与卧推第一次到顶的手腕添加漫画「+1」。两处「+1」同步使用 watchOS 运行时的 `3rdParty_DirectionUp_Haptic.caf`，对应手表计数的 `WKInterfaceDevice.play(.directionUp)`，用 `score-counted.py 17.125` 混音。卧推顶点留 11 帧定格，后续声音同步后移。用 `counted.ffconcat` 依次拼合 191 帧开场和 220 帧双页品牌片尾，配上 `score-counted.m4a`，导出 `官网完整版-首次数反馈.mp4`。发布前核对两个计数点及片尾品牌同框，再更新网站视频及封面。

训练页顶部字幕随实际播报切换。手机特写使用独立模拟器训练页的 5 次和 6 次截图（`full-brand/caption-{5,6}.png`），由 `caption_phone.py` 将原生标题区与动态波形一起贴回手机。片尾先按内屏四角贴图，再把实拍画面和四角坐标同时转正，浮出动画沿校正后的四角起步。官网采用全屏背景视频，标题与下载按钮覆盖左侧。动作海报字在片内底部向中央收拢，「加油，保持节奏」排在右半幅；预览时用实际首页核对裁切与按钮遮挡。

实时心率版制作与预览位于同级 `live-heart-preview/`。手机特写使用原生界面的 `heart-5.png` 和 `heart-6.png`，心率为模拟样本。运行本目录的 `counted-opening.py`，再用 `counted.ffconcat` 和原版 `score-counted.m4a` 合成。

动作动图版位于同级 `exercise-motion-preview/`。实时训练、记录与趋势的动作图取自 iPhone 模拟器录屏。运行 `counted-opening.py` 和 `ending.py` 后，按 `counted.ffconcat` 拼接并配上 `full-brand/score-counted.m4a`，可重建《动作动图版预览》。

月兔栗栗版位于同级 `moon-rabbit-preview/`。手机特写取自独立安装的 iPhone 模拟器训练页，动作、次数和心率用模拟数据驱动。按 `capture-frame.txt` 从录屏抽取 5 次和 6 次的连续画面，跳过数字过渡帧。原片的 `k=118` 对应卧推定格后的成片帧号 129（从 0 起算），手机数字和字幕在此同步切到 6 次。运行 `counted-opening.py` 后，按 `counted.ffconcat` 拼接原有记录与趋势片尾，配上 `full-brand/score-counted.m4a`，导出 `官网短片-月兔栗栗.mp4`。

独立表情和耳朵动作的版本在同级 `moon-rabbit-live/`。使用 `rabbitHD.mov` 中带有抬头、视线变化和计数回应的连续帧，截取区间见该目录的 `capture-frame.txt`。沿用上述拼接和混音流程，输出 `官网短片-灵动栗栗.mp4`。

头部回正和动作平滑处理后的预览位于同级 `moon-rabbit-smooth/`。手机训练页使用新版 `rabbitHD.mov` 的模拟器实录，按 `capture-frame.txt` 以 24 fps 取第 128–140 帧和第 147–164 帧。用相同流程合成 `官网短片-栗栗新版.mp4`，第 129 帧的手机计数与字幕同时切到 6 次。

人形栗栗版位于同级 `training-partner/`。训练页取自独立安装的 iPhone 模拟器，使用模拟的弯举进度、次数和心率。按 `capture-frame.txt` 从 `partnerHD.mov` 以 24 fps 取第 142–154 帧和第 162–179 帧，沿用上述流程合成 `官网短片-人形栗栗.mp4`。成片第 129 帧的手机计数和字幕同步变为 6 次。

高马尾栗栗版（131）位于同级 `lili-ponytail-131/`。独立安装的模拟器副本使用正式训练页和本地图集，弯举进度、次数和心率为模拟数据。按 `capture-frame.txt` 从 `ponytail131.mov` 以 24 fps 选取第 133–145 帧和第 153–170 帧，合成 `官网短片-高马尾栗栗.mp4`。成片共 411 帧，第 129 帧手机和字幕同步变为 6 次。

132 版位于同级 `lili-ponytail-132/`。沿用弯举镜头，使用 132 版训练页的原生录屏和模拟计数、心率。按 `capture-frame.txt` 从 `ponytail132.mov` 以 24 fps 选取第 133–145 帧和第 152–169 帧。重新合成后共 411 帧，手机和字幕在第 129 帧同步切换到 6 次。卷腹和俄罗斯转体的手动计数画面单独保存在该版本的本地测试凭证目录 `native-preview/`。

实时 3D 栗栗版位于同级 `lili-live-3d/`。使用独立安装的 iPhone 模拟器副本录制原生 Metal 训练卡片，弯举进度、次数和心率均为模拟数据。按 `capture-frame.txt` 从 `orbitCurl.mov` 以 24 fps 选取第 150–162 帧和第 169–186 帧。沿用原剪辑和音轨合成 `官网短片-3D栗栗.mp4`。成片共 411 帧，第 129 帧手机和字幕同步切换到 6 次。

发带栗栗版位于同级 `lili-ribbon-3d/`。换模型后，用 `scripts/render-companion-poster.swift` 重新渲染训练页加载时的静态首帧。短片使用独立模拟器录制的深色训练页，弯举进度、次数和心率来自模拟数据。按 `capture-frame.txt` 从 `ribbonCurlDark.mov` 以 24 fps 取第 171–183 帧和第 192–209 帧。沿用 `counted-opening.py`、`counted.ffconcat` 和原音轨重建 `官网短片-发带栗栗.mp4`，共 411 帧。手机计数和字幕在第 129 帧同步变为 6 次。

薄荷栗栗版位于同级 `lili-mint-3d/`。短发和丸子头使用独立关节，表情资源为 `CompanionStudio-expressions`。改完模型或表情后，先运行 `scripts/verify-companion-3d.swift` 检查关节和取景，再用 `scripts/render-companion-poster.swift` 更新首帧。短片取自独立模拟器的深色训练页，使用模拟弯举、计数和心率。按 `capture-frame.txt` 从 `mintCurl.mov` 以 24 fps 取第 190–202 帧和第 210–227 帧。沿用上版合成步骤制作 `官网短片-薄荷栗栗.mp4`，共 411 帧，手机和字幕同步在第 129 帧切到 6 次。

灵动栗栗 3D 版位于同级 `lili-motion-3d/`。运行 `scripts/verify-companion-3d.swift` 复测连续动作、握持、脚底位置和旋转取景，用 `scripts/render-companion-poster.swift` 更新加载首帧。独立模拟器录制的 `motionCurl.mov` 使用模拟弯举进度、次数和心率。按 `capture-frame.txt` 以 24 fps 取第 160–172 帧和第 181–198 帧，沿用原合成步骤。目录中的 `picture-pair.mp4` 来自 134 版的 `film-preview/`，保留训练记录与肌肉趋势画面。`官网短片-灵动栗栗.mp4` 共 411 帧，手机计数与字幕在第 129 帧同步切到 6 次。
