# 气泡改名助手 · 简体中文分支

> 本仓库是上游 [Eywa186/FakeName-Changer-For-PSVita](https://github.com/Eywa186/FakeName-Changer-For-PSVita) 的**下游汉化分支**（fork），默认分支为 `zh-CN`。
> 界面文字、按键说明、随附说明文档全部为中文；功能与上游保持一致，另外补充了操作反馈与危险操作二次确认。
> 并重新编译了运行时引擎，修复系统输入法无法显示/输入中文的问题，改名可直接使用系统输入法打字。
> 中文文档：[使用说明.txt](使用说明.txt) ｜ [按键与确认说明.md](按键与确认说明.md) ｜ [汉化与改动说明.md](汉化与改动说明.md) ｜ [引擎修复说明.md](引擎修复说明.md) ｜ [第五版修复说明.md](第五版修复说明.md)
>
> **第五版（2026-12-31）已修复刷新 / 备份 / 改名等功能键卡死**，详见[第五版修复说明](第五版修复说明.md)。

## 一、这个软件做什么

在 PS Vita / PSTV 上直接修改 LiveArea 桌面气泡的显示名称，不用逐个改游戏的 `PARAM.SFO`。

它读取 `ur0:shell/db/app.db` 里的气泡标题，让你改名、备份、恢复。

- 只改 `tbl_appinfo_icon.title`（显示名称），不动游戏本体与 `PARAM.SFO`
- 首次运行自动留一份原始备份，可随时恢复
- **改名实时生效，不用重启主机**；桌面名称立即更新

> 注意：如果重建了数据库（如删 `app.db` 让系统重建），名字会恢复成原名。所以改完名建议按 □ 方块键备份一份。

## 二、与上游的区别

| 项目 | 上游原版 | 本中文分支 |
|---|---|---|
| 界面语言 | 英文 | 全中文，按键名也译成中文 |
| 按键说明 | X / Square / Triangle / Select / Start / Home | 叉键 / 方块键 / 三角键 / 选择键 / 开始键 / 主页键 |
| 备份、恢复 | 按下立即执行 | 先弹确认框，圆圈键确认、叉键返回 |
| 操作结果 | 无提示 | 底部状态栏显示结果 |
| 中文显示 | 不支持 | 内置全覆盖字库 `cjk.ttf`（简繁中 / 日文假名 / CJK 符号） |
| 中文输入 | 系统输入法中文乱码 | 重编译引擎修复 UTF-8↔UTF-16 转换，系统输入法可直接打中文 |
| 生效时机 | — | **实时生效，不重启、不锁主页键** |
| 启动崩溃 | — | 已修复字库导致的显存崩溃（见[汉化与改动说明](汉化与改动说明.md)） |
| 功能键卡死 | `wait_release()` 无上限等待，按键残留即全卡 | 第五版加 90 帧超时 + 数据库/备份 `pcall` 保护 + 键盘输入超时 |

## 三、安装

1. 准备已破解的 PS Vita / PSTV，装有 VitaShell，并有可用的 HENkaku / Enso 自制软件环境。
2. 下载仓库根目录下的 `FakeNameChanger_v2.1_简体中文_系统输入法修复版.vpk`（或 Release 附件 `FakeNameChanger_v2.1_zhCN.vpk`）。
3. 通过 VitaShell 的 USB 或 FTP 把 VPK 拷进机器，放哪里都行，例如 `ux0:/VPK/`。
4. 在 VitaShell 里选中该 VPK，按叉键，选择「安装」。
5. 安装完成后回到 LiveArea，打开新出现的气泡即可。

如果之前装过旧版，直接覆盖安装即可；`ux0:/data/FakeNameChanger/` 里的备份不会被删除。

## 四、按键

| 按键 | 作用 |
|---|---|
| 十字键 / 左摇杆 | 移动选中项 |
| L / R 肩键 | 翻页 |
| ○ 圆圈键 | 给选中的气泡改名（实时生效）；确认框中＝确认执行 |
| □ 方块键 | 备份（需二次确认） |
| △ 三角键 | 恢复备份（需二次确认） |
| 选择键（SELECT） | 刷新气泡列表 |
| 开始键（START） | 应用（刷新列表，不重启） |
| × 叉键 | 返回退出；确认框中＝取消返回 |
| 主页键（PS） | 随时可直接退出，**不锁定** |

完整说明见 [按键与确认说明.md](按键与确认说明.md)。

## 五、确认环节与实时生效

备份、恢复这两类操作不再一按就执行，而是先弹中文确认框：

- 按 **○ 圆圈键** 确认执行
- 按 **× 叉键**（或 △ 三角键）取消返回，底部状态栏提示「已取消」

改名**实时生效**：按 ○ 输入新名字确认后，写库立即完成，桌面名称马上更新，不用重启，也不用按开始键。
**首次改名后**会弹一次提醒，建议按 □ 备份一份——因为重建数据库会把名字恢复成原名。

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

- **文字变方框**：本分支字库已覆盖全部简体/繁体中文、日文假名与常用符号；若仍出现，请确认安装的是本分支成品 VPK。字库文件是 `cjk.ttf`，需放在应用目录。
- **改名后名字没了**：重建数据库会恢复原名。改完名请按 □ 方块键备份，需要时用 △ 恢复。
- **想退出却退不出**：本版本不锁主页键，随时可按 PS 直接退出。若按 PS 无反应，是系统 `sceShellUtilLock` 层面的问题，与本应用无关。
- **刷新 / 备份 / 改名卡死**：第五版已修复 `wait_release()` 无限等待与数据库无保护调用；若提示「app.db 打开失败（可能被系统占用）」，是系统正在写库，稍等数秒重开即可。
- **中文键盘只出拼音**：确认 `index.lua` 里没有 `OPT_NO_ASSISTANCE` 选项，该选项会禁用候选词转换。

## 八、目录结构

```
FakeNameChanger_v2.1_简体中文_系统输入法修复版.vpk   成品：修复引擎 + 中文界面 + 全覆盖字库
FakeNameChanger_v2.1_zhCN.vpk                      同上（Release 附件名，纯 ASCII）
index.lua                                          现行中文界面脚本
cjk.ttf                                            全覆盖字库（简繁中/日文假名/CJK符号）
tools/make_ime.py                                  现行脚本：生成中文界面 index.lua
tools/pack_ime.py                                  现行打包脚本
tools/rebuild_font_full.py                         字库重建脚本（覆盖当前设备气泡名）
tools/lpp-vita-引擎修复/                           引擎补丁源码与中文说明
引擎修复说明.md                                     引擎重编译修复记录
按键与确认说明.md                                   按键与确认框说明
汉化与改动说明.md                                   汉化改动记录
第二版修复说明.md / 第三版修复说明.md / 第四版修复说明.md / 第五版修复说明.md   逐版修复记录
283错误修复说明.md                                  283 disk I/O error 修复记录
```

`main` 分支保留上游原样，`zh-CN` 为本分支的发布分支。

成品 VPK 内同时包含修复后的 `eboot.bin`、中文 `index.lua` 与 `cjk.ttf`；其引擎补丁源码与完整复现步骤见[引擎修复说明.md](引擎修复说明.md)。

## 九、致谢

- 上游项目 [Eywa186/FakeName-Changer-For-PSVita](https://github.com/Eywa186/FakeName-Changer-For-PSVita)
- [Rinnegatamante/lpp-vita](https://github.com/Rinnegatamante/lpp-vita)（Lua Player Plus Vita 运行时）
- [xerpi/libvita2d](https://github.com/xerpi/libvita2d)（字体与绘制）
- 字库取自系统字体，用 [fonttools](https://github.com/fonttools/fonttools) 提取子集

本分支仅作个人与同好使用，请自行备份数据后再操作。

## 关于「283 disk I/O error」

早期上传的「系统输入法修复版」引擎使用了不带权限标识的 `-s` 签名方式，
导致应用无法打开 `ur0:shell/db/app.db`，启动即报 `283 disk I/O error`。
现已改用带原版权限标识 `0x2800000000000001` 的引擎重新打包，
仓库中的成品 VPK 与 Release 附件均已替换为修复版。
详见 [283错误修复说明.md](283错误修复说明.md)。

## 关于功能键卡死（第五版）

第五版针对「方向键正常、但选择键刷新 / □ 备份 / ○ 改名全卡」的问题加固了 `index.lua`：

- `wait_release()` 加 90 帧上限，按键位残留时不会无限等待
- `Database.open` / `execQuery` / `close` 与 `System.copyFile` 全部加 `pcall` 保护，失败时底部状态栏给出明确提示
- 系统输入法循环加超时，避免输入法死锁

第五版成品 VPK 为 6,637,027 B（MD5 `e288d9aaa091dc8e1c4617da90fc02c5`），`index.lua` 28,513 B（MD5 `b0fb278937571c609d8dec910e21448c`）。
引擎 `eboot.bin` 与字库 `cjk.ttf` 未变，旧版直接覆盖安装即可，备份目录 `ux0:/data/FakeNameChanger/` 不会被删除。
详见[第五版修复说明.md](第五版修复说明.md)。
