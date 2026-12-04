# 潮落灯明 · Tide Ebbs, Lamps Hold

**灯在，人就在。**

《潮落灯明》是以浙南海防史事与永昌堡为灵感的横版分道防守游戏。驾驶唬船在五条航道上支援堡炮，打坏敌船的帆或火器，在敌船贴近时接舷。七场海战之间有六次港口休整，可以补给、修船修堡、铸炮弹和升级。撑过最后一战时的灯火决定结局。

## 开始游戏

Windows 10/11 x64 玩家将发行 ZIP 全部解压到同一文件夹，双击 `TideEbbsLampsHold.exe`。开始战役时可选晏年、常年、警年或炼狱。已有自动存档时，可从主菜单继续到存档关卡开头。主菜单和战斗暂停菜单都有「退出游戏」。

从源码运行时，用 Godot 4.7.2 打开本目录的 `project.godot`，按 F5 进入主菜单。用干净的工程副本和同版本 Windows 导出模板，创建 `build` 目录后即可打包。

```powershell
godot --headless --editor --import --path .
godot --headless --path . --export-release "Windows x64" build/TideEbbsLampsHold.exe
```

## 操作

| 场景 | 操作 | 效果 |
| --- | --- | --- |
| 战斗 | A / D、W / S | 沿航道移动、上下换道 |
| 战斗 | 鼠标、左键 | 瞄准、开炮 |
| 战斗 | 1 / 2 / 3、Q | 切换实心弹、绳链弹、爆炸弹，切换单发与齐射 |
| 接舷 | 连按空格、长按 T | 压制敌船、强行脱身 |
| 对话 | 空格、Esc | 显示整句或翻页、跳过战前对话 |
| 战斗 | Esc | 暂停，可继续、调整设置、查看图鉴或结束本次游玩 |
| 经营 | 鼠标选择，铸造时按空格 | 领取补给、修理和升级，或在铸造判定区落锤 |
| 图鉴 | 鼠标、方向键、Esc | 查看词条和船型演示、返回入口 |

关前和港口结算后会自动保存。续关从该战的开局状态开始。破堡后可重打本关、消耗一次兜底次数继续，或放弃并观看失守结局。重打保留兜底次数。

## Dora SSR

Dora SSR 1.10.2 的 Windows OpenGL 版可从仓库根目录运行 `init.lua`。从源码启动前，先按上面的导入命令生成 Godot 资源缓存。也可以用下面的命令导出 `TideEbbsLampsHold.pck` 到仓库根目录，Dora 会优先运行该包。

```powershell
godot --headless --path . --export-pack "Windows x64" ../TideEbbsLampsHold.pck
```

[GodotNode 加载说明](https://dora-ssr.net/zh-Hans/docs/tutorial/Using%20Nodes/using-godot-node/) · [Dora SSR 1.10.2 下载](https://github.com/IppClub/Dora-SSR/releases/tag/v1.10.2)

## 源码和署名

工程原创代码采用 [AGPL-3.0](../LICENSE)，项目组有权授权的原创非代码资产采用 [CC BY 4.0](LICENSES/CC-BY-4.0.txt)。再使用资产时，请保留《潮落灯明》项目组及登记表所列作者的署名，注明许可并说明修改内容。Godot 和第三方资源依各自的许可。组件、字体、素材来源和 AI 辅助记录见 [素材与许可登记](LICENSES.md)。

## 调试

在 Godot 中选中 `Scenes/battle.tscn` 的根节点 `Battle`，勾选 `Debug Instant Win` 后运行。进入战斗后按数字小键盘的 `*`，可以走正常胜利结算。该开关默认关闭，发行构建禁用此快捷键。在调试构建里按 F8 可轮播战斗提示。

[升级说明表](升级说明表.md) · [开发记录](development.md)
