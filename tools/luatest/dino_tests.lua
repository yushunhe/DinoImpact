-- Headless tests for the design-doc dinosaur runner (docs/design-plan.md).
-- Covers: five-state heading, damage model, obstacle effect classes,
-- items, archery, nuisance dinos, mount swap and skills.
package.path = "tools/luatest/?.lua;Assets/StreamingAssets/Lua/?.lua;" .. package.path
local Mock = require("mock_host")

local host = Mock.new()
_G.Host = host
local I = require("input")
local Game = require("main")
local P = require("dino_player")
local D = require("dino_dinos")
local M = require("dino_mount")
local T = require("dino_track")
local W = require("dino_world")
local Config = require("dino_config")
local Data = require("dino_data")

local failures = 0
local function check(cond, msg)
    if cond then io.write("  ok   " .. msg .. "\n")
    else failures = failures + 1; io.write("  FAIL " .. msg .. "\n") end
end

local function step(dt, keys)
    I.setOverride(keys or {})
    host._debug.advance(dt)
    Game.update(dt)
    I.setOverride(nil)
end

local function steps(n, dt, keys)
    for i = 1, n do step(dt, keys) end
end

-- a real player resumes after every hit instead of sitting stunned
-- (keys default to W; pass {right=true} to resume while holding heading 右)
local function resumeSteps(n, keys)
    keys = keys or { up = true }
    for _ = 1, n do
        if P.stunned then step(.05, keys) else step(.05) end
    end
end

local function countEntities()
    local n = 0
    for _ in pairs(host._debug.entities()) do n = n + 1 end
    return n
end

local function startFresh()
    Game.startRun()
    Game.debugClearTrack()
end

-- same, but the spawn director stays armed (natural rows appear)
local function startLive()
    startFresh()
    Game.debugEnableSpawning()
end

io.write("boot / menu\n")
local musicEnabled
host.audio.music = function(on) musicEnabled = on end
local ambienceEnabled
host.audio.ambient = function(on) ambienceEnabled = on end
Game.init()
check(musicEnabled == false, "the title screen starts with background music disabled")
check(ambienceEnabled == false, "the ambient noise loop stays silent")
check(Game.state == "menu", "boots into menu")
check(host._debug.visible().menu_bg == true, "cover visible at startup")
check(countEntities() > 5, "scenery spawned")
check(host._debug.icons().menu_title == "Hud/title_logo", "title uses the illustrated wordmark")
step(.01, { down = true })
step(.01, { confirm = true })
check(Game.state == "settings" and host._debug.visible().settings_sound
    and not host._debug.visible().menu_start, "keyboard opens settings from the title")
host._debug.click("settings_sound")
check(host.muted and host._debug.icons().settings_sound == "Hud/popup_sound_off", "settings mutes sound")
step(.01, { mute = true })
check(not host.muted and not musicEnabled and host._debug.icons().settings_sound == "Hud/popup_sound_on",
    "unmuting effects keeps the music off and updates the sound button")
host._debug.click("settings_music")
check(musicEnabled and not host.muted and host.save.getInt("music") == 1
    and host._debug.icons().pause_music == "Hud/popup_music_on", "music preference syncs to pause")
host._debug.click("settings_music")
step(.01, { back = true })
check(Game.state == "menu" and not host._debug.visible().settings_card, "Escape closes settings")

