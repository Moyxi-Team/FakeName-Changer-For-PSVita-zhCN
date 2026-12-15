# -*- coding: utf-8 -*-
"""回退选字器，恢复系统输入法（引擎 eboot.bin 已修好 UTF-8<->UTF-16 转换）。
保留：UTF-8 安全截断/清洗、按键中文、危险操作确认框、cjk.ttf 中文渲染。
"""
import io, os, re

SRC = 'fnc_vpk_picker/index.lua'
OUT = 'fnc_vpk_ime/index.lua'
s = io.open(SRC, encoding='utf-8').read()

start = '-- ===== 中文选字器（不使用系统输入法）====='
end_marker = 'local function ask_for_title(current_title)'
i = s.index(start)
j = s.index(end_marker)
print('删除选字器块字符数', j - i)
s = s[:i] + s[j:]

old = '''local function ask_for_title(current_title)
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

new = '''local function ask_for_title(current_title)
    -- 引擎 eboot.bin 已修复 ascii2utf/utf2ascii，系统输入法可正常显示/输入中文
    local initial = utf8_safe_sub(clean_display_text(current_title or ""), 64)
    local ok_start = pcall(function()
        Keyboard.start("气泡改名助手", initial, 64, TYPE_DEFAULT, MODE_TEXT,
                       OPT_NO_AUTOCAP + OPT_NO_ASSISTANCE)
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
            text = utf8_sanitize(text or "")
            if text == "" then
                status = "已取消：名称无有效字符"
                return nil
            end
            return text
        elseif st == CANCELED then
            Keyboard.clear()
            status = "已取消输入"
            return nil
        end
        Screen.waitVblankStart()
    end
end'''

assert old in s, 'ask_for_title 模板不匹配'
s = s.replace(old, new, 1)
assert 'pick_title' not in s and 'ZI_TABLE' not in s, '选字器残留'
for k in ['Keyboard.start', 'Keyboard.getState', 'Keyboard.getInput', 'Keyboard.clear',
          'TYPE_DEFAULT', 'MODE_TEXT', 'OPT_NO_AUTOCAP', 'FINISHED', 'CANCELED',
          'utf8_safe_sub', 'utf8_sanitize', 'init_cjk_font', 'ask_confirm']:
    assert k in s, '缺依赖 ' + k

os.makedirs('fnc_vpk_ime', exist_ok=True)
io.open(OUT, 'w', encoding='utf-8', newline='\n').write(s)
try:
    from luaparser import ast
    ast.parse(s)
    print('Lua 语法 OK')
except Exception as e:
    print('Lua 语法错误:', type(e).__name__, str(e)[:400])
    raise
print(OUT, os.path.getsize(OUT), 'B')
# 注释说明改为系统输入法
print('系统输入法调用', s.count('Keyboard.'), '处')
