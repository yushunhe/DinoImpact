-- The preview uses the same stride and poses as the rider, without a world update.
local Data = require("dino_data")
local Config = require("dino_config")
local I = require("input")
local fx = require("fx")
local C = Config.colors
local roster = Data.starters
local Selection = {}
local widgets, index, elapsed, frame, onAction
local gold, cream, mint = "#FFCF65", "#FFF4D7", "#91E3CC"

local function widget(name)
    widgets[#widgets + 1] = name
    return name
end

local function icon(name, sprite, x, y, w, h)
    Host.ui.icon(widget(name), sprite, x / 1920, y / 1080, w, h)
end

local function label(name, text, x, y, size, color, align)
    Host.ui.label(widget(name), text, x / 1920, y / 1080, size, color, align or "center")
end

function Selection.key()
    return roster[index]
end

local function choose(i)
    if index == i then return end
    if index then fx.sound("tick", .5) end
    index, elapsed, frame = i, 0, 1
    local key = roster[i]
    local d = Data.mounts[key]
    for j, other in ipairs(roster) do
        local selected = j == i
        Host.ui.setButtonColors("pick_" .. other, selected and gold or "#153734", cream)
        Host.ui.setColor("pick_name_" .. other, selected and "#192825" or cream)
        Host.ui.setScale("pick_face_" .. other, selected and 1.09 or .92)
    end
    Host.ui.setPos("pick_glow", 110 / 1920, (198 + (i - 1) * 112) / 1080)
    Host.ui.setIcon("pick_run", d.run[1])
    Host.ui.setScale("pick_run", key == "trex" and .72 or 1)
    Host.ui.setIcon("pick_emblem", "Hud/emblem_" .. key)
    Host.ui.setText("pick_title", d.label)
    Host.ui.setText("pick_skill", d.skillName)
    Host.ui.setText("pick_trigger", d.active and "ACTIVE   /   SPACE" or "PASSIVE   /   AUTOMATIC")
    local duration = d.chargeDur or d.jumpDur or d.flyDur
    local description = d.summary
    if d.boostMul then
        description = string.format(d.summary, d.boostMul, d.boostDur)
    elseif duration then
        description = string.format(d.summary, duration)
    end
    Host.ui.setText("pick_desc", description)
    Host.ui.setText("pick_speed", math.floor(d.speedMul * 100 + .5) .. "%")
    Host.ui.setText("pick_stamina", Config.mount.staminaSeconds .. " s")
    Host.ui.setText("pick_uses", tostring(d.uses))
end

local function confirm()
    if not index then return end
    fx.sound("click", .7)
    onAction("confirm_mount")
end

local function back()
    if not index then return end
    fx.sound("click", .7)
    onAction("menu")
end

function Selection.init(action)
    onAction, widgets, index = action, {}, nil
    Host.ui.panel(widget("pick_backdrop"), .5, .5, 6000, 6000, "#091C1E")
    icon("pick_field", "Hud/selection_field", 960, 540, 1920, 1080)
    label("pick_heading", "CHOOSE A DINO", 261, 83, 39, gold)
    label("pick_title", "", 888, 83, 52, cream)
    label("pick_details", "SKILL GUIDE", 1576, 83, 39, gold)

    -- The full row is clickable. Portraits and text let pointer events through.
    for i, key in ipairs(roster) do
        local y = 198 + (i - 1) * 112
        local slot = i
        Host.ui.button(widget("pick_" .. key), "", 261 / 1920, y / 1080, 418, 96,
            function() if index then choose(slot) end end, "roster")
        label("pick_name_" .. key, Data.mounts[key].label, 176, y, 24, cream, "left")
    end
    icon("pick_glow", "Hud/skill_glow", 110, 198, 142, 142)
    for i, key in ipairs(roster) do
        icon("pick_face_" .. key, "Hud/" .. key, 110, 198 + (i - 1) * 112, 96, 96)
    end

    icon("pick_shadow", "shadow", 896, 548, 258, 186)
    icon("pick_run", Data.mounts.comps.run[1], 888, 535, 530, 614)
    icon("pick_emblem", "Hud/emblem_comps", 1576, 280, 192, 192)
    label("pick_skill", "", 1576, 423, 43, gold)
    label("pick_trigger", "", 1576, 480, 23, mint)
    label("pick_desc", "", 1576, 584, 26, cream)
    local titles = { "RUN SPEED", "STAMINA", "SKILL USES" }
    for i, stat in ipairs({ "speed", "stamina", "uses" }) do
        local y = 731 + (i - 1) * 66
        label("pick_stat_" .. stat, titles[i], 1366, y, 23, mint, "left")
        label("pick_" .. stat, "", 1786, y, 31, cream, "right")
    end
    Host.ui.button(widget("pick_back"), "BACK", 261 / 1920, 996 / 1080, 346, 68, back, "home")
    Host.ui.button(widget("pick_start"), "START RUN", 1576 / 1920, 996 / 1080, 434, 78, confirm, "start")
    Host.ui.setButtonColors("pick_back", "#173D36", cream)
    Host.ui.setButtonColors("pick_start", C.buttonHi, C.darkText)
    label("pick_hint", "<color=#FFCF65>W / S</color>   SELECT       <color=#FFCF65>ENTER</color>   START       <color=#FFCF65>ESC</color>   BACK",
        888, 996, 23, cream)
    if Host.ui.fitGroup then Host.ui.fitGroup("pick_") end
    for _, name in ipairs(widgets) do Host.ui.show(name, false) end
end

function Selection.open(starter)
    for _, name in ipairs(widgets) do Host.ui.show(name, true) end
    for i, key in ipairs(roster) do
        if key == starter then choose(i) return end
    end
    choose(1)
end

function Selection.close()
    if not index then return end
    index = nil
    for _, name in ipairs(widgets) do Host.ui.show(name, false) end
end

function Selection.update(dt)
    if I.back() then back() return end
    if I.down() or I.right() then choose(index % #roster + 1)
    elseif I.up() or I.left() then choose((index - 2) % #roster + 1) end
    if I.confirm() then confirm() return end

    local run = Data.mounts[roster[index]].run
    elapsed = (elapsed + dt) % (#run * run.frameTime)
    -- Round away floating-point drift at exact frame boundaries, including the wrap.
    local nextFrame = 1 + math.floor(elapsed / run.frameTime + 1e-7) % #run
    if nextFrame ~= frame then
        frame = nextFrame
        Host.ui.setIcon("pick_run", run[frame])
    end
end

return Selection
