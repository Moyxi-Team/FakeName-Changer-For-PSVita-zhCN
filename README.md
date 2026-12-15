# 气泡改名助手 · 简体中文分支

> 本仓库是上游 [Eywa186/FakeName-Changer-For-PSVita](https://github.com/Eywa186/FakeName-Changer-For-PSVita) 的**下游汉化分支**（fork），默认分支为 `zh-CN`。
> 界面文字、按键说明、随附说明文档全部为中文；功能与上游保持一致，另外补充了操作反馈与危险操作二次确认。
> 并重新编译了运行时引擎，修复系统输入法无法显示/输入中文的问题，改名可直接使用系统输入法打字。
> 中文文档：[使用说明.txt](使用说明.txt) ｜ [按键与确认说明.md](按键与确认说明.md) ｜ [汉化与改动说明.md](汉化与改动说明.md) ｜ [引擎修复说明.md](引擎修复说明.md)

## 一、这个软件做什么

在 PS Vita / PSTV 上直接修改 LiveArea 桌面气泡的显示名称，不用逐个改游戏的 `PARAM.SFO`。

它读取 `ur0:shell/db/app.db` 里的气泡标题，让你改名、备份，重启后主屏幕按新名字刷新。

- 只改 `tbl_appinfo_icon.title`（显示名称），不动游戏本体与 `PARAM.SFO`
- 首次运行自动留一份原始备份，可随时恢复
- 改完必须重启一次，主屏幕才会刷新出新名字

## 二、与上游的区别

| 项目 | 上游原版 | 本中文分支 |
|---|---|---|
| 界面语言 | 英文 | 全中文，按键名也译成中文 |
| 按键说明 | X / Square / Triangle / Select / Start / Home | 叉键 / 方块键 / 三角键 / 选择键 / 开始键 / 主页键 |
| 备份、恢复、重启 | 按下立即执行 | 先弹确认框，叉键确认、圆圈键取消 |
| 操作结果 | 无提示 | 底部状态栏显示结果 |
| 中文显示 | 不支持 | 内置 GB2312 全汉字精简字库 `cjk.ttf` |
| 中文输入 | 系统输入法中文乱码 | 重编译引擎修复 UTF-8↔UTF-16 转换，系统输入法可直接打中文 |
| 启动崩溃 | — | 已修复字库导致的显存崩溃（见[汉化与改动说明](汉化与改动说明.md)） |

## 三、安装

1. 准备已破解的 PS Vita / PSTV，装有 VitaShell，并有可用的 HENkaku / Enso 自制软件环境。
2. 下载仓库根目录下的 `FakeNameChanger_v2.1_简体中文_系统输入法修复版.vpk`。
3. 通过 VitaShell 的 USB 或 FTP 把 VPK 拷进机器，放哪里都行，例如 `ux0:/VPK/`。
4. 在 VitaShell 里选中该 VPK，按叉键，选择「安装」。
5. 安装完成后回到 LiveArea，打开新出现的气泡即可。

如果之前装过旧版，直接覆盖安装即可；`ux0:/data/FakeNameChanger/` 里的备份不会被删除。

## 四、按键

| 按键 | 作用 |
|---|---|
| 十字键 / 左摇杆 | 移动选中项 |
| L / R 肩键 | 翻页 |
| × 叉键 | 给选中的气泡改名 |
| □ 方块键 | 备份（需二次确认） |
| △ 三角键 | 恢复备份并重启（需二次确认） |
| 选择键（SELECT） | 刷新气泡列表 |
| 开始键（START） | 应用改动并重启（需二次确认） |
| ○ 圆圈键 | 确认框中＝取消返回 |
| 主页键（HOME） | 首次保存后自动锁定，防止误退出 |

完整说明见 [按键与确认说明.md](按键与确认说明.md)。

## 五、确认环节

备份、恢复并重启、应用并重启这三类操作不再一按就执行，而是先弹出中文确认框，写明将要发生的事：

- 按 **× 叉键** 确认执行
- 按 **○ 圆圈键**（或 △ 三角键）取消，底部状态栏会提示「已取消」

这样按三角键不会直接重启、按方块键不会直接备份。

## 六、备份文件

所有备份都在 `ux0:/data/FakeNameChanger/`：

| 文件 | 用途 |
|---|---|
| `app_original_first_run.db` | 首次运行时的完整数据库，只留一次 |
| `titles_original_first_run.tsv` | 首次运行时的名字对照表 |
| `titles_before_last_patch.tsv` | 最近一次改动前的名字对照表，恢复时用它 |
| `app_before_last_patch.db` | 改动前的完整数据库，仅作应急 |

「恢复备份」只把名字字段写回去，不会整体替换 `app.db`。

## 七、排障

- **文字变方框**：两个可能原因，本分支都已修复——① 字库缺字（已改用 GB2312 全汉字字库）；② 列表标题按字节截断把 UTF-8 汉字切成残缺字节（已改为按码点安全截断）。若仍出现，请确认安装的是本分支成品 VPK。
- **打开编辑时中文变乱码**：lpp-vita 运行时把 UTF-8 逐字节当成 UTF-16 码元传给系统输入法，回填又只取低 8 位。本分支已**重新编译引擎**修正这两个转换函数，系统输入法可正常显示与输入中文，详见[引擎修复说明](引擎修复说明.md)。
- **打开就崩溃**：旧版曾因加载 3.2MB 的 PGF 字库爆显存；本分支用精简 TTF 字库，已修复。崩溃转储在 `ux0:/data/` 下的 `*.psp2dmp`。
- **改名后主屏幕没变**：需要按开始键重启一次。
- **提示「尚未找到名字备份，无法恢复」**：先按方块键做一次备份。

## 八、仓库结构

```
index.lua                                       中文界面主程序
config.lua                                      配置
cjk.ttf                                         GB2312 全汉字精简字库
sce_sys/                                        气泡图标与 LiveArea 资源
FakeNameChanger_v2.1_简体中文_系统输入法修复版.vpk  可直接安装的成品
使用说明.txt                                    中文使用说明
按键与确认说明.md                                按键与确认框说明
汉化与改动说明.md                                汉化实现与修复记录
tools/make_confirm.py                           生成按键中文化与确认框版 index.lua
tools/make_picker.py                            历史脚本：自绘中文选字器版（已被 make_ime.py 取代）
tools/make_ime.py                               现行脚本：回退选字器、恢复系统输入法调用
tools/pack_confirm.py                           早期打包脚本
tools/pack_picker.py                            历史打包脚本（选字器版）
tools/pack_ime.py                               现行打包脚本：替换修复版 eboot.bin、生成字库并打包
tools/lpp-vita-引擎修复/                       引擎补丁源码与中文说明
引擎修复说明.md                                 引擎重编译修复记录
```

`main` 分支保留上游原样，`zh-CN` 为本分支的发布分支。

成品 VPK 内同时包含修复后的 `eboot.bin`、中文 `index.lua` 与 `cjk.ttf`；其引擎补丁源码与完整复现步骤见[引擎修复说明.md](引擎修复说明.md)。

## 九、致谢

- 上游项目 [Eywa186/FakeName-Changer-For-PSVita](https://github.com/Eywa186/FakeName-Changer-For-PSVita)
- [Rinnegatamante/lpp-vita](https://github.com/Rinnegatamante/lpp-vita)（Lua Player Plus Vita 运行时）
- [xerpi/libvita2d](https://github.com/xerpi/libvita2d)（字体与绘制）
- 字库取自系统黑体，用 [fonttools](https://github.com/fonttools/fonttools) 提取子集

本分支仅作个人与同好使用，请自行备份数据后再操作。


## 关于「283 disk I/O error」

早期上传的「系统输入法修复版」引擎使用了不带权限标识的 `-s` 签名方式，
导致应用无法打开 `ur0:shell/db/app.db`，启动即报 `283 disk I/O error`。
现已改用带原版权限标识 `0x2800000000000001` 的引擎重新打包，
仓库中的成品 VPK 与 Release 附件均已替换为修复版。
详见 [283错误修复说明.md](283错误修复说明.md)。
