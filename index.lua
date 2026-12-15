-- 气泡改名助手（简体中文分支）—— 全部气泡名称编辑器
-- 仅修改 ur0:shell/db/app.db 里的显示名称。
-- 不改动各游戏的 PARAM.SFO 与应用内部数据。

local APP_DB = "ur0:shell/db/app.db"
local DATA_DIR = "ux0:/data/FakeNameChanger"
local ORIGINAL_BACKUP = DATA_DIR .. "/app_original_first_run.db"
local LAST_BACKUP = DATA_DIR .. "/app_before_last_patch.db"
local TITLE_BACKUP = DATA_DIR .. "/titles_before_last_patch.tsv"
local ORIGINAL_TITLE_BACKUP = DATA_DIR .. "/titles_original_first_run.tsv"
local AUTO_REBOOT_AFTER_PATCH = false
local PAGE_SIZE = 11

local WHITE = Color.new(235,235,228,255)
local SILVER = Color.new(185,185,180,255)
local MAROON = Color.new(112,18,28,255)
local MAROON_DARK = Color.new(48,8,13,255)
local OXBLOOD = Color.new(150,28,38,255)
local GREEN = Color.new(210,210,200,255)
local RED   = Color.new(190,45,55,255)
local YELL  = Color.new(200,175,145,255)
local GREY  = Color.new(145,145,140,255)
local DARK  = Color.new(5,5,6,255)
local PANEL = Color.new(16,16,17,245)
local PANEL_SOFT = Color.new(26,24,24,230)
local SEL   = Color.new(86,22,28,245)
local LINE  = Color.new(88,80,76,255)

local MENU_BG = nil

-- ===== 中文字体支持（精简 TTF 子集） =====
local CJK_FONT = "app0:/cjk.ttf"
local cjkFont = nil
local cjkReady = false
local function init_cjk_font()
    if Font == nil or Font.load == nil then return end
    local ok, f = pcall(Font.load, CJK_FONT)
    if ok and f ~= nil then
        cjkFont = f
        -- 不设字号：Font.load 默认 size=16/scale=0.919，与系统 debugPrint 视觉一致，布局不变
        cjkReady = true
    end
end
-- 统一文本输出：优先中文字体，失败时退回系统字体
function txt(x, y, str, color)
    if cjkReady and cjkFont ~= nil then
        local ok = pcall(Font.print, cjkFont, x, y, str, color)
        if ok then return end
    end
    Graphics.debugPrint(x, y, str, color)
end

local function load_theme_assets()
    local ok, img
    if Graphics ~= nil and Graphics.loadImage ~= nil then
        ok, img = pcall(Graphics.loadImage, "app0:/menu_bg.png")
        if ok and img ~= nil then MENU_BG = img return end
    end
    if Image ~= nil and Image.load ~= nil then
        ok, img = pcall(Image.load, "app0:/menu_bg.png")
        if ok and img ~= nil then MENU_BG = img return end
    end
end

local function draw_theme_image()
    if MENU_BG == nil then return false end
    local ok = false
    if Graphics ~= nil and Graphics.drawImage ~= nil then
        ok = pcall(Graphics.drawImage, 0, 0, MENU_BG)
        if ok then return true end
    end
    if Image ~= nil and Image.draw ~= nil then
        ok = pcall(Image.draw, MENU_BG, 0, 0)
        if ok then return true end
        ok = pcall(Image.draw, 0, 0, MENU_BG)
        if ok then return true end
    end
    return false
end

local bubbles = {}
local selected = 1
local scroll = 1
local status = ""
local oldpad = 0
local prev_up = false
local prev_down = false
local prev_left = false
local prev_right = false
local hold_up = 0
local hold_down = 0
local hold_left = 0
local hold_right = 0
local pending_reboot = false
local home_locked = false
local confirm_box = nil

local function safe_tostring(v)
    if v == nil then return "" end
    return tostring(v)
end

local function clean_display_text(s)
    s = safe_tostring(s)
    s = string.gsub(s, "[%c]", " ")
    s = string.gsub(s, "%s+", " ")
    return s
end

local function sql_escape(s)
    s = clean_display_text(s)
    return string.gsub(s, "'", "''")
end

-- 按字节上限截断，但不切断 UTF-8 多字节字符。
-- 用 string.sub 按字节硬截会把汉字切成残缺字节，渲染出来就是方框。
local function utf8_safe_sub(s, maxbytes)
    if #s <= maxbytes then return s end
    local i, last = 1, 0
    while i <= #s do
        local b = string.byte(s, i)
        local n = 1
        if b >= 0xC2 and b <= 0xDF then n = 2
        elseif b >= 0xE0 and b <= 0xEF then n = 3
        elseif b >= 0xF0 and b <= 0xF4 then n = 4 end
        if i + n - 1 > #s then break end
        if i + n - 1 > maxbytes then break end
        last = i + n - 1
        i = i + n
    end
    return string.sub(s, 1, last)
end

