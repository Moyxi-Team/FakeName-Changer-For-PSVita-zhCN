# -*- coding: utf-8 -*-
"""在修正版基础上：汉化按键名 + 危险操作二次确认。"""
import io, os, re
from luaparser import ast

SRC = 'fnc_vpk_fix/index.lua'
OUT_DIR = 'fnc_vpk_confirm'
OUT = OUT_DIR + '/index.lua'
os.makedirs(OUT_DIR, exist_ok=True)
s = io.open(SRC, encoding='utf-8').read()
n = 0


def rep(old, new):
    global s, n
    assert old in s, 'NOT FOUND: ' + old[:100]
    s = s.replace(old, new, 1)
    n += 1


# 1) 全局确认框状态
rep('local home_locked = false\n',
    'local home_locked = false\nlocal confirm_box = nil\n')

# 2) 其余界面文案里的英文按键名
for a, b in [
    ('"选中后按 X 改名"', '"选中后按叉键改名"'),
    ('"已保存并锁定 Home 键。改完后按 START 重启生效"', '"已保存并锁定主页键。改完后按开始键重启生效"'),
    ('"已保存。请按 START 重启生效"', '"已保存。请按开始键重启生效"'),
    ('"请按 START 重启以应用改动"', '"请按开始键重启以应用改动"'),
    ('"请按 START 重启"', '"请按开始键重启"'),
]:
    rep(a, b)

# 3) 按键说明区：按键名全部中文化
rep('''    draw_label(84, 416, "按键说明", WHITE, true)
    txt(84, 436, "移动: 方向键 / 左摇杆", YELL)
    txt(470, 436, "翻页: L / R", YELL)
    txt(84, 456, "X: 改名", YELL)
    txt(470, 456, "□: 备份", YELL)
    txt(84, 476, "Select: 刷新列表", YELL)
    txt(470, 476, "Start: 应用并重启", YELL)

    local hint_left = "Triangle: 恢复备份并重启"
    local hint_right = "Home 键: 首次保存后锁定"
    if pending_reboot then
        hint_right = "有改动待生效: 按 START"
    end''',
'''    draw_label(84, 416, "按键说明（危险操作需二次确认）", WHITE, true)
    txt(84, 436, "移动: 十字键 / 左摇杆", YELL)
    txt(470, 436, "翻页: L / R 肩键", YELL)
    txt(84, 456, "× 叉键: 改名", YELL)
    txt(470, 456, "□ 方块键: 备份", YELL)
    txt(84, 476, "选择键: 刷新列表", YELL)
    txt(470, 476, "开始键: 应用并重启", YELL)

    local hint_left = "△ 三角键: 恢复备份并重启"
    local hint_right = "主页键: 首次保存后锁定"
    if pending_reboot then
        hint_right = "有改动待生效: 按开始键重启"
    end''')

# 4) draw() 末尾叠加确认框
rep('''    Graphics.termBlend()
    Screen.flip()
end''',
'''    -- ===== 操作确认框（覆盖在界面之上） =====
    if confirm_box ~= nil then
        Graphics.fillRect(0, 960, 0, 544, Color.new(0, 0, 0, 170))
        Graphics.fillRect(180, 780, 170, 400, PANEL)
        draw_line(180, 780, 170, 172, OXBLOOD)
        draw_line(180, 780, 398, 400, OXBLOOD)
        draw_line(180, 182, 170, 400, OXBLOOD)
        draw_line(778, 780, 170, 400, OXBLOOD)
        draw_label(210, 192, confirm_box.title, WHITE, true)
        for i = 1, #confirm_box.lines do
            txt(210, 228 + (i - 1) * 24, confirm_box.lines[i], SILVER)
        end
        txt(210, 344, "× 叉键: 确认执行", YELL)
        txt(210, 368, "○ 圆圈键: 取消返回", YELL)
    end

    Graphics.termBlend()
    Screen.flip()
end''')

