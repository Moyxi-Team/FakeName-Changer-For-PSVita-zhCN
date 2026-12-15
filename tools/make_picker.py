# -*- coding: utf-8 -*-
"""修方框 + 用自绘中文选字器替换系统 IME（引擎不支持 UTF-8）。"""
import io, os, re

SRC = 'fnc_vpk_confirm/index.lua'
OUT_DIR = 'fnc_vpk_picker'
s = io.open(SRC, encoding='utf-8').read()

# ---- 候选字表：GB2312 全汉字（UTF-8 每字 3 字节，定长索引）+ 常用符号 ----
zi = []
for hi in range(0xb0, 0xf8):
    for lo in range(0xa1, 0xff):
        try:
            c = bytes([hi, lo]).decode('gb2312')
            if '\u4e00' <= c <= '\u9fff':
                zi.append(c)
        except Exception:
            pass
ZI = ''.join(zi)
EXTRA = list('「」：，。、（）／＋－ⅠⅡⅢ×□△○·！？；『』【】《》…—＋％＃＆＊')
print('汉字', len(zi), '符号', len(EXTRA))

zi_lit = '"' + ZI + '"'
extra_lit = '{' + ','.join('"' + c + '"' for c in EXTRA) + '}'

FONT_BLOCK = '''
-- ===== 中文选字器（不使用系统输入法）=====
-- lpp-vita 的 Keyboard 用 ascii2utf 逐字节拷进 UTF-16、回填用 &0xFF 截断，
-- 系统输入法无法显示/输入中文，故改名改为自绘选字器，用 cjk.ttf 渲染。
local ZI_TABLE = %s
local EXTRA_CHARS = %s
local CAND = {}
for i = 1, #ZI_TABLE / 3 do
    CAND[#CAND + 1] = string.sub(ZI_TABLE, (i - 1) * 3 + 1, i * 3)
end
for i = 1, #EXTRA_CHARS do
    CAND[#CAND + 1] = EXTRA_CHARS[i]
end
local PICK_COLS, PICK_ROWS = 24, 11
local PICK_PER_PAGE = PICK_COLS * PICK_ROWS
local PICK_PAGES = math.ceil(#CAND / PICK_PER_PAGE)

local function pick_grid_x(col) return 52 + (col - 1) * 36 end
local function pick_grid_y(row) return 132 + (row - 1) * 27 end

local function draw_picker(buf, page, cur)
    Screen.clear(DARK)
    Graphics.initBlend()
    Graphics.fillRect(0, 960, 0, 62, Color.new(28, 12, 16, 255))
    draw_line(0, 960, 62, 64, OXBLOOD)
    txt(52, 20, "输入新名称", WHITE, true)
    txt(300, 20, "第 " .. tostring(page + 1) .. " / " .. tostring(PICK_PAGES) .. " 页", SILVER)
    txt(52, 76, "当前: " .. (buf ~= "" and buf or "（空）"), YELL)
    local base = page * PICK_PER_PAGE
    for r = 1, PICK_ROWS do
        local line = {}
        for c = 1, PICK_COLS do
            local idx = base + (r - 1) * PICK_COLS + c
            line[c] = (idx <= #CAND) and CAND[idx] or " "
        end
        txt(52, pick_grid_y(r), table.concat(line), SILVER)
    end
    local cr = math.floor((cur - 1) / PICK_COLS) + 1
    local cc = (cur - 1) %% PICK_COLS + 1
    local idx = base + cur
    local ch = (idx <= #CAND) and CAND[idx] or " "
    local gx, gy = pick_grid_x(cc), pick_grid_y(cr)
    Graphics.fillRect(gx - 3, gx + 31, gy - 3, gy + 23, OXBLOOD)
    txt(gx, gy, ch, WHITE, true)
    draw_line(0, 960, 452, 454, OXBLOOD)
    txt(52, 466, "十字键/摇杆: 选字    × 叉键: 输入    ○ 圆圈键: 退格    △ 三角键: 完成", SILVER)
    txt(52, 492, "L / R 肩键: 翻页    选择键: 清空    开始键: 完成    主页键直接退出", SILVER)
    Graphics.termBlend()
    Screen.flip()
end

local function drop_last_utf8(s)
    if s == "" then return s end
    local i = #s
    while i > 1 do
        local b = string.byte(s, i)
        if b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    return string.sub(s, 1, i - 1)
end

local function pick_title(current)
    local buf = utf8_safe_sub(clean_display_text(current or ""), 64)
    local page, cur = 0, 1
    wait_release()
    while true do
        draw_picker(buf, page, cur)
        local pad = Controls.read()
        local ax, ay = Controls.readLeftAnalog()
        local function edge(btn) return Controls.check(pad, btn) and not Controls.check(oldpad, btn) end
        if edge(SCE_CTRL_UP) or ay < 80 then
            cur = cur - PICK_COLS
            if cur < 1 then cur = cur + PICK_PER_PAGE end
        elseif edge(SCE_CTRL_DOWN) or ay > 176 then
            cur = cur + PICK_COLS
            if cur > PICK_PER_PAGE then cur = cur - PICK_PER_PAGE end
        elseif edge(SCE_CTRL_LEFT) or ax < 80 then
            cur = cur - 1
            if cur < 1 then cur = PICK_PER_PAGE end
        elseif edge(SCE_CTRL_RIGHT) or ax > 176 then
            cur = cur + 1
            if cur > PICK_PER_PAGE then cur = 1 end
        elseif edge(SCE_CTRL_LTRIGGER) then
            page = (page - 1) %% PICK_PAGES
        elseif edge(SCE_CTRL_RTRIGGER) then
            page = (page + 1) %% PICK_PAGES
        elseif edge(SCE_CTRL_CROSS) then
            local idx = page * PICK_PER_PAGE + cur
            if idx <= #CAND and #buf + #CAND[idx] <= 64 then buf = buf .. CAND[idx] end
        elseif edge(SCE_CTRL_CIRCLE) then
            buf = drop_last_utf8(buf)
        elseif edge(SCE_CTRL_SELECT) then
            buf = ""
        elseif edge(SCE_CTRL_TRIANGLE) or edge(SCE_CTRL_START) then
            wait_release()
            return buf
        end
        oldpad = pad
        Screen.waitVblankStart()
    end
end
''' % (zi_lit, extra_lit)

