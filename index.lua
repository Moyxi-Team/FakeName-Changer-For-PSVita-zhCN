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
local save_reminder_shown = false -- 改名实时生效提醒只弹一次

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
        pcall(System.copyFile, APP_DB, ORIGINAL_BACKUP)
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
    pcall(System.copyFile, APP_DB, LAST_BACKUP)
    backup_original_once()
end

local function open_db()
    local ok, db = pcall(Database.open, APP_DB)
    if ok and db ~= nil then return db end
    return nil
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
    if db == nil then return false end
    local q = "SELECT titleId, title FROM tbl_appinfo_icon " ..
              "WHERE titleId IS NOT NULL AND title IS NOT NULL " ..
              "ORDER BY titleId COLLATE NOCASE"
    local ok, rows = pcall(Database.execQuery, db, q)
    pcall(Database.close, db)

    if not ok or rows == nil then return false end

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
    if db == nil then
        status = "app.db 打开失败（可能被系统占用）"
        return
    end
    local q = "SELECT titleId, title FROM tbl_appinfo_icon " ..
              "WHERE titleId IS NOT NULL AND title IS NOT NULL " ..
              "ORDER BY title COLLATE NOCASE"
    local ok, rows = pcall(Database.execQuery, db, q)
    pcall(Database.close, db)
    if not ok then
        status = "读取 app.db 失败（可能被系统占用）"
        return
    end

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
    draw_label(372, 106, "选中后按圆圈键改名", WHITE, true)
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

    draw_label(84, 416, "按键说明 - 危险操作需二次确认", WHITE, true)
    txt(84, 436, "移动: 十字键 / 左摇杆", YELL)
    txt(470, 436, "翻页: L / R 肩键", YELL)
    txt(84, 456, "○ 圆圈键: 改名", YELL)
    txt(470, 456, "□ 方块键: 备份", YELL)
    txt(84, 476, "× 叉键: 返回退出", YELL)
    txt(470, 476, "选择键: 刷新 / 开始键: 应用", YELL)

    local hint_left = "△ 三角键: 恢复备份"
    local hint_right = "主页键: 按 PS 可直接退出，改动实时生效"
    if pending_reboot then
        hint_right = "按 PS 可直接退出，改动实时生效，重建数据库会恢复"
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
        txt(210, 344, "○ 圆圈键: 确认执行", YELL)
        txt(210, 368, "× 叉键: 取消返回", YELL)
    end

    Graphics.termBlend()
    Screen.flip()
end

local function wait_release()
    -- 防护：某些运行环境/插件会让 Controls.read() 长时间非零，
    -- 无上限等待会让所有功能键一起假死。最多等 90 帧（约 1.5 秒）后强制放行。
    local frames = 0
    repeat
        Screen.waitVblankStart()
        frames = frames + 1
    until Controls.read() == 0 or frames >= 90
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
    -- 不锁定 PS 主页键：改完名可直接按 PS 退回主界面
    return false
end

-- ===== 危险操作二次确认：圆圈键确认 / 叉键返回 =====
local function ask_confirm(title, lines)
    confirm_box = { title = title, lines = lines }
    wait_release()
    while true do
        draw()
        local pad = Controls.read()
        if Controls.check(pad, SCE_CTRL_CIRCLE) and not Controls.check(oldpad, SCE_CTRL_CIRCLE) then
            confirm_box = nil
            wait_release()
            return true
        elseif (Controls.check(pad, SCE_CTRL_CROSS) or Controls.check(pad, SCE_CTRL_TRIANGLE))
                and not (Controls.check(oldpad, SCE_CTRL_CROSS) or Controls.check(oldpad, SCE_CTRL_TRIANGLE)) then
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
    if db == nil then
        status = "改名失败：app.db 打开失败（可能被系统占用）"
        return false
    end
    local q = "UPDATE tbl_appinfo_icon SET title = '" .. sql_escape(new_title) ..
              "' WHERE titleId = '" .. sql_escape(row.titleId) .. "'"
    local ok = pcall(Database.execQuery, db, q)
    pcall(Database.close, db)
    if not ok then
        status = "改名失败：写入 app.db 失败（可能被系统占用）"
        return false
    end

    row.title = new_title
    pending_reboot = true
    status = "已改名，实时生效，不重启，重建数据库会恢复原名"

    -- 首次改名后提醒一次：改动实时生效，但重建数据库会恢复；询问是否备份当前名字
    if not save_reminder_shown then
        save_reminder_shown = true
        if ask_confirm("改名已实时生效", {
            "名字已实时生效，桌面立即更新，不用重启。",
            "注意：重建数据库会恢复成原来的名字。",
            "建议备份当前名字，重建后可按 △ 恢复。",
            "是否现在备份？ ○ 备份 / × 暂不",
        }) then
            backup_before_patch() -- 备份改名后的当前状态
            status = "已备份当前名字，重建数据库后可按 △ 恢复"
        else
            status = "未备份。重建数据库会恢复原名"
        end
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
    status = "已恢复 " .. tostring(count) .. " 个气泡名称，实时生效，不重启，重建数据库会恢复"
    return true