# 5) ask_confirm：× 确认 / ○ 取消
rep('''local function reboot_now(msg)''',
'''-- ===== 危险操作二次确认：叉键确认 / 圆圈键取消 =====
local function ask_confirm(title, lines)
    confirm_box = { title = title, lines = lines }
    wait_release()
    while true do
        draw()
        local pad = Controls.read()
        if Controls.check(pad, SCE_CTRL_CROSS) and not Controls.check(oldpad, SCE_CTRL_CROSS) then
            confirm_box = nil
            wait_release()
            return true
        elseif (Controls.check(pad, SCE_CTRL_CIRCLE) or Controls.check(pad, SCE_CTRL_TRIANGLE))
                and not (Controls.check(oldpad, SCE_CTRL_CIRCLE) or Controls.check(oldpad, SCE_CTRL_TRIANGLE)) then
            confirm_box = nil
            wait_release()
            return false
        end
        oldpad = pad
        Screen.waitVblankStart()
    end
end

local function reboot_now(msg)''')

# 6) 主循环：□ 备份、△ 恢复并重启 加确认
rep('''    elseif Controls.check(pad, SCE_CTRL_SQUARE) and not Controls.check(oldpad, SCE_CTRL_SQUARE) then
        wait_release()
        make_manual_backup()
    elseif Controls.check(pad, SCE_CTRL_TRIANGLE) and not Controls.check(oldpad, SCE_CTRL_TRIANGLE) then
        wait_release()
        local ok = restore_last_backup()
        draw()
        if ok then
            reboot_now("备份已恢复，正在重启...")
        end''',
'''    elseif Controls.check(pad, SCE_CTRL_SQUARE) and not Controls.check(oldpad, SCE_CTRL_SQUARE) then
        wait_release()
        if ask_confirm("确认备份", {
            "将当前全部气泡名称导出成备份文件，",
            "并另存一份完整数据库作应急。",
            "本操作不会重启主机。",
        }) then
            make_manual_backup()
        else
            status = "已取消备份，未做任何修改"
        end
    elseif Controls.check(pad, SCE_CTRL_TRIANGLE) and not Controls.check(oldpad, SCE_CTRL_TRIANGLE) then
        wait_release()
        if not System.doesFileExist(TITLE_BACKUP) then
            status = "尚未找到名字备份，无法恢复"
        elseif ask_confirm("确认恢复备份并重启", {
            "将用最近一次的名字备份覆盖当前气泡名称，",
            "随后立即重启主机。",
            "尚未重启生效的改动会丢失。",
        }) then
            local ok = restore_last_backup()
            draw()
            if ok then
                reboot_now("备份已恢复，正在重启...")
            end
        else
            status = "已取消恢复，未重启"
        end''')

# 7) 主循环：START 重启 加确认
rep('''    elseif Controls.check(pad, SCE_CTRL_START) and not Controls.check(oldpad, SCE_CTRL_START) then
        wait_release()
        if pending_reboot then
            reboot_now("正在重启以刷新桌面气泡...")
        else
            reboot_now("没有待生效的改动，仍将重启...")
        end''',
'''    elseif Controls.check(pad, SCE_CTRL_START) and not Controls.check(oldpad, SCE_CTRL_START) then
        wait_release()
        local reboot_lines
        if pending_reboot then
            reboot_lines = {
                "将重启主机，使刚才修改的气泡名称生效。",
                "重启前请确认已完成全部改名。",
            }
        else
            reboot_lines = { "当前没有待生效的改动，仍将重启主机。" }
        end
        if ask_confirm("确认重启主机", reboot_lines) then
            if pending_reboot then
                reboot_now("正在重启以刷新桌面气泡...")
            else
                reboot_now("没有待生效的改动，仍将重启...")
            end
        else
            status = "已取消重启"
        end''')

io.open(OUT, 'w', encoding='utf-8', newline='\n').write(s)
ast.parse(s)
print('Lua 语法 OK；替换', n, '处；字节', len(s.encode('utf-8')))
chars = sorted(set(re.findall(r'[^\x00-\x7f]', s)))
print('非 ASCII 字符', len(chars), '：', ''.join(chars))
