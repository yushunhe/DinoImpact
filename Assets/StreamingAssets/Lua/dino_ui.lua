-- All HUD and menus are built from Lua through Host.ui.
-- Animation is driven by fx.lua (easing + tweens); keyboard navigation is
-- handled here so every screen can be driven without a mouse.
-- HUD follows the design sketch in section 2, with live mount and ammo badges.
local Config = require("dino_config")
local Data = require("dino_data")
local Dino = require("dino_dinos")
local U = require("util")
local I = require("input")
local fx = require("fx")

local C = Config.colors
local R = Config.run
local UI = {
    onAction = nil,
    cache = {},
    hudNames = {},
    menuNames = {},
    pauseNames = {},
    resultsNames = {},
    screen = nil,
    index = 1,
    lastEggs = 0,
    lastMounts = 0,
    titleT = 0,
    displayT = 0,
    fade = { a = 0, color = C.ink },
    toast = { y = .30, a = 1, s = 1 },
}

-- BUTTONS: which Lua action each button triggers, per screen.
local SCREENS = {
    menu = {
        { name = "menu_start", action = "start" },
    },
    pause = {
        { name = "pause_resume", action = "resume" },
        { name = "pause_restart", action = "restart" },
        { name = "pause_menu", action = "menu" },
    },
    results = {
        { name = "results_retry", action = "retry" },
        { name = "results_menu", action = "menu" },
    },
}

local function performAction(name)
    fx.sound("click", .7)
    if name == "window_size" then
        Host.ui.cycleWindowSize()
        UI.displayT = 0
    elseif UI.onAction then
        UI.onAction(name)
    end
end

local function action(name)
    return function() performAction(name) end
end

local function setText(name, text)
    if UI.cache[name] ~= text then
        UI.cache[name] = text
        Host.ui.setText(name, text)
    end
end

local function showAll(names, visible)
    for i = 1, #names do Host.ui.show(names[i], visible) end
end

local function styleButton(name)
    Host.ui.setButtonColors(name, C.button, C.white)
end

-- Scale pop: jump to `amount`, then ease back to 1.
local function popLabel(name, amount, dur)
    amount = amount or 1.3
    dur = dur or .12
    Host.ui.setScale(name, amount)
    fx.to(dur, { s = amount }, { s = 1 }, fx.ease.quad_out, nil, "pop_" .. name,
        function(t) Host.ui.setScale(name, t.s) end)
end

local function popIn(names, delay)
    for i = 1, #names do
        local n = names[i]
        Host.ui.setScale(n, .85)
        fx.after((delay or 0) + (i - 1) * .04, function()
            fx.to(.32, { s = .85 }, { s = 1 }, fx.ease.back_out, nil, "popin_" .. n,
                function(t) Host.ui.setScale(n, t.s) end)
        end, "popin_wait_" .. n)
    end
end

-- ------------------------------------------------------------------ fade / flash

local function applyFade()
    Host.ui.setFade(UI.fade.a, UI.fade.color)
end

function UI.fadeTo(a, dur, color, done)
    if color then UI.fade.color = color end
    fx.to(dur or .3, UI.fade, { a = a }, fx.ease.quad_in_out,
        function() applyFade(); if done then done() end end,
        "fade", function() applyFade() end)
end

function UI.flash(color, dur)
    UI.fade.color = color or "#FFFFFF"
    UI.fade.a = .8
    applyFade()
    fx.to(dur or .35, UI.fade, { a = 0 }, fx.ease.quad_out,
        function() UI.fade.color = C.ink; applyFade() end,
        "fade", function() applyFade() end)
end

function UI.transitionIn(dur)
    UI.fade.a = 1
    UI.fade.color = C.ink
    applyFade()
    UI.fadeTo(0, dur or .35)
end

-- ------------------------------------------------------------------ init

