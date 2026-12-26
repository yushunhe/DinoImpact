-- DINO IMPACT - riding and dinosaur skills (design doc 1.2.7).
--
-- Colliding with a sleeping dinosaur hurts. Entering C.mount.range shows
-- the rope prompt from any direction; K leaps onto it: the new dinosaur bolts
-- forward, the old one is left standing in place until it leaves the view.
-- Space fires the current dinosaur's skill (uses reset by energy fruit or by
-- mounting another dinosaur).
local Config = require("dino_config")
local Data = require("dino_data")
local Dino = require("dino_dinos")
local U = require("util")
local fx = require("fx")

local M = {
    current = { key = "comps", uses = 1, stamina = Config.mount.staminaSeconds },
    mountCount = 0,
    prompt = nil,        -- sleeping dino currently mountable (UI reads this)
    strays = {},         -- abandoned dinosaurs, left in place
    chicks = {},         -- parasaur baby entities (visual only)
    ropeId = nil,        -- 绳索提示实体（1113 反馈：换乘范围可视化）
}

local function info() return Data.mounts[M.current.key] end

function M.info()
    local d = info()
    return { key = M.current.key, label = d.label, uses = M.current.uses, usesMax = d.uses,
        stamina = M.current.stamina, staminaMax = Config.mount.staminaSeconds }
end

local function applyMount(key, P)
    local d = Data.mounts[key]
    M.current = { key = key, uses = d.uses, stamina = Config.mount.staminaSeconds }
    P.mountMul = d.speedMul
    P.setMountSprites(d)
    -- 鸭嘴龙：崽替玩家挡刀（1.2.7 护盾），"次数"即崽数
    if d.passive == "shield" then
        P.onShield = function()
            if M.current.uses > 0 then
                M.current.uses = M.current.uses - 1
                M.current.skillActive = true
                fx.event("impact", P.x, P.y, .8)
                fx.sound("crash", .5)
                return true
            end
            return false
        end
    else
        P.onShield = nil
    end
end

function M.reset(P, starter)
    M.mountCount = 0
    M.prompt = nil
    if M.ropeId and Host.entity.exists(M.ropeId) then Host.entity.kill(M.ropeId) end
    M.ropeId = nil
    for i = #M.strays, 1, -1 do
        if Host.entity.exists(M.strays[i]) then Host.entity.kill(M.strays[i]) end
        table.remove(M.strays, i)
    end
    applyMount(starter or "comps", P)
    M.syncChicks(P, true)
end

-- 能量果实：重置当前骑乘恐龙的技能次数（1.2.4 (2)）
function M.onFruit(kind)
    if kind == "fruit_energy" then
        M.current.uses = info().uses
        fx.sound("boost", .6)
    end
end

-- ------------------------------------------------------------------ skills
function M.useSkill(P)
    local d = info()
    if M.current.uses <= 0 or not d.active then return false end
    M.current.uses = M.current.uses - 1
    M.current.skillActive = true
    fx.sound(Config.juice.skillSound, .8)
    if d.active == "boost" then
        P:boostSkill(d.boostDur, d.boostMul)
        fx.event("boost", P.x, P.y, 1)
    elseif d.active == "charge" then
        P:charge(d.chargeDur)
        fx.shake(.12, .2)
    elseif d.active == "jump" then
        P:airborne(d.jumpDur, true)
        fx.event("splash", P.x, P.y, .7)
    elseif d.active == "fly" then
        P:fly(d.flyDur)
        fx.event("boost", P.x, P.y, 1.2)
    end
    return true
end

-- Only a skill or shield can start the portrait effect. Other sources of
-- airtime and invulnerability (springs, swaps, damage) must not trigger it.
local function skillRunning(P)
    local d = info()
    if d.active == "boost" then return P.boostSkillT > 0 end
    if d.active == "charge" then return P.chargeT > 0 end
    if d.active == "jump" then return P.airborneT > 0 end
    if d.active == "fly" then return P.flyT > 0 end
    return d.passive == "shield" and P.invulnT > 0
end

function M.tryTakeoff(P, skill)
    if info().active ~= "fly" then return false end
    local requested = skill or M.current.takeoffPending
    M.current.takeoffPending = nil
    return requested == true and M.useSkill(P)
end

local function passives(P)
    local d = info()
    if d.passive == "devour" then
        -- 靠近可被击杀的恐龙时直接一口吞掉（睡觉龙也算，1113 反馈）
        Dino.killNear(P.x, P.y + .6, d.devourR, true)
    end
end