io.write("choose a starting dinosaur\n")
do
    local icons, texts, visible = host._debug.icons(), host._debug.texts(), host._debug.visible()
    check(host._debug.click("menu_start") and Game.state == "selecting", "start opens the roster")
    check(visible.pick_run and not visible.menu_bg and not visible.hud_mount, "selection has its own screen")
    check(icons.pick_field == "Hud/selection_clearing" and visible.pick_marker,
        "the clearing and selection marker open with the roster")
    step(.01, { left = true })
    check(texts.pick_title == Data.mounts.para.label, "left wraps to the last portrait")
    step(.01, { right = true })
    check(texts.pick_title == Data.mounts.comps.label, "right wraps to the first portrait")
    local run = Data.mounts.comps.run
    check(icons.pick_run == run[1], "preview starts on the first stride")
    step(run.frameTime * 1.1)
    check(icons.pick_run == run[2], "preview advances without moving the rider")
    step(run.frameTime * (#run - 1))
    check(icons.pick_run == run[1], "preview loops through the complete stride")
    steps(650, .05)
    check(Game.state == "selecting" and P.distance == 0 and M.current.stamina == Data.mounts.comps.staminaSeconds,
        "browsing longer than the stamina limit costs no time or distance")
    step(.01, { up = true })
    check(icons.pick_run == Data.mounts.para.run[1] and texts.pick_trigger:find("PASSIVE"),
        "keyboard wraps to the passive shield")
    step(.01, { down = true })
    check(icons.pick_run == run[1], "down wraps to the first portrait")
    host._debug.click("pick_dein")
    step(.01, { back = true })
    check(Game.state == "menu" and visible.menu_bg and not visible.pick_start and Game.starter == "comps",
        "back cancels the highlighted choice")
    for _, key in ipairs(Data.starters) do
        local d = Data.mounts[key]
        step(.01, { confirm = true })
        host._debug.click("pick_" .. key)
        check(Game.state == "selecting" and icons.pick_run == d.run[1] and texts.pick_title == d.label
            and icons["pick_" .. key] == "Hud/" .. key
            and icons.pick_emblem == "Hud/emblem_" .. key and texts.pick_skill == d.skillName
            and not texts.pick_desc:find("%%s") and texts.pick_uses == tostring(d.uses),
            key .. " portrait updates the preview, skill and charges")
        local emblem = icons.pick_emblem
        local complete = true
        for i = 1, #d.run do
            step(d.run.frameTime)
            complete = complete and icons.pick_run == d.run[1 + i % #d.run]
                and icons.pick_shadow == icons.pick_run
        end
        check(complete, key .. " displays every stride pose once per loop at exact frame intervals")
        step(.01, { confirm = true })
        check(icons.hud_mount == emblem and icons.hud_mount ~= icons["pick_" .. key],
            key .. " carries the action badge into the run and keeps the portrait for selection")
        check(Game.state == "playing" and not visible.pick_run and not visible.pick_marker
            and not visible.pick_field and P.spriteSet == d and P.mountMul == d.speedMul
            and icons.hud_mount == "Hud/emblem_" .. key and M.current.uses == d.uses and M.mountCount == 0
            and M.current.stamina == d.staminaSeconds and P.distance == 0,
            key .. " starts with full stamina, correct skills and zero swaps")
        check(texts.pick_speed == math.floor(d.speedMul * 100 + .5) .. "%"
            and texts.pick_stamina == d.staminaSeconds .. " s",
            key .. " selection screen shows its speed tier and stamina tier")
        if key == "dein" then
            check(icons.hud_quiver == "Hud/blue_arrows_3", "starting on Deinonychus equips feathers")
        elseif key == "para" then
            check(#M.chicks == d.uses and P.onShield ~= nil, "starting on Parasaurolophus spawns its shields")
            Game.debugClearTrack()
            Game.debugSpawnMount("trike", 1, 1)
            step(.05, { mount = true, stop = true })
            check(M.current.key == "trike" and M.mountCount == 1, "the chosen starter can be swapped")
            step(.05, { restart = true })
            check(M.current.key == key and M.mountCount == 0 and #M.chicks == d.uses,
                "restart restores the confirmed starter after a swap")
        end
        Game.enterMenu()
    end
    host._debug.click("menu_start")
    check(texts.pick_title == Data.mounts.para.label, "reopening highlights the last confirmed starter")
    host._debug.click("pick_back")
    check(Game.state == "menu" and not visible.pick_run, "back button returns to the cover")
end

io.write("start run / default mount\n")
host._debug.click("menu_start")
host._debug.click("pick_comps")
check(host._debug.click("pick_start") and Game.state == "playing", "confirm button starts the run")
check(host._debug.visible().menu_bg == false, "cover hides when the run starts")
check(M.current.key == "comps" and Data.mounts.comps.label == "ORNITHOMIMUS",
    "default ride is an Ornithomimus (1.2.7)")
check(P.hp == 3 and Config.run.hpMax == 5, "run starts with 3 of 5 hearts")
check(host._debug.icons().hud_heart_3 == "Hud/heart" and host._debug.icons().hud_heart_4 == "Hud/empty"
    and host._debug.icons().hud_heart_5 == "Hud/empty", "HUD shows two empty starting slots")
check(P.arrows == 3, "run starts with 3 stored arrows")
Game.debugClearTrack()

io.write("auto-forward (1.2.1)\n")
local y0 = P.y
steps(40, .05)
check(P.y > y0 + 8, string.format("dinosaur runs on its own (dy=%.1f)", P.y - y0))
check(P.distance >= P.y - y0, "distance tracks the path")

io.write("five-state heading\n")
startFresh()
check(P.heading == 0, "starts centred")
step(.05, { left = true }); check(P.heading == -1, "A once: 中->微左")
step(.05, { left = true }); check(P.heading == -2, "A twice: 微左->左")
step(.05, { left = true }); check(P.heading == -2, "clamped at 左")
step(.05, { right = true }); check(P.heading == -1, "D steps back right: 左 -> 微左")
step(.05, { left = true, right = true })
check(P.heading == -2, "simultaneous left and right: A (left) wins, one step left")
step(.05, { up = true });   check(P.heading == 0, "W snaps straight to 中")
step(.05, { right = true }); step(.05, { right = true })
check(P.heading == 2, "D twice: 中->微右->右")
step(.05, { left = true });  check(P.heading == 1, "A from 右 steps to 微右 (one notch, no skip)")
step(.05, { left = true });  check(P.heading == 0, "A from 微右 steps to 中")
step(.05, { right = true }); step(.05, { right = true })
check(P.heading == 2, "D twice again: 中->微右->右")
local xL = P.x
steps(40, .05)
check(P.x > xL + 4, string.format("非中朝向 keeps drifting right (dx=%.1f)", P.x - xL))
step(.05, { up = true })
local xC = P.x
steps(40, .05)
check(math.abs(P.x - xC) < .1, "中 keeps a straight line")

io.write("damage model (1.2.2)\n")
startFresh()
Game.debugSpawnObstacle("rock", P.x, P.y)
step(.05)
check(P.hp == 2, "blocking obstacle costs one heart")
check(P.stunned, "player stops moving after a hit")
local yStop = P.y
steps(10, .05)
check(P.y == yStop, "stays stopped until a key is pressed")
step(.05, { left = true })
check(not P.stunned, "A resumes the run")
check(P.heading == -1, "and steers while resuming")
local hpNow = P.hp
Game.debugSpawnObstacle("rock", P.x, P.y)
step(.05)
check(P.hp == hpNow, "invulnerable right after a hit")
P.invulnT = 0
P.stunned = false
Game.debugSpawnObstacle("rock", P.x, P.y)
step(.05)
check(P.hp == 1 or P.stunned, "takes another hit once invulnerability ends")
P.hp = 1; P.invulnT = 0; P.stunned = false
Game.debugSpawnObstacle("rock", P.x, P.y)
step(.05)
check(Game.state == "over", "zero hearts ends the run (not the first hit)")
steps(8, .05)
check(host._debug.visible().results_bg == true, "results overlay appears")

io.write("results show the four stats (1.2.2)\n")
do
    local texts = host._debug.texts()
    check(host._debug.icons().results_title == "Hud/popup_over" and host._debug.visible().results_card,
        "game over uses the illustrated result dialog")
    check(texts.results_distance == math.floor(P.distance + .5) .. " m"
        and texts.results_eggs == tostring(P.eggs), "distance and egg counters")
    check(texts.results_kills == tostring(D.kills) and texts.results_mounts == tostring(M.mountCount),
        "kill and mount counters")
    steps(14, .05)
    check(texts.results_score == require("util").comma(Game.score), "animated score reaches the final value")
    step(.05, { right = true })
    step(.05, { confirm = true })
    check(Game.state == "menu" and not host._debug.visible().results_card, "results home button returns to menu")
end

io.write("archery (1.2.3)\n")
startFresh()
step(.05, { shoot = true })
check(P.arrows == 2, "J fires an arrow")
check(#D.shots >= 1, "arrow entity flies")
step(.05, { shoot = true }); step(.05, { shoot = true })
step(.05, { shoot = true })
check(P.arrows == 0, "cannot fire below zero stored arrows")
steps(30, .05)
check(P.arrows == 0, "2 秒 CD 之前不回填（1.5 s 仍为空）")
steps(15, .05)
check(P.arrows >= 1, "arrows recharge after the 2 s cooldown")

io.write("rider poses follow the quiver\n")
startFresh()
local function riderSprite()
    local rider = host._debug.entities()[P.riderId]
    return rider.sprite or rider.kind
end
check(riderSprite() == "rider", "a fresh run shows the full quiver")
for remaining = 2, 0, -1 do
    step(.05, { shoot = true })
    check(riderSprite() == "rider_shoot_" .. remaining,
        "a successful shot shows the release pose with " .. remaining .. " arrows")
end
step(.1)
step(.05, { shoot = true })
check(riderSprite() == "rider_shoot_0", "an empty shot does not change the active release pose")
step(.05, { shoot = true })
check(riderSprite() == "rider_idle_0", "an empty shot does not restart the release pose")
for restored = 1, 3 do
    steps(40, .05)
    local expected = restored == 3 and "rider" or "rider_idle_" .. restored
    check(P.arrows == restored and riderSprite() == expected,
        "the idle quiver shows " .. restored .. " arrows after automatic refill")
end
step(.05, { right = true })
local riderEntity = host._debug.entities()[P.riderId]
local mountEntity = host._debug.entities()[P.id]
check(riderEntity.x > mountEntity.x and riderEntity.rot[3] == mountEntity.rot[3],
    "the rider stays seated on the mount when turning")
P:hurt(false)
local blinkTogether, sawBlink = true, false
for _ = 1, 6 do
    step(.05)
    blinkTogether = blinkTogether and riderEntity.visible == mountEntity.visible
    sawBlink = sawBlink or not mountEntity.visible
end
check(blinkTogether and sawBlink, "the rider blinks with the stunned mount")

startFresh()
step(.05, { shoot = true })
P.arrowT = .02
step(.05)
check(P.arrows == 3 and riderSprite() == "rider_shoot_3",
    "a quiver refilled during the release pose shows all three arrows")

io.write("character scale and saddle alignment\n")
startFresh()
local entities = host._debug.entities()
local sleeping = T.addSleepDino("trike", P.x, P.y)
local restingScale = entities[sleeping.id].scale[1]
D.spawnEvent("para", P, P.y + 15)
local wild = D.enemies[#D.enemies]
local wildScale = wild.baby and Config.para.babyScale or Data.enemies.para.visualScale
check(entities[wild.id].scale[1] == Config.dinoScale * wildScale, "wild dinosaurs use species scale")
step(.05, { mount = true })
step(.05)
local function checkMountedScale(airScale)
    local mount = entities[P.id]
    local rider = entities[P.riderId]
    local factor = Config.dinoScale * airScale
    check(math.abs(mount.scale[1] - restingScale * airScale) < .001
        and math.abs(rider.scale[1] - Config.rider.artistMountScale * factor) < .001
        and math.abs(rider.y - mount.y - Data.mounts.trike.riderSeat * factor) < .001,
        "mount, rider and saddle position scale together at air scale " .. airScale)
end
checkMountedScale(1)
check(riderSprite() == "rider", "switching to the trike keeps the default rider pose")
step(.05, { shoot = true })
check(riderSprite() == "rider_shoot_2", "the trike uses the default release pose")
P:fly(1)
step(.05)
checkMountedScale(1.4)
startFresh()
step(.05)
check(riderSprite() == "rider" and math.abs(host._debug.entities()[P.riderId].scale[1]
    - Config.rider.artistMountScale * Config.dinoScale) < .001,
    "the Ornithomimus uses the shared artist reference rider size")

io.write("artist dinosaur poses\n")
for _, kind in ipairs({ "comps", "trike", "ankylo" }) do
    startFresh()
    D.spawnEvent(kind, P, P.y + 10)
    local enemy = D.enemies[#D.enemies]
    local visual = host._debug.entities()[enemy.id]
    local run = Data.mounts[kind].run
    check(visual.kind == run[1], kind .. " starts with the artist's first stride")
    local angle = math.rad(visual.rot[3])
    local forwardSpeed = enemy.overtaker and 1 or (enemy.vy or 0)
    check(-math.sin(angle) * (enemy.vx or 0) + math.cos(angle) * forwardSpeed > 0,
        kind .. " faces its direction of travel")
    local sleeper = T.addSleepDino(kind, P.x + 4, P.y + 4)
    local ring = host._debug.entities()[sleeper.ring]
    local height = host.entity.getSpriteHeight(sleeper.id)
    check(visual.scale[1] == host._debug.entities()[sleeper.id].scale[1],
        kind .. " has the same ground scale while wild and resting")
    check(math.abs(sleeper.range - Config.mount.range * height / Config.mount.referenceHeight) < .001
        and math.abs(ring.scale[1] - 2 * sleeper.range) < .001, kind .. " ring fits its body")
    check(#T.findMountsNear(sleeper.x + sleeper.range - .01, sleeper.y) == 1
        and #T.findMountsNear(sleeper.x + sleeper.range + .01, sleeper.y) == 0,
        kind .. " mount prompt uses its own ring radius")
    steps(3, .04)
    check(visual.sprite ~= run[1], kind .. " steps while the sleeping mount rests")
    local resting = host._debug.entities()[sleeper.id]
    check((resting.sprite or resting.kind) == Data.mounts[kind].sleep,
        kind .. " stays in its resting pose at the swap point")
    P.x, P.y = sleeper.x, sleeper.y
    step(.05, { mount = true })
    local mounted = host._debug.entities()[P.id]
    check(M.current.key == kind and mounted.scale[1] == resting.scale[1],
        kind .. " keeps its ground scale after mounting")
end

io.write("Eight-frame stride transitions\n")
for _, kind in ipairs({ "comps", "trike", "dein", "para", "ankylo" }) do
    startFresh()
    if M.current.key ~= kind then
        Game.debugSpawnMount(kind, P.x, P.y + 2)
        step(.02, { mount = true, stop = true })
    end
    local run = Data.mounts[kind].run
    local prefix = "mount_" .. kind .. "_run"
    check(#run == 8 and run[1] == prefix .. "0" and run[5] == prefix .. "1",
        kind .. " footfalls are half a cycle apart")
    D.spawnEvent(kind, P, P.y + 15)
    local wild = host._debug.entities()[D.enemies[1].id]
    local seen = {}
    step(.005)
    for i, pose in ipairs(run) do
        check(not seen[pose] and (wild.sprite or wild.kind) == pose and P.spriteName == pose,
            kind .. " reaches distinct stride pose " .. i .. " wild and mounted")
        seen[pose] = true
        step(run.frameTime)
    end
    check(wild.sprite == run[1] and P.spriteName == run[1], "both strides loop back to the first footfall")
    step(run.frameTime, { stop = true })
    check(wild.sprite == run[2] and P.spriteName == run[1], "braking freezes only the ridden " .. kind)
end

io.write("Ornithomimus ground cadence\n")
do
    startFresh()
    local run = Data.mounts.comps.run
    P.blockT = .2
    step(run.frameTime)
    check(P.spriteName == run[1]
        and math.abs(P.animT - run.frameTime * Config.run.treeSlow * P.mountMul) < .0001,
        "a slowed rider holds the planted foot longer")
    P.blockT = 0
    P:collectLightning()
    P:boostSkill(1, Data.mounts.comps.boostMul)
    step(run.frameTime)
    local expected = run.frameTime * (Config.run.treeSlow * P.mountMul + Config.player.compsCadenceMax - 1)
    check(P.speed() > Config.run.speed0 * Config.player.compsCadenceMax
        and P.spriteName == run[2] and math.abs(P.animT - expected) < .0001,
        "stacking sprint and lightning caps cadence without resetting the stride")
    step(run.frameTime, { stop = true })
    check(P.spriteName == run[2] and math.abs(P.animT - expected) < .0001,
        "braking freezes the current pose even during a sprint")
end

io.write("arrow flight matches the heading (箭头朝向=玩家偏转方向)\n")
startFresh()
step(.05, { shoot = true })
check(math.abs(D.shots[#D.shots].rotZ - 90) < .01, "直行射击：箭尖指向前方（屏幕上方）")
step(.05, { right = true, shoot = true })   -- 微右 = +20°，箭应同步右倾
check(math.abs(D.shots[#D.shots].rotZ - 70) < .01, "偏右射击：箭尖沿当前朝向偏转")

io.write("shooting dinos (1.2.6)\n")
-- keep exactly one enemy on the field: events may roll lone stragglers or
-- full packs/walls, and leftover bodies would muddy the counts
local function keepOnlyLast()
    local e = D.enemies[#D.enemies]
    for i = #D.enemies - 1, 1, -1 do
        Host.entity.kill(D.enemies[i].id)
        table.remove(D.enemies, i)
    end
    return e
end
startFresh()
D.spawnEvent("comps", P, P.y + 2)
local e = keepOnlyLast()
e.x, e.y, e.vx, e.vy = P.x, P.y + 2, 0, 0
step(.05, { shoot = true })
steps(8, .05)
check(D.kills == 1, "one arrow kills an Ornithomimus (def 1)")
check(D.countEnemies() == 0, "its body leaves the field")
startFresh()
D.spawnEvent("trike", P, P.y + 2)
local e2 = keepOnlyLast()
e2.x, e2.y, e2.vy = P.x, P.y + 4, 0
step(.05, { shoot = true })
steps(8, .05)
check(D.kills == 0, "one arrow is not enough for a triceratops (def 2)")
-- hold it still and out of contact range, then finish it off
P.stunned = false; P.invulnT = 0
e2.x, e2.y = P.x, P.y + 4
step(.05, { shoot = true })
steps(8, .05)
check(D.kills == 1, "the second arrow downs it")

io.write("obstacle effect classes (1.2.5)\n")
startFresh()
do
    local footprints = 0
    for _, entry in ipairs(Data.obstacleWeights) do
        if entry[1] == "footprint" then footprints = footprints + 1 end
    end
    check(footprints == 0 and not Game.debugSpawnObstacle("footprint", P.x, P.y),
        "footprint pits are absent from random rows and the obstacle registry")
    local beforeGrass = P.speed()
    local grass = Game.debugSpawnObstacle("grass_tuft", P.x, P.y)
    step(.05)
    check(P.speed() >= beforeGrass and Host.entity.exists(grass.id), "grass stays in place without slowing the rider")
    local occupied = Game.debugSpawnObstacle("grass_tuft", P.x, P.y + 3.5)
    occupied.hiding = true
    steps(4, .05, { stop = true })
    check(#D.enemies == 0 and occupied.warningT > 0, "occupied grass gives advance warning")
    steps(5, .05, { stop = true })
    local animal = D.enemies[1]
    check(#D.enemies == 1 and (animal.kind == "comps" or animal.kind == "trike"
        or animal.kind == "ankylo" or animal.kind == "para") and animal.x > occupied.x,
        "one animal emerges from occupied grass and moves away")
    Game.debugSpawnTerrain("swamp", P.x, P.y, 8, 6)
    P.braking = false
    local grounded = P.cruiseSpeed() * P.mountMul   -- 似鸟龙现在是最快的一档，不再是 1.0
    check(math.abs(grounded * Config.effects.pondMul - P.speed()) < .001, "a pond slows a grounded mount")
    P.airborneT = .5
    check(P.speed() == grounded, "jumping clears the water")
    P.airborneT, P.flyT = 0, .5
    check(P.speed() == grounded * Config.skills.flySpeedMul, "flight ignores ponds")
    P.flyT, P.x = 0, P.x + 4
    check(P.speed() == grounded, "leaving the pond immediately restores speed")
end
io.write("grass ambush, sleeping marker, and spring crossing\n")
startFresh()
do
    local shelter = T.spawnGrassAmbush(P.x + 2.8, P.y + 6)
    local sleeper = Game.debugSpawnMount("trike", P.x - 5, P.y + 9)
    local entities = host._debug.entities()
    check(entities[shelter.id].scale[1] >= 1.8 and not D.enemies[2], "ambush starts as a large visible grass patch")
    steps(4, .05, { stop = true })
    check(shelter.warningT and entities[shelter.id].rot[3] ~= 0 and not D.enemies[2], "grass shakes before spawning the attacker")
    local sleepSprite = entities[sleeper.zzz].sprite
    steps(6, .05, { stop = true })
    local dein = D.enemies[2]
    check(dein and dein.kind == "dein" and dein.emergeT and math.abs(dein.x - shelter.x) < 1.1
        and #D.their == 0, "the Deinonychus runs from the grass before it can shoot")
    check(entities[sleeper.zzz].sprite ~= sleepSprite and entities[sleeper.zzz].sprite:match("^zzz_"),
        "a sleeping mount cycles rising Z frames")
end
startFresh()
do
    local crossing = T.spawnSpringCrossing(P.x, P.y + 8)
    check(crossing and #T.items == 15 and not T.addEgg(P.x, crossing.y + 1),
        "three spring pads lead into two full rows and the launch lane is reserved")
    P.mountMul = Data.mounts.ankylo.speedMul
    local hp = P.hp
    steps(70, .04)
    check(P.y > crossing.y + 5 and P.hp == hp, "a slow mount clears both log rows on a spring")
    check(not T.spawnSpringCrossing(P.x, crossing.y + 1), "the director cannot stack overlapping courses")
end
startFresh()
do
    local crossing = T.spawnSpringCrossing(P.x, P.y + 8)
    P.x = crossing.x + 5.4
    steps(55, .04)
    check(P.hp < Config.run.hpStart and P.y < crossing.y + 3,
        "crossing the central logs without using a spring causes a collision")
end
startFresh()
do
    Game.debugSpawnObstacle("mushroom", P.x + 3, P.y)
    step(.05, { stop = true })
    check(P.confuseT > 0, "the red mycelium applies confusion near the sides of its wider footprint")
end
startFresh()
Game.debugSpawnObstacle("turn_pickup", P.x, P.y)
P.heading = 2
step(.05)
check(P.heading == -2, "the turn pickup mirrors 右 into 左")
P.heading = 0
P.effectCd = 1
Game.debugSpawnObstacle("turn_pickup", P.x, P.y)
step(.05)
check(P.heading ~= 0, "the pickup turns a centered rider immediately during effect cooldown")
startFresh()
do
    local red = Game.debugSpawnObstacle("mushroom", P.x, P.y)
    step(.05, { stop = true })
    local star = host._debug.entities()[P.stars[1]]
    local x, y, mist = star.x, star.y, red.mistFrame
    steps(4, .05, { stop = true })
    check(#P.stars == 3 and x ~= star.x and y ~= star.y, "three stars orbit the rider during confusion")
    check(Host.entity.exists(red.mist) and red.mistFrame ~= mist, "the spore effect animates above the carpet")
    steps(20, .05, { stop = true })
    check(P.confuseT > 0 and P.confuseT < 1.5 and P.starsId and Host.entity.exists(red.id),
        "red mushrooms remain and show stars without refreshing confusion during one contact")
end
step(.05, { left = true })
check(P.heading == 1, "confused: A does D's job")
P.confuseT = 0
step(.05, { left = true })
check(P.heading == 0 and not P.starsId, "after confusion ends A steps to 中 and the stars clear")
startFresh()
Game.debugSpawnObstacle("spring", P.x, P.y); step(.05)
check(P.airborneT > 0, "弹簧草 launches into the air")
local hpB = P.hp
Game.debugSpawnObstacle("rock", P.x, P.y + .3)
steps(2, .05)
check(P.hp == hpB, "滞空期间无视一切障碍")

io.write("egg, fruit and lightning sounds\n")
do
    startFresh()
    local play, sounds = host.audio.play, {}
    host.audio.play = function(name) sounds[#sounds + 1] = name end
    local juice = Config.juice
    T.addEgg(P.x, P.y)
    T.addEgg(P.x + .5, P.y)
    step(.01, { stop = true })
    check(P.eggs == 2 and #sounds == 1 and sounds[1] == juice.eggSound,
        "a cluster awards every egg with a single shell sound")
    steps(3, .04, { stop = true })
    T.addEgg(P.x, P.y)
    step(.01, { stop = true })
    check(#sounds == 2 and sounds[2] == juice.eggSound, "the next egg on a trail sounds again")
    T.addFruit("fruit_life", P.x, P.y)
    T.addFruit("fruit_energy", P.x, P.y)
    Game.debugSpawnLightning(P.x, P.y)
    step(.01, { stop = true })
    host.audio.play = play
    check(#sounds == 5 and sounds[3] == juice.fruitSound and sounds[4] == juice.fruitSound
        and sounds[5] == juice.lightningSound and juice.fruitSound ~= juice.eggSound
        and juice.lightningSound ~= juice.eggSound and juice.lightningSound ~= juice.fruitSound,
        "both fruits play once and the egg, fruit and lightning cues are distinct")
end

io.write("distance difficulty and marked obstacle gaps\n")
do
    startFresh()
    local run, spawn = Config.run, Config.spawn
    P.distance = run.rampStart
    check(P.cruiseSpeed() == run.speed0, "the opening stretch stays at base speed")
    P.distance = (run.rampStart + run.rampEnd) / 2
    check(P.cruiseSpeed() > run.speed0 and P.cruiseSpeed() < run.speed0 * run.rampMax,
        "cruise speed increases gradually")
    P.distance = run.rampEnd * 5
    check(P.cruiseSpeed() == run.speed0 * run.rampMax, "long runs plateau at the cruise cap")
    P:boostSkill(1, Data.mounts.comps.boostMul)
    P:collectLightning()
    check(P.speed() == run.speedLimit, "sprint plus lightning respects the absolute speed limit")
    startFresh()
    check(P.difficulty() == 0 and P.speed() == run.speed0 * Data.mounts.comps.speedMul,
        "retry resets difficulty and temporary boosts")
    local sleep, fruit, spring, gate = spawn.sleepChance, spawn.fruitChance, spawn.crossingChance, spawn.lateGateChance
    spawn.sleepChance, spawn.fruitChance, spawn.crossingChance, spawn.lateGateChance = 0, 0, 0, 1
    local y = spawn.ahead - 1
    T.nextObstacle = y
    step(.01, { stop = true })
    local firstGap = T.nextObstacle - y
    check(firstGap >= spawn.obstacleGapMin and firstGap <= spawn.obstacleGapMax,
        "the first row uses opening spacing")
    local clear, tighter = true, true
    for i = 1, 12 do
        startFresh()
        P.distance, T.nextObstacle = run.rampEnd, y
        step(.01, { stop = true })
        local gap = T.nextObstacle - y
        tighter = tighter and gap < firstGap and gap >= spawn.lateGapMin and gap <= spawn.lateGapMax
        local eggs, x = 0, nil
        for _, it in ipairs(T.items) do
            if it.guide then
                eggs = eggs + 1
                x = x or it.x
                clear = clear and it.x == x
            end
        end
        clear = clear and eggs == 3
        if x then
            P.x, P.y = x, y - 4
            T.nextObstacle = 1e9
            steps(19, .05)
            clear = clear and P.eggs == 3 and P.hp == run.hpStart and P.y > y + 4
        end
    end
    spawn.sleepChance, spawn.fruitChance, spawn.crossingChance, spawn.lateGateChance = sleep, fruit, spring, gate
    check(tighter, "late rows are closer but keep a minimum reaction gap")
    check(clear, "a rider can follow all three guide eggs through the mirrored gates at full cruise")
end

io.write("lightning pickups stack with Ornithomimus sprint\n")
do
    Game.startRun()
    local firstBolt
    for _, item in ipairs(T.items) do
        if item.type == "lightning" then firstBolt = item end
    end
    check(firstBolt and firstBolt.x == P.x and firstBolt.y < Config.spawn.safeStart,
        "the starting lane offers a lightning pickup before the first obstacle row")
    startFresh()
    step(.05, { skill = true })
    local sprintSpeed = P.speed() / P.cruiseSpeed()
    P.effectCd = 1
    local bolt = Game.debugSpawnLightning(P.x, P.y)
    step(.05)
    check(bolt.dead and not Host.entity.exists(bolt.id) and P.lightningT == Config.lightning.dur,
        "an overlapping bolt is consumed immediately even during a skill and effect cooldown")
    -- 最快一档的似鸟龙叠满加速+闪电会撞到绝对速度上限
    check(math.abs(P.speed() / P.cruiseSpeed()
        - math.min(sprintSpeed * Config.lightning.mul, Config.run.speedLimit / P.cruiseSpeed())) < .001,
        "the lightning and the active sprint multiply the current speed up to the limit")
    P.lightningT = .01
    step(.05)
    check(P.lightningT == 0 and math.abs(P.speed() / P.cruiseSpeed() - sprintSpeed) < .001,
        "lightning expires independently of the skill sprint")
end

io.write("tree collision and one-shot obstacle cleanup\n")
startFresh()
check(Data.obstacles.tree.class == "block" and Data.obstacles.tree.radius <= 1.5,
    "tree is a blocking obstacle with a trunk-sized hitbox")
local hpTree = P.hp
local tree = Game.debugSpawnObstacle("tree", P.x + 1.2, P.y)
step(.05)
check(P.hp == hpTree - 1, "the tree damages the player")
check(not tree.dead and Host.entity.exists(tree.id), "blocking trees stay after impact")

io.write("grove field landmark\n")
startFresh()
local field = T.spawnGroveField(P.x, P.y + 8)
local blockers = 0
local fieldItem
for i = 1, #T.items do
    if T.items[i].field then
        blockers = blockers + 1
        fieldItem = T.items[i]
    end
end
check(blockers == #field.crowns and blockers >= 4 and blockers <= 5,
    "the landmark spawns each crown of its irregular outline")
local connected = { [1] = true }
for _ = 2, blockers do
    for a, crown in ipairs(field.crowns) do
        for b, other in ipairs(field.crowns) do
            local dx, dy = crown.x - other.x, crown.hitY - other.hitY
            if connected[a] and dx * dx + dy * dy < (crown.radius + other.radius)^2 then
                connected[b] = true
            end
        end
    end
end
local reached = 0
for _ in pairs(connected) do reached = reached + 1 end
check(reached == blockers, "the crowns form one continuous wood")
check(fieldItem and fieldItem.hitY and fieldItem.hitY > fieldItem.y + 2,
    "field collision is centred on the canopy, not the empty ground below")
check(T.isBlocked(P.x, P.y + 9), "grove field footprint is marked impassable")
check(not T.isBlocked(P.x + 40, P.y + 9), "outside the grove field stays open")
check(T.addEgg(P.x, P.y + 9) == nil, "eggs are not placed inside the grove field")
local fieldBefore = blockers
P.y = P.y + 8
step(.05)
local fieldAfter = 0
for i = 1, #T.items do
    if T.items[i].field then fieldAfter = fieldAfter + 1 end
end
check(fieldAfter == fieldBefore, "impact does not consume the grove field")
check(not P.stunned and P.blockT > 0,
    "the rider wades through the grove field slowly instead of stopping")

io.write("trees are permanent and the rider walks through them\n")
startFresh()
local hpW = P.hp
local treeW = Game.debugSpawnObstacle("tree", P.x, P.y)
step(.05)
check(P.hp == hpW - 1, "tree hit costs one heart")
check(not P.stunned and P.blockT > 0,
    "tree hit slows the rider instead of stunning")
local yW = P.y
steps(4, .05)
check(P.y > yW, "the rider keeps moving slowly inside the tree")
check(not treeW.dead and Host.entity.exists(treeW.id), "the tree stays in place")
P.invulnT = 0; P.blockT = 0; P.chargeT = 1
local chargedTree = Game.debugSpawnObstacle("tree", P.x, P.y)
step(.05)
check(not chargedTree.dead and Host.entity.exists(chargedTree.id),
    "charge cannot destroy a tree")
P.chargeT = 0

startFresh()
local turnHit = Game.debugSpawnObstacle("turn_pickup", P.x, P.y)
step(.05)
do
    local turned = P.heading
    local star = P.stars[1]
    check(turnHit.class == "turn" and P.starsId and Host.entity.exists(turnHit.id),
        "blue mushrooms stay and show stars on contact")
    steps(22, .05, { stop = true })
    check(not Host.entity.exists(star) and Host.entity.exists(turnHit.mist),
        "turn stars disappear while the blue mushroom keeps releasing spores")
    check(not P.starsId and P.heading == turned, "blue stars fade and braking does not repeatedly steer")
    P.x = turnHit.x + 3
    step(.05, { stop = true })
    P.x = turnHit.x
    step(.05, { stop = true })
    check(P.heading == -turned, "a fresh contact can trigger the same mushrooms again")
    startFresh()
    check(not Host.entity.exists(turnHit.mist), "reset clears spore effects")
    local pad = Game.debugSpawnObstacle("spring", P.x, P.y)
    steps(25, .05, { stop = true })
    check(P.airborneT == 0 and Host.entity.exists(pad.id), "landing on the same spring does not loop")
    P.x = pad.x + 3
    step(.05, { stop = true })
    P.x = pad.x
    step(.05, { stop = true })
    check(P.airborneT > 0, "a second approach reuses the spring")
end

io.write("obstacle silhouettes and open fruit lanes\n")
do
    for _, sample in ipairs({
        { "log_h", 0, .92, .65, 0 }, { "log_v", .92, 0, 0, .65 },
        { "log_up", -1, 1, 1, 1 }, { "log_down", 1, 1, -1, 1 },
        { "rock", 1.15, 0, .8, 0 }, { "rock_small", .97, 0, .65, 0 },
    }) do
        startFresh()
        Game.debugSpawnObstacle(sample[1], 0, 2)
        P.x, P.y = sample[2], 2 + sample[3]
        step(.05, { stop = true })
        check(P.hp == 3, sample[1] .. " allows a narrow pass outside the painted body")
        P.x, P.y = sample[4], 2 + sample[5]
        step(.05, { stop = true })
        check(P.hp == 2, sample[1] .. " still hits on the solid part")
    end
    local spawn, seen = Config.spawn, {}
    local sleepChance, fruitChance = spawn.sleepChance, spawn.fruitChance
    spawn.sleepChance, spawn.fruitChance = 0, 1
    math.randomseed(42)
    for n = 1, 30 do
        startFresh()
        T.nextObstacle = spawn.ahead - 1
        step(.05, { stop = true })
        T.nextObstacle = 1e9
        local fruit = T.items[1]
        seen[#T.items - 1] = true
        P.x, P.y = fruit.x, fruit.baseY - 4
        steps(30, .05)
        local expectedHp = fruit.kind == "fruit_life" and 4 or 3
        check(fruit.dead and P.y > fruit.baseY + 4 and P.hp == expectedHp, "clear fruit entrance and exit #" .. n)
    end
    spawn.sleepChance, spawn.fruitChance = sleepChance, fruitChance
    check(seen[1] and seen[2] and seen[4], "all three fruit difficulties spawn")
end

io.write("items (1.2.4)\n")
startFresh()
P.hp = 1
T.addFruit("fruit_life", P.x, P.y + 1); step(.05)
check(P.hp == 2, "生命果实 restores a heart")
for _ = 1, 5 do
    T.addFruit("fruit_life", P.x, P.y + 1); step(.05)
end
check(P.hp == 5, "life fruit fills both empty starting slots and caps at 5")
check(host._debug.icons().hud_heart_5 == "Hud/heart", "life fruit fills the final heart icon")
startFresh()
M.current.uses = 0
step(.05)
T.addFruit("fruit_energy", P.x, P.y + 1); step(.05)
check(M.current.uses == M.info().usesMax, "能量果实 resets the skill charges")
check(host._debug.texts().hud_uses == "1", "energy fruit restores the number on the skill badge")
startFresh()
local eggsBefore = P.eggs
T.addEgg(P.x, P.y + .2); step(.05)
check(P.eggs == eggsBefore + 1, "eggs still collect")

io.write("mount stamina and exhaustion\n")
do
    local full = Data.mounts.comps.staminaSeconds
    local warning = math.floor(full * Config.mount.warningFrac)   -- 低耐力阈值 = 上限 × warningFrac
    local visible, texts = host._debug.visible(), host._debug.texts()
    startFresh()
    check(M.info().stamina == full and visible.hud_stamina and visible.hud_stamina_frame
        and texts.hud_stamina_time == full .. "s", "the starting mount has a full stamina bar and timer")
    steps(20, .05, { stop = true })
    check(math.abs(M.current.stamina - (full - 1)) < 1e-6 and P.y == 0,
        "holding the brake still consumes one second of stamina per second")
    local beforePause = M.current.stamina
    Game.pause()
    steps(40, .05)
    check(M.current.stamina == beforePause and not visible.hud_stamina and not visible.hud_stamina_time,
        "pause freezes and hides stamina")
    Game.resume()
    check(visible.hud_stamina and M.current.stamina == beforePause, "resume preserves the mount timer")

    M.current.stamina = warning + .05
    M.current.uses = 0
    T.addFruit("fruit_energy", P.x, P.y)
    step(.05, { mount = true, stop = true })
    check(M.current.uses == M.info().usesMax and math.abs(M.current.stamina - warning) < 1e-6,
        "energy fruit and an unsuccessful K press do not refill stamina")
    check(visible.hud_prompt and texts.hud_prompt:find("FIND A NEW MOUNT")
        and texts.hud_stamina_time == warning .. "s", "low stamina warns the rider before a mount is nearby")
    Game.debugSpawnMount("comps", P.x, P.y + 2)
    step(.05, { stop = true })
    check(texts.hud_prompt:find("%[K%]"), "the low stamina hint switches to K in swap range")
    M.current.stamina = .01
    step(.05, { mount = true, stop = true })
    check(Game.state == "playing" and M.mountCount == 1 and M.current.key == "comps"
        and M.current.stamina == full and not visible.hud_prompt and texts.hud_stamina_time == full .. "s",
        "swapping to another animal of the same species on the final frame resets the bar and warning")
    step(.05, { skill = true })
    check(P.boostSkillT > 0 and M.current.stamina == full - .05, "skill use does not suspend the new timer")

    startFresh()
    Game.debugSpawnMount("para", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })
    P.stunned = true
    local shields = M.current.uses
    steps(math.floor(Data.mounts.para.staminaSeconds * 20) - 1, .05)
    check(P.alive and texts.hud_stamina_time == "1s", "hit stun drains stamina up to the final tick")
    step(.05)
    check(Game.state == "over" and not P.alive and M.current.stamina == 0
        and P.hp == Config.run.hpStart and M.current.uses == shields,
        "exhaustion ends a run through invulnerability and shields without taking hearts")
    steps(5, .05)
    check(texts.results_reason == "Your mount ran out of stamina." and not visible.hud_stamina,
        "the results explain exhaustion and hide the bar")
    Game.onAction("retry")
    check(Game.debugState().stamina == full and M.mountCount == 0 and not visible.hud_prompt,
        "retry clears the warning and refills the starting mount")

    startFresh()
    Game.debugSpawnMount("pter", P.x, P.y + 2)
    step(.05, { mount = true })
    M.current.stamina = .03
    step(.05, { skill = true })
    check(P.flyT > 0 and Game.state == "playing" and math.abs(M.current.stamina - .03) < 1e-6,
        "flight holds the stamina timer instead of draining it")
    steps(5, .05, { stop = true })
    check(P.flyT > 0 and M.current.stamina == .03, "a long flight still costs no stamina")
    P.flyT = .01
    step(.05, { stop = true })
    check(P.flyT == 0 and Game.state == "over" and M.current.stamina == 0,
        "exhaustion resumes the moment the pteranodon lands")

    startFresh()
    local oldChance = Config.spawn.sleepChance
    Config.spawn.sleepChance = 0
    T.nextObstacle = Config.spawn.ahead - 1
    T.lastMountY = T.nextObstacle - Config.spawn.mountGapLimit
    step(.05, { stop = true })
    Config.spawn.sleepChance = oldChance
    check(#T.items == 1 and T.items[1].mount and T.lastMountY == T.items[1].y,
        "a clear row offers a mount after a long gap even without a random spawn")
end

io.write("mount swap (1.2.7)\n")
startFresh()
Game.debugSpawnMount("trike", P.x + 1, P.y + 2.2)
steps(1, .05)
check(M.prompt ~= nil, "rope prompt shows when close and facing it")
check(host._debug.visible().hud_prompt_bg, "the mount prompt has a visible backdrop")
local mountsBefore = M.mountCount
step(.05, { mount = true })
check(M.current.key == "trike", "K swaps onto the sleeping triceratops")
check(not host._debug.visible().hud_prompt_bg, "the prompt backdrop disappears after mounting")
check(M.mountCount == mountsBefore + 1, "the swap counts toward the results")
check(M.current.uses == 2, "skill charges come from the new dinosaur")

io.write("skills (1.2.7)\n")
step(.05, { skill = true })
check(P.chargeT > 0, "triceratops skill: dash")
check(M.current.uses == 1 and host._debug.texts().hud_uses == "1",
    "the first dash leaves one of the two charges")
step(.05, { skill = true })
check(M.current.uses == 0 and host._debug.texts().hud_uses == "0",
    "the second dash spends the last charge")
step(.05, { skill = true })
check(M.current.uses == 0, "no phantom charges")
T.addFruit("fruit_energy", P.x, P.y)
step(.05, { stop = true })
check(M.current.uses == 2, "energy fruit refills the triceratops to two charges")

io.write("Pteranodon folded stride, takeoff and touchdown\n")
do
    startFresh()
    Game.debugSpawnMount("pter", P.x, P.y + 2)
    step(.02, { mount = true, stop = true })
    local set = Data.mounts.pter
    local run, fly = set.run, set.fly
    check(#run == 8 and #fly == 8 and #set.unfold == 2, "pteranodon has separate ground, flight and transition poses")
    step(.005)
    for i, pose in ipairs(run) do
        check(P.spriteName == pose, "folded stride reaches pose " .. i)
        step(run.frameTime)
    end
    step(3 * run.frameTime)
    step(.01, { skill = true, stop = true })
    check(P.spriteName == set.unfold[1], "takeoff starts folded regardless of the walking phase")
    step(fly.frameTime, { stop = true })
    check(P.spriteName == set.unfold[2], "the second opening pose precedes the first wingbeat")
    for i, pose in ipairs(fly) do
        step(fly.frameTime, { stop = true })
        check(P.spriteName == pose, "hover reaches wingbeat pose " .. i)
    end
    step(fly.frameTime, { stop = true })
    check(P.spriteName == fly[1], "flight loops without replaying takeoff")
    P.flyT = 2 * fly.frameTime
    step(.01, { stop = true })
    check(P.spriteName == set.unfold[2], "approach reverses the opening poses")
    step(fly.frameTime, { stop = true })
    check(P.spriteName == set.unfold[1], "the wings fold before touchdown")
    step(fly.frameTime, { stop = true })
    check(P.spriteName == run[4], "landing resumes the paused walking phase")
end

startFresh()
Game.debugSpawnMount("pter", P.x, P.y + 2.2)
steps(1, .05)
step(.05, { mount = true })
step(.05, { skill = true })
check(P.flyT > 0, "pteranodon skill: take flight")
check(math.abs(P.speed() / (P.cruiseSpeed() * P.mountMul) - Config.skills.flySpeedMul) < .001,
    "flight increases cruise speed for the skill duration")
do
    local x, y, frame = P.x, P.y, P.spriteName
    step(Config.player.animRate, { stop = true })
    check(P.x == x and P.y == y and P.spriteName ~= frame and P.spriteName:match("^mount_pter_fly"),
        "holding S keeps the pteranodon in place while its wings flap")
end
local hpF = P.hp
Game.debugSpawnObstacle("rock", P.x, P.y + .2)
steps(4, .05)
check(P.hp == hpF, "flying ignores everything (全程无敌)")
check(P.spriteName:match("^mount_pter_fly"), "flying pteranodon opens its wings")
P.flyT = .01
step(.05)
check(P.spriteName:match("^mount_pter_run"), "landing restores the folded-wing stride")
check(math.abs(P.speed() - P.cruiseSpeed() * P.mountMul) < .001, "landing ends the flight boost")

io.write("flying pteranodon crosses the grove field\n")
startFresh()
P.flyT = 5
local flyHp = P.hp
T.spawnGroveField(P.x, P.y + 4)
local flyY0 = P.y
steps(20, .05)
check(P.hp == flyHp, "flying over the grove field costs nothing")
check(P.y > flyY0 + 4,
    "flying crosses the grove field instead of being pushed back")

io.write("pteranodon flight draws above the world and skips ground pickups\n")
startFresh()
Game.debugSpawnMount("pter", P.x, P.y + 2.2)
steps(1, .05)
step(.05, { mount = true })
local eggsFly = P.eggs
local eggFly = T.addEgg(P.x, P.y)
local lifeFly = T.addFruit("fruit_life", P.x, P.y)
local energyFly = T.addFruit("fruit_energy", P.x, P.y)
P.hp = Config.run.hpMax - 1
step(.05, { mount = true, skill = true, stop = true })
check(P.flyT > 0 and P.spriteName:match("^mount_pter_fly"),
    "pressing K without a target does not delay takeoff")
local flightEntities = host._debug.entities()
local flightBody, flightRider = flightEntities[P.id], flightEntities[P.riderId]
check(flightBody.order == 32766 and flightRider.order == 32767,
    "the flying mount and rider use the top world draw orders")
steps(4, .05, { stop = true })
check(not eggFly.dead and not lifeFly.dead and not energyFly.dead and
    P.eggs == eggsFly and P.hp == Config.run.hpMax - 1 and M.current.uses == 0,
    "takeoff and flight skip eggs and both fruits")
P.flyT = .01
step(.05, { stop = true })
check(P.flyT == 0 and eggFly.dead and lifeFly.dead and energyFly.dead and
    P.eggs == eggsFly + 1 and P.hp == Config.run.hpMax and M.current.uses == 1,
    "landing restores all pickups")
check(flightBody.order < 32766 and flightRider.order == flightBody.order + 1,
    "landing restores ground draw order and keeps the rider above the mount")

local flyMount = Game.debugSpawnMount("trike", P.x, P.y + 2.2)
step(.05, { mount = true, skill = true, stop = true })
check(M.current.key == "pter" and P.flyT > 0 and not flyMount.dead,
    "takeoff takes priority when a swap and takeoff are requested together")
step(.05)
check(M.prompt == flyMount, "flying pterosaur sees the mount prompt")
check(host._debug.texts().hud_prompt == "[K] MOUNT THE " .. Data.mounts.trike.label,
    "the mount prompt names the target dinosaur")
local mountsFly = M.mountCount
step(.05, { mount = true })
check(M.current.key == "trike" and M.mountCount == mountsFly + 1,
    "flying pterosaur can swap mounts")
check(P.flyT == 0, "swapping lands on the new mount")

startFresh()
Game.debugSpawnMount("pter", P.x, P.y + 2.2)
step(.05, { mount = true, skill = true, stop = true })
check(M.current.key == "pter" and P.flyT == 0, "mounting a pterosaur queues the simultaneous takeoff")
local eggAfterSwap = T.addEgg(P.x, P.y)
step(.05, { stop = true })
check(P.flyT > 0 and not eggAfterSwap.dead, "queued takeoff starts before ground pickups")

io.write("Mounted parasaur steering poses\n")
do
    startFresh()
    M.reset(P, "para")
    local entities = host._debug.entities()
    local function rotation(id) return entities[id].rot[3] end
    local dt = Config.player.turnTime / 8
    local run = Data.mounts.para.run
    local x = P.x
    step(dt, { right = true })
    check(P.heading == 1 and P.x > x and math.abs((P.x - x) / P.distance -
        math.sin(math.rad(Config.heading.angleDeg[1]))) < .0001,
        "turning affects the route immediately even as the neck starts to lead")
    local last = 0
    for i, stage in ipairs({ "reach", "bank", "follow", "settle" }) do
        if i > 1 then steps(2, dt) end
        local angle = -rotation(P.id)
        check(angle > last and angle < Config.heading.angleDeg[1] and
            P.spriteName == "mount_para_turn_right_" .. stage .. run[P.frame + 1]:match("run(.*)"),
            "the " .. stage .. " pose keeps the current footfall and advances the body angle")
        check(rotation(P.riderId) == -angle, "the rider follows the " .. stage .. " pose")
        last = angle
    end
    step(dt)
    check(rotation(P.id) == -20 and P.spriteName == run[P.frame + 1] and P.frame == 2,
        "the stride continues without a reset when the turn finishes")
    step(.05, { right = true })
    local mid = -rotation(P.id)
    step(.015, { up = true })
    check(mid > 20 and mid < 48 and P.heading == 0 and -rotation(P.id) < mid and
        -rotation(P.id) > 20 and P.spriteName:match("turn_left"),
        "centering during the second step turns back from the current visible angle")
    steps(5, .05)
    local frame = P.frame
    step(.02, { left = true, stop = true })
    step(.02, { right = true, stop = true })
    steps(4, .05, { stop = true })
    check(P.frame == frame and P.spriteName == run[frame + 1] and rotation(P.id) == 0,
        "cancelling a quick tap while braking does not move the feet or leave a bend")
    step(.03, { left = true })
    Game.debugSpawnMount("trike", P.x, P.y + 2)
    step(.01, { mount = true })
    local swapAngle = rotation(P.id)
    check(M.current.key == "trike" and P.turn == nil and swapAngle > 0 and swapAngle < 20
        and #M.chicks == 0, "swapping clears the parasaur bend while preserving the saddle angle")
    step(.01, { left = true })
    check(rotation(P.id) > swapAngle and rotation(P.id) < 48 and P.spriteName:match("^mount_trike_run"),
        "the new mount continues steering from the visible angle")
end

io.write("Mounted neck lead, tail follow and aerial turns\n")
for _, key in ipairs({ "comps", "trike", "ankylo", "trex", "dein", "pter" }) do
    startFresh()
    M.reset(P, key)
    local entities = host._debug.entities()
    local body, rider = entities[P.id], entities[P.riderId]
    local set = Data.mounts[key]
    local dt = Config.player.turnTime / 3
    step(dt, { right = true })
    check(P.heading == 1 and P.x > 0 and body.rot[3] < 0 and body.rot[3] > -20 and
        body.rot[3] == rider.rot[3] and body.lean[1] > .99 * set.bend.neck,
        key .. " leads into an immediate route change with its neck")
    step(dt)
    check(body.lean[2] > .99 * set.bend.tail and P.spriteName == set.run[P.frame + 1],
        key .. " swings the tail after the neck without restarting its feet")
    step(dt)
    check(body.rot[3] == -20 and body.lean[1] == 0 and body.lean[2] == 0 and
        P.frame == math.floor(3 * dt / set.run.frameTime), key .. " settles on the ongoing footfall")
    local frame = P.frame
    step(.045, { right = true, stop = true })
    local angle, neck = body.rot[3], body.lean[1]
    step(.005, { up = true, stop = true })
    check(body.rot[3] > angle and body.rot[3] < -20 and body.lean[1] > 0 and body.lean[1] < neck,
        key .. " releases the previous bend smoothly on a reversal")
    steps(5, .04, { stop = true })
    check(body.rot[3] == 0 and P.frame == frame and body.lean[2] == 0,
        key .. " centers while braking with feet planted")
    if set.jump then
        P:airborne(set.jumpDur, false)
        step(dt, { left = true, stop = true })
        check(P.spriteName == set.jump[1] and body.lean[1] < 0 and body.y > P.y and
            body.y < P.y + Config.player.jumpLift and rider.rot[3] == body.rot[3],
            key .. " banks while lifting off gradually")
        P.airborneT = dt + .001
        step(dt, { stop = true })
        check(P.spriteName == set.jump[#set.jump] and body.y - P.y < .01,
            key .. " approaches the ground on the final landing pose")
    elseif set.fly then
        P:fly(set.flyDur)
        steps(4, .04, { stop = true })
        step(dt, { left = true, stop = true })
        check(body.lean[3] < 0 and P.spriteName == set.fly[1], "banking keeps the wingbeat in phase")
        steps(2, dt, { stop = true })
        check(body.lean[3] == 0 and P.spriteName == set.fly[2], "both wings level after the turn")
    end
end

io.write("Independent parasaur followers\n")
do
    local function distance(e, x, y)
        return math.sqrt((e.x - x)^2 + (e.y - y)^2)
    end
    for _, dt in ipairs({ 1/60, .05 }) do
        startFresh()
        M.reset(P, "para")
        local entities = host._debug.entities()
        local left, right = entities[M.chicks[1]], entities[M.chicks[2]]
        local lx, ly, rx, ry = left.x, left.y, right.x, right.y
        step(dt, { right = true })
        steps(math.floor(.15 / dt) - 1, dt)
        check(distance(left, lx, ly) > P.distance and distance(right, rx, ry) < P.distance,
            "the outer chick runs farther while the inner chick shortens its stride")
        check(left.rot[3] > right.rot[3] and right.rot[3] > entities[P.id].rot[3],
            "the siblings take separate arcs and follow the parent's turn")
        step(dt, { right = true })
        steps(math.floor(.8 / dt), dt)
        P.forceTurn()
        local clear, bounded = true, true
        for i = 1, math.floor(.8 / dt) do
            lx, ly, rx, ry = left.x, left.y, right.x, right.y
            local d = P.distance
            step(dt)
            local limit = (P.distance - d) * (1 + Config.mount.chickSpeedRange) + 1e-6
            bounded = bounded and distance(left, lx, ly) <= limit and distance(right, rx, ry) <= limit
            clear = clear and left.x < right.x and distance(left, P.x, P.y) > 1
                and distance(right, P.x, P.y) > 1
        end
        check(clear and bounded, "a forced reversal keeps both chicks clear without snapping across the parent")
        step(dt, { up = true })
        steps(math.floor(2 / dt), dt)
        local side = Config.mount.chickSide * Config.dinoScale
        local y = P.y - Config.mount.chickBehind * Config.dinoScale
        check(distance(left, P.x - side, y) < .05 and distance(right, P.x + side, y) < .05,
            "both chicks settle back into their own lanes after straightening")
        P:boostSkill(2, Config.run.speedLimit / Config.run.speed0 / P.mountMul)
        steps(2, dt, { right = true })
        steps(math.floor(.6 / dt), dt)
        P.forceTurn()
        local minGap = math.huge
        for i = 1, math.floor(.45 / dt) do
            step(dt)
            minGap = math.min(minGap, distance(left, P.x, P.y), distance(right, P.x, P.y))
        end
        check(minGap > 1, "the speed cap still leaves room to steer around both chicks")
    end
end

io.write("parasaur chicks as shield (1.2.7)\n")
startFresh()
local sleepingPara = Game.debugSpawnMount("para", P.x, P.y + 2.2)
local artEntities = host._debug.entities()
local sleepingParaScale = artEntities[sleepingPara.id].scale[1]
check(artEntities[sleepingPara.id].kind == "mount_para_sleep", "the sleeping parasaur uses its closed-eye sprite")
steps(1, .05)
step(.05, { mount = true })
check(M.current.uses == 2, "parasaur rides with two babies")
check(P.spriteName:match("^mount_para_run") and artEntities[M.chicks[1]].kind == "enemy_para_baby",
    "the mounted parasaur and its followers use the adult and baby art")
check(artEntities[M.chicks[1]].scale[1] == Config.dinoScale * 3, "shield chicks are three times larger")
do
    local chick = artEntities[M.chicks[1]]
    local previous = chick.sprite
    local groundedScale = Config.dinoScale * Config.mount.groundScale
    check(sleepingParaScale * 142 > groundedScale * 194 and artEntities[P.id].scale[1] == sleepingParaScale,
        "the sleeping and mounted adults are longer than an Ornithomimus or Deinonychus")
    step(Config.player.animRate * 1.1, { right = true })
    check(chick.sprite ~= previous, "a following chick alternates its running frames as it moves")
    local x, y, angle = chick.x, chick.y, chick.rot[3]
    previous = chick.sprite
    step(.05, { stop = true, up = true })
    check(chick.sprite == previous and chick.x == x and chick.y == y and chick.rot[3] == angle,
        "braking and steering in place do not drag the chicks around the parent")
end
local hpP = P.hp
P.invulnT = 0; P.stunned = false
Game.debugSpawnObstacle("rock", P.x, P.y); step(.05)
check(M.current.uses == 1, "a hit costs a chick, not a heart")
check(host._debug.texts().hud_uses == "1" and host._debug.texts().hud_hint:find("SHIELD"),
    "the parasaur badge shows remaining chicks and hints at the passive shield")
check(P.hp == hpP, "the rider keeps their hearts")
do
    local survivor = M.chicks[1]
    M.onFruit("fruit_energy")
    step(.01, { stop = true })
    check(#M.chicks == 2 and M.chicks[1] == survivor and
        artEntities[M.chicks[2]].x > P.x, "recharging the shield restores the missing chick on its own side")
end

io.write("wild parasaur family moves and the chicks charge\n")
do
    local counts = {}
    local validFamilies = true
    for seed = 1, 24 do
        startFresh()
        math.randomseed(seed)
        D.spawnEvent("para", P, P.y + 10)
        validFamilies = validFamilies and #D.enemies >= 1 and #D.enemies <= 3
            and D.enemies[1].kind == "para"
        counts[#D.enemies - 1] = true
    end
    check(validFamilies and counts[0] and counts[1] and counts[2],
        "the event can spawn an adult with zero, one or two chicks")
    while #D.enemies < 2 do
        D.clear()
        D.spawnEvent("para", P, P.y + 10)
    end
    local adult, baby = D.enemies[1], D.enemies[2]
    local entities = host._debug.entities()
    local startX, velocityX, velocityY = adult.x, adult.vx, adult.vy
    step(.005, { stop = true })
    local adultRun, babyRun = Data.enemies.para.run, Data.enemies.para.babies.run
    local seen = {}
    for i, pose in ipairs(babyRun) do
        check(not seen[pose] and baby.pose == pose, "a wild chick reaches distinct stride pose " .. i)
        seen[pose] = true
        step(babyRun.frameTime, { stop = true })
    end
    check(adult.kind == "para" and adult.x ~= startX and math.abs(adult.vx) < 2.2
        and entities[adult.id].sprite == adultRun[1 + math.floor(adult.t / adultRun.frameTime) % #adultRun],
        "the adult walks sideways more slowly than Ornithomimus")
    check(entities[adult.id].scale[1] == sleepingParaScale, "the wild adult uses the larger scale")
    check(not baby.charge and baby.vx == velocityX and baby.vy == velocityY
        and #babyRun == 8 and entities[baby.id].sprite == babyRun[1],
        "distant chicks match the adult's velocity with a quicker stride")
    check(entities[baby.id].scale[1] == Config.dinoScale * 3, "wild chicks are three times larger")
    baby.x, baby.y = P.x + 2, P.y + 3
    step(.05, { stop = true })
    check(baby.charge and baby.vy == -Config.para.babyChargeSpeed and baby.vy < -3.2 and baby.y < P.y + 3,
        "a nearby chick charges toward the player longitudinally, faster than a Triceratops")
    check(not adult.charge and adult.vx == velocityX and adult.vy == velocityY,
        "the adult keeps walking at the same speed after the chick charges")
end

io.write("T-Rex hatchling mount poses\n")
do
    startFresh()
    local entities = host._debug.entities()
    local hatchling = Game.debugSpawnMount("trex", P.x, P.y + 2.2)
    check(entities[hatchling.id].kind == "mount_trex_sleep", "the hatchling uses its separate resting art")
    step(.05, { mount = true, stop = true })
    check(M.current.key == "trex" and P.spriteName == "mount_trex_run0",
        "mounting swaps the player to the hatchling stride art")
    local mount = Data.mounts.trex
    check(#mount.run == 8 and #mount.jump == 8, "the hatchling has eight running and eight jumping poses")
    step(.005)
    for i, pose in ipairs(mount.run) do
        check(entities[P.id].sprite == pose, "mounted hatchling reaches running pose " .. i)
        step(mount.run.frameTime)
    end
    step(.02, { skill = true })
    step(mount.jumpDur / 16)
    for i, pose in ipairs(mount.jump) do
        check(P.spriteName == pose, "hatchling reaches jumping pose " .. i)
        steps(2, mount.jumpDur / 16)
    end
    check(P.spriteName:match("^mount_trex_run"), "the hatchling resumes its stride on landing")
end

io.write("chicks gone -> hearts at risk (1.2.7)\n")
startFresh()
Game.debugSpawnMount("para", P.x, P.y + 2.2)
steps(1, .05)
step(.05, { mount = true })
M.current.uses = 0
P.invulnT = 0; P.stunned = false
local hpP2 = P.hp
Game.debugSpawnObstacle("rock", P.x, P.y); step(.05)
check(P.hp == hpP2 - 1, "with no chicks left the rider is hurt")

io.write("chick block still enters the invulnerable stun (1.2.7)\n")
startFresh()
Game.debugSpawnMount("para", P.x, P.y + 2.2)
steps(1, .05)
step(.05, { mount = true })
P.invulnT = 0; P.stunned = false
Game.debugSpawnObstacle("rock", P.x, P.y); step(.05)
check(P.stunned and P.invulnT > 0, "崽挡刀后玩家照常进入无敌+停顿")

io.write("charge ignores non-blocking obstacles (1.2.7)\n")
startFresh()
Game.debugSpawnMount("trike", P.x, P.y + 2.2)
steps(1, .05)
step(.05, { mount = true })
step(.05, { skill = true })
check(P.chargeT > 0, "triceratops is charging")
local hCharge = P.heading
Game.debugSpawnObstacle("turn_pickup", P.x, P.y); step(.05)
check(P.heading ~= hCharge, "blue mushrooms retain the instant turn during a charge")
Game.debugSpawnObstacle("mushroom", P.x, P.y); step(.05)
check(P.confuseT == 0, "蘑菇丛在冲锋期间不生效")

io.write("trike dash: speed, head effect, projectiles (1.2.7)\n")
do
    startFresh()
    Game.debugSpawnMount("trike", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    P.invulnT = 0
    step(.05, { skill = true, right = true })
    step(.05)
    local chargeId = P.chargeId
    local impact = host._debug.entities()[chargeId]
    local speedIncrease = P.speed() / (P.cruiseSpeed() * P.mountMul) - 1
    check(math.abs(speedIncrease - (Data.mounts.trike.chargeMul - 1)) < .001,
        "trike dash applies its own speed multiplier")
    check(Data.mounts.trike.chargeMul < Data.mounts.comps.boostMul
        and Data.mounts.trike.chargeMul > Config.skills.chargeSpeedMul,
        "the dash is slower than the ornithomimus sprint but faster than the old charge")
    check(impact and impact.kind == "charge_impact" and impact.x > P.x and impact.y > P.y
        and impact.rot[3] == host._debug.entities()[P.id].rot[3],
        "trike dash effect follows its head through a turn")
    step(.05, { up = true, stop = true })
    local attacker = Game.debugSpawnEnemy("dein", P.x, P.y + 5)
    attacker.blocker, attacker.shooter, attacker.shootT = true, false, 0
    steps(22, .05, { stop = true })
    check(P.chargeT > 0 and P.hp == Config.run.hpStart and not P.stunned,
        "trike blocks a wild Deinonychus volley while dashing")

    P.chargeT = .01
    attacker.shootT = 0
    steps(22, .05, { stop = true })
    check(P.chargeT == 0 and P.hp == Config.run.hpStart - 1,
        "trike takes projectile damage after the dash ends")
    check(not P.chargeId and not Host.entity.exists(chargeId), "trike removes its charge effect when the skill ends")
    P.chargeT = 1
    check(P:hurt(true, "Lethal collision") == "died", "trike remains vulnerable to lethal hits")
end

io.write("dash debris and armor impact feedback\n")
do
    local events, emit, lean = {}, host.fx.event, host.entity.setLean
    local guard
    host.fx.event = function(kind) events[kind] = (events[kind] or 0) + 1 end
    host.entity.setLean = function(id, neck, tail, wing, curl, armor)
        if id == P.id then guard = armor end
        lean(id, neck, tail, wing, curl, armor)
    end
    startFresh()
    Game.debugSpawnMount("trike", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    step(.05, { skill = true })
    step(.05)
    local wake = host._debug.entities()[P.chargeId]
    local frame = wake.sprite
    steps(2, .05)
    check(events.stomp == 1 and events.hoof == 2 and frame ~= wake.sprite,
        "a dash kicks up paired footfalls and animates the horn wake")
    local rock = Game.debugSpawnObstacle("rock", P.chargeX, P.chargeY)
    step(.05, { stop = true })
    check(rock.dead and rock.y > P.y + 2, "rocks shatter on the horns before reaching the saddle")
    Game.debugSpawnObstacle("log_h", P.x, P.y)
    step(.05, { stop = true })
    check(events.hoof == 2 and events.crush == 1 and events.splinter == 1,
        "braking stops the dust trail while rock and timber break into distinct debris")
    startFresh()
    Game.debugSpawnMount("ankylo", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    step(.05, { skill = true, stop = true })
    for i = 1, 12 do
        step(.05, { stop = true })
        P:hurt(false)
    end
    check(guard == P.guardT and guard > 0 and events.deflect == 1,
        "armor shines during guard and sustained contact produces one impact")
    steps(8, .05, { stop = true })
    P:hurt(false)
    P.guardT = .01
    step(.05, { stop = true })
    check(events.deflect == 2 and guard == 0, "a fresh impact can deflect again and guard light expires")
    for _, side in ipairs({ -1, 1 }) do
        P.onChaseCatch({ x = P.x + side })
        steps(8, .05, { stop = true })
    end
    check(events.club_left == 1 and events.club_right == 1,
        "each tail swing throws fragments once in the direction of the strike")
    host.fx.event, host.entity.setLean = emit, lean
end

io.write("trike dash smashes rocks and knockable dinosaurs\n")
do
    startFresh()
    Game.debugSpawnMount("trike", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    P.invulnT = 0
    step(.05, { skill = true })
    Game.debugSpawnObstacle("rock", P.x, P.y)
    -- 驰龙一次只生成一只（似鸟龙/三角龙随机走"一排墙"模式，只撞得到其中几只）
    local prey = Game.debugSpawnEnemy("dein", P.x, P.y)
    local kills = D.kills
    step(.05, { stop = true })
    check(P.chargeT > 0 and P.hp == Config.run.hpStart and not P.stunned, "dashing through a rock costs nothing")
    check(#T.items == 0, "the dash smashes the rock")
    check(D.kills == kills + 1 and #D.enemies == 0, "the dash knocks away a shootable dinosaur and scores the kill")
end

io.write("ankylosaurus guard: slow, armoured, smashes nothing\n")
do
    startFresh()
    Game.debugSpawnMount("ankylo", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    P.invulnT = 0
    step(.05, { skill = true, right = true })
    step(.05)
    check(P.guardT > 0 and P.chargeT == 0 and M.current.uses == 0, "ankylosaurus skill: guard")
    check(math.abs(P.speed() / (P.cruiseSpeed() * P.mountMul) - Config.skills.guardSpeedMul) < .001,
        "guard slows the ankylosaurus to the guard multiplier")
    check(not P.chargeId, "guard has no charge head effect")
    Game.debugSpawnObstacle("mushroom", P.x, P.y); step(.05, { stop = true })
    check(P.confuseT == 0, "mushrooms do not take effect while guarding")
    Game.debugSpawnObstacle("rock", P.x, P.y); step(.05, { stop = true })
    check(P.hp == Config.run.hpStart and not P.stunned, "guard blocks a rock hit")
    local rock
    for _, it in ipairs(T.items) do if it.class == "block" then rock = it end end
    check(rock and not rock.dead and Host.entity.exists(rock.id), "guard does not smash the rock")
    local prey = Game.debugSpawnEnemy("dein", P.x, P.y)
    local kills = D.kills
    step(.05, { stop = true })
    check(P.hp == Config.run.hpStart and D.kills == kills and #D.enemies == 1,
        "guard does not knock away dinosaurs; they just cannot hurt you")
    P.guardT = .01
    P.invulnT = 0
    Game.debugSpawnObstacle("rock", P.x, P.y); step(.05, { stop = true })
    check(P.guardT == 0 and P.hp == Config.run.hpStart - 1 and P.stunned, "the rock hurts once the guard ends")
    P.guardT = 1
    check(P:hurt(true, "Lethal collision") == "died", "ankylosaurus remains vulnerable to lethal hits")
end

io.write("ankylosaurus tail guard: swats chasers, deflects feathers\n")
do
    startFresh()
    Game.debugSpawnMount("ankylo", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    check(P.onChaseCatch ~= nil and P.onBullet ~= nil, "mounting the ankylosaurus installs its tail hooks")
    local rex = Game.debugSpawnEnemy("trex", P.x, P.y - 1)
    rex.y = P.y - 3
    local kills = D.kills
    steps(4, .05, { stop = true })
    check(P.windup < 0 and D.kills == kills, "the club draws back before contact")
    step(.05, { stop = true })
    check(P.alive and P.hp == Config.run.hpStart and not P.stunned,
        "the tail swats the chasing T-Rex instead of being eaten")
    local actor = host._debug.entities()[rex.id]
    check(D.kills == kills + 1 and #D.enemies == 0 and D.fallen[1] == rex and actor,
        "a swatted T-Rex leaves combat immediately and counts once")
    steps(2, .05, { stop = true })
    check(host._debug.entities()[P.id].lean[2] > .1 and actor.rot[3] < -5,
        "the club follows through and the T-Rex starts tipping sideways")
    steps(6, .05, { stop = true })
    check(actor.sprite == Data.enemies.trex.fall[3] and actor.rot[3] < -70 and not P.swat,
        "the adult lands on its side and the club returns to rest")
    local star = rex.stars[1]
    check(Host.entity.exists(star), "the dazed adult shows stars on landing")
    steps(24, .05, { stop = true })
    check(#D.fallen == 0 and not Host.entity.exists(rex.id) and not Host.entity.exists(star)
        and D.kills == kills + 1 and P.alive,
        "the grounded adult fades once without hurting a stationary rider")
    rex = Game.debugSpawnEnemy("trex", P.x - .25)
    check(rex ~= nil, "a new chase can start after a swat")
    rex.y = P.y - 1
    steps(3, .05, { stop = true })
    check(host._debug.entities()[rex.id].rot[3] > 0, "a left-side attacker falls to the left")
    local nextRex = Game.debugSpawnEnemy("trex", P.x)
    check(nextRex and D.chaser == nextRex, "a falling sprite does not reserve the chase slot")
    Game.debugSpawnMount("comps", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })
    check(P.alive and not P.swat and P.windup == 0 and Host.entity.exists(rex.id),
        "a mount swap cancels the club swing while the harmless fall continues")
    Game.debugClearTrack()
    check(not Host.entity.exists(rex.id) and #D.fallen == 0 and not D.chaser,
        "clearing the track removes a mid-fall sprite and the next pursuer")
    Game.debugSpawnMount("ankylo", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })

    -- 驰龙羽毛：没开技能也弹开，不耗次数
    local attacker = Game.debugSpawnEnemy("dein", P.x, P.y + 5)
    attacker.blocker, attacker.shooter, attacker.shootT = true, false, 0
    steps(22, .05, { stop = true })
    check(P.hp == Config.run.hpStart and not P.stunned and M.current.uses == 1,
        "wild feathers bounce off the ankylosaurus without spending the skill")
    Host.entity.kill(attacker.id)
    for i = #D.enemies, 1, -1 do
        if D.enemies[i] == attacker then table.remove(D.enemies, i) end
    end

    -- 翼龙大便不是羽毛：照常受伤
    P.invulnT = 0
    table.insert(D.their, { kind = "poop", x = P.x, y = P.y, radius = Config.ptero.radius, t = 0,
        id = Host.entity.new("poop", P.x, P.y, 0) })
    step(.05, { stop = true })
    check(P.hp == Config.run.hpStart - 1, "droppings still hurt the ankylosaurus")

    -- 野生甲龙群的普通接触不在被动范围内
    startFresh()
    Game.debugSpawnMount("ankylo", P.x, P.y + 2.2)
    step(.05, { mount = true, stop = true })
    Game.debugSpawnEnemy("ankylo", P.x, P.y - 6)
    for _, e in ipairs(D.enemies) do e.y = P.y end
    P.invulnT = 0
    step(.05, { stop = true })
    check(P.hp == Config.run.hpStart - 1, "a wild ankylosaurus herd still hurts on contact")

    -- 换乘：guard 结束、钩子清掉、追逐恢复即死
    step(.05, { up = true, stop = true })
    step(.05, { skill = true, stop = true })
    check(P.guardT > 0, "guard is running before the swap")
    Game.debugSpawnMount("comps", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })
    check(M.current.key == "comps" and P.guardT == 0 and P.onChaseCatch == nil and P.onBullet == nil,
        "swapping off the ankylosaurus ends the guard and clears the tail hooks")
    local rex2 = Game.debugSpawnEnemy("trex", P.x, P.y - 1)
    rex2.y = P.y
    step(.05, { stop = true })
    check(not P.alive and P.deathReason == "The chasing T-Rex caught you.",
        "other mounts are still eaten by the chase")

    P.onChaseCatch, P.onBullet = function() return true end, function() return true end
    Game.onAction("retry")
    check(P.onChaseCatch == nil and P.onBullet == nil and P.alive,
        "restart clears stale tail hooks")
end

io.write("T-Rex only ramps while you hold one heading (1.2.6)\n")
startFresh()
local rex = Game.debugSpawnEnemy("trex", P.x, P.y - 8)
steps(20, .05)   -- heading stays 中
check(rex and rex.steerT > .8, "保持方向不变：暴龙加速计时累积")
step(.05, { right = true })
check(rex and rex.steerT < .2, "换档立刻重置追逐加速")

io.write("T-Rex contact is confined to its current body\n")
do
    startFresh()
    local adult = Game.debugSpawnEnemy("trex", P.x)
    adult.y = P.y - 1
    P.flyT = .1
    step(.05, { stop = true })
    check(P.alive, "flying avoids an overlapping T-Rex")
    step(.05, { stop = true })
    check(not P.alive, "landing in contact with the T-Rex is lethal")

    for _, lead in ipairs({ 4, 22 }) do
        startFresh()
        adult = Game.debugSpawnEnemy("trex", P.x)
        adult.y = P.y + lead
        local startY = P.y
        steps(5, .05)
        check(P.alive and P.y > startY and adult.life > 0 and Host.entity.exists(adult.id),
            "running in the same lane behind an active T-Rex is safe at a lead of " .. lead)
    end
end

io.write("adult T-Rex runs off or stops at a blocking obstacle\n")
do
    startFresh()
    local rex = Game.debugSpawnEnemy("trex", P.x + 5)
    local run = Data.enemies.trex.run
    local seen = {}
    check(#run == 8 and run[1] == "enemy_trex" and run[5] == "enemy_trex_run1",
        "the original adult footfalls are half a stride apart")
    local actor = host._debug.entities()[rex.id]
    local travel, nextPose = 0, 1
    for frame = 1, 60 do
        local x, y = rex.x, rex.y
        step(.01, { stop = true })
        travel = travel + math.sqrt((rex.x - x)^2 + (rex.y - y)^2)
        if not seen[rex.pose] then
            check(rex.pose == run[nextPose], "chasing T-Rex reaches distinct stride pose " .. nextPose)
            seen[rex.pose] = true
            nextPose = nextPose + 1
        end
        if frame == 6 then
            check(rex.vx < 0 and rex.vx > -Config.trex.lateralLimit and actor.rot[3] > 0
                and actor.lean[1] < 0, "jaws lead a smooth bank toward the left")
        end
    end
    check(nextPose == 9 and math.abs(rex.stride - travel / (Config.run.speed0 * run.frameTime) % 8) < .001,
        "the adult keeps its stride in phase with ground travel")
    check(P.cam.pullback > 0 and actor.y < rex.y - 2, "the camera opens behind the rider and the jaws lead the body")
    local x, y = rex.x, rex.y
    local approach = math.abs(rex.vx)
    rex.life = .01
    step(.05, { stop = true })
    check(Host.entity.exists(rex.id) and math.abs(rex.vx) < approach and rex.y > y,
        "after pursuit the T-Rex eases out of its last turn")
    steps(18, .05, { stop = true })
    check(math.abs(rex.vx) < .01 and math.abs(actor.rot[3]) < 2 and math.abs(rex.x - x) < 1,
        "the departing adult straightens without tracking the rider")
    steps(150, .05, { stop = true })
    check(not Host.entity.exists(rex.id) and rex.y > P.y + Config.spawn.ahead + 16,
        "the departing T-Rex runs past the forward cull boundary")

    startFresh()
    rex = Game.debugSpawnEnemy("trex", P.x)
    local rock = Game.debugSpawnObstacle("rock", rex.x, rex.y + 3)
    steps(4, .05, { stop = true })
    check(Host.entity.exists(rex.id) and rex.still, "a rock stops the chasing T-Rex in place")
    local stoppedPose = rex.pose
    x, y = rex.x, rex.y
    rock.dead = true
    rex.life = .01
    steps(20, .05, { stop = true })
    check(Host.entity.exists(rex.id) and rex.x == x and rex.y == y, "the stopped T-Rex stays put after the chase would end")
    check(rex.pose == stoppedPose, "a blocked adult stops stepping")
end

io.write("adult T-Rex chase schedule and scale\n")
do
    startFresh()
    T.nextChase = Config.trex.firstAt
    P.distance = T.nextChase - 1
    step(.05, { stop = true })
    check(#D.enemies == 0, "the first chase waits for its distance threshold")
    P.distance = T.nextChase
    step(.05, { stop = true })
    local adult = D.enemies[1]
    check(adult and adult.chase and adult.y < P.y and
        T.nextChase - P.distance >= Config.trex.gapMin and T.nextChase - P.distance <= Config.trex.gapMax,
        "the first adult chases from behind and schedules another chase at a bounded interval")
    local scale = host._debug.entities()[adult.id].scale[1]
    local trikeScale = Config.dinoScale * Config.mount.groundScale
    check(178 * scale >= 191 * trikeScale and 46 * scale >= 80 * trikeScale,
        "the adult T-Rex is at least as long and wide as a Triceratops")
    check(not Game.debugSpawnEnemy("trex", P.x, P.y) and #D.enemies == 1,
        "the director never starts two adult chases at once")
end

io.write("pteranodon carpet-bombs the battlefield in waves\n")
do
    local left, right
    for seed = 1, 24 do
        startFresh()
        math.randomseed(seed)
        local leader = Game.debugSpawnEnemy("ptero")
        local dir = leader.speed > 0 and 1 or -1
        local startX = leader.x
        step(.05, { stop = true })
        local wing = host._debug.entities()[leader.flock[1].id]
        check(startX * dir < 0 and (leader.x - startX) * dir > 0
            and leader.rotZ == -90 * dir and wing.rot[3] == leader.rotZ
            and leader.flock[1].dx * dir < 0 and (leader.bombs[2].x - leader.bombs[1].x) * dir > 0,
            "formation, facing and drops follow the same flight direction")
        left, right = left or dir < 0, right or dir > 0
        if left and right then break end
    end
    check(left and right, "flocks cross from either side")
    steps(115, .05, { stop = true })
    local pile = D.their[1]
    check(pile and pile.t > 5 and Host.entity.exists(pile.id), "droppings outlive the flock")
    P.x, P.y = pile.x, pile.y
    steps(3, .05, { stop = true })
    check(P.hp == 2 and Host.entity.exists(pile.id), "touching a dropping hurts once and leaves it in place")
    P.y = pile.y + Config.world.cullBack + 1
    step(.05, { stop = true })
    check(not Host.entity.exists(pile.id), "distant droppings are culled")
end
do
    startFresh()
    local leader = Game.debugSpawnEnemy("ptero", P.x, P.y + 10)
    local fly = Data.mounts.pter.fly
    local entities = host._debug.entities()
    step(.005)
    for i, pose in ipairs(fly) do
        local wingman = entities[leader.flock[2].id]
        local lead = entities[leader.id]
        check((lead.sprite or lead.kind) == pose and (wingman.sprite or wingman.kind) == fly[i % #fly + 1],
            "the second wingman stays one pose ahead at flight pose " .. i)
        step(fly.frameTime)
    end
end
startFresh()
P.flyT = 100   -- keep the test alive while inspecting the pattern
local ptero = Game.debugSpawnEnemy("ptero", P.x, P.y + 10)
check(#ptero.flock == 2 * Config.ptero.flockPairs and #ptero.flock >= 8,
    "a full formation joins the lead pteranodon")
do
    local entities = host._debug.entities()
    local expected = Config.dinoScale * Config.mount.groundScale * Config.mount.flightScale
    check(entities[ptero.id].scale[1] == expected and entities[ptero.flock[1].id].scale[1] == expected,
        "the flock leader and its wingmen match the ridden pteranodon's flight scale")
end
local minX, maxX = math.huge, -math.huge
local minY, maxY = math.huge, -math.huge
local minAt, maxAt = math.huge, -math.huge
for _, spot in ipairs(ptero.bombs) do
    minX, maxX = math.min(minX, spot.x), math.max(maxX, spot.x)
    minY, maxY = math.min(minY, spot.y), math.max(maxY, spot.y)
    minAt, maxAt = math.min(minAt, spot.at), math.max(maxAt, spot.at)
end
check(#ptero.bombs >= 40, "poop pattern covers the screen with many drops")
check(maxX - minX >= 34 and maxY - minY >= 10, "poop pattern spans the full battlefield")
check(maxAt - minAt >= 2.5, "poops are staggered instead of landing simultaneously")
local ddCarpet = Game.debugGetDinos()
step(.05)
local warning = host._debug.entities()[ptero.bombs[1].sid]
steps(3, .05)
check(#ddCarpet.their > 0 and #ddCarpet.their < #ptero.bombs,
    "only the early waves have landed")
local firstDrop = host._debug.entities()[ddCarpet.their[1].id]
check(warning and warning.kind == "poop_shadow" and warning.scale[1] == firstDrop.scale[1] and
    warning.scale[2] == firstDrop.scale[2] and warning.x == firstDrop.x and warning.y == firstDrop.y,
    "each small warning shadow uses the same scale and contact point as its drop")
steps(120, .05)
local dropped = 0
for _, spot in ipairs(ptero.bombs) do
    if spot.dropped then dropped = dropped + 1 end
end
check(dropped == #ptero.bombs, "every scheduled poop eventually lands")
local pteroGone = true
for _, e in ipairs(ddCarpet.enemies) do
    if e == ptero then pteroGone = false end
end
check(pteroGone, "pteranodon leaves after its carpet finishes")
local flockGone = true
for _, bird in ipairs(ptero.flock) do
    flockGone = flockGone and not Host.entity.exists(bird.id)
end
check(flockGone, "all flock members leave with the lead pteranodon")

io.write("sauropods cross ahead in independent rows\n")
do
    local c = Config.sauropod
    local solo, herd, left, right, mixed
    local aligned = true
    for seed = 1, 40 do
        startFresh()
        math.randomseed(seed)
        D.spawnEvent("sauropod", P, P.y + Config.spawn.ahead)
        local rows, comps = 0, false
        D.update(.05, P, T)
        for _, e in ipairs(D.enemies) do
            if e.walk then
                rows = rows + 1
                left, right = left or e.dir < 0, right or e.dir > 0
                local art = host._debug.entities()[e.id]
                aligned = aligned and art.flip[1] == (e.dir > 0) and not art.flip[2]
                    and e.y >= P.y + Config.spawn.ahead and art.y == e.y
            elseif e.kind == "comps" then
                comps = true
            end
        end
        solo, herd = solo or rows == 1, herd or rows == c.maxHerd
        mixed = mixed or (comps and rows > 1)
        if solo and herd and left and right and mixed then break end
    end
    check(solo and herd and left and right, "single and multiple rows survive the forward cull, facing either way")
    check(aligned, "all sauropods start ahead and face their direction of travel")
    check(mixed, "a herd can share the crossing with wandering Ornithomimus")
    check(not Game.debugSpawnEnemy("ptero", P.x), "no dropping flock during a crossing")
    startFresh()
    Game.debugSpawnEnemy("ptero", P.x)
    check(not Game.debugSpawnEnemy("sauropod", P.x), "an active flock also excludes a new crossing")

    startFresh()
    D.spawnEvent("sauropod", P, P.y + 30)
    local s = keepOnlyLast()
    local x, y = s.x, s.y
    steps(10, .05, { stop = true })
    check(s.y == y and math.abs(s.x - x - s.dir * .5 * c.speed) < 1e-6,
        "braking does not retarget or stop a horizontally crossing sauropod")
    s.x, s.y = P.x, P.y
    D.update(0, P, T)
    local art = host._debug.entities()[s.id]
    check(P.alive and art.order > host._debug.entities()[P.id].order and art.color < 1,
        "the torso passes over the rider and fades to reveal the route")
    check(D.killNear(s.x, s.y, 1) == 0, "a sauropod cannot be eaten")
    s.y = P.y - Config.world.cullBack - 1
    D.update(0, P, T)
    check(not Host.entity.exists(s.id) and Game.debugSpawnEnemy("ptero", P.x),
        "after the last row leaves, flocks can return")
end

io.write("only the four painted sauropod feet are lethal\n")
do
    startFresh()
    D.spawnEvent("sauropod", P, P.y + 30)
    local s = keepOnlyLast()
    local scale = Config.dinoScale / Data.enemies.sauropod.ppu
    local art = host._debug.entities()[s.id]
    local function contact(dx, dy)
        P.alive, P.hp = true, Config.run.hpStart
        s.x, s.y = P.x + s.dir * dx * scale, P.y - dy * scale
        D.update(0, P, T)
        return not P.alive
    end
    local frames = {
        "1", "1a", "1b", "1c", "2", "2a", "2b", "2c",
        "4", "4a", "4b", "4c", "3", "3a", "3b", "3c",
    }
    local interval = Config.sauropod.frameTime
    check(#s.walk == #frames and math.abs(#s.walk * interval - 2.2) < 1e-6,
        "sixteen poses preserve the 2.2-second crossing stride")
    for i, frame in ipairs(frames) do
        s.t = (i - .5) * interval
        local hit = true
        for dir = -1, 1, 2 do
            s.dir = dir
            hit = hit and not contact(0, 0) and not contact(-500, 0) and not contact(700, 0)
                and not contact(0, -150) and not contact(0, 150)
            for _, foot in ipairs(s.pose.feet) do
                hit = hit and contact(foot[1], foot[2]) and
                    not contact(foot[1] + foot[3] * .85, foot[2] + foot[4] * .85)
            end
        end
        check(hit and #s.pose.feet == 4 and (art.sprite or art.kind) == "enemy_sauropod_walk" .. frame,
            "frame " .. frame .. " aligns four mirrored ellipses and leaves gaps, neck, tail and belly clear")
        local nextPose = s.walk[i % #frames + 1]
        local moving, maxTravel = 0, 0
        for j, foot in ipairs(s.pose.feet) do
            local travel = math.abs(foot[1] - nextPose.feet[j][1])
            maxTravel = math.max(maxTravel, travel)
            if travel > 0 then moving = moving + 1 end
        end
        check(moving == 2 and maxTravel <= 40, "one pair steps smoothly after pose " .. frame)
    end
    s.t = #frames * interval
    check(not contact(0, 0) and s.pose == s.walk[1], "the last passing pose loops to the first key")
    s.dir, s.t = -1, 0
    P.chargeT, P.invulnT = 1, 1
    check(contact(-212, -145), "a front foot bypasses charge and invulnerability")
    s.t = interval * 8
    check(not contact(-212, -145), "a vacated footprint immediately becomes safe")
    P.flyT = 1
    check(not contact(-212, 145), "a flying mount passes above the feet")
end

io.write("a crossing stops the chasing adult but lets smaller dinosaurs through\n")
do
    startFresh()
    D.spawnEvent("sauropod", P, P.y + 30)
    local s = keepOnlyLast()
    s.x, s.y = P.x, P.y - 1
    local adult = Game.debugSpawnEnemy("trex", P.x)
    local runner = Game.debugSpawnEnemy("comps", P.x + 3, s.y)
    runner.vx, runner.vy = 2, 0
    local x = runner.x
    for _ = 1, 16 do D.update(.05, P, T) end
    check(adult.still and adult.y < s.y and P.alive, "the T-Rex stops even in a gap between the feet")
    check(runner.x > x + 1 and Host.entity.exists(runner.id), "a smaller dinosaur moves under the torso")
    local stoppedAt = adult.y
    s.x = P.x + 50
    D.update(.05, P, T)
    check(adult.y == stoppedAt and adult.still, "the chase stays over after the herd passes")

    s.x, s.y, s.t, s.dir = P.x, P.y + 10, 0, -1
    runner.x, runner.y = s.x - 212 / 32, s.y - 145 / 32
    x = runner.x
    D.update(.05, P, T)
    check(runner.x == x, "a smaller dinosaur waits at a planted foot")
    s.t = Config.sauropod.frameTime * 8
    D.update(.05, P, T)
    check(runner.x > x, "a smaller dinosaur resumes as the foot lifts")
end

io.write("ankylosaurus pursuit ignores the player's brake\n")
startFresh()
local ank = Game.debugSpawnEnemy("ankylo", P.x, P.y - 6)
local ankY, playerY = ank.y, P.y
steps(20, .05, { stop = true })
check(P.y == playerY, "player remains stopped while holding S")
check(ank.y > ankY + 2, "ankylosaurus keeps moving independently")

io.write("sleeping mount collision and proximity mounting\n")
startFresh()
local hpS = P.hp
local sleepy = Game.debugSpawnMount("trike", P.x, P.y)   -- right on top of us
check(sleepy.ring ~= nil and Host.entity.exists(sleepy.ring), "睡觉龙脚下有换乘范围圈（反馈1）")
steps(4, .05)
check(P.hp == hpS - 1 and P.stunned, "撞上睡觉恐龙扣一心并停顿")
check(M.prompt == sleepy, "重合时仍出绳索提示，按 K 能换")
step(.05, { mount = true })
check(M.current.key == "trike" and P.hp == hpS - 1, "mounting after impact costs no further heart")
startFresh()
Game.debugSpawnMount("trike", P.x, P.y)
step(.05, { mount = true })
check(P.hp == hpS and M.current.key == "trike", "K on the first contact frame completes a safe swap")
startFresh()
Game.debugSpawnMount("trike", P.x, P.y)
P.flyT = .3
step(.05, { stop = true })
check(P.hp == hpS, "flying clears a sleeping mount")
-- mount from directly behind, heading 中: old facing rule is gone
startFresh()
Game.debugSpawnMount("pter", P.x, P.y - 3)
steps(1, .05)
check(M.prompt ~= nil, "背后 3 格也出提示（只看距离，不看朝向）")
local mountsS = M.mountCount
step(.05, { mount = true })
check(M.current.key == "pter" and M.mountCount == mountsS + 1, "进圈按 K 即换乘")

io.write("deinonychus: mounted feather fan and hostile volley\n")
do
    startFresh()
    Game.debugSpawnMount("dein", P.x, P.y + 2.2)
    step(.02, { mount = true, stop = true })
    steps(5, Config.player.deinFrameTime)
    local mount = Data.mounts.dein
    local seen = {}
    check(#mount.jump == 8, "the wing spread spans eight poses")
    step(.02, { skill = true, stop = true })
    -- Mount skills start after the player update. Sample each pose halfway through.
    step(mount.jumpDur / (#mount.jump * 2), { stop = true })
    for i, pose in ipairs(mount.jump) do
        check(P.spriteName == pose and not seen[pose], "braking mid-jump reaches distinct wing pose " .. i)
        seen[pose] = true
        steps(2, mount.jumpDur / (#mount.jump * 2), { stop = true })
    end
    check(P.airborneT == 0 and P.spriteName == mount.run[6], "landing resumes the paused stride")
end
startFresh()
local dd = Game.debugGetDinos()
Game.debugSpawnMount("dein", P.x, P.y + 2.2)
step(.05, { mount = true, stop = true })
check(M.current.key == "dein", "mounting Deinonychus enables feather shots")
local target = Game.debugSpawnEnemy("dein", P.x, P.y + 6)
target.y, target.still = P.y + 6, true
target.vx, target.shooter, target.blocker = nil, false, false
local arrows0 = P.arrows
local uses0 = M.current.uses
steps(65, .05, { stop = true })
check(not P.tailWhip and #dd.shots == 0, "a nearby enemy does not fire the player's feathers")
local body = host._debug.entities()[P.id]
step(.05, { shoot = true, stop = true })
check(#dd.shots == 0 and P.arrows == arrows0 and P.tailWhip.curl > 1 and body.rot[3] < 0,
    "J starts a visible counter-turn and gathers the tail before spending ammunition")
steps(2, .05, { stop = true })
check(#dd.shots == 0 and P.tailWhip.curl > 0 and P.tailWhip.curl < 1 and
    body.rot[3] > 0 and body.rot[3] < 90, "the hips swing ahead of the unfurling tip")
step(.05, { stop = true })
check(#dd.shots == 3 and dd.shots[1].sprite == "feather_hostile" and
    dd.shots[2].sprite == "feather_hostile" and dd.shots[3].sprite == "feather_hostile",
    "the extended tail fires a single three-feather fan")
check(dd.shots[1].vx < 0 and dd.shots[2].vx == 0 and dd.shots[3].vx > 0,
    "the fan spreads around the heading")
check(P.arrows == arrows0 - 1 and M.current.uses == uses0, "the fan spends one arrow charge")
check(P.spriteName == "mount_dein_fire1" and P.riderSprite == Config.sprites.riderShoot[arrows0 - 1],
    "the tail extends on release while the rider stays seated")
local feather = dd.shots[2]
local bodyScale = Config.mount.groundScale * Config.dinoScale
local travelTime = .20 - Config.feather.riderWindup
check(math.abs(body.rot[3] - 90) < .001 and
    math.abs(feather.x - P.x + Config.feather.tailUp * bodyScale) < .001 and
    math.abs(feather.y - feather.vy * travelTime - P.y - Config.feather.tailRight * bodyScale) < .001,
    "even at 20 fps the feather travels from the tip only after extension")
steps(6, .05, { stop = true })
check(target.hp == 0, "the player's feathers hit shootable enemies")
check(P.spriteName:match("^mount_dein_run"), "the dinosaur resumes its stride after the tail whip")
local sleeping = Game.debugSpawnMount("trike", P.x, P.y + 1.55)
step(.05, { shoot = true, stop = true })
steps(3, .05, { stop = true })
check(sleeping.target.hp == 1, "manual feathers can hit a sleeping mount inside the tail's reach")
local shotsBefore = #dd.shots
step(.05, { shoot = true, stop = true })
check(P.nextFan and P.arrows == 1 and #dd.shots == shotsBefore, "a recovery tap buffers one follow-up")
steps(8, .05, { stop = true })
check(P.arrows == 0 and #dd.shots > shotsBefore, "the follow-up fires after its own windup")
local lastWhip = P.tailWhip
step(.05, { shoot = true, stop = true })
check(P.arrows == 0 and P.tailWhip == lastWhip, "an empty quiver does not restart the tail whip")

step(.05, { skill = true, stop = true })
steps(6, .05, { stop = true })
check(P.airborneT > 0 and P.spriteName:match("^mount_dein_jump"),
    "the dinosaur spreads its wings while jumping")
P.airborneT = .01
step(.05, { stop = true })
check(P.spriteName:match("^mount_dein_run"), "landing restores the running pose")

do
    startFresh()
    M.reset(P, "dein")
    P.heading = -2
    steps(5, .04, { stop = true })
    P:airborne(Data.mounts.dein.jumpDur, false)
    step(.02, { shoot = true, stop = true })
    steps(8, .02, { stop = true })
    local body = host._debug.entities()[P.id]
    local angle = body.rot[3]
    check(angle == 138 and body.lean[2] == 0 and #D.shots == 3,
        "airborne release uses the painted tail tip at the firing heading")
    P.forceTurn()
    local sawUncurl = false
    for i = 1, 13 do
        step(.02, { stop = true })
        check(body.rot[3] <= angle and angle - body.rot[3] < 40 and
            body.rot[3] == host._debug.entities()[P.riderId].rot[3],
            "a reversal during tail recovery unwinds continuously at step " .. i)
        if P.tailWhip and P.tailWhip.curl > 1 then
            sawUncurl = true
        end
        angle = body.rot[3]
    end
    check(sawUncurl and not P.tailWhip and angle == -48 and body.lean[2] == 0 and
        P.spriteName == Data.mounts.dein.jump[6], "the tail settles back into the current leap phase")
end

do
    startFresh()
    M.reset(P, "dein")
    local play, releases = host.audio.play, 0
    host.audio.play = function(name)
        if name == Config.juice.shootSound then releases = releases + 1 end
    end
    step(.02, { shoot = true, stop = true })
    local first = P.tailWhip
    step(.02, { shoot = true, right = true, stop = true })
    step(.02, { shoot = true, up = true, stop = true })
    check(P.tailWhip == first and P.nextFan == math.rad(20) and P.arrows == 3 and releases == 0,
        "rapid taps retain the first swing and one follow-up aimed at its tap heading")
    steps(6, .02, { stop = true })
    check(#D.shots == 3 and D.shots[2].vx == 0 and P.arrows == 2 and releases == 1,
        "steering preserves the first fan's aim and the sound plays on release")
    steps(21, .02, { stop = true })
    check(#D.shots == 6 and D.shots[5].vx > 0 and P.arrows == 1,
        "the buffered swing fires once in its own direction")
    steps(13, .02, { stop = true })
    step(.02, { shoot = true, stop = true })
    Game.debugSpawnMount("trike", P.x, P.y + 2)
    step(.02, { mount = true, stop = true })
    steps(5, .05, { stop = true })
    host.audio.play = play
    check(M.current.key == "trike" and not P.tailWhip and not P.nextFan and P.arrows == 1 and releases == 2,
        "swapping during windup cancels the unspent shot")
end

startFresh()
dd = Game.debugGetDinos()
local wildDein = Game.debugSpawnEnemy("dein", P.x, P.y + 7)
wildDein.shootT = 0
step(.05)
check(#dd.their == 0 and wildDein.pose == "mount_dein_fire0", "the wild dinosaur winds up")
steps(3, .05)
check(#dd.their == 3 and dd.their[2].sprite == "feather_hostile" and dd.their[2].vy < 0,
    "the wild dinosaur aims its three feathers at the player")
local enemyRot = host._debug.entities()[wildDein.id].rot[3] * math.pi / 180
check(wildDein.pose == "mount_dein_fire1" and
    math.abs(dd.their[2].vx / Config.feather.enemySpeed - math.cos(enemyRot)) < .001 and
    math.abs(dd.their[2].vy / Config.feather.enemySpeed - math.sin(enemyRot)) < .001,
    "the hostile fan follows the extended tail towards the player")

io.write("sleeping mounts are shootable targets (1113)\n")
startFresh()
local dd2 = Game.debugGetDinos()
local sleepy2 = Game.debugSpawnMount("ankylo", P.x + 3, P.y + 8)
local tgt
for _, e in ipairs(dd2.enemies) do
    if e.sleepMount and e.item == sleepy2 then tgt = e end
end
check(tgt ~= nil and tgt.def == 3 and tgt.hp == 3, "睡觉龙注册为可射击目标（甲龙防 3）")
local kills0 = dd2.kills
dd2.spawnArrow(tgt.x, tgt.y - 1, 0, 1)
steps(1, .05)
check(tgt.hp == 2, "一箭命中：3→2")
dd2.spawnArrow(tgt.x, tgt.y - 1, 0, 1)
steps(1, .05)
check(tgt.hp == 1, "两箭：2→1")
dd2.spawnArrow(tgt.x, tgt.y - 1, 0, 1)
steps(1, .05)
check(tgt.hp == 0 and dd2.kills == kills0 + 1, "三箭击杀并计入结算")
check(sleepy2.dead == true, "被射杀的睡觉龙从轨道上消失")

io.write("the chasing T-Rex gulps sleeping mounts (1113)\n")
startFresh()
local dd3 = Game.debugGetDinos()
local sleepy3 = Game.debugSpawnMount("comps", P.x + 3, P.y + 8)
local tgt3
for _, e in ipairs(dd3.enemies) do
    if e.sleepMount and e.item == sleepy3 then tgt3 = e end
end
local rex = Game.debugSpawnEnemy("trex", P.x + 3, P.y + 7)
rex.x, rex.y = tgt3.x, tgt3.y - 1
local kills1 = dd3.kills
steps(2, .05)
local stillThere = false
for _, e in ipairs(dd3.enemies) do if e == tgt3 then stillThere = true end end
check(not stillThere and sleepy3.dead, "路过一口吞掉睡觉的骑乘龙")
check(dd3.kills == kills1, "被暴龙吞掉不算玩家击杀")

io.write("S brakes: still, but never safe (1113)\n")
startFresh()
local y0 = P.y
steps(20, .05, { stop = true })
check(P.y == y0, "按住 S：前进冻结")
local dd4 = Game.debugGetDinos()
check(#dd4.enemies == 0, "刹车期间前方生成器不出龙（位置不动）")
-- Exercise a visible visitor here. A grass ambush only spawns its attacker later.
math.randomseed(42)
T.brakeT = .01
step(.05, { stop = true })
check(#dd4.enemies >= 1, "刹车也会上门：干扰龙事件照常出现")
local ev = dd4.enemies[#dd4.enemies]
check(math.abs(ev.y - P.y) < 30, "刹车事件就近生成，跑不掉")

io.write("blocking obstacles are one-shot and do not stick\n")
startFresh()
local hpG = P.hp
local stuckRock = Game.debugSpawnObstacle("rock", P.x, P.y + .5)
step(.05)
check(P.hp == hpG - 1 and P.stunned,
    "the rock deals one hit and stuns the player")
check(not stuckRock.dead and Host.entity.exists(stuckRock.id),
    "blocking rocks stay in place")
resumeSteps(24, { up = true })
check(P.invulnT > 0, "invulnerability prevents further damage from the same rock")

io.write("endless sideways + spawns follow the heading\n")
-- no air walls anywhere: the player may run arbitrarily far from x = 0,
-- and egg/obstacle rows anchor on the predicted path wherever they are.
-- (eggs only here: obstacle rows also follow the line, and a player who
-- never weaves would get pinned against one - not what we check here)
local function startEggField()
    startFresh()
    Game.debugEnableSpawning("eggs")
end
startEggField()
step(.05, { right = true }); step(.05, { right = true })   -- heading 右
resumeSteps(150, { right = true })
check(P.x > 25, "no air walls: holding 右 walks arbitrarily far out (x=" .. string.format("%.1f", P.x) .. ")")
-- rows must sit on the heading's path (lateral deviation vs the diagonal),
-- not merely "near x" - on a sustained 右 run the path itself is far out
local tanNow = math.tan(Config.heading.angleDeg[P.heading] * math.pi / 180)
local near = 0
for _, it in ipairs(T.items) do
    local dy = it.y - P.y
    if dy > 0 and dy < 30 and math.abs(it.x - (P.x + tanNow * dy)) < 8 then
        near = near + 1
    end
end
check(near > 0, "supplies follow you into the middle of nowhere: " .. near .. " items on-path ahead")
local eggsFar = P.eggs
resumeSteps(300, { right = true })
check(P.eggs - eggsFar >= 3, "still collecting eggs far off-center (" .. (P.eggs - eggsFar) .. ")")
startEggField()
local eggsCenter = P.eggs
resumeSteps(250)
check(P.eggs - eggsCenter >= 2, "straight run still feeds eggs along the middle (+" .. (P.eggs - eggsCenter) .. ")")
-- the prediction itself
startFresh()
check(math.abs(P:futureX(P.y + 10) - P.x) < .01, "futureX straight = current x")
step(.05, { right = true })
check(P:futureX(P.y + 10) > P.x + 2, "futureX leans right with the heading")

io.write("pause / resume / restart\n")
startFresh()
steps(10, .05)
step(.05, { pause = true })
check(Game.state == "paused", "escape pauses")
check(host._debug.visible().pause_card and host._debug.icons().pause_title == "Hud/popup_paused",
    "pause opens the illustrated dialog")
step(.05, { up = true })
step(.05, { confirm = true })
step(.05, { right = true })
step(.05, { confirm = true })
check(musicEnabled and host.muted and host.save.getInt("muteEffects") == 1
    and host._debug.icons().settings_sound == "Hud/popup_sound_off",
    "pause toggles music and effects independently and saves the choices")
host._debug.click("pause_music")
host._debug.click("pause_sound")
check(not musicEnabled and not host.muted and Game.state == "paused",
    "both controls work by mouse without resuming the game")
steps(10, .05, { pause = false })
step(.05, { pause = true })
check(Game.state == "playing", "escape resumes")
step(.05, { restart = true })
check(Game.state == "playing" and P.y == 0, "R restarts")

io.write("menu round trip\n")
Game.enterMenu()
check(Game.state == "menu" and host._debug.visible().menu_bg == true, "cover visible again after returning to the menu")

io.write("endless plain and bounded entities\n")
-- Seed BEFORE startRun: the opening world is rolled with the current RNG, so
-- seeding afterwards left this loop at the mercy of every earlier test.
math.randomseed(7)
startLive()
local maxEnts, sawEnemy, sawMount, eggsTotal, farthest = 0, false, false, 0, 0
for i = 1, 2400 do
    P.hp = 99   -- survive blocking hits so the sim keeps running
    -- gentle meander like a real player: lean one way, recenter, lean back
    if i % 200 == 0 then step(.05, { right = true }) end
    if i % 200 == 40 then step(.05, { up = true }) end
    if i % 200 == 100 then step(.05, { left = true }) end
    if i % 200 == 140 then step(.05, { up = true }) end
    if i % 200 == 0 then step(.05, { shoot = true }) end
    farthest = math.max(farthest, P.y)
    if Game.state ~= "playing" then eggsTotal = eggsTotal + P.eggs; startLive() end
    if P.stunned then step(.05, { up = true }) else step(.05) end
    if D.countEnemies() > 0 then sawEnemy = true end
    for _, it in ipairs(T.items) do
        if it.type == "mount" then sawMount = true; break end
    end
    local n = countEntities()
    if n > maxEnts then maxEnts = n end
end
eggsTotal = eggsTotal + P.eggs
check(maxEnts < 700, "entity count stays bounded with live spawning (" .. maxEnts .. ")")
check(farthest > 100, "the plain extends beyond the initial rows (max y=" .. math.floor(farthest) .. ")")
check(sawEnemy, "the event director spawns nuisance dinos")
check(sawMount, "sleeping mount dinos appear on the road")
check(eggsTotal > 20, "a real run harvests eggs naturally (eggs=" .. eggsTotal .. ")")

io.write("vegetation communities and revisits\n")
do
    local standaloneTrees = false
    for _, entry in ipairs(Data.obstacleWeights) do
        standaloneTrees = standaloneTrees or entry[1] == "tree"
    end
    check(not standaloneTrees, "ordinary obstacle rows do not spawn standalone trees")
    local world = Config.world
    local originalChance, originalCompanion = world.largePatchChance, world.companionPatch
    world.companionPatch = 0
    for _, size in ipairs({ world.smallPatch, world.largePatch }) do
        world.largePatchChance = size == world.largePatch and 1 or 0
        W.reset({ x = 0, y = 0 })
        local groups, mixed = 0, true
        for _, cell in pairs(W.cells) do
            if #cell.items > 0 then
                groups = groups + 1
                local species = {}
                for _, item in ipairs(cell.items) do
                    species[host._debug.entities()[item.id].kind] = true
                end
                local kinds = 0
                for _ in pairs(species) do kinds = kinds + 1 end
                mixed = mixed and #cell.items == size.count and kinds >= 3
            end
        end
        check(groups > 0 and mixed, "every " .. size.count .. "-plant patch uses at least three species")
    end
    world.largePatchChance, world.companionPatch = originalChance, originalCompanion
    W.reset({ x = 0, y = 0 })
    local function patchSignature()
        local patches, plants = {}, {}
        for key, cell in pairs(W.cells) do
            patches[key] = #cell.items
            for _, item in ipairs(cell.items) do
                local plant = host._debug.entities()[item.id]
                plants[#plants + 1] = string.format("%s/%s/%.4f/%.4f/%.4f", key, plant.kind,
                    item.x, item.y, plant.scale[1])
            end
        end
        table.sort(plants)
        return table.concat(plants, "|"), patches
    end
    local habitats = {}
    local wetlandPlants = { horsetail = true, horsetail_cone = true, fern_frond = true }
    for _, cell in pairs(W.cells) do
        local terrain = W.debugTerrainPlan(cell.cx, cell.cy)
        if terrain and terrain.kind == "swamp" then
            for _, item in ipairs(cell.items) do
                habitats[#habitats + 1] = host._debug.entities()[item.id].kind
            end
        end
    end
    local wetland = #habitats > 0
    for _, kind in ipairs(habitats) do wetland = wetland and wetlandPlants[kind] end
    check(wetland, "swamp banks grow horsetail communities")
    local original, patches = patchSignature()
    local empty, clustered = 0, true
    for _, count in pairs(patches) do
        if count == 0 then empty = empty + 1
        elseif count < world.smallPatch.count then clustered = false end
    end
    check(empty > 0 and clustered and original ~= "", "open meadow cells alternate with groups of plants")
    W.update(.05, { x = -220, y = 160 })
    check(W.cells["0:0"] == nil, "departed vegetation cells unload")
    W.update(.05, { x = 0, y = 0 })
    check(patchSignature() == original, "revisiting regenerates the same plants, positions and sizes")
end

io.write("terrain biomes: mostly grass, some fern, rare swamp\n")
local counts = { grass = 0, fern = 0, swamp = 0 }
local widths = {}
local heights = {}
for cy = -20, 20 do
    for cx = -20, 20 do
        local plan = W.debugTerrainPlan(cx, cy)
        if plan then
            counts[plan.kind] = (counts[plan.kind] or 0) + 1
            widths[#widths + 1] = plan.blobs[1].w
            heights[#heights + 1] = plan.blobs[1].h
        else
            counts.grass = counts.grass + 1
        end
    end
end
check(counts.grass > counts.fern + counts.swamp, "grass covers most of the map ("
    .. counts.grass .. "/" .. (counts.grass + counts.fern + counts.swamp) .. ")")
check(counts.fern > 0, "fern ground occurs")
check(counts.swamp > 0, "swamp occurs")
check(counts.fern > counts.swamp, "swamp is rarer than fern ground ("
    .. counts.swamp .. " vs " .. counts.fern .. ")")
table.sort(widths)
table.sort(heights)
check(#widths > 10 and widths[#widths] - widths[1] > 2,
    "patch widths vary randomly (" .. string.format("%.1f..%.1f", widths[1], widths[#widths]) .. ")")
check(heights[#heights] - heights[1] > 1.5, "patch heights vary randomly")
local planA = W.debugTerrainPlan(3, -7)
local planB = W.debugTerrainPlan(3, -7)
local samePlan = false
if planA == nil and planB == nil then
    samePlan = true
elseif planA and planB then
    samePlan = planA.kind == planB.kind
        and math.abs(planA.blobs[1].w - planB.blobs[1].w) < 1e-9
        and math.abs(planA.blobs[1].h - planB.blobs[1].h) < 1e-9
end
check(samePlan, "the same cell always rolls the same terrain")

startFresh()
local patches, patchKinds = 0, {}
for _, p in pairs(host._debug.terrain()) do
    patches = patches + 1
    patchKinds[p.kind] = true
end

check(patches > 0, "terrain patches are instantiated on the ground (" .. patches .. ")")
check(patchKinds.fern or patchKinds.swamp, "at least one non-grass biome is visible near the start")
check(patches == host.terrain.count(), "Host.terrain.count matches the instantiated patches")
W.clear()
local afterClear = 0
for _ in pairs(host._debug.terrain()) do afterClear = afterClear + 1 end
check(afterClear == 0, "clearing the world removes every terrain patch")
W.update(.05, P)
check(host.terrain.count() == patches and next(W.cells) ~= nil,
    "updating at the same position after a clear restores terrain and vegetation")

io.write("floodplain entry, banks and exit\n")
do
    local cell, zone = Config.terrain.cell, Config.terrain.floodplain
    local first = math.floor(zone.firstAt / cell + .5)
    local function isWet(cx, cy)
        local plan = W.debugTerrainPlan(cx, cy)
        return plan and plan.kind == "floodplain"
    end
    local function loaded()
        for _, patch in pairs(host._debug.terrain()) do
            if patch.kind == "floodplain" then return true end
        end
        return false
    end
    startFresh()
    check(not loaded(), "the opening meadow is unchanged")
    local clearOpening = true
    for row = 1, first do
        Game.debugSetPlayer({ y = row * cell, distance = row * cell })
        W.update(.05, P)
        if row < first and isWet(0, row) then clearOpening = false end
    end
    check(clearOpening and first * cell >= 250 and zone.rows == 1,
        "the first floodplain is delayed and lasts just one row")
    local band = not isWet(0, first - 1) and not isWet(0, first + zone.rows)
    for row = first, first + zone.rows - 1 do
        for x = -3, 3 do band = band and isWet(x, row) end
    end
    check(loaded() and band, "a finite stretch of shallows spans all headings")
    local pool = W.debugTerrainPlan(0, first).blobs[1]
    Game.debugSetPlayer({ x = pool.x, y = pool.y, distance = pool.y })
    check(not W.onPond(P.x, P.y) and P.speed() == P.cruiseSpeed() * P.mountMul,
        "the bright shallows do not inherit deep swamp slowdown")
    local plants, behind = {}, true
    for _, item in ipairs(W.cells["0:" .. first].items) do
        local e = host._debug.entities()[item.id]
        plants[e.kind] = true
        behind = behind and e.order and e.order < -10000
    end
    check(behind and plants.cycad and plants.palm and (plants.horsetail or plants.horsetail_cone),
        "bank plants sit behind the rider and pickups")
    local function bankSignature()
        local entries = {}
        for _, item in ipairs(W.cells["0:" .. first].items) do
            local e = host._debug.entities()[item.id]
            entries[#entries + 1] = string.format("%s/%.4f/%.4f/%.4f", e.kind, item.x, item.y, e.scale[1])
        end
        return table.concat(entries, "|")
    end
    local signature = bankSignature()
    local rich, kinds = true, {}
    for _, bank in pairs(W.cells) do
        if isWet(bank.cx, bank.cy) then
            local found = {}
            for _, item in ipairs(bank.items) do
                local kind = host._debug.entities()[item.id].kind
                found[kind], kinds[kind] = true, true
            end
            rich = rich and found.marsh_tree_fern and found.marsh_cycad_bed
                and found.marsh_giant_horsetail and found.marsh_sword_palm
                and #bank.items >= zone.bankGroups * (zone.bankPatch.count + 1)
        end
    end
    check(rich and kinds.crown and kinds.clubmoss_small and kinds.flower,
        "every pool mixes four large stands with a varied understory")
    W.update(.05, { x = -220, y = P.y, distance = P.distance, heading = -2 })
    W.update(.05, P)
    local same = W.debugTerrainPlan(0, first).blobs[1]
    check(same.x == pool.x and same.y == pool.y and same.variant == pool.variant,
        "turning and reloading a bank preserves its location and artwork")
    check(bankSignature() == signature, "reloading a floodplain bank restores plant species, positions and sizes")

    -- Sample the painted trunks in the original 384px artwork, independently of collision data.
    local pools = {}
    for cx = -2, 1 do
        local b = W.debugTerrainPlan(cx, first).blobs[1]
        pools[b.variant] = b
    end
    local function point(variant, x, y)
        local b = pools[variant]
        return b.x + (x - 192) * b.w / 384, b.y + (192 - y) * b.h / 384
    end
    local x, y = point(0, 123, 242)
    check(T.isBlocked(point(0, 84, 252)) and T.isBlocked(point(0, 162, 232))
        and not T.isBlocked(point(0, 162, 260)), "the fallen trunk follows the diagonal, leaving water beside it open")
    check(not T.addEgg(x, y) and not T.isBlocked(point(1, 123, 242)),
        "eggs avoid painted wood and clear pools have no invisible log")
    check(not T.spawnSpringCrossing(x, y - Config.spawn.crossingFar),
        "a spring cannot land the rider on a painted log")
    T.nextGrove = 1e9
    for _, sample in ipairs({ {0, 123, 242}, {2, 139, 94}, {3, 251, 121} }) do
        local wx, wy = point(table.unpack(sample))
        Game.debugSetPlayer({ x = wx, y = wy - .7, hp = 3, invulnT = 0, stunned = false })
        T.update(.01, P)
        check(P.hp == 2 and P.stunned and P.y < wy - .7,
            "ground contact with painted wood damages and pushes back on variant " .. sample[1])
    end
    for _, timer in ipairs({ "airborneT", "flyT", "chargeT" }) do
        Game.debugSetPlayer({ x = x, y = y - .5, hp = 3, invulnT = 0, stunned = false, [timer] = 1 })
        T.update(.01, P)
        check(P.hp == 3 and P.y == y - .5 and T.isBlocked(x, y), timer .. " passes through without erasing the log")
        P[timer] = 0
    end
    local exit = (first + zone.rows + 4) * cell
    W.update(.05, { x = 0, y = exit, distance = exit })
    check(not loaded() and not T.isBlocked(x, y), "floodplain tiles and wood unload together")
    local previous, gaps, spaced = first * cell, 0, true
    for distance = exit + cell, zone.firstAt + 2 * zone.gapMax + cell, cell do
        W.update(.05, { x = 0, y = distance, distance = distance })
        if isWet(0, math.floor(distance / cell)) then
            local gap = distance - previous
            spaced = spaced and gap >= zone.gapMin - cell and gap <= zone.gapMax + cell
            previous, gaps = distance, gaps + 1
        end
    end
    check(spaced and gaps >= 2 and zone.gapMin >= 300, "short floodplains recur only after long stretches of meadow")
    startFresh()
    local angle = math.rad(Config.heading.angleDeg[2])
    local y = zone.firstAt * math.cos(angle)
    W.update(.05, { x = zone.firstAt * math.sin(angle), y = y, distance = zone.firstAt, heading = 2 })
    check(isWet(5, math.floor(y / cell + .5)), "diagonal runs use the odometer and reset the previous entrance")
    startFresh()
end

io.write("skill badge feedback\n")
do
    local icons, visible = host._debug.icons(), host._debug.visible()
    local function showing(key)
        return not icons.hud_expression and visible.hud_skill_glow and icons.hud_mount == "Hud/emblem_" .. key
    end
    local function resting()
        return not visible.hud_skill_glow
    end
    for _, key in ipairs({ "comps", "trike", "ankylo", "dein", "trex", "pter" }) do
        startFresh()
        Game.debugSpawnMount(key, P.x, P.y + 2.5)
        step(.05, { stop = true, mount = true })
        check(resting(), key .. " swap protection alone does not light the skill badge")
        step(.05, { stop = true, skill = true })
        check(showing(key), key .. " skill glows behind the action badge")
        Game.pause()
        check(resting(), key .. " hides the skill glow on pause")
        Game.resume()
        check(showing(key), key .. " restores the skill glow on resume")
        local d = Data.mounts[key]
        local duration = d.boostDur or d.chargeDur or d.guardDur or d.jumpDur or d.flyDur
        steps(math.ceil(duration / .05) + 1, .05, { stop = true })
        check(resting(), key .. " glow ends with its skill")
    end
    startFresh()
    Game.debugSpawnMount("para", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })
    P.invulnT = 0
    Game.debugSpawnObstacle("rock", P.x + .6, P.y)
    step(.05, { stop = true })
    check(showing("para") and M.current.uses == 1, "a chick taking the hit lights the family guard badge")
    step(.05, { up = true })
    steps(28, .05)
    check(resting(), "the shield glow ends with protection")
    startFresh()
    Game.debugSpawnMount("dein", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })
    Game.debugSpawnObstacle("spring", P.x, P.y)
    step(.05, { stop = true })
    check(P.airborneT > 0 and resting(), "spring grass cannot activate a jump skill badge")
    startFresh()
    step(.05, { skill = true })
    Game.debugSpawnMount("trike", P.x, P.y + 2)
    step(.05, { mount = true, stop = true })
    check(resting() and icons.hud_mount == "Hud/emblem_trike", "the old skill glow does not transfer on a swap")
    step(.05, { skill = true })
    step(.05, { restart = true })
    check(resting(), "restart clears the skill effect")
end

io.write("HUD icons and counters\n")
startFresh()
do
    local icons, texts, visible = host._debug.icons(), host._debug.texts(), host._debug.visible()
    P.hp = 2
    step(.05)
    check(icons.hud_heart_2 == "Hud/heart" and icons.hud_heart_3 == "Hud/empty", "lost heart becomes an empty slot")
    for count = 2, 0, -1 do
        step(.05, { shoot = true })
        check(icons.hud_quiver == "Hud/white_arrows_" .. count and texts.hud_arrows == tostring(count),
            "quiver art and counter show " .. count .. " arrows after shooting")
    end
    steps(41, .05)
    check(icons.hud_quiver == "Hud/white_arrows_1" and texts.hud_arrows == "1", "the quiver refills with the player")
    Game.debugSpawnMount("dein", P.x, P.y + 2)
    step(.05, { mount = true })
    check(icons.hud_quiver == "Hud/blue_arrows_1", "mounting Deinonychus turns the same arrow count blue")
    Game.debugSpawnMount("comps", P.x, P.y + 2)
    step(.05, { mount = true })
    check(icons.hud_quiver == "Hud/white_arrows_1", "swapping back restores white feathers immediately")
    for key, mount in pairs(Data.mounts) do
        startFresh()
        Game.debugSpawnMount(key, P.x, P.y + 2)
        step(.05, { mount = true })
        check(icons.hud_mount == "Hud/emblem_" .. key and texts.hud_uses == tostring(mount.uses)
            and texts.hud_mounts == "1", key .. " swap updates the skill badge, ability count and total mounts")
    end
    Game.pause()
    check(not visible.hud_mount and not visible.hud_hint_bg and not visible.hud_heart_1, "pause hides HUD art")
    Game.resume()
    check(visible.hud_mount and not visible.hud_prompt_bg, "resume restores the skill badge without a stale prompt")
    startFresh()
    check(icons.hud_mount == "Hud/emblem_comps" and icons.hud_quiver == "Hud/white_arrows_3"
        and texts.hud_mounts == "0", "restart restores the default HUD")
end

io.write("lighting (global time-of-day tint, docs/lighting-plan.md)\n")
local Light = require("dino_light")
local Lc = Config.light
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function sameRGB(a, b)
    for i = 1, 3 do if not near(a[i], b[i]) then return false end end
    return true
end

startFresh()
step(.05)
local unlit = host._debug.light()
check(not Lc.enabled and unlit.sun == 0 and unlit.vignette == 0 and host._debug.lights().n == 0
    and sameRGB(unlit.tint, { 1, 1, 1 }) and sameRGB(unlit.lift, { 0, 0, 0 }),
    "runs default to the original sprite colours without sunlight, local lights or vignette")
-- Exercise the optional lighting system independently of the default art direction.
Lc.enabled = true
step(.05)
local dayNow = host._debug.light()
check(dayNow.sun == Lc.timeZones.day.sun and dayNow.castLength == Lc.castLength
    and dayNow.dx == Lc.sunDir[1] and dayNow.dy == Lc.sunDir[2], "sun and cast shadows share the day direction")

check(dayNow and sameRGB(dayNow.tint, { 1, 1, 1 }) and sameRGB(dayNow.lift, { 0, 0, 0 }),
    "default day zone is neutral (pre-lighting visuals unchanged)")
check(dayNow and sameRGB(dayNow.bg, Lc.timeZones.day.bg), "day background matches the configured day bg")

step(.05)
local clouds = host._debug.light()
check(near(clouds.cloudX - dayNow.cloudX, .05 * Lc.clouds.windX)
    and near(clouds.cloudY - dayNow.cloudY, .05 * Lc.clouds.windY)
    and near(clouds.cloudScale, 1 / Lc.clouds.tileSize) and clouds.shafts == Lc.clouds.shafts,
    "cloud shadows and sun shafts use the same wind-driven world offset")

Game.debugSetTimeZone("night")
step(.05)
local mid = host._debug.light()
check(mid.sun < dayNow.sun and mid.sun > Lc.timeZones.night.sun, "sun and tree shadows fade during dusk transitions")
check(mid and not sameRGB(mid.tint, Lc.timeZones.night.tint) and not sameRGB(mid.tint, { 1, 1, 1 }),
    "night transition is in progress mid-blend")
steps(60, .05)  -- 3 s, longer than Lc.transition
check(sameRGB(host._debug.light().tint, Lc.timeZones.night.tint), "night tint is reached after the transition time")
check(Light.zoneName() == "night", "zone name reports night")

Game.debugSetTimeZone("dusk", true)
step(.05)
check(sameRGB(host._debug.light().tint, Lc.timeZones.dusk.tint), "instant switch jumps straight to dusk")

Game.debugSetTimeZone("night")
steps(10, .05)
local beforeRetarget = Light.current().tint[1]
Game.debugSetTimeZone("day")
check(near(Light.current().tint[1], beforeRetarget), "retargeting mid-transition does not jump on screen")
steps(60, .05)

Lc.enabled = false
step(.05)
local off = host._debug.light()
check(off.sun == 0, "lighting switch disables directional light and canopy shadows")
check(sameRGB(off.tint, { 1, 1, 1 }) and sameRGB(off.lift, { 0, 0, 0 }),
    "light.enabled=false forces neutral tint regardless of zone")
Game.debugSetTimeZone("dusk", true)
step(.05)
check(sameRGB(host._debug.light().tint, { 1, 1, 1 }), "disabled stays neutral even after a zone change")
Lc.enabled = true
step(.05)
check(sameRGB(host._debug.light().tint, Lc.timeZones.dusk.tint), "re-enabling shows the current zone")
Game.debugSetTimeZone("day", true)
step(.05)

local A = { tint = { 0, 0, 0 }, lift = { 0, 0, 0 }, bg = { 0, 0, 0 } }
local B = { tint = { 1, 1, 1 }, lift = { 1, 1, 1 }, bg = { 1, 1, 1 } }
check(near(Light.blend(A, B, 0).tint[1], 0) and near(Light.blend(A, B, 1).tint[1], 1),
    "blend returns the endpoints at k=0 and k=1")
check(near(Light.blend(A, B, .5).tint[1], .5), "blend is symmetric at the midpoint")
check(A.tint[1] == 0 and B.tint[1] == 1, "blend does not mutate its inputs")

io.write("local light sources (docs/lighting-plan.md 第 2 步)\n")
local function srcs(list)
    -- list[1] is the player; the rest are {x, y, kind, seed}
    return list
end

-- pure selection: player first, nearest first, capped, range-limited
local player = { x = 0, y = 0, kind = "player", seed = 0 }
local near = { x = 2, y = 0, kind = "fruit", seed = 1 }
local far = { x = 9, y = 0, kind = "fruit", seed = 2 }
local outOfRange = { x = 100, y = 0, kind = "fruit", seed = 3 }
-- sources[1] is the player by contract
local picked = Light.pickLights(srcs({ player, far, near, outOfRange }), 8, 30)
check(#picked == 3, "out-of-range sources are dropped (got " .. #picked .. ")")
check(picked[1].x == 0 and picked[1].y == 0 and picked[1].r == Lc.sources.player.radius,
    "the player light is always first")
check(picked[2].x == 2, "the nearer fruit is picked first")
check(picked[3].x == 9, "the farther fruit follows")

local crowd = { player }
for i = 1, 14 do crowd[#crowd + 1] = { x = i * .5, y = 0, kind = "fruit", seed = i } end
local capped = Light.pickLights(crowd, Lc.maxLights, 30)
check(#capped == Lc.maxLights, "light count is capped at maxLights (" .. #capped .. "/" .. Lc.maxLights .. ")")

-- flicker stays within [1-amp, 1+amp] and is deterministic
local amp = .1
local inRange, deterministic = true, true
for t = 0, 20, .13 do
    local f = Light.flicker(t, 1.7, amp)
    if f < 1 - amp - 1e-9 or f > 1 + amp + 1e-9 then inRange = false end
    if Light.flicker(t, 1.7, amp) ~= f then deterministic = false end
end
check(inRange, "flicker stays inside [1-amp, 1+amp]")
check(deterministic, "flicker is a pure function of (time, seed)")
check(Light.flicker(3, 0, 0) == 1, "zero flicker amplitude means a constant 1")

-- game integration: the mock receives the player light and the flat buffer
startFresh()
step(.05)
-- Light.tick runs at the top of Game.update, before P.update, so the light
-- is centred on where the player was at the start of the frame.
local px0, py0 = P.x, P.y
step(.05)
local ls = host._debug.lights()
check(ls.n >= 1, "during play the mock receives at least the player light (n=" .. ls.n .. ")")
check(math.abs(ls.flat[1] - px0) < 1e-6 and math.abs(ls.flat[2] - py0) < 1e-6,
    "the first light is centred on the player (start-of-frame position)")
check(ls.flat[3] == Lc.sources.player.radius, "the first light uses the player radius")
check(ls.n <= Lc.maxLights, "the game never sends more than maxLights lights")

local unlitEgg = T.addEgg(P.x + 4, P.y + 3)
local litFruit = T.addFruit("fruit_energy", P.x - 4, P.y + 3)
step(.05)
ls = host._debug.lights()
check(unlitEgg and host._debug.entities()[unlitEgg.id] and litFruit
    and ls.n == 2 and ls.flat[8] == litFruit.x and ls.flat[10] == Lc.sources.fruit.radius,
    "a visible egg emits no light or halo while the fruit still glows")

Game.enterMenu()
step(.05)
check(host._debug.lights().n == 0, "menu sends no light sources")

startFresh()
Lc.enabled = false
step(.05)
check(host._debug.lights().n == 0, "light.enabled=false sends zero light sources")
check(sameRGB(host._debug.light().tint, { 1, 1, 1 }), "light.enabled=false keeps neutral tint too")
Lc.enabled = true
step(.05)
check(host._debug.lights().n >= 1, "re-enabling restores the light sources")

io.write("atmosphere: halos and vignette\n")
startFresh()
step(.05)
local tintNow = host._debug.light()
check(math.abs(tintNow.vignette - Lc.vignette) < 1e-9, "vignette strength is sent to the host (" .. tostring(tintNow.vignette) .. ")")
local lightsNow = host._debug.lights()
check(math.abs(lightsNow.haloAlpha - Lc.halo.alpha) < 1e-9 and math.abs(lightsNow.haloScale - Lc.halo.scale) < 1e-9,
    "halo alpha and scale are sent with the light list")

Lc.enabled = false
step(.05)
check(host._debug.light().vignette == 0, "light.enabled=false turns the vignette off")

local hasContactShadow = false
for _, entity in pairs(host._debug.entities()) do
    if entity.kind == "shadow" then hasContactShadow = true end
end
check(not hasContactShadow, "the player no longer spawns a circular contact shadow")

io.write("\n" .. (failures == 0 and "ALL DINO TESTS PASSED" or (failures .. " TEST(S) FAILED")) .. "\n")
os.exit(failures == 0 and 0 or 1)