end

local function make_manual_backup()
    backup_before_patch()
    status = "名字备份已保存，另存完整数据库作应急"
end

local function ask_for_title(current_title)
    -- 引擎 eboot.bin 已修复 ascii2utf/utf2ascii，系统输入法可正常显示/输入中文
    local initial = utf8_safe_sub(clean_display_text(current_title or ""), 64)
    local ok_start = pcall(function()
        -- 不能用 OPT_NO_ASSISTANCE：它禁用候选词转换，中文拼音将无法选字上屏
        Keyboard.start("气泡改名助手", initial, 64, TYPE_DEFAULT, MODE_TEXT,
                       OPT_NO_AUTOCAP)
    end)
    if not ok_start then
        status = "键盘启动失败，当前运行环境可能不支持"
        return nil
    end

    local kb_frames = 0
    while true do
        draw()
        local st = Keyboard.getState()
        kb_frames = kb_frames + 1
        if kb_frames > 10800 then
            pcall(Keyboard.clear)
            status = "输入超时，已取消"
            return nil
        end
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
    -- 不锁 PS 键，按 PS 可直接回主界面
    local pad = Controls.read()
    local analogX, analogY = Controls.readLeftAnalog()

    local up_now = Controls.check(pad, SCE_CTRL_UP) or analogY < 116
    local down_now = Controls.check(pad, SCE_CTRL_DOWN) or analogY > 140
    local left_now = Controls.check(pad, SCE_CTRL_LTRIGGER) or analogX < 110
    local right_now = Controls.check(pad, SCE_CTRL_RTRIGGER) or analogX > 146

    if Controls.check(pad, SCE_CTRL_CIRCLE) and not Controls.check(oldpad, SCE_CTRL_CIRCLE) then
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
            "本操作不用重启主机。",
        }) then
            make_manual_backup()
        else
            status = "已取消备份，未做任何修改"
        end
    elseif Controls.check(pad, SCE_CTRL_TRIANGLE) and not Controls.check(oldpad, SCE_CTRL_TRIANGLE) then
        wait_release()
        if not System.doesFileExist(TITLE_BACKUP) then
            status = "尚未找到名字备份，无法恢复"
        elseif ask_confirm("确认恢复备份", {
            "将用最近一次的名字备份覆盖当前气泡名称。",
            "恢复后实时生效，不用重启主机。",
        }) then
            local ok = restore_last_backup()
            draw()
            if not ok then
                status = "恢复失败"
            end
        else
            status = "已取消恢复"
        end
    elseif Controls.check(pad, SCE_CTRL_SELECT) and not Controls.check(oldpad, SCE_CTRL_SELECT) then
        wait_release()
        load_bubbles()
    elseif Controls.check(pad, SCE_CTRL_START) and not Controls.check(oldpad, SCE_CTRL_START) then
        wait_release()
        if ask_confirm("应用", {
            "改动已是实时生效的，不用重启主机。",
            "按确认将刷新列表以同步显示。",
            "重建数据库会恢复原名，建议用 □ 备份。",
        }) then
            load_bubbles()
            status = "已应用"
        else
            status = "已取消应用"
        end
    elseif Controls.check(pad, SCE_CTRL_CROSS) and not Controls.check(oldpad, SCE_CTRL_CROSS) then
        wait_release()
        System.exit()
    else
        hold_up, prev_up = handle_repeat(up_now and not down_now, prev_up, hold_up, 16, 3, function() move_selection(-1) end)
        hold_down, prev_down = handle_repeat(down_now and not up_now, prev_down, hold_down, 16, 3, function() move_selection(1) end)
        hold_left, prev_left = handle_repeat(left_now and not right_now, prev_left, hold_left, 18, 6, function() page_selection(-1) end)
        hold_right, prev_right = handle_repeat(right_now and not left_now, prev_right, hold_right, 18, 6, function() page_selection(1) end)
    end

    oldpad = pad
    Screen.waitVblankStart()
end
