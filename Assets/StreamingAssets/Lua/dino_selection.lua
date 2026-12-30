-- The preview uses the same stride and poses as the rider, without a world update.
local Data = require("dino_data")
local Config = require("dino_config")
local I = require("input")
local fx = require("fx")
local roster = Data.starters
local Selection = {}
local widgets, index, elapsed, frame, onAction
local gold, cream, sage = "#F4BD65", "#FFF1CF", "#C1CA93"
local portraitY = 891

local function portraitX(i)
    return 838 + (i - (#roster + 1) / 2) * 168
end

local function widget(name)
    widgets[#widgets + 1] = name
    return name
end

local function icon(name, sprite, x, y, w, h)
    Host.ui.icon(widget(name), sprite, x / 1920, y / 1080, w, h)
end

local function label(name, text, x, y, size, color, face, width)
    Host.ui.label(widget(name), text, x / 1920, y / 1080, size, color, "center", face, width)
end

function Selection.key()
    return roster[index]
end

local function showPose(sprite)
    Host.ui.setIcon("pick_run", sprite)
    Host.ui.setIcon("pick_shadow", sprite)
end

local function choose(i)
    if index == i then return end
    if index then fx.sound("tick", .5) end
    index, elapsed, frame = i, 0, 1
    local key = roster[i]
    local d = Data.mounts[key]
    for j, other in ipairs(roster) do
        local selected = j == i
        local name = "pick_" .. other
        Host.ui.setButtonColors(name, selected and "#FFFFFF" or "#BCBAA6", cream)
        Host.ui.setScale(name, selected and 1.18 or .94)
        Host.ui.setOffset(name, 0, selected and -9 or 0)
    end
    Host.ui.setPos("pick_marker", portraitX(i) / 1920, (portraitY - 112) / 1080)
    showPose(d.run[1])
    local scale = key == "trex" and .72 or 1
    Host.ui.setScale("pick_run", scale)
    Host.ui.setScale("pick_shadow", scale)
    Host.ui.setIcon("pick_emblem", "Hud/emblem_" .. key)
    Host.ui.setText("pick_title", d.label)
    Host.ui.setText("pick_skill", d.skillName)
    Host.ui.setText("pick_trigger", d.active and "ACTIVE   /   SPACE" or "PASSIVE")
    local duration = d.chargeDur or d.guardDur or d.jumpDur or d.flyDur
    local description = d.summary
    if d.boostMul then
        description = string.format(d.summary, d.boostMul, d.boostDur)
    elseif d.chargeMul then
        description = string.format(d.summary, d.chargeMul, d.chargeDur)
    elseif duration then
        description = string.format(d.summary, duration)
    end
    Host.ui.setText("pick_desc", description)
    Host.ui.setText("pick_speed", math.floor(d.speedMul * 100 + .5) .. "%")
    Host.ui.setText("pick_stamina", d.staminaSeconds .. " s")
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
    Host.ui.panel(widget("pick_backdrop"), .5, .5, 6000, 6000, "#141708")
    icon("pick_field", "Hud/selection_clearing", 960, 540, 1920, 1080)
    local firstPose = Data.mounts[roster[1]].run[1]
    icon("pick_shadow", firstPose, 1233, 469, 556, 584)
    Host.ui.setColor("pick_shadow", "#2A180D61")
    icon("pick_run", firstPose, 1250, 447, 556, 584)

    -- The shaded left side of the clearing doubles as the reading area.
    local x = 427
    label("pick_heading", "CHOOSE YOUR DINO", x, 112, 28, gold)
    label("pick_title", "", x, 182, 61, "#FFFFFF", "stat", 694)
    icon("pick_emblem", "Hud/emblem_comps", x, 311, 148, 148)
    label("pick_skill", "", x, 418, 43, cream)
    label("pick_trigger", "", x, 468, 24, gold)
    label("pick_desc", "", x, 556, 29, cream)
    local titles = { "SPEED", "STAMINA", "SKILL USES" }
    for i, stat in ipairs({ "speed", "stamina", "uses" }) do
        local column = x + (i - 2) * 209
        label("pick_stat_" .. stat, titles[i], column, 659, 23, sage)
        label("pick_" .. stat, "", column, 705, 36, cream)
    end

    -- The portrait itself is the hit target for both mouse and touch.
    for i, key in ipairs(roster) do
        local slot, name = i, "pick_" .. key
        Host.ui.button(widget(name), "", portraitX(i) / 1920, portraitY / 1080, 135, 135,
            function() if index then choose(slot) end end)
        Host.ui.setIcon(name, "Hud/" .. key)
    end
    icon("pick_marker", "Hud/selection_marker", portraitX(1), portraitY - 112, 40, 29)
    Host.ui.button(widget("pick_back"), "", 132 / 1920, portraitY / 1080, 126, 126, back, "popup_home")
    Host.ui.button(widget("pick_start"), "", 1666 / 1920, portraitY / 1080, 394, 133, confirm, "popup_start_run")
    Host.ui.setButtonColors("pick_back", "#FFFFFF", cream)
    Host.ui.setButtonColors("pick_start", "#FFFFFF", cream)
    label("pick_hint", "<color=#F4BD65>A / D</color>   SELECT       <color=#F4BD65>ENTER</color>   START       <color=#F4BD65>ESC</color>   BACK",
        838, 1015, 23, cream)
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
        showPose(run[frame])
    end
end

return Selection
