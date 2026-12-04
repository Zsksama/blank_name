# LICENSES · 第三方素材登记

> 依据：`策划agent原始修改区/07-素材与授权.md` 第四、五节。
> 规则：**下载那一刻就登记**，不要等提交前补。CC0 也要登记来源与许可证明。
> 原始素材放 `LICENSES/<许可>/`，修改后的素材另存，不要覆盖原件。

## 一、素材登记表

| 素材名称 | 作者 | 来源网址 | 许可证 | 下载日期 | 是否修改 | 修改内容 | 许可文件 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 出怪海螺 `Assets/Audio/SFX/enemy_spawn.ogg` | 待项目组确认 | 策划配套文件 `音效音乐/enemy_spawn.ogg`，文件元数据标注使用 LMMS | 待项目组确认 | 2026-11-27 | 否 | 原文件复制至项目资源目录 | 待补录 |
| 节日事件音效 `Assets/Audio/SFX/ui_management_festival.ogg` | Freesound 作者待主策划补录 | 策划交付 `美术任务＆素材/素材/节日事件音效.ogg`（Freesound 来源，原链接待补录） | 待主策划补录 | 2026-12-04 | 否 | 原文件复制接入，游戏内以 −13.0 dB 轻柔播放 | 待补录 |
| 铸造音效 `Assets/Audio/SFX/ui_management_forge.ogg` | Freesound 作者待主策划补录 | 策划交付 `美术任务＆素材/素材/铸造音效.ogg`（Freesound 来源，原链接待补录） | 待主策划补录 | 2026-12-04 | 否 | 原文件无损复制接入，因原录电平偏轻（RMS −36.5 dBFS），游戏内以 −3.5 dB 轻柔播放（有效 RMS 约 −41 dBFS，绝不盖过 BGM） | 待补录 |
| Godot 4.7.2 运行时 | Godot Engine contributors | [Godot Engine](https://godotengine.org/license/) | MIT 及运行时随附的第三方许可 | 2026-12-03 | 否 | 使用官方 Windows 导出模板 | Windows 压缩包 `LICENSES` 目录内的 Godot 声明 |
| Godot 默认字体及字体回退 | 见 Godot 随附版权声明 | [Godot Engine](https://godotengine.org/license/) | 见 Godot 随附版权声明 | — | 否 | 正文使用引擎默认主题。标题优先用系统已安装的字体，发行包不附同名字体文件 | Windows 压缩包 `LICENSES` 目录内的 Godot 声明 |

出怪海螺的作者和可再分发许可仍待补录，第三方资产占比待这条及其余交付素材由项目组核齐后统计。

## 二、本项目自产内容

| 内容 | 产出方 | 说明 |
| --- | --- | --- |
| 占位色块贴图（T-002/T-003 用） | 程序自产 | 临时占位，正式美术到位后替换 |
| 全部游戏脚本与场景 | 程序 | 本次比赛期间原创 |
| 沿海堡完整态 `Assets/Art/Environment/fort_coastal_intact.png` | 美术组交付 | 源图为 `美术任务＆素材/素材/堡.png`，在 Godot 中裁取左侧 112×360 |
| 白天天空 `Assets/Art/Environment/sky_day.png` | 美术组交付 | 源图为 `美术任务＆素材/素材/白天天空2.png`，按地平线裁切 |
| 空仓音效 `Assets/Audio/SFX/empty_ammo.wav` | 程序合成 | 早期短促金属空击占位音（现已由 `player_ammo_empty.ogg` 替换接入） |
| 全套战斗/接舷/界面/环境音效 `Assets/Audio/SFX/*.ogg`（81 份程序合成） | 程序合成 | 本次比赛期间使用 Python（NumPy + SciPy + SoundFile）物理建模与 DSP 合成的 44.1 kHz 立体声 OGG Vorbis 原创音效，覆盖玩家炮击与装填、命中与沉没、敌船箭铳破帆与撤退、堡炮垮档与破堡、接舷战鼓呐喊与 QTE、海浪/风/暴雨无缝循环、界面/经营/铸造落锤“叮”与鸣金胜败终局（第六轮移除 `boarding_rally_horn.ogg`、新增 `ui_forge_ding.ogg`，`boarding_win.ogg` 改为 AI 群体欢呼），无第三方素材 |
| 战斗、首领战与经营背景音乐 `Assets/Audio/BGM/bgm_battle.ogg`、`bgm_boss.ogg`、`bgm_management.ogg` | 程序合成 | 本次比赛期间使用 Python DSP（Karplus-Strong 弹拨、箫笛/唢呐泛音、战鼓与铜锣模型）原创合成的五声音阶无缝循环 44.1 kHz 立体声 OGG Vorbis 曲目 |
| 经营界面 `Assets/Art/UI/Management/` | 美术组交付 | `美术任务＆素材/素材/ui` 的框图、日历，以及 `美术任务＆素材/素材` 的三档灯火 `denghuo.png`（192×64，每帧 64×64）、材料、弹药图标、司南底与勺和四帧锤子 |
| 主角船船身和木桨 | 美术组交付 | `美术任务＆素材/素材/主角船` 的 `zhujuechuan.png` 和 `chuanjiang.png`。后者以 `player_oar.png` 接入 |
| 重船与敌船损伤、移动特效 | 美术组交付 | 源图位于 `美术任务＆素材/素材/敌船/`。重船沿用原创像素稿，交付版对齐水线并内收边缘。游戏接入使用交付的 PNG |
| 接舷战人物剪影 `Assets/Art/Effects/boarding_militia.png`、`boarding_wokou.png` | 程序自产（Python PIL） | 依据《永昌堡》《纪效新书》《筹海图编》及《倭寇图卷》史料原创绘制的 64×48 双角色双帧像素剪影精灵表（我方永昌堡乡兵：斗笠+藤牌腰刀、巾帻+长枪；敌方倭寇：月代头+双手长倭刀、额带乱发+双弯刀），无第三方素材 |

## 三、AI 生成内容

> 用了 AI 生成的图/音/文，都要在这里记：工具、用途、生成内容、人工修改。
> 最终需并入提交材料《AI 使用与素材声明》。

| 工具 | 用途 | 生成内容 | 人工修改 |
| --- | --- | --- | --- |
| OpenAI ImageGen | 经营场景剧情背景 | `Assets/Art/UI/management_harbor.png`，参考纸墨木刻风格生成的沿海港口插画 | 使用生成原图，Godot 按视口比例裁切显示 |
| OpenAI ImageGen | 早期敌船共用船图 | `Assets/Art/Characters/ship_enemy_shared.png`，以现有船图为参考重画朝向、轮廓和甲板布局 | 清理轮廓外低透明度像素并缩放至 270×180，曾用于按船型染色的原型 |
| OpenAI ImageGen | 火力船 1、火力船 2、首领船底稿 | 以主角船和敌船原型为参考，生成的底稿用于 `Assets/Art/Characters/Enemy/` 下的敌船素材 | 美术组透明去底、对齐像素网格、量化色盘并逐像素修整。快船和普通船沿用火力船舰体底模，手工去武器、改舷墙、换船首和帆 |
| Codex、Godot Image | 主角船帆与划桨 | 基于美术组船身绘制 `Assets/Art/Characters/player_ship_sails.png`，包含完整、破损、毁坏三态。使用美术组木桨制作划水循环 | — |
| OpenAI ImageGen | 沿海堡的破损、破坏、门毁三态 | `Assets/Art/Environment/fort_coastal_damaged.png`、`fort_coastal_broken.png`、`fort_coastal_open.png`，由美术组的堡图派生裂纹、坍塌和透明水门，门毁图沿用破坏态墙面 | 在 Godot 中裁取左侧 296×941，并与完整态统一显示范围 |
| OpenAI ImageGen | 沿海堡的早期炮位原型 | `Assets/Art/Environment/fort_cannon_embrasure.png`，参考原堡图的石材颜色与视角绘制石砌矩形炮孔 | 试做时截取炮管和炮孔供场景联调 |
| Gemini ImageGen | 经营五段重绘插图（M5） | `Assets/Art/UI/Management/Stages/stage_story.png`、`stage_regular.png`、`stage_repair.png`、`stage_forge.png`、`stage_upgrade.png`，按剧情/经营/修理/铸造/升级五段分别绘制的纸墨像素风永昌堡港口插图 | 统一裁切至 3:1（1200×400）并按经营阶段切换接入 |
| Gemini ImageGen | 敌船漂浮残骸贴图（M4） | `Assets/Art/Effects/wreck_planks.png`、`wreck_sail.png`、`wreck_hull_piece.png`，与敌船像素画风统一的木板、断帆与碎船体残骸 | 透明去底、边缘去紫边、像素量化至 52px 宽并接入随浪漂浮逻辑 |
| Gemini ImageGen | 海浪拍打堡底 4 帧浪花（M3） | `Assets/Art/Effects/fort_wave_crash.png`，四帧（涌起/拍击/浪花飞溅/回落）海岸拍岸浪花序列帧 | 透明去底、边缘羽化、拼装为 256×64 四帧精灵表并由 `FortSurf` 随天气与波浪同步驱动 |
| Gemini ImageGen | 早期城头灯火三档像素灯笼（已由美术交付版替换） | 早期版本 `Assets/Art/UI/Management/denghuo.png`（96×48） | 第六轮已替换为美术组交付的 `美术任务＆素材/素材/denghuo.png`（192×64），旧版 AI 灯笼不再入包 |
| Gemini TTS (`gemini-3.8-flash-tts`) | 接舷战胜利群体欢呼声 | `Assets/Audio/SFX/boarding_win.ogg`，4 组豪迈男声欢呼干声 | Python DSP 将 4 组人声按船员编组错位变调混音，叠加轻微露天海风底噪与甲板反射，导出 44.1 kHz 立体声 OGG Vorbis |
| Python PIL（基于 `视觉参考图/战斗场景堡ai设计图.png`） | 沿海堡四态重绘、水门开关分层与堡-海连接处（M1/M2） | `Assets/Art/Environment/fort_coastal_intact.png`、`fort_coastal_damaged.png`、`fort_coastal_broken.png`、`fort_coastal_open.png` 及水门开关动画分层 `fort_gate_cutout.png`、`fort_gate_door.png`、`fort_gate_far_jamb.png`、`fort_gate_canal.png` | 对齐五航道炮位与水门受击轮廓、重绘偏右约 80° 内嵌石拱水门与 3 号敌台前景遮挡、拆分升降木闸门与远侧石柱分层实现穿门遮挡、并添加潮间带条石护基与破损/焚毁/门毁三态 |

| Codex | 程序开发与发版整理 | 12 月 3 日的自动存档、菜单、战斗与经营交互、回归测试和发行说明 | 依据策划任务卡修改并在 Godot 中验收。配音试听未进发行包 |

## 四、游戏内署名（主菜单「制作人员 / Credits」页）

> 逐条抄第一部分里许可为 CC BY / CC BY-SA 的素材；CC0 可只写来源。
> 结构见 `07-素材与授权.md` 第四节，本条待 HUD/主菜单（美06）落地后实现。