-- Keep the icon and number on a common anchor so they stay registered on
-- different aspect ratios. Offsets and sizes are in the 1920x1080 canvas.
local function buildHud()
    local function place(name, dx, dy)
        Host.ui.setOffset(name, dx, dy)
        table.insert(UI.hudNames, name)
    end
    local function icon(name, sprite, anchor, dx, dy, w, h)
        Host.ui.icon(name, "Hud/" .. sprite, anchor, 0, w, h)
        place(name, dx, dy)
    end
    local function number(name, anchor, dx, dy, size, width, face)
        Host.ui.label(name, "", anchor, 0, size, "#FFFFFF", "center", face or "stat", width)
        place(name, dx, dy)
    end

    for i = 1, R.hpMax do
        local dx = (i - (R.hpMax + 1) / 2) * 68
        icon("hud_heart_" .. i, "empty", .5, dx, 60, 64, 64)
    end

    -- The 3x pixel frame has an 82x6 opening and a recessed timer on the right.
    Host.ui.bar("hud_stamina", .5, 0, 250, 22, "#282225", C.accent2)
    place("hud_stamina", -12, 116)
    icon("hud_stamina_frame", "stamina", .5, 0, 116, 348, 42)
    number("hud_stamina_time", .5, 138, 116, 26, 54)

    for i, stat in ipairs({ "distance", "eggs", "kills", "mounts" }) do
        local dy = 164 + (i - 1) * 92
        icon("hud_t_" .. stat, stat, 0, 156, dy, 240, 80)
        number("hud_" .. stat, 0, 188, dy, 40, 144)
    end

    local function badge(name, sprite, counter, dy)
        icon(name, sprite, 1, -136, dy, 176, 176)
        if name == "hud_mount" then
            Host.ui.icon("hud_expression", "Hud/active_comps", 1, 0, 176, 176)
            Host.ui.setOffset("hud_expression", -136, dy)
        end
        icon(counter .. "_frame", "counter", 1, -72, dy + 56, 64, 64)
        number(counter, 1, -72, dy + 56, 50, 48, "badge")
    end
    icon("hud_quiver_base", "arrows_0", 1, -136, 192, 176, 176)
    badge("hud_quiver", "white_arrows_3", "hud_arrows", 192)
    Host.ui.icon("hud_skill_glow", "Hud/skill_glow", 1, 0, 240, 240)
    Host.ui.setOffset("hud_skill_glow", -136, 400)
    badge("hud_mount", "comps", "hud_uses", 400)

    Host.ui.icon("hud_prompt_bg", "Hud/ribbon", .5, 0, 648, 42)
    Host.ui.label("hud_prompt", "", .5, 0, 24, C.buttonHi, "center")
    Host.ui.setOffset("hud_prompt_bg", 0, 166)
    Host.ui.setOffset("hud_prompt", 0, 166)
    Host.ui.icon("hud_hint_bg", "Hud/ribbon", .5, .95, 864, 56)
    Host.ui.label("hud_hint", "", .5, .95, 20, C.white, "center")
    Host.ui.label("hud_toast", "", .5, .24, 48, C.accent, "center", "stat", 190)
    table.insert(UI.hudNames, "hud_hint_bg")
    table.insert(UI.hudNames, "hud_hint")
end