# 插入到 ask_for_title 之前：draw_line / wait_release / status / oldpad / 颜色常量均已定义
anchor = 'local function ask_for_title(current_title)'
assert anchor in s
s = s.replace(anchor, FONT_BLOCK.strip() + '\n\n' + anchor, 1)

# ---- 替换 ask_for_title 为自绘选字器 ----
old = '''local function ask_for_title(current_title)
    local initial = current_title or ""
    local ok_start = pcall(function()
        Keyboard.start("气泡改名助手", initial, 64, TYPE_DEFAULT, MODE_TEXT, OPT_NO_AUTOCAP + OPT_NO_ASSISTANCE)
    end)

    if not ok_start then
        status = "键盘启动失败，当前运行环境可能不支持"
        return nil
    end

    while true do
        draw()
        local st = Keyboard.getState()
        if st == FINISHED then
            local text = Keyboard.getInput()
            Keyboard.clear()
            return text
        elseif st == CANCELED then
            Keyboard.clear()
            status = "已取消输入"
            return nil
        end
        Screen.waitVblankStart()
    end
end'''
assert old in s, 'ask_for_title 未匹配'
new = '''local function ask_for_title(current_title)
    local text = pick_title(current_title)
    if text == nil or text == "" then
        status = "已取消输入，名称未修改"
        return nil
    end
    text = utf8_sanitize(text)
    if text == "" then
        status = "已取消：名称无有效字符"
        return nil
    end
    return text
end'''
s = s.replace(old, new, 1)

os.makedirs(OUT_DIR, exist_ok=True)
io.open(OUT_DIR + '/index.lua', 'w', encoding='utf-8', newline='\n').write(s)
print('写出', OUT_DIR + '/index.lua', os.path.getsize(OUT_DIR + '/index.lua'), 'B')

from luaparser import ast
ast.parse(s)
print('Lua 语法 OK')