-- ------------------------------------------------------------------ chicks
function M.syncChicks(P, force)
    local d = info()
    local want = (d.passive == "shield") and M.current.uses or 0
    if force then
        for i = #M.chicks, 1, -1 do
            if Host.entity.exists(M.chicks[i]) then Host.entity.kill(M.chicks[i]) end
            table.remove(M.chicks, i)
        end
    end
    local poses = Data.enemies.para.babies.run
    while #M.chicks < want do
        local chick = Host.entity.new(poses[1], 0, -100, 0)
        local scale = Config.dinoScale * Config.para.babyScale
        Host.entity.setScale(chick, scale, scale, 1)
        M.chicks[#M.chicks + 1] = chick
    end
    while #M.chicks > want do
        local c = table.remove(M.chicks)
        if Host.entity.exists(c) then Host.entity.kill(c) end
    end
    if #M.chicks == 0 then return end
    local heading = Config.heading.angleDeg[P.heading]
    local angle = heading * U.rad
    local sin, cos = math.sin(angle), math.cos(angle)
    local stride = math.floor(P.distance / (Config.run.speed0 * poses.frameTime))
    local behind = Config.mount.chickBehind * Config.dinoScale
    for i, chick in ipairs(M.chicks) do
        local side = (i % 2 == 1) and -1 or 1
        local across = side * Config.mount.chickSide * Config.dinoScale
        local x = P.x + across * cos - behind * sin
        local y = P.y - across * sin - behind * cos
        Host.entity.setPos(chick, x, y, .1)
        Host.entity.setRot(chick, 0, 0, -heading)
        local phase = stride + (i - 1) * (#poses / 2)
        Host.entity.setSprite(chick, poses[1 + phase % #poses])
    end
end

-- ------------------------------------------------------------------ update
function M.update(dt, P, T, takeMount, skill)
    -- rope prompt: pure proximity (设计调整) - within C.mount.range the
    -- nearest sleeping dinosaur is mountable, from any heading, even behind.
    M.prompt = nil
    if P.alive then
        local near = T.findMountsNear(P.x, P.y)
        local best, bestD = nil, nil
        for i = 1, #near do
            local it = near[i]
            local d = U.dist2(it.x, it.y, P.x, P.y)
            if not bestD or d < bestD then best, bestD = it, d end
        end
        M.prompt = best
    end

    -- 绳索提示实体（1113 反馈）：范围里有睡觉龙就在它头顶晃绳子
    if M.prompt then
        local ropeY = M.prompt.y + M.prompt.markerHeight + .4 * Config.dinoScale
        if not M.ropeId or not Host.entity.exists(M.ropeId) then
            M.ropeId = Host.entity.new(Config.sprites.rope, M.prompt.x, ropeY, -.5)
        end
        Host.entity.setPos(M.ropeId,
            M.prompt.x + math.sin(Host.time() * 4) * .18, ropeY, -.5)
        Host.entity.setOrder(M.ropeId, math.floor(-M.prompt.y * 8 + .5) + 2)
        M.ropeT = (M.ropeT or 0) - dt
        if M.ropeT <= 0 then
            M.ropeT = .45
            fx.event("sparkle", M.prompt.x, M.prompt.y + 1.2 * Config.dinoScale, .4)
        end
    elseif M.ropeId then
        if Host.entity.exists(M.ropeId) then Host.entity.kill(M.ropeId) end
        M.ropeId = nil
    end

    -- A successful swap on the last playable frame starts a fresh timer.
    local previous = M.current
    if M.prompt and takeMount then
        local it = M.prompt
        -- 旧恐龙留在原地，逐渐退出视野
        local dOld = Data.mounts[M.current.key]
        local stray = Host.entity.new(dOld.idle, P.x, P.y, 0)
        local scale = Config.mount.groundScale * Config.dinoScale
        Host.entity.setScale(stray, scale, scale, 1)
        M.strays[#M.strays + 1] = stray
        Dino.dropSleepMount(it)   -- 射杀目标随之消失（不算击杀数）
        T.removeMount(it)
        applyMount(it.kind, P)
        -- 从飞行中的翼龙换乘会落到新坐骑上，不把旧技能状态带过去。
        P.flyT, P.flyMax = 0, 0
        M.mountCount = M.mountCount + 1
        M.prompt = nil
        P.invulnT = math.max(P.invulnT, .5)
        fx.sound(Config.juice.mountSound, .8)
        fx.event("boost", P.x, P.y, 1)
    elseif M.prompt and P.airborneT <= 0 and P.flyT <= 0 then
        -- A successful K swap takes priority over touching the same body.
        local it = M.prompt
        if U.dist2(it.x, it.y, P.x, P.y) < (it.radius + P.radius) ^ 2 then
            if P:hurt(false) == "hurt" then
                fx.sound(Config.juice.hurtSound, .8)
                fx.event("impact", it.x, it.y, 1)
            end
        end
    end

    if not P.alive then return end
    if M.current == previous then
        -- Active play time includes braking, hit stun and all skills.
        previous.stamina = previous.stamina - dt
        if previous.stamina <= 1e-7 then
            previous.stamina = 0
            P.alive = false
            P.deathReason = "Your mount ran out of stamina."
            return
        end
    end

    -- Space: skill
    if skill then
        if info().active == "fly" then
            -- A mount swap or fruit may have made flight available this frame.
            M.current.takeoffPending = M.current.uses > 0
        else
            M.useSkill(P)
        end
    end

    passives(P)
    if M.current.skillActive and not skillRunning(P) then M.current.skillActive = false end
    M.syncChicks(P, false)

    -- cull abandoned dinosaurs once they are far behind
    local i = 1
    while i <= #M.strays do
        local id = M.strays[i]
        local _, sy = Host.entity.getPos(id)
        if not Host.entity.exists(id) or sy < P.y - Config.world.cullBack then
            if Host.entity.exists(id) then Host.entity.kill(id) end
            table.remove(M.strays, i)
        else
            i = i + 1
        end
    end
end

return M