function UI.init()
    buildHud()

    -- Title -----------------------------------------------------------------
    Host.ui.backdrop("menu_bg", "Dino/title_cover", C.ink)
    Host.ui.panel("menu_card", .5, .815, 760, 350, C.panel)
    Host.ui.label("menu_title", Config.title, .5, .697, 64, C.accent, "center")
    Host.ui.label("menu_best", "BEST  0", .5, .75, 22, C.white, "center")
    Host.ui.button("menu_start", "CHOOSE DINO", .5, .805, 344, 60, action("start"), "start")
    Host.ui.label("menu_footer", "PRESS ENTER TO CHOOSE", .5, .872, 18, C.white, "center")
    Host.ui.label("menu_controls", "A/D STEER    W CENTER    S STOP    J SHOOT    K MOUNT    SPACE SKILL", .5, .951, 18, C.muted, "center")
    UI.menuNames = {
        "menu_bg", "menu_card", "menu_title", "menu_best", "menu_start", "menu_controls", "menu_footer",
    }
    styleButton("menu_start")

    -- Pause -----------------------------------------------------------------
    Host.ui.panel("pause_bg", .5, .5, 1920, 1080, C.ink)
    Host.ui.label("pause_title", "PAUSED", .5, .26, 78, C.accent, "center")
    Host.ui.button("pause_resume", "RESUME", .5, .46, 380, 70, action("resume"), "resume")
    Host.ui.button("pause_restart", "RESTART", .5, .57, 380, 70, action("restart"), "retry")
    Host.ui.button("pause_menu", "MAIN MENU", .5, .68, 380, 70, action("menu"), "home")
    styleButton("pause_resume"); styleButton("pause_restart"); styleButton("pause_menu")
    UI.pauseNames = { "pause_bg", "pause_title", "pause_resume", "pause_restart", "pause_menu" }

    if Host.ui.windowSize then
        for _, choice in ipairs({
            { screen = "menu", names = UI.menuNames, y = .871, h = 52 },
            { screen = "pause", names = UI.pauseNames, y = .81 },
        }) do
            local name = choice.screen .. "_window"
            Host.ui.button(name, "WINDOW SIZE   " .. Host.ui.windowSize(), .5, choice.y, 440, choice.h or 64,
                action("window_size"), "window")
            styleButton(name)
            table.insert(choice.names, name)
            table.insert(SCREENS[choice.screen], { name = name, action = "window_size" })
        end
        Host.ui.setPos("menu_footer", .5, .92)
        Host.ui.setText("menu_footer", "ARROWS / WASD TO SELECT      ENTER TO CONFIRM")
    end

    -- Results ---------------------------------------------------------------
    Host.ui.panel("results_bg", .5, .5, 1920, 1080, C.ink)
    Host.ui.label("results_title", "GAME OVER", .5, .18, 76, C.red, "center")
    Host.ui.label("results_reason", "", .5, .265, 24, C.muted, "center")
    Host.ui.label("results_score", "SCORE 0", .5, .36, 52, C.accent, "center")
    Host.ui.label("results_d1", "", .5, .45, 24, C.white, "center")
    Host.ui.label("results_d2", "", .5, .505, 24, C.white, "center")
    Host.ui.label("results_best", "", .5, .585, 24, C.gold, "center")
    Host.ui.button("results_retry", "RUN AGAIN", .5, .69, 380, 70, action("retry"), "retry")
    Host.ui.button("results_menu", "MAIN MENU", .5, .79, 380, 70, action("menu"), "home")
    styleButton("results_retry"); styleButton("results_menu")
    UI.resultsNames = {
        "results_bg", "results_title", "results_reason", "results_score",
        "results_d1", "results_d2", "results_best", "results_retry", "results_menu",
    }

    UI.showHud(false)
    UI.showPause(false)
    UI.showResults(false)
    UI.showMenu(true)
    UI.fade.a = 0
    applyFade()
    Host.ui.setVignette(false)
end

-- ------------------------------------------------------------------ screens

local function clearSelection()
    for _, screen in pairs(SCREENS) do
        for _, b in ipairs(screen) do
            Host.ui.setButtonColors(b.name, C.button, C.white)
        end
    end
end

local function refreshSelection()
    clearSelection()
    if not UI.screen then return end
    local list = SCREENS[UI.screen]
    if not list then return end
    for i, b in ipairs(list) do
        if i == UI.index then
            Host.ui.setButtonColors(b.name, C.buttonHi, C.darkText)
        end
    end
end

local function setActive(screen)
    UI.screen = screen
    UI.displayT = 0
    if screen and SCREENS[screen] then
        if UI.index > #SCREENS[screen] then UI.index = 1 end
        if UI.index < 1 then UI.index = 1 end
    end
    refreshSelection()
end

function UI.showMenu(v)
    showAll(UI.menuNames, v)
    if v then setActive("menu")
    elseif UI.screen == "menu" then setActive(nil) end
end

local function showPrompt(visible)
    Host.ui.show("hud_prompt", visible)
    Host.ui.show("hud_prompt_bg", visible)
end

local function showSkill(v)
    Host.ui.show("hud_expression", v)
    Host.ui.show("hud_skill_glow", v)
end

function UI.showHud(v)
    showAll(UI.hudNames, v)
    showSkill(v and UI.cache.activePortrait ~= nil)
    showPrompt(v and UI.cache.hud_prompt ~= nil)
    if v then setActive(nil) else Host.ui.show("hud_toast", false) end
end

function UI.showPause(v)
    showAll(UI.pauseNames, v)
    if v then setActive("pause") end
end

function UI.showResults(v)
    showAll(UI.resultsNames, v)
    if v then setActive("results") end
end

-- ------------------------------------------------------------------ navigation