-- 丢弃非法/残缺的 UTF-8 字节，避免写回 app.db 后显示成方框。
local function utf8_sanitize(s)
    local out, good = {}, {}
    local i = 1
    while i <= #s do
        local b = string.byte(s, i)
        local n = 1
        if b >= 0xC2 and b <= 0xDF then n = 2
        elseif b >= 0xE0 and b <= 0xEF then n = 3
        elseif b >= 0xF0 and b <= 0xF4 then n = 4
        elseif b >= 0x80 then n = 0 end
        local seg, valid = nil, false
        if n > 0 and i + n - 1 <= #s then
            seg = string.sub(s, i, i + n - 1)
            valid = true
            for k = 2, n do
                local c = string.byte(seg, k)
                if c < 0x80 or c > 0xBF then valid = false break end
            end
        end
        if valid then good[#good + 1] = seg; i = i + n
        else i = i + 1 end
    end
    return table.concat(good)
end

local function ensure_data_dir()
    if not System.doesDirExist(DATA_DIR) then
        System.createDirectory(DATA_DIR)
    end
end

local export_title_map
local import_title_map

local function backup_original_once()
    ensure_data_dir()
    if not System.doesFileExist(ORIGINAL_BACKUP) then
        System.copyFile(APP_DB, ORIGINAL_BACKUP)
    end
    if export_title_map ~= nil and not System.doesFileExist(ORIGINAL_TITLE_BACKUP) then
        export_title_map(ORIGINAL_TITLE_BACKUP)
    end
end

local function backup_before_patch()
    ensure_data_dir()
    if export_title_map ~= nil then
        export_title_map(TITLE_BACKUP)
    end
    -- Legacy full DB backup is kept only as an emergency copy.
    -- Normal restore now restores title fields only and does not replace app.db.
    System.copyFile(APP_DB, LAST_BACKUP)
    backup_original_once()
end

local function open_db()
    return Database.open(APP_DB)
end

local function write_text_file(path, content)
    local ok = false
    if System ~= nil and System.openFile ~= nil then
        local success, handle = pcall(System.openFile, path, FCREATE)
        if success and handle ~= nil then
            pcall(System.writeFile, handle, content, string.len(content))
            pcall(System.closeFile, handle)
            ok = true
        end
    end
    return ok
end

local function read_text_file(path)
    if System == nil or System.openFile == nil or not System.doesFileExist(path) then
        return nil
    end

    local size = 262144
    if System.statFile ~= nil then
        local ok_stat, stat = pcall(System.statFile, path)
        if ok_stat and stat ~= nil then
            local s = stat.size or stat.filesize or stat.fileSize
            if s ~= nil and tonumber(s) ~= nil and tonumber(s) > 0 then
                size = tonumber(s)
            end
        end
    end

    local ok_open, handle = pcall(System.openFile, path, FREAD)
    if not ok_open or handle == nil then return nil end

    local ok_read, data = pcall(System.readFile, handle, size)
    pcall(System.closeFile, handle)

    if ok_read then return data end
    return nil
end

export_title_map = function(path)
    local db = open_db()
    local q = "SELECT titleId, title FROM tbl_appinfo_icon " ..
              "WHERE titleId IS NOT NULL AND title IS NOT NULL " ..
              "ORDER BY titleId COLLATE NOCASE"
    local rows = Database.execQuery(db, q)
    Database.close(db)

    if rows == nil then return false end

    local out = {}
    for i=1,#rows do
        local id = rows[i].titleId or rows[i].titleid or rows[i].TITLEID
        local title = rows[i].title or rows[i].TITLE
        if id ~= nil and title ~= nil then
            out[#out + 1] = clean_display_text(id) .. "\t" .. clean_display_text(title)
        end
    end

    return write_text_file(path, table.concat(out, "\n"))
end

import_title_map = function(path)
    local data = read_text_file(path)
    if data == nil or data == "" then
        return false, 0
    end

    local db = open_db()
    local count = 0

    for line in string.gmatch(data, "[^\r\n]+") do
        local sep = string.find(line, "\t")
        if sep ~= nil then
            local id = string.sub(line, 1, sep - 1)
            local title = string.sub(line, sep + 1)
            if id ~= "" and title ~= "" then
                local q = "UPDATE tbl_appinfo_icon SET title = '" .. sql_escape(title) ..
                          "' WHERE titleId = '" .. sql_escape(id) .. "'"
                Database.execQuery(db, q)
                count = count + 1
            end
        end
    end

    Database.close(db)
    return true, count
end

local function load_bubbles()
    local db = open_db()
    local q = "SELECT titleId, title FROM tbl_appinfo_icon " ..
              "WHERE titleId IS NOT NULL AND title IS NOT NULL " ..
              "ORDER BY title COLLATE NOCASE"
    local rows = Database.execQuery(db, q)
    Database.close(db)

    bubbles = {}
    if rows then
        for i=1,#rows do
            local id = rows[i].titleId or rows[i].titleid or rows[i].TITLEID
            local title = rows[i].title or rows[i].TITLE
            if id ~= nil and title ~= nil then
                bubbles[#bubbles + 1] = { titleId = clean_display_text(id), title = clean_display_text(title) }
            end
        end
    end

    if #bubbles < 1 then
        status = "未找到气泡，app.db 可能无法访问"
        selected = 1
        scroll = 1
    else
        if selected > #bubbles then selected = #bubbles end
        if selected < 1 then selected = 1 end
        if scroll > selected then scroll = selected end
        if selected >= scroll + PAGE_SIZE then scroll = selected - PAGE_SIZE + 1 end
        if scroll < 1 then scroll = 1 end
        status = ""
    end
end

local function visible_title(row)
    local t = clean_display_text(row.title or "")
    if #t > 33 then t = utf8_safe_sub(t, 30) .. "..." end
    return t
end

local function draw_line(x1, x2, y1, y2, c)
    Graphics.fillRect(x1, x2, y1, y2, c)
end

local function draw_label(x, y, s, c, bold)
    txt(x, y, s, c)
    if bold then
        txt(x + 1, y, s, c)
    end
end

local function pad2(n)
    n = tonumber(n) or 0
    if n < 10 then return "0" .. tostring(n) end
    return tostring(n)
end

local function get_clock_strings()
    local h, mi, s = 0, 0, 0
    local day_num, d, mo, y = 1, 1, 1, 2000
    if System ~= nil and System.getTime ~= nil then
        local ok, a, b, c = pcall(System.getTime)
        if ok then
            h, mi, s = a or 0, b or 0, c or 0
        end
    end
    if System ~= nil and System.getDate ~= nil then
        local ok, a, b, c, d2 = pcall(System.getDate)
        if ok then
            day_num, d, mo, y = a or 1, b or 1, c or 1, d2 or 2000
        end
    end

    local suffix = "AM"
    local hour12 = tonumber(h) or 0
    if hour12 >= 12 then suffix = "PM" end
    hour12 = hour12 % 12
    if hour12 == 0 then hour12 = 12 end

    local date_text = pad2(mo) .. "/" .. pad2(d) .. "/" .. tostring(y)
    local time_text = tostring(hour12) .. ":" .. pad2(mi) .. " " .. suffix
    return date_text, time_text
end

local function get_battery_status()
    local pct = 0
    local charging = false
    if System ~= nil and System.getBatteryPercentage ~= nil then
        local ok, val = pcall(System.getBatteryPercentage)
        if ok and val ~= nil then pct = tonumber(val) or 0 end
    end
    if System ~= nil and System.isBatteryCharging ~= nil then
        local ok, val = pcall(System.isBatteryCharging)
        if ok then charging = not not val end
    end
    if pct < 0 then pct = 0 end
    if pct > 100 then pct = 100 end
    return pct, charging
end

local function draw_battery_widget(x, y, pct, charging)
    local body_w = 34
    local body_h = 13
    local cap_w = 4

    draw_line(x, x + body_w, y, y + 1, WHITE)
    draw_line(x, x + body_w, y + body_h, y + body_h + 1, WHITE)
    draw_line(x, x + 1, y, y + body_h + 1, WHITE)
    draw_line(x + body_w, x + body_w + 1, y, y + body_h + 1, WHITE)
    Graphics.fillRect(x + body_w + 1, x + body_w + cap_w, y + 4, y + body_h - 3, WHITE)

    local inner_left = x + 2
    local inner_right = x + body_w - 2
    local inner_top = y + 2
    local inner_bottom = y + body_h - 2
    local inner_total = inner_right - inner_left
    local fill_w = math.floor(inner_total * pct / 100)
    local fill_color = WHITE
    if pct <= 20 then fill_color = RED end
    if charging then fill_color = Color.new(120, 220, 120, 255) end
    if fill_w > 0 then
        Graphics.fillRect(inner_left, inner_left + fill_w, inner_top, inner_bottom, fill_color)
    end
end

local function draw_top_status()
    local date_text, time_text = get_clock_strings()
    local pct, charging = get_battery_status()
    local text_y = 18

    draw_label(618, text_y, date_text, WHITE, true)
    draw_label(760, text_y, time_text, WHITE, true)

    local pct_text = tostring(pct) .. "%"
    draw_label(854, text_y, pct_text, WHITE, true)

    draw_battery_widget(912, 22, pct, charging)
end


local function draw_scroll_arrows()
    if #bubbles <= PAGE_SIZE then return end

    local arrow_x = 866
    local arrow_color = WHITE
    local last_visible = scroll + PAGE_SIZE - 1
    if last_visible > #bubbles then last_visible = #bubbles end

    if scroll > 1 then
        draw_label(arrow_x, 132, "^", arrow_color, true)
    end
    if last_visible < #bubbles then
        draw_label(arrow_x, 382, "v", arrow_color, true)
    end
end

local function draw_bg()
    if draw_theme_image() then
        Graphics.fillRect(0, 960, 0, 544, Color.new(0,0,0,34))
        Graphics.fillRect(0, 960, 0, 54, Color.new(12,8,10,185))
        Graphics.fillRect(0, 960, 54, 56, MAROON)
        Graphics.fillRect(62, 898, 70, 400, Color.new(0,0,0,94))
        Graphics.fillRect(62, 898, 420, 522, Color.new(0,0,0,146))
        draw_line(18, 26, 0, 544, MAROON)
        draw_line(934, 942, 0, 544, MAROON)
        draw_line(36, 924, 14, 16, OXBLOOD)
        draw_line(36, 924, 26, 28, MAROON)
        draw_line(70, 890, 66, 68, LINE)
        draw_line(70, 890, 88, 90, MAROON)
        draw_line(70, 890, 400, 402, LINE)
        draw_line(70, 890, 420, 422, MAROON)
        draw_line(70, 890, 522, 524, LINE)
        draw_line(60, 62, 88, 522, LINE)
        draw_line(898, 900, 88, 522, LINE)
        return
    end

    Graphics.fillRect(0, 960, 0, 544, DARK)
    Graphics.fillRect(0, 960, 0, 54, Color.new(12,8,10,185))
    Graphics.fillRect(0, 960, 54, 56, MAROON)
    Graphics.fillRect(0, 44, 0, 544, MAROON_DARK)
    Graphics.fillRect(916, 960, 0, 544, MAROON_DARK)
    Graphics.fillRect(50, 910, 52, 530, PANEL)
    Graphics.fillRect(62, 898, 70, 400, PANEL_SOFT)
    Graphics.fillRect(62, 898, 420, 522, Color.new(10,10,10,226))

    draw_line(18, 26, 0, 544, MAROON)
    draw_line(934, 942, 0, 544, MAROON)
    draw_line(36, 924, 14, 16, OXBLOOD)
    draw_line(36, 924, 26, 28, MAROON)
    draw_line(70, 890, 66, 68, LINE)
    draw_line(70, 890, 88, 90, MAROON)
    draw_line(70, 890, 400, 402, LINE)
    draw_line(70, 890, 420, 422, MAROON)
    draw_line(70, 890, 522, 524, LINE)
    draw_line(60, 62, 88, 522, LINE)
    draw_line(898, 900, 88, 522, LINE)
end

local function draw()
    Graphics.initBlend()
    Screen.clear(DARK)
    draw_bg()

    draw_label(88, 16, "气泡改名助手", WHITE, true)
    txt(88, 38, "仅修改桌面气泡名称，不动游戏本身 PARAM.SFO", WHITE)
    draw_top_status()

    local count_text = "已加载气泡: " .. #bubbles
    draw_label(74, 106, count_text, WHITE, true)
    draw_label(372, 106, "选中后按叉键改名", WHITE, true)
    draw_scroll_arrows()

    local y = 136
    local last = math.min(scroll + PAGE_SIZE - 1, #bubbles)
    for i=scroll,last do
        local row = bubbles[i]
        if i == selected then
            Graphics.fillRect(70, 890, y - 4, y + 17, SEL)
            txt(84, y, "> " .. row.titleId .. "  |  " .. visible_title(row), GREEN)
        else
            txt(84, y, "  " .. row.titleId .. "  |  " .. visible_title(row), WHITE)
        end
        y = y + 24
    end

    draw_label(84, 416, "按键说明（危险操作需二次确认）", WHITE, true)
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
    end
    txt(84, 496, hint_left, SILVER)
    txt(470, 496, hint_right, SILVER)

    -- 显示操作反馈（备份/恢复结果）
    if status ~= nil and status ~= "" then
        txt(84, 514, status, YELL)
    end

    -- ===== 操作确认框（覆盖在界面之上） =====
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
end

local function wait_release()
    repeat
        Screen.waitVblankStart()
    until Controls.read() == 0
    oldpad = 0
    prev_up, prev_down, prev_left, prev_right = false, false, false, false
    hold_up, hold_down, hold_left, hold_right = 0, 0, 0, 0
end

local function move_selection(delta)
    if #bubbles < 1 then return end
    selected = selected + delta
    while selected < 1 do
        selected = selected + #bubbles
    end
    while selected > #bubbles do
        selected = selected - #bubbles
    end

    if #bubbles <= PAGE_SIZE then
        scroll = 1
        return
    end

    if selected < scroll then
        scroll = selected
    elseif selected >= scroll + PAGE_SIZE then
        scroll = selected - PAGE_SIZE + 1
    end

    if scroll < 1 then scroll = 1 end
    local max_scroll = #bubbles - PAGE_SIZE + 1
    if scroll > max_scroll then scroll = max_scroll end
end

local function page_selection(delta)
    if #bubbles < 1 then return end
    move_selection(delta * PAGE_SIZE)
end

local function lock_home_after_edit()
    if home_locked then return true end
    local ok = false
    if Controls ~= nil and Controls.lockHomeButton ~= nil then
        ok = pcall(function()
            Controls.lockHomeButton()
        end)
    end
    if ok then
        home_locked = true
        return true
    end
    return false
end

-- ===== 危险操作二次确认：叉键确认 / 圆圈键取消 =====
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

local function reboot_now(msg)
    status = msg or "正在重启..."
    draw()
    System.wait(900)
    System.reboot()
end

local function patch_selected_title(new_title)
    if #bubbles < 1 then
        status = "未选中任何气泡"
        return false
    end
    new_title = clean_display_text(new_title)
    if new_title == nil or new_title == "" then
        status = "已取消：名称为空，未做修改"
        return false
    end
    if #new_title > 64 then new_title = utf8_safe_sub(new_title, 64) end

    local row = bubbles[selected]
    backup_before_patch()

    local db = open_db()
    local q = "UPDATE tbl_appinfo_icon SET title = '" .. sql_escape(new_title) ..
              "' WHERE titleId = '" .. sql_escape(row.titleId) .. "'"
    Database.execQuery(db, q)
    Database.close(db)

    row.title = new_title
    pending_reboot = true
    if lock_home_after_edit() then
        status = "已保存并锁定主页键。改完后按开始键重启生效"
    else
        status = "已保存。请按开始键重启生效"
    end
    return true
end

local function restore_last_backup()
    if import_title_map == nil or not System.doesFileExist(TITLE_BACKUP) then
        status = "尚未找到名字备份，无法恢复"
        return false
    end

    local ok, count = import_title_map(TITLE_BACKUP)
    if not ok then
        status = "名字恢复失败"
        return false
    end

    load_bubbles()
    pending_reboot = true
    lock_home_after_edit()
    status = "已恢复 " .. tostring(count) .. " 个气泡名称"
    return true
end

local function make_manual_backup()
    backup_before_patch()
    status = "名字备份已保存，另存完整数据库作应急"
end

-- ===== 中文选字器（不使用系统输入法）=====
-- lpp-vita 的 Keyboard 用 ascii2utf 逐字节拷进 UTF-16、回填用 &0xFF 截断，
-- 系统输入法无法显示/输入中文，故改名改为自绘选字器，用 cjk.ttf 渲染。
local ZI_TABLE = "啊阿埃挨哎唉哀皑癌蔼矮艾碍爱隘鞍氨安俺按暗岸胺案肮昂盎凹敖熬翱袄傲奥懊澳芭捌扒叭吧笆八疤巴拔跋靶把耙坝霸罢爸白柏百摆佰败拜稗斑班搬扳般颁板版扮拌伴瓣半办绊邦帮梆榜膀绑棒磅蚌镑傍谤苞胞包褒剥薄雹保堡饱宝抱报暴豹鲍爆杯碑悲卑北辈背贝钡倍狈备惫焙被奔苯本笨崩绷甭泵蹦迸逼鼻比鄙笔彼碧蓖蔽毕毙毖币庇痹闭敝弊必辟壁臂避陛鞭边编贬扁便变卞辨辩辫遍标彪膘表鳖憋别瘪彬斌濒滨宾摈兵冰柄丙秉饼炳病并玻菠播拨钵波博勃搏铂箔伯帛舶脖膊渤泊驳捕卜哺补埠不布步簿部怖擦猜裁材才财睬踩采彩菜蔡餐参蚕残惭惨灿苍舱仓沧藏操糙槽曹草厕策侧册测层蹭插叉茬茶查碴搽察岔差诧拆柴豺搀掺蝉馋谗缠铲产阐颤昌猖场尝常长偿肠厂敞畅唱倡超抄钞朝嘲潮巢吵炒车扯撤掣彻澈郴臣辰尘晨忱沉陈趁衬撑称城橙成呈乘程惩澄诚承逞骋秤吃痴持匙池迟弛驰耻齿侈尺赤翅斥炽充冲虫崇宠抽酬畴踌稠愁筹仇绸瞅丑臭初出橱厨躇锄雏滁除楚础储矗搐触处揣川穿椽传船喘串疮窗幢床闯创吹炊捶锤垂春椿醇唇淳纯蠢戳绰疵茨磁雌辞慈瓷词此刺赐次聪葱囱匆从丛凑粗醋簇促蹿篡窜摧崔催脆瘁粹淬翠村存寸磋撮搓措挫错搭达答瘩打大呆歹傣戴带殆代贷袋待逮怠耽担丹单郸掸胆旦氮但惮淡诞弹蛋当挡党荡档刀捣蹈倒岛祷导到稻悼道盗德得的蹬灯登等瞪凳邓堤低滴迪敌笛狄涤翟嫡抵底地蒂第帝弟递缔颠掂滇碘点典靛垫电佃甸店惦奠淀殿碉叼雕凋刁掉吊钓调跌爹碟蝶迭谍叠丁盯叮钉顶鼎锭定订丢东冬董懂动栋侗恫冻洞兜抖斗陡豆逗痘都督毒犊独读堵睹赌杜镀肚度渡妒端短锻段断缎堆兑队对墩吨蹲敦顿囤钝盾遁掇哆多夺垛躲朵跺舵剁惰堕蛾峨鹅俄额讹娥恶厄扼遏鄂饿恩而儿耳尔饵洱二贰发罚筏伐乏阀法珐藩帆番翻樊矾钒繁凡烦反返范贩犯饭泛坊芳方肪房防妨仿访纺放菲非啡飞肥匪诽吠肺废沸费芬酚吩氛分纷坟焚汾粉奋份忿愤粪丰封枫蜂峰锋风疯烽逢冯缝讽奉凤佛否夫敷肤孵扶拂辐幅氟符伏俘服浮涪福袱弗甫抚辅俯釜斧脯腑府腐赴副覆赋复傅付阜父腹负富讣附妇缚咐噶嘎该改概钙盖溉干甘杆柑竿肝赶感秆敢赣冈刚钢缸肛纲岗港杠篙皋高膏羔糕搞镐稿告哥歌搁戈鸽胳疙割革葛格蛤阁隔铬个各给根跟耕更庚羹埂耿梗工攻功恭龚供躬公宫弓巩汞拱贡共钩勾沟苟狗垢构购够辜菇咕箍估沽孤姑鼓古蛊骨谷股故顾固雇刮瓜剐寡挂褂乖拐怪棺关官冠观管馆罐惯灌贯光广逛瑰规圭硅归龟闺轨鬼诡癸桂柜跪贵刽辊滚棍锅郭国果裹过哈骸孩海氦亥害骇酣憨邯韩含涵寒函喊罕翰撼捍旱憾悍焊汗汉夯杭航壕嚎豪毫郝好耗号浩呵喝荷菏核禾和何合盒貉阂河涸赫褐鹤贺嘿黑痕很狠恨哼亨横衡恒轰哄烘虹鸿洪宏弘红喉侯猴吼厚候后呼乎忽瑚壶葫胡蝴狐糊湖弧虎唬护互沪户花哗华猾滑画划化话槐徊怀淮坏欢环桓还缓换患唤痪豢焕涣宦幻荒慌黄磺蝗簧皇凰惶煌晃幌恍谎灰挥辉徽恢蛔回毁悔慧卉惠晦贿秽会烩汇讳诲绘荤昏婚魂浑混豁活伙火获或惑霍货祸击圾基机畸稽积箕肌饥迹激讥鸡姬绩缉吉极棘辑籍集及急疾汲即嫉级挤几脊己蓟技冀季伎祭剂悸济寄寂计记既忌际妓继纪嘉枷夹佳家加荚颊贾甲钾假稼价架驾嫁歼监坚尖笺间煎兼肩艰奸缄茧检柬碱硷拣捡简俭剪减荐槛鉴践贱见键箭件健舰剑饯渐溅涧建僵姜将浆江疆蒋桨奖讲匠酱降蕉椒礁焦胶交郊浇骄娇嚼搅铰矫侥脚狡角饺缴绞剿教酵轿较叫窖揭接皆秸街阶截劫节桔杰捷睫竭洁结解姐戒藉芥界借介疥诫届巾筋斤金今津襟紧锦仅谨进靳晋禁近烬浸尽劲荆兢茎睛晶鲸京惊精粳经井警景颈静境敬镜径痉靖竟竞净炯窘揪究纠玖韭久灸九酒厩救旧臼舅咎就疚鞠拘狙疽居驹菊局咀矩举沮聚拒据巨具距踞锯俱句惧炬剧捐鹃娟倦眷卷绢撅攫抉掘倔爵觉决诀绝均菌钧军君峻俊竣浚郡骏喀咖卡咯开揩楷凯慨刊堪勘坎砍看康慷糠扛抗亢炕考拷烤靠坷苛柯棵磕颗科壳咳可渴克刻客课肯啃垦恳坑吭空恐孔控抠口扣寇枯哭窟苦酷库裤夸垮挎跨胯块筷侩快宽款匡筐狂框矿眶旷况亏盔岿窥葵奎魁傀馈愧溃坤昆捆困括扩廓阔垃拉喇蜡腊辣啦莱来赖蓝婪栏拦篮阑兰澜谰揽览懒缆烂滥琅榔狼廊郎朗浪捞劳牢老佬姥酪烙涝勒乐雷镭蕾磊累儡垒擂肋类泪棱楞冷厘梨犁黎篱狸离漓理李里鲤礼莉荔吏栗丽厉励砾历利傈例俐痢立粒沥隶力璃哩俩联莲连镰廉怜涟帘敛脸链恋炼练粮凉梁粱良两辆量晾亮谅撩聊僚疗燎寥辽潦了撂镣廖料列裂烈劣猎琳林磷霖临邻鳞淋凛赁吝拎玲菱零龄铃伶羚凌灵陵岭领另令溜琉榴硫馏留刘瘤流柳六龙聋咙笼窿隆垄拢陇楼娄搂篓漏陋芦卢颅庐炉掳卤虏鲁麓碌露路赂鹿潞禄录陆戮驴吕铝侣旅履屡缕虑氯律率滤绿峦挛孪滦卵乱掠略抡轮伦仑沦纶论萝螺罗逻锣箩骡裸落洛骆络妈麻玛码蚂马骂嘛吗埋买麦卖迈脉瞒馒蛮满蔓曼慢漫谩芒茫盲氓忙莽猫茅锚毛矛铆卯茂冒帽貌贸么玫枚梅酶霉煤没眉媒镁每美昧寐妹媚门闷们萌蒙檬盟锰猛梦孟眯醚靡糜迷谜弥米秘觅泌蜜密幂棉眠绵冕免勉娩缅面苗描瞄藐秒渺庙妙蔑灭民抿皿敏悯闽明螟鸣铭名命谬摸摹蘑模膜磨摩魔抹末莫墨默沫漠寞陌谋牟某拇牡亩姆母墓暮幕募慕木目睦牧穆拿哪呐钠那娜纳氖乃奶耐奈南男难囊挠脑恼闹淖呢馁内嫩能妮霓倪泥尼拟你匿腻逆溺蔫拈年碾撵捻念娘酿鸟尿捏聂孽啮镊镍涅您柠狞凝宁拧泞牛扭钮纽脓浓农弄奴努怒女暖虐疟挪懦糯诺哦欧鸥殴藕呕偶沤啪趴爬帕怕琶拍排牌徘湃派攀潘盘磐盼畔判叛乓庞旁耪胖抛咆刨炮袍跑泡呸胚培裴赔陪配佩沛喷盆砰抨烹澎彭蓬棚硼篷膨朋鹏捧碰坯砒霹批披劈琵毗啤脾疲皮匹痞僻屁譬篇偏片骗飘漂瓢票撇瞥拼频贫品聘乒坪苹萍平凭瓶评屏坡泼颇婆破魄迫粕剖扑铺仆莆葡菩蒲埔朴圃普浦谱曝瀑期欺栖戚妻七凄漆柒沏其棋奇歧畦崎脐齐旗祈祁骑起岂乞企启契砌器气迄弃汽泣讫掐恰洽牵扦钎铅千迁签仟谦乾黔钱钳前潜遣浅谴堑嵌欠歉枪呛腔羌墙蔷强抢橇锹敲悄桥瞧乔侨巧鞘撬翘峭俏窍切茄且怯窃钦侵亲秦琴勤芹擒禽寝沁青轻氢倾卿清擎晴氰情顷请庆琼穷秋丘邱球求囚酋泅趋区蛆曲躯屈驱渠取娶龋趣去圈颧权醛泉全痊拳犬券劝缺炔瘸却鹊榷确雀裙群然燃冉染瓤壤攘嚷让饶扰绕惹热壬仁人忍韧任认刃妊纫扔仍日戎茸蓉荣融熔溶容绒冗揉柔肉茹蠕儒孺如辱乳汝入褥软阮蕊瑞锐闰润若弱撒洒萨腮鳃塞赛三叁伞散桑嗓丧搔骚扫嫂瑟色涩森僧莎砂杀刹沙纱傻啥煞筛晒珊苫杉山删煽衫闪陕擅赡膳善汕扇缮墒伤商赏晌上尚裳梢捎稍烧芍勺韶少哨邵绍奢赊蛇舌舍赦摄射慑涉社设砷申呻伸身深娠绅神沈审婶甚肾慎渗声生甥牲升绳省盛剩胜圣师失狮施湿诗尸虱十石拾时什食蚀实识史矢使屎驶始式示士世柿事拭誓逝势是嗜噬适仕侍释饰氏市恃室视试收手首守寿授售受瘦兽蔬枢梳殊抒输叔舒淑疏书赎孰熟薯暑曙署蜀黍鼠属术述树束戍竖墅庶数漱恕刷耍摔衰甩帅栓拴霜双爽谁水睡税吮瞬顺舜说硕朔烁斯撕嘶思私司丝死肆寺嗣四伺似饲巳松耸怂颂送宋讼诵搜艘擞嗽苏酥俗素速粟僳塑溯宿诉肃酸蒜算虽隋随绥髓碎岁穗遂隧祟孙损笋蓑梭唆缩琐索锁所塌他它她塔獭挞蹋踏胎苔抬台泰酞太态汰坍摊贪瘫滩坛檀痰潭谭谈坦毯袒碳探叹炭汤塘搪堂棠膛唐糖倘躺淌趟烫掏涛滔绦萄桃逃淘陶讨套特藤腾疼誊梯剔踢锑提题蹄啼体替嚏惕涕剃屉天添填田甜恬舔腆挑条迢眺跳贴铁帖厅听烃汀廷停亭庭挺艇通桐酮瞳同铜彤童桶捅筒统痛偷投头透凸秃突图徒途涂屠土吐兔湍团推颓腿蜕褪退吞屯臀拖托脱鸵陀驮驼椭妥拓唾挖哇蛙洼娃瓦袜歪外豌弯湾玩顽丸烷完碗挽晚皖惋宛婉万腕汪王亡枉网往旺望忘妄威巍微危韦违桅围唯惟为潍维苇萎委伟伪尾纬未蔚味畏胃喂魏位渭谓尉慰卫瘟温蚊文闻纹吻稳紊问嗡翁瓮挝蜗涡窝我斡卧握沃巫呜钨乌污诬屋无芜梧吾吴毋武五捂午舞伍侮坞戊雾晤物勿务悟误昔熙析西硒矽晰嘻吸锡牺稀息希悉膝夕惜熄烯溪汐犀檄袭席习媳喜铣洗系隙戏细瞎虾匣霞辖暇峡侠狭下厦夏吓掀锨先仙鲜纤咸贤衔舷闲涎弦嫌显险现献县腺馅羡宪陷限线相厢镶香箱襄湘乡翔祥详想响享项巷橡像向象萧硝霄削哮嚣销消宵淆晓小孝校肖啸笑效楔些歇蝎鞋协挟携邪斜胁谐写械卸蟹懈泄泻谢屑薪芯锌欣辛新忻心信衅星腥猩惺兴刑型形邢行醒幸杏性姓兄凶胸匈汹雄熊休修羞朽嗅锈秀袖绣墟戌需虚嘘须徐许蓄酗叙旭序畜恤絮婿绪续轩喧宣悬旋玄选癣眩绚靴薛学穴雪血勋熏循旬询寻驯巡殉汛训讯逊迅压押鸦鸭呀丫芽牙蚜崖衙涯雅哑亚讶焉咽阉烟淹盐严研蜒岩延言颜阎炎沿奄掩眼衍演艳堰燕厌砚雁唁彦焰宴谚验殃央鸯秧杨扬佯疡羊洋阳氧仰痒养样漾邀腰妖瑶摇尧遥窑谣姚咬舀药要耀椰噎耶爷野冶也页掖业叶曳腋夜液一壹医揖铱依伊衣颐夷遗移仪胰疑沂宜姨彝椅蚁倚已乙矣以艺抑易邑屹亿役臆逸肄疫亦裔意毅忆义益溢诣议谊译异翼翌绎茵荫因殷音阴姻吟银淫寅饮尹引隐印英樱婴鹰应缨莹萤营荧蝇迎赢盈影颖硬映哟拥佣臃痈庸雍踊蛹咏泳涌永恿勇用幽优悠忧尤由邮铀犹油游酉有友右佑釉诱又幼迂淤于盂榆虞愚舆余俞逾鱼愉渝渔隅予娱雨与屿禹宇语羽玉域芋郁吁遇喻峪御愈欲狱育誉浴寓裕预豫驭鸳渊冤元垣袁原援辕园员圆猿源缘远苑愿怨院曰约越跃钥岳粤月悦阅耘云郧匀陨允运蕴酝晕韵孕匝砸杂栽哉灾宰载再在咱攒暂赞赃脏葬遭糟凿藻枣早澡蚤躁噪造皂灶燥责择则泽贼怎增憎曾赠扎喳渣札轧铡闸眨栅榨咋乍炸诈摘斋宅窄债寨瞻毡詹粘沾盏斩辗崭展蘸栈占战站湛绽樟章彰漳张掌涨杖丈帐账仗胀瘴障招昭找沼赵照罩兆肇召遮折哲蛰辙者锗蔗这浙珍斟真甄砧臻贞针侦枕疹诊震振镇阵蒸挣睁征狰争怔整拯正政帧症郑证芝枝支吱蜘知肢脂汁之织职直植殖执值侄址指止趾只旨纸志挚掷至致置帜峙制智秩稚质炙痔滞治窒中盅忠钟衷终种肿重仲众舟周州洲诌粥轴肘帚咒皱宙昼骤珠株蛛朱猪诸诛逐竹烛煮拄瞩嘱主著柱助蛀贮铸筑住注祝驻抓爪拽专砖转撰赚篆桩庄装妆撞壮状椎锥追赘坠缀谆准捉拙卓桌琢茁酌啄着灼浊兹咨资姿滋淄孜紫仔籽滓子自渍字鬃棕踪宗综总纵邹走奏揍租足卒族祖诅阻组钻纂嘴醉最罪尊遵昨左佐柞做作坐座亍丌兀丐廿卅丕亘丞鬲孬噩丨禺丿匕乇夭爻卮氐囟胤馗毓睾鼗丶亟鼐乜乩亓芈孛啬嘏仄厍厝厣厥厮靥赝匚叵匦匮匾赜卦卣刂刈刎刭刳刿剀剌剞剡剜蒯剽劂劁劐劓冂罔亻仃仉仂仨仡仫仞伛仳伢佤仵伥伧伉伫佞佧攸佚佝佟佗伲伽佶佴侑侉侃侏佾佻侪佼侬侔俦俨俪俅俚俣俜俑俟俸倩偌俳倬倏倮倭俾倜倌倥倨偾偃偕偈偎偬偻傥傧傩傺僖儆僭僬僦僮儇儋仝氽佘佥俎龠汆籴兮巽黉馘冁夔勹匍訇匐凫夙兕亠兖亳衮袤亵脔裒禀嬴蠃羸冫冱冽冼凇冖冢冥讠讦讧讪讴讵讷诂诃诋诏诎诒诓诔诖诘诙诜诟诠诤诨诩诮诰诳诶诹诼诿谀谂谄谇谌谏谑谒谔谕谖谙谛谘谝谟谠谡谥谧谪谫谮谯谲谳谵谶卩卺阝阢阡阱阪阽阼陂陉陔陟陧陬陲陴隈隍隗隰邗邛邝邙邬邡邴邳邶邺邸邰郏郅邾郐郄郇郓郦郢郜郗郛郫郯郾鄄鄢鄞鄣鄱鄯鄹酃酆刍奂劢劬劭劾哿勐勖勰叟燮矍廴凵凼鬯厶弁畚巯坌垩垡塾墼壅壑圩圬圪圳圹圮圯坜圻坂坩垅坫垆坼坻坨坭坶坳垭垤垌垲埏垧垴垓垠埕埘埚埙埒垸埴埯埸埤埝堋堍埽埭堀堞堙塄堠塥塬墁墉墚墀馨鼙懿艹艽艿芏芊芨芄芎芑芗芙芫芸芾芰苈苊苣芘芷芮苋苌苁芩芴芡芪芟苄苎芤苡茉苷苤茏茇苜苴苒苘茌苻苓茑茚茆茔茕苠苕茜荑荛荜茈莒茼茴茱莛荞茯荏荇荃荟荀茗荠茭茺茳荦荥荨茛荩荬荪荭荮莰荸莳莴莠莪莓莜莅荼莶莩荽莸荻莘莞莨莺莼菁萁菥菘堇萘萋菝菽菖萜萸萑萆菔菟萏萃菸菹菪菅菀萦菰菡葜葑葚葙葳蒇蒈葺蒉葸萼葆葩葶蒌蒎萱葭蓁蓍蓐蓦蒽蓓蓊蒿蒺蓠蒡蒹蒴蒗蓥蓣蔌甍蔸蓰蔹蔟蔺蕖蔻蓿蓼蕙蕈蕨蕤蕞蕺瞢蕃蕲蕻薤薨薇薏蕹薮薜薅薹薷薰藓藁藜藿蘧蘅蘩蘖蘼廾弈夼奁耷奕奚奘匏尢尥尬尴扌扪抟抻拊拚拗拮挢拶挹捋捃掭揶捱捺掎掴捭掬掊捩掮掼揲揸揠揿揄揞揎摒揆掾摅摁搋搛搠搌搦搡摞撄摭撖摺撷撸撙撺擀擐擗擤擢攉攥攮弋忒甙弑卟叱叽叩叨叻吒吖吆呋呒呓呔呖呃吡呗呙吣吲咂咔呷呱呤咚咛咄呶呦咝哐咭哂咴哒咧咦哓哔呲咣哕咻咿哌哙哚哜咩咪咤哝哏哞唛哧唠哽唔哳唢唣唏唑唧唪啧喏喵啉啭啁啕唿啐唼唷啖啵啶啷唳唰啜喋嗒喃喱喹喈喁喟啾嗖喑啻嗟喽喾喔喙嗪嗷嗉嘟嗑嗫嗬嗔嗦嗝嗄嗯嗥嗲嗳嗌嗍嗨嗵嗤辔嘞嘈嘌嘁嘤嘣嗾嘀嘧嘭噘嘹噗嘬噍噢噙噜噌噔嚆噤噱噫噻噼嚅嚓嚯囔囗囝囡囵囫囹囿圄圊圉圜帏帙帔帑帱帻帼帷幄幔幛幞幡岌屺岍岐岖岈岘岙岑岚岜岵岢岽岬岫岱岣峁岷峄峒峤峋峥崂崃崧崦崮崤崞崆崛嵘崾崴崽嵬嵛嵯嵝嵫嵋嵊嵩嵴嶂嶙嶝豳嶷巅彳彷徂徇徉後徕徙徜徨徭徵徼衢彡犭犰犴犷犸狃狁狎狍狒狨狯狩狲狴狷猁狳猃狺狻猗猓猡猊猞猝猕猢猹猥猬猸猱獐獍獗獠獬獯獾舛夥飧夤夂饣饧饨饩饪饫饬饴饷饽馀馄馇馊馍馐馑馓馔馕庀庑庋庖庥庠庹庵庾庳赓廒廑廛廨廪膺忄忉忖忏怃忮怄忡忤忾怅怆忪忭忸怙怵怦怛怏怍怩怫怊怿怡恸恹恻恺恂恪恽悖悚悭悝悃悒悌悛惬悻悱惝惘惆惚悴愠愦愕愣惴愀愎愫慊慵憬憔憧憷懔懵忝隳闩闫闱闳闵闶闼闾阃阄阆阈阊阋阌阍阏阒阕阖阗阙阚丬爿戕氵汔汜汊沣沅沐沔沌汨汩汴汶沆沩泐泔沭泷泸泱泗沲泠泖泺泫泮沱泓泯泾洹洧洌浃浈洇洄洙洎洫浍洮洵洚浏浒浔洳涑浯涞涠浞涓涔浜浠浼浣渚淇淅淞渎涿淠渑淦淝淙渖涫渌涮渫湮湎湫溲湟溆湓湔渲渥湄滟溱溘滠漭滢溥溧溽溻溷滗溴滏溏滂溟潢潆潇漤漕滹漯漶潋潴漪漉漩澉澍澌潸潲潼潺濑濉澧澹澶濂濡濮濞濠濯瀚瀣瀛瀹瀵灏灞宀宄宕宓宥宸甯骞搴寤寮褰寰蹇謇辶迓迕迥迮迤迩迦迳迨逅逄逋逦逑逍逖逡逵逶逭逯遄遑遒遐遨遘遢遛暹遴遽邂邈邃邋彐彗彖彘尻咫屐屙孱屣屦羼弪弩弭艴弼鬻屮妁妃妍妩妪妣妗姊妫妞妤姒妲妯姗妾娅娆姝娈姣姘姹娌娉娲娴娑娣娓婀婧婊婕娼婢婵胬媪媛婷婺媾嫫媲嫒嫔媸嫠嫣嫱嫖嫦嫘嫜嬉嬗嬖嬲嬷孀尕尜孚孥孳孑孓孢驵驷驸驺驿驽骀骁骅骈骊骐骒骓骖骘骛骜骝骟骠骢骣骥骧纟纡纣纥纨纩纭纰纾绀绁绂绉绋绌绐绔绗绛绠绡绨绫绮绯绱绲缍绶绺绻绾缁缂缃缇缈缋缌缏缑缒缗缙缜缛缟缡缢缣缤缥缦缧缪缫缬缭缯缰缱缲缳缵幺畿巛甾邕玎玑玮玢玟珏珂珑玷玳珀珉珈珥珙顼琊珩珧珞玺珲琏琪瑛琦琥琨琰琮琬琛琚瑁瑜瑗瑕瑙瑷瑭瑾璜璎璀璁璇璋璞璨璩璐璧瓒璺韪韫韬杌杓杞杈杩枥枇杪杳枘枧杵枨枞枭枋杷杼柰栉柘栊柩枰栌柙枵柚枳柝栀柃枸柢栎柁柽栲栳桠桡桎桢桄桤梃栝桕桦桁桧桀栾桊桉栩梵梏桴桷梓桫棂楮棼椟椠棹椤棰椋椁楗棣椐楱椹楠楂楝榄楫榀榘楸椴槌榇榈槎榉楦楣楹榛榧榻榫榭槔榱槁槊槟榕槠榍槿樯槭樗樘橥槲橄樾檠橐橛樵檎橹樽樨橘橼檑檐檩檗檫猷獒殁殂殇殄殒殓殍殚殛殡殪轫轭轱轲轳轵轶轸轷轹轺轼轾辁辂辄辇辋辍辎辏辘辚軎戋戗戛戟戢戡戥戤戬臧瓯瓴瓿甏甑甓攴旮旯旰昊昙杲昃昕昀炅曷昝昴昱昶昵耆晟晔晁晏晖晡晗晷暄暌暧暝暾曛曜曦曩贲贳贶贻贽赀赅赆赈赉赇赍赕赙觇觊觋觌觎觏觐觑牮犟牝牦牯牾牿犄犋犍犏犒挈挲掰搿擘耄毪毳毽毵毹氅氇氆氍氕氘氙氚氡氩氤氪氲攵敕敫牍牒牖爰虢刖肟肜肓肼朊肽肱肫肭肴肷胧胨胩胪胛胂胄胙胍胗朐胝胫胱胴胭脍脎胲胼朕脒豚脶脞脬脘脲腈腌腓腴腙腚腱腠腩腼腽腭腧塍媵膈膂膑滕膣膪臌朦臊膻臁膦欤欷欹歃歆歙飑飒飓飕飙飚殳彀毂觳斐齑斓於旆旄旃旌旎旒旖炀炜炖炝炻烀炷炫炱烨烊焐焓焖焯焱煳煜煨煅煲煊煸煺熘熳熵熨熠燠燔燧燹爝爨灬焘煦熹戾戽扃扈扉礻祀祆祉祛祜祓祚祢祗祠祯祧祺禅禊禚禧禳忑忐怼恝恚恧恁恙恣悫愆愍慝憩憝懋懑戆肀聿沓泶淼矶矸砀砉砗砘砑斫砭砜砝砹砺砻砟砼砥砬砣砩硎硭硖硗砦硐硇硌硪碛碓碚碇碜碡碣碲碹碥磔磙磉磬磲礅磴礓礤礞礴龛黹黻黼盱眄眍盹眇眈眚眢眙眭眦眵眸睐睑睇睃睚睨睢睥睿瞍睽瞀瞌瞑瞟瞠瞰瞵瞽町畀畎畋畈畛畲畹疃罘罡罟詈罨罴罱罹羁罾盍盥蠲钅钆钇钋钊钌钍钏钐钔钗钕钚钛钜钣钤钫钪钭钬钯钰钲钴钶钷钸钹钺钼钽钿铄铈铉铊铋铌铍铎铐铑铒铕铖铗铙铘铛铞铟铠铢铤铥铧铨铪铩铫铮铯铳铴铵铷铹铼铽铿锃锂锆锇锉锊锍锎锏锒锓锔锕锖锘锛锝锞锟锢锪锫锩锬锱锲锴锶锷锸锼锾锿镂锵镄镅镆镉镌镎镏镒镓镔镖镗镘镙镛镞镟镝镡镢镤镥镦镧镨镩镪镫镬镯镱镲镳锺矧矬雉秕秭秣秫稆嵇稃稂稞稔稹稷穑黏馥穰皈皎皓皙皤瓞瓠甬鸠鸢鸨鸩鸪鸫鸬鸲鸱鸶鸸鸷鸹鸺鸾鹁鹂鹄鹆鹇鹈鹉鹋鹌鹎鹑鹕鹗鹚鹛鹜鹞鹣鹦鹧鹨鹩鹪鹫鹬鹱鹭鹳疒疔疖疠疝疬疣疳疴疸痄疱疰痃痂痖痍痣痨痦痤痫痧瘃痱痼痿瘐瘀瘅瘌瘗瘊瘥瘘瘕瘙瘛瘼瘢瘠癀瘭瘰瘿瘵癃瘾瘳癍癞癔癜癖癫癯翊竦穸穹窀窆窈窕窦窠窬窨窭窳衤衩衲衽衿袂袢裆袷袼裉裢裎裣裥裱褚裼裨裾裰褡褙褓褛褊褴褫褶襁襦襻疋胥皲皴矜耒耔耖耜耠耢耥耦耧耩耨耱耋耵聃聆聍聒聩聱覃顸颀颃颉颌颍颏颔颚颛颞颟颡颢颥颦虍虔虬虮虿虺虼虻蚨蚍蚋蚬蚝蚧蚣蚪蚓蚩蚶蛄蚵蛎蚰蚺蚱蚯蛉蛏蚴蛩蛱蛲蛭蛳蛐蜓蛞蛴蛟蛘蛑蜃蜇蛸蜈蜊蜍蜉蜣蜻蜞蜥蜮蜚蜾蝈蜴蜱蜩蜷蜿螂蜢蝽蝾蝻蝠蝰蝌蝮螋蝓蝣蝼蝤蝙蝥螓螯螨蟒蟆螈螅螭螗螃螫蟥螬螵螳蟋蟓螽蟑蟀蟊蟛蟪蟠蟮蠖蠓蟾蠊蠛蠡蠹蠼缶罂罄罅舐竺竽笈笃笄笕笊笫笏筇笸笪笙笮笱笠笥笤笳笾笞筘筚筅筵筌筝筠筮筻筢筲筱箐箦箧箸箬箝箨箅箪箜箢箫箴篑篁篌篝篚篥篦篪簌篾篼簏簖簋簟簪簦簸籁籀臾舁舂舄臬衄舡舢舣舭舯舨舫舸舻舳舴舾艄艉艋艏艚艟艨衾袅袈裘裟襞羝羟羧羯羰羲籼敉粑粝粜粞粢粲粼粽糁糇糌糍糈糅糗糨艮暨羿翎翕翥翡翦翩翮翳糸絷綦綮繇纛麸麴赳趄趔趑趱赧赭豇豉酊酐酎酏酤酢酡酰酩酯酽酾酲酴酹醌醅醐醍醑醢醣醪醭醮醯醵醴醺豕鹾趸跫踅蹙蹩趵趿趼趺跄跖跗跚跞跎跏跛跆跬跷跸跣跹跻跤踉跽踔踝踟踬踮踣踯踺蹀踹踵踽踱蹉蹁蹂蹑蹒蹊蹰蹶蹼蹯蹴躅躏躔躐躜躞豸貂貊貅貘貔斛觖觞觚觜觥觫觯訾謦靓雩雳雯霆霁霈霏霎霪霭霰霾龀龃龅龆龇龈龉龊龌黾鼋鼍隹隼隽雎雒瞿雠銎銮鋈錾鍪鏊鎏鐾鑫鱿鲂鲅鲆鲇鲈稣鲋鲎鲐鲑鲒鲔鲕鲚鲛鲞鲟鲠鲡鲢鲣鲥鲦鲧鲨鲩鲫鲭鲮鲰鲱鲲鲳鲴鲵鲶鲷鲺鲻鲼鲽鳄鳅鳆鳇鳊鳋鳌鳍鳎鳏鳐鳓鳔鳕鳗鳘鳙鳜鳝鳟鳢靼鞅鞑鞒鞔鞯鞫鞣鞲鞴骱骰骷鹘骶骺骼髁髀髅髂髋髌髑魅魃魇魉魈魍魑飨餍餮饕饔髟髡髦髯髫髻髭髹鬈鬏鬓鬟鬣麽麾縻麂麇麈麋麒鏖麝麟黛黜黝黠黟黢黩黧黥黪黯鼢鼬鼯鼹鼷鼽鼾齄"
local EXTRA_CHARS = {"「","」","：","，","。","、","（","）","／","＋","－","Ⅰ","Ⅱ","Ⅲ","×","□","△","○","·","！","？","；","『","』","【","】","《","》","…","—","＋","％","＃","＆","＊"}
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
    local cc = (cur - 1) % PICK_COLS + 1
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
            page = (page - 1) % PICK_PAGES
        elseif edge(SCE_CTRL_RTRIGGER) then
            page = (page + 1) % PICK_PAGES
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

local function ask_for_title(current_title)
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
end

local function handle_repeat(is_down, was_down, counter, first_delay, repeat_delay, action)
    if is_down then
        if not was_down then
            action()
            return 1, true
        else
            counter = counter + 1
            if counter > first_delay and ((counter - first_delay) % repeat_delay == 0) then
                action()
            end
            return counter, true
        end
    end
    return 0, false
end

init_cjk_font()
load_theme_assets()
ensure_data_dir()
backup_original_once()
load_bubbles()

while true do
    draw()
    if pending_reboot then lock_home_after_edit() end
    local pad = Controls.read()
    local analogX, analogY = Controls.readLeftAnalog()

    local up_now = Controls.check(pad, SCE_CTRL_UP) or analogY < 116
    local down_now = Controls.check(pad, SCE_CTRL_DOWN) or analogY > 140
    local left_now = Controls.check(pad, SCE_CTRL_LTRIGGER) or analogX < 110
    local right_now = Controls.check(pad, SCE_CTRL_RTRIGGER) or analogX > 146

    if Controls.check(pad, SCE_CTRL_CROSS) and not Controls.check(oldpad, SCE_CTRL_CROSS) then
        wait_release()
        if #bubbles > 0 then
            local row = bubbles[selected]
            local new_title = ask_for_title(row.title)
            if new_title ~= nil then
                patch_selected_title(new_title)
                draw()
            end
        end
    elseif Controls.check(pad, SCE_CTRL_SQUARE) and not Controls.check(oldpad, SCE_CTRL_SQUARE) then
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
        end
    elseif Controls.check(pad, SCE_CTRL_SELECT) and not Controls.check(oldpad, SCE_CTRL_SELECT) then
        wait_release()
        load_bubbles()
    elseif Controls.check(pad, SCE_CTRL_START) and not Controls.check(oldpad, SCE_CTRL_START) then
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
        end
    elseif Controls.check(pad, SCE_CTRL_CIRCLE) and not Controls.check(oldpad, SCE_CTRL_CIRCLE) then
        wait_release()
        if pending_reboot then
            status = "请按开始键重启以应用改动"
        else
            status = "请按开始键重启"
        end
    else
        hold_up, prev_up = handle_repeat(up_now and not down_now, prev_up, hold_up, 16, 3, function() move_selection(-1) end)
        hold_down, prev_down = handle_repeat(down_now and not up_now, prev_down, hold_down, 16, 3, function() move_selection(1) end)
        hold_left, prev_left = handle_repeat(left_now and not right_now, prev_left, hold_left, 18, 6, function() page_selection(-1) end)
        hold_right, prev_right = handle_repeat(right_now and not left_now, prev_right, hold_right, 18, 6, function() page_selection(1) end)
    end

    oldpad = pad
    Screen.waitVblankStart()
end