function UI.handleNav()
    if not UI.screen then return false end
    local list = SCREENS[UI.screen]
    if not list or #list < 2 then return false end
    local moved = 0
    if I.down() or I.right() then moved = 1
    elseif I.up() or I.left() then moved = -1 end
    if moved ~= 0 then
        UI.index = ((UI.index - 1 + moved) % #list) + 1
        refreshSelection()
        fx.sound("tick", .5)
        return true
    end
    return false
end

function UI.activateSelected()
    if not UI.screen then return false end
    local list = SCREENS[UI.screen]
    if not list then return false end
    local b = list[UI.index]
    if not b or not UI.onAction then return false end
    performAction(b.action)
    return true
end

-- ------------------------------------------------------------------ hud

function UI.setBest(best)
    UI.cache.menu_best = nil
    setText("menu_best", "BEST  " .. U.comma(best or 0))
end

function UI.resetRun()
    UI.cache = {}
    UI.lastEggs, UI.lastMounts = 0, 0
    UI.showMenu(false)
    UI.showPause(false)
    UI.showResults(false)
    UI.showHud(true)
    Host.ui.show("hud_toast", false)
    Host.ui.setVignette(false)
    UI.transitionIn(.35)
    fx.sound("gate", .8)
end

local function showToast(text)
    Host.ui.show("hud_toast", true)
    Host.ui.setText("hud_toast", text)
    Host.ui.setPos("hud_toast", .5, .30)
    Host.ui.setColor("hud_toast", fx.rgba(C.accent, 1))
    Host.ui.setScale("hud_toast", 1.15)
    UI.toast.y, UI.toast.a, UI.toast.s = .30, 1, 1.15
    fx.to(.75, UI.toast, { y = .235, a = 0, s = .95 }, fx.ease.quad_out,
        function() Host.ui.show("hud_toast", false) end, "toast",
        function(t)
            Host.ui.setPos("hud_toast", .5, t.y)
            Host.ui.setColor("hud_toast", fx.rgba(C.accent, t.a))
            Host.ui.setScale("hud_toast", t.s)
        end)
end

local function setCounter(name, count)
    local value = tostring(count)
    if UI.cache[name] == value then return false end
    if UI.cache[name] then popLabel(name, 1.25, .16) end
    setText(name, value)
    Host.ui.setColor(name, count > 0 and "#FFFFFF" or "#FF6954")
    return true
end

local function keyHint(key, action)
    return "<color=" .. C.gold .. ">" .. key .. "</color> " .. action
end

local controls = table.concat({
    keyHint("A/D", "STEER"), keyHint("W", "CENTER"), keyHint("S", "STOP"),
    keyHint("J", "SHOOT"), keyHint("K", "MOUNT"),
}, "   ")

local function updateStamina(seconds)
    local remaining = math.ceil(seconds - 1e-7)
    local low = remaining <= Config.mount.warningSeconds
    Host.ui.setBar("hud_stamina", seconds / Config.mount.staminaSeconds)
    if UI.cache.staminaSeconds ~= remaining then
        UI.cache.staminaSeconds = remaining
        setText("hud_stamina_time", remaining .. "s")
    end
    if UI.cache.lowStamina ~= low then
        UI.cache.lowStamina = low
        Host.ui.setColor("hud_stamina", low and C.red or C.accent2)
        Host.ui.setColor("hud_stamina_time", low and "#FF9372" or C.white)
    end
    return low
end

function UI.updateHud(P, Mount)
    local distance = math.floor(P.distance + .5)
    if UI.cache.distance ~= distance then
        setText("hud_distance", U.comma(distance) .. " m")
        UI.cache.distance = distance
    end
    setText("hud_eggs", tostring(P.eggs))
    setText("hud_kills", tostring(Dino.kills))

    if UI.cache.hp ~= P.hp then
        for i = 1, R.hpMax do
            local name = "hud_heart_" .. i
            local full = i <= P.hp
            if UI.cache.hp == nil or full ~= (i <= UI.cache.hp) then
                Host.ui.setIcon(name, full and "Hud/heart" or "Hud/empty")
                if UI.cache.hp then popLabel(name, 1.25, .2) end
            end
        end
        if P.hp < (UI.cache.hp or R.hpStart) then UI.flash(C.red, .25) end
        UI.cache.hp = P.hp
    end

    local arrowStyle = P.spriteSet.featherShot and "blue_arrows_" or "white_arrows_"
    if setCounter("hud_arrows", P.arrows) or UI.cache.arrowStyle ~= arrowStyle then
        Host.ui.setIcon("hud_quiver", "Hud/" .. arrowStyle .. math.min(3, P.arrows))
        UI.cache.arrowStyle = arrowStyle
    end
    if Mount then
        local info = Mount.current
        local low = updateStamina(info.stamina)
        if UI.cache.mount ~= info.key then
            Host.ui.setIcon("hud_mount", "Hud/" .. info.key)
            if UI.cache.mount then
                popLabel("hud_mount", 1.12, .2)
                popLabel("hud_expression", 1.12, .2)
            end
            UI.cache.mount = info.key
            local d = Data.mounts[info.key]
            local skill = d.active and keyHint("SPACE", string.upper(d.active)) or keyHint("AUTO", "SHIELD")
            setText("hud_hint", controls .. "   " .. skill)
        end
        local active = P.alive and info.skillActive and info.key or nil
        if UI.cache.activePortrait ~= active then
            UI.cache.activePortrait = active
            if active then Host.ui.setIcon("hud_expression", "Hud/active_" .. active) end
            showSkill(active ~= nil)
        end
        if active then
            Host.ui.setScale("hud_skill_glow", 1 + .045 * math.sin(Host.time() * 9))
        end
        setCounter("hud_uses", info.uses)
        if Mount.mountCount > UI.lastMounts then
            UI.lastMounts = Mount.mountCount
            popLabel("hud_mounts", 1.4, .2)
        end
        setText("hud_mounts", tostring(Mount.mountCount))
        -- mount prompt (1.2.7)
        if Mount.prompt or low then
            if not UI.cache.hud_prompt then showPrompt(true) end
            if low then
                setText("hud_prompt", Mount.prompt and "LOW STAMINA   [K] MOUNT NOW"
                    or "LOW STAMINA   FIND A NEW MOUNT")
            else
                setText("hud_prompt", "[K] MOUNT THE " .. Data.mounts[Mount.prompt.kind].label)
            end
        elseif UI.cache.hud_prompt then
            UI.cache.hud_prompt = nil
            showPrompt(false)
        end
    end

    if P.eggs > UI.lastEggs then
        UI.lastEggs = P.eggs
        popLabel("hud_eggs", 1.4, .16)
        showToast("+" .. Config.spawn.eggValue)
    elseif P.eggs < UI.lastEggs then
        UI.lastEggs = P.eggs
    end
end

function UI.updateMenu(dt)
    UI.titleT = UI.titleT + dt
    local s = 1 + math.sin(UI.titleT * 2.2) * .015
    Host.ui.setScale("menu_title", s)
end

function UI.update(dt)
    if not Host.ui.windowSize or (UI.screen ~= "menu" and UI.screen ~= "pause") then return end
    UI.displayT = UI.displayT - dt
    if UI.displayT > 0 then return end
    UI.displayT = .25
    setText(UI.screen .. "_window", "WINDOW SIZE   " .. Host.ui.windowSize())
end

-- ------------------------------------------------------------------ overlays

function UI.showPauseOverlay()
    UI.showHud(false)
    UI.showPause(true)
    popIn({ "pause_title", "pause_resume", "pause_restart", "pause_menu" })
end

function UI.showResultsPanel(data)
    UI.showHud(false)
    UI.showPause(false)
    UI.showResults(true)
    for _, n in ipairs({ "results_title", "results_reason", "results_d1",
                         "results_d2", "results_best", "results_score" }) do
        UI.cache[n] = nil
    end
    setText("results_title", data.title or "GAME OVER")
    setText("results_reason", data.reason or "You hit an obstacle.")
    -- the four stat lines from 1.2.2 / section 2
    setText("results_d1", string.format("DISTANCE  %s m      EGGS  %d",
        U.comma(math.floor((data.distance or 0) + .5)), data.eggs or 0))
    setText("results_d2", string.format("KILLS  %d      MOUNTS  %d",
        data.kills or 0, data.mounts or 0))
    if data.newBest then
        setText("results_best", "NEW BEST!")
    else
        setText("results_best", "BEST  " .. U.comma(data.best or 0))
    end

    local target = data.score or 0
    setText("results_score", "SCORE  0")
    fx.to(.75, { v = 0 }, { v = target }, fx.ease.cubic_out,
        function() setText("results_score", "SCORE  " .. U.comma(target)) end,
        "resultscore",
        function(t)
            Host.ui.setText("results_score", "SCORE  " .. U.comma(math.floor(t.v + .5)))
        end)

    popIn({ "results_title", "results_score", "results_d1", "results_d2",
            "results_best", "results_retry", "results_menu" })

    if data.newBest then
        UI.flash(C.gold, .4)
        fx.after(.25, function() popLabel("results_best", 1.5, .35) end, "bestpop")
    end
end

return UI
