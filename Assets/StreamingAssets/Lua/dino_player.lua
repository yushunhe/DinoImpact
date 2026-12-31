-- Player: the design-doc runner (1.2.1/1.2.2/1.2.3/1.2.5 effects).
--
-- Movement is discrete: five heading states (左/微左/中/微右/右). The dinosaur
-- always cruises forward automatically; A/D step one notch per press (1.2.1), and
-- W snaps back to 中. A hit costs a heart, stops the run and puts the player in
-- a short invulnerable stun that any A/W/D press resumes (the press also
-- steers, per 1.2.2).
local Config = require("dino_config")
local Dino = require("dino_dinos")
local World = require("dino_world")
local I = require("input")
local U = require("util")
local fx = require("fx")

local H = Config.heading
local R = Config.run
local E = Config.effects
local A = Config.arrow
local FLIGHT_ORDER = 32766 -- Leave one order above the mount for its rider.


local function fxSound(name, vol)
    if Host.audio and Host.audio.play then Host.audio.play(name, vol or 1) end
end

local P = {
    x = 0, y = 0,
    heading = 0,
    distance = 0, eggs = 0,
    hp = R.hpStart,
    radius = Config.player.radius,
    alive = true,

    -- status timers
    invulnT = 0, stunned = false,
    lightningT = 0, confuseT = 0, turnStarT = 0,
    airborneT = 0, airMax = 0, flyT = 0, flyMax = 0,
    chargeT = 0, chargeMul = nil,   -- chargeMul：三角龙冲刺单独倍率（nil=默认冲锋）
    guardT = 0, guardHitT = 0,      -- 甲龙 guard：减速无敌
    boostSkillT = 0, boostSkillMul = 1, pushT = 0,
    effectCd = 0,
    blockT = 0,           -- 在树/小树林里缓慢无敌移动（track 每帧续）

    -- archery (1.2.3)
    arrows = A.max, arrowT = 0, shootPoseT = 0,

    -- 1113 反馈：S 按住 = 停止前进（恐龙事件仍会来找你）
    braking = false,

    -- mount-facing state written by dino_mount
    mountMul = 1,
    fxT = 0,              -- 技能状态特效节拍器
    spriteSet = { run = { "dino_run0", "dino_run1" }, idle = "dino_idle" },

    id = nil, chargeId = nil, riderId = nil,
    animT = 0, frame = 0, spriteName = nil, riderSprite = nil,
    cam = { x = 0, y = Config.camera.yOffset, size = Config.camera.size },
}

-- ------------------------------------------------------------------ speed
function P.difficulty()
    return U.clamp((P.distance - R.rampStart) / (R.rampEnd - R.rampStart), 0, 1)
end

local function cruise()
    return R.speed0 * (1 + (R.rampMax - 1) * P.difficulty())
end

local function currentSpeed()
    if P.stunned then return 0 end
    if P.braking then return 0 end   -- 1113 反馈：S 停止前进
    local mul = P.mountMul
    if P.flyT <= 0 and P.airborneT <= 0 and P.chargeT <= 0 and P.boostSkillT <= 0
        and P.guardT <= 0 and World.onPond(P.x, P.y) then mul = mul * E.pondMul end
    if P.lightningT > 0 then mul = mul * Config.lightning.mul end
    if P.boostSkillT > 0 then mul = mul * P.boostSkillMul end
    if P.flyT > 0 then mul = mul * Config.skills.flySpeedMul end
    if P.chargeT > 0 then mul = mul * (P.chargeMul or Config.skills.chargeSpeedMul) end
    if P.guardT > 0 then mul = mul * Config.skills.guardSpeedMul end
    if P.pushT > 0 then mul = mul * E.jumpPush end
    if P.blockT > 0 then mul = mul * R.treeSlow end
    return math.min(R.speedLimit, cruise() * mul)
end

local function headingAngle()
    return H.angleDeg[P.heading] or 0
end

-- Travel and aim use the discrete heading. The saddle follows the visible body.
local function resetTurn()
    P.turn = nil
    P.visualAngle = headingAngle()
    P.neck, P.tail = 0, 0
end

local function turnPose(dt, frames)
    local target = headingAngle()
    if not P.turn and P.visualAngle == target then
        return target, frames
    end
    if not P.turn or P.turn.target ~= target then
        local delta = target - P.visualAngle
        if math.abs(delta) < .01 then
            resetTurn()
            return target, frames
        end
        -- Retarget from the visible pose even when the next tap arrives
        -- halfway through a turn. Larger angles get a little more time.
        P.turn = {
            from = P.visualAngle, target = target, delta = delta, t = 0,
            neck = P.neck, tail = P.tail,
            duration = math.min(Config.player.turnMax,
                Config.player.turnTime * math.sqrt(math.abs(delta) / H.angleDeg[1])),
        }
    end
    local turn = P.turn
    turn.t = turn.t + dt / turn.duration
    if turn.t >= 1 - 1e-6 then
        resetTurn()
        return target, frames
    end
    local t = turn.t
    P.visualAngle = turn.from + turn.delta * t * t * (3 - 2 * t)
    if P.spriteSet.bend then
        -- Two overlapping arcs: the neck leads the saddle, the tail catches
        -- up after it. Blend out any previous bend on a mid-turn reversal.
        local strength = U.clamp(turn.delta / H.angleDeg[1], -1, 1)
        local arc = 6.75 * t * (1 - t) * strength
        local blend = U.clamp01(t * 3)
        P.neck = U.lerp(turn.neck, arc * (1 - t), blend)
        P.tail = U.lerp(turn.tail, arc * t, blend)
        return P.visualAngle, frames
    end
    -- Cancelling a tap after only a few degrees should not whip the neck.
    if not P.spriteSet.turns or math.abs(turn.delta) < H.angleDeg[1] * .5 then
        return P.visualAngle, frames
    end
    local poses = P.spriteSet.turns[turn.delta > 0 and 1 or -1]
    return P.visualAngle, poses[1 + math.floor(t * #poses)]
end

local function groundScale()
    return Config.mount.groundScale * Config.dinoScale * (P.spriteSet.visualScale or 1)
end

function P.speed()
    return currentSpeed()
end

-- Enemy pursuit speed follows the run's difficulty ramp, not the player's
-- brake, mount multiplier or temporary effects.
function P.cruiseSpeed()
    return cruise()
end

-- Predicted x when the world ahead reaches distance y: project exactly along
-- the current heading, but never anchor a row more than anchorLimit sideways
-- from the player (so it stays inside the existence-cull band and reachable
-- by the time the player gets there). No walls anywhere: this only bounds
-- where content spawns relative to you, not where you can walk.
function P:futureX(y)
    local tan = math.tan(headingAngle() * U.rad)
    local lim = Config.spawn.anchorLimit
    local x = P.x + tan * math.max(0, y - P.y)
    return U.clamp(x, P.x - lim, P.x + lim)
end

-- ------------------------------------------------------------------ camera
local function cameraTarget()
    local run = math.min(1, currentSpeed() / (R.speed0 * R.rampMax))
    local back = P.cam.pullback
    return P.x, P.y + Config.camera.yOffset - back, Config.camera.size - Config.camera.zoomRun * run + back
end

local function cameraSnap()
    P.cam.pullback = 0
    P.cam.x, P.cam.y, P.cam.size = cameraTarget()
    Host.camera.set2d(P.cam.x, P.cam.y, P.cam.size)
end

local function cameraFollow(dt)
    local rex = Dino.chaser
    local back = #Dino.fallen > 0 and Config.trex.cameraPullback or 0
    if rex and not rex.still and rex.y < P.y then
        local distance = U.dist(P.x, P.y, rex.x, rex.y)
        local visible = U.clamp01((Config.world.cullBack - distance) / Config.camera.size)
        back = math.max(back, Config.trex.cameraPullback * visible)
    end
    P.cam.pullback = U.lerp(P.cam.pullback, back, U.expSmooth(Config.camera.sizeLerp, dt))
    local tx, ty, ts = cameraTarget()
    P.cam.x = U.lerp(P.cam.x, tx, U.expSmooth(Config.camera.followRate, dt))
    P.cam.y = U.lerp(P.cam.y, ty, U.expSmooth(Config.camera.followRate, dt))
    P.cam.size = U.lerp(P.cam.size, ts, U.expSmooth(Config.camera.sizeLerp, dt))
    Host.camera.set2d(P.cam.x, P.cam.y, P.cam.size)
end

local function riderSpriteName()
    local poses = P.shootPoseT > 0 and Config.sprites.riderShoot or Config.sprites.riderIdle
    return poses[P.arrows]
end

local function setRiderSprite()
    local name = riderSpriteName()
    if P.riderSprite ~= name then
        Host.entity.setSprite(P.riderId, name)
        P.riderSprite = name
    end
end

local function mountOrder(mountY)
    return P.flyT > 0 and FLIGHT_ORDER or math.floor(-mountY * 8 + .5)
end

local function clearChargeImpact()
    if P.chargeId then Host.entity.kill(P.chargeId); P.chargeId = nil end
    P.chargeX, P.chargeY = nil, nil
    P.chargeFrame, P.hoofTravel = nil, 0
end

local function syncChargeImpact(mountY, tilt, scale, neck, travel)
    local head = P.spriteSet.chargeHead
    if P.chargeT <= 0 or not head then
        if P.chargeId then clearChargeImpact() end
        return
    end
    local a = -tilt * U.rad
    -- The nose is 60% of a sprite height ahead of the pivot.
    local offset = neck * head * scale / .6
    local x = P.x + math.sin(a) * head * scale + math.cos(a) * offset
    local y = mountY + math.cos(a) * head * scale - math.sin(a) * offset
    P.chargeX, P.chargeY = x, y
    if not P.chargeId then P.chargeId = Host.entity.new("charge_impact", x, y, -.4) end
    local frame = math.floor((P.spriteSet.chargeDur - P.chargeT) / Config.juice.chargeFrameTime) % 16
    if frame ~= P.chargeFrame then
        Host.entity.setSprite(P.chargeId, "charge_impact_" .. frame)
        P.chargeFrame = frame
    end
    Host.entity.setColor(P.chargeId, math.min(1, P.chargeT * 5) * (travel > 0 and 1 or .25))
    Host.entity.setPos(P.chargeId, x, y, -.4)
    Host.entity.setRot(P.chargeId, 0, 0, tilt)
    Host.entity.setScale(P.chargeId, scale, scale, 1)
    Host.entity.setOrder(P.chargeId, mountOrder(mountY) + 2)
    P.hoofTravel = P.hoofTravel + travel
    if P.hoofTravel >= Config.juice.hoofGap then
        P.hoofTravel = P.hoofTravel % Config.juice.hoofGap
        for side = -1, 1, 2 do
            local dx = side * .52 * scale
            fx.event("hoof", P.x + math.cos(a) * dx - math.sin(a) * .45,
                mountY - math.sin(a) * dx - math.cos(a) * .45, 1)
        end
    end
end

local function syncRider(mountY, tilt, airScale, visible)
    if not P.riderId then return end
    local bodyScale = Config.dinoScale * airScale
    local seat = (P.spriteSet.riderSeat or Config.rider.seat) * bodyScale * (P.spriteSet.visualScale or 1)
    local angle = -tilt * U.rad
    local scale = (P.spriteSet.artistPose and Config.rider.artistMountScale or Config.rider.scale) * bodyScale
    setRiderSprite()
    Host.entity.setPos(P.riderId, P.x + math.sin(angle) * seat, mountY + math.cos(angle) * seat, -.3)
    Host.entity.setRot(P.riderId, 0, 0, tilt)
    Host.entity.setScale(P.riderId, scale, scale, 1)
    Host.entity.setOrder(P.riderId, mountOrder(mountY) + 1)
    Host.entity.setVisible(P.riderId, visible)
end

function P.syncVisual()
    if P.id then
        Host.entity.setPos(P.id, P.x, P.y, 0)
        Host.entity.setOrder(P.id, mountOrder(P.y))
    end
    syncRider(P.y, -P.visualAngle, 1, true)
    cameraSnap()
end

-- ------------------------------------------------------------------ heading
local function setSprite(name)
    if P.spriteName == name then return end
    P.spriteName = name
    if P.id then Host.entity.setSprite(P.id, name) end
end

function P.clear()
    clearChargeImpact()
    fx.clearStars(P)
    for _, k in ipairs({ "id", "riderId" }) do
        if P[k] then Host.entity.kill(P[k]); P[k] = nil end
    end
    P.spriteName, P.riderSprite = nil, nil
end

function P.reset()
    P.x, P.y = 0, 0
    P.heading = 0
    resetTurn()
    P.distance, P.eggs = 0, 0
    P.hp = R.hpStart
    P.alive = true
    P.deathReason = nil
    P.invulnT, P.stunned = 0, false
    P.lightningT, P.confuseT, P.turnStarT = 0, 0, 0
    P.airborneT, P.airMax, P.flyT, P.flyMax, P.chargeT, P.guardT = 0, 0, 0, 0, 0, 0
    P.chargeMul, P.guardHitT = nil, 0
    P.boostSkillT, P.boostSkillMul, P.pushT = 0, 1, 0
    P.blockT = 0
    P.effectCd = 0
    P.arrows, P.arrowT, P.shootPoseT = A.max, 0, 0
    P.braking, P.fxT = false, 0
    P.mountMul = 1
    P.animT, P.frame = 0, 0
    P.spriteName = nil
    P.onShield = nil
    P.onChaseCatch, P.onBullet = nil, nil   -- 甲龙被动钩子（dino_mount 安装）

    P.clear()
    P.id = Host.entity.new(P.spriteSet.idle, P.x, P.y, 0)
    local scale = groundScale()
    Host.entity.setScale(P.id, scale, scale, 1)
    P.riderSprite = riderSpriteName()
    P.riderId = Host.entity.new(P.riderSprite, P.x, P.y, -.3)
    syncRider(P.y, 0, 1, true)
    cameraSnap()
    setSprite(P.spriteSet.idle)
end

function P.setMountSprites(set)
    P.chargeT, P.guardT = 0, 0
    P.guardHitT = 0
    clearChargeImpact()
    P.spriteSet = set
    -- Keep the current saddle angle through a swap, discard the old body bend.
    P.turn, P.neck, P.tail = nil, 0, 0
    P.tailWhip, P.nextFan = nil, nil
    P.swat, P.windup = nil, 0
    P.frame, P.animT, P.shootPoseT = 0, 0, 0
    setSprite(set.idle)
    if P.id then
        local scale = groundScale()
        Host.entity.setScale(P.id, scale, scale, 1)
        Host.entity.setRot(P.id, 0, 0, -P.visualAngle)
        Host.entity.setLean(P.id, 0, 0, 0)
    end
    syncRider(P.y, -P.visualAngle, 1, true)
end

-- A pressed: one step left. D pressed: one step right. W: snap to 中.
-- While stunned the first A/W/D press also resumes movement (1.2.2).
local function steerEdge()
    local l, r = I.left(), I.right()
    if P.confuseT > 0 then l, r = r, l end   -- 蘑菇丛：按键效果对调
    if l then P:inputTurn(-1); return true end
    if r then P:inputTurn(1); return true end
    if I.up() then P:inputCenter(); return true end
    return false
end

-- 1.2.1：A/D 逐档切换，反向键同样只退一档（中→微左→左，左→微左→中…）。
function P:inputTurn(dir)
    if P.stunned then P:resume() end
    P.heading = U.clamp(P.heading + dir, H.min, H.max)
end

function P:inputCenter()
    if P.stunned then P:resume() end
    P.heading = 0
end

function P.resume()
    P.stunned = false
end

-- 转向型障碍（1.2.5 (4)）：左/微左 ↔ 右/微右；"中"→随机非中（偏向微转）
function P.forceTurn()
    P.turnStarT = E.turnStarDur
    if P.heading == 0 then
        P.heading = U.pick({ { -1, 5 }, { 1, 5 }, { -2, 1 }, { 2, 1 } })
    else
        P.heading = -P.heading
    end
end

-- ------------------------------------------------------------------ damage
-- Returns "died", "hurt" or "blocked". Lethal sources (T-Rex bite, sauropod
-- stomp) can bypass the protection from jumping, flying, charging and guarding.
function P:hurt(lethal, reason)
    if not P.alive then return "blocked" end
    if not lethal and P.guardT > 0 then
        if P.guardHitT <= 0 then
            fx.event("deflect", P.x, P.y, .85)
            fx.shake(.08, .11)
            fx.sound(Config.juice.hurtSound, .45)
        end
        P.guardHitT = Config.juice.guardHitGap
        return "blocked"
    end
    if not lethal and (P.invulnT > 0 or P.airborneT > 0 or P.flyT > 0 or P.chargeT > 0) then
        return "blocked"
    end
    -- 鸭嘴龙的崽挡刀（hook installed by dino_mount）：
    -- 崽被撞飞、不掉心，但玩家照常进入无敌+停顿（1.2.7）
    if not lethal and P.onShield and P.onShield() then
        P.invulnT = R.invuln
        P.stunned = true
        return "hurt"
    end
    P.hp = P.hp - 1
    if P.hp <= 0 or lethal then
        P.hp = 0
        P.alive = false
        P.deathReason = reason or "You hit an obstacle."
        return "died"
    end
    P.invulnT = R.invuln
    P.stunned = true
    return "hurt"
end

-- 伤害无敌持续到本次碰撞判定结束：track 在玩家仍与障碍物重叠时延长它
function P:extendInvuln(t)
    if P.invulnT < t then P.invulnT = t end
end

function P:kill()
    P.hp = 0
    P.alive = false
end

-- ------------------------------------------------------------------ effects
local function canEffect()
    -- 三角龙冲刺、甲龙 guard、似鸟龙加速期间"不受非阻拦型障碍物影响"（1.2.7）
    if P.chargeT > 0 or P.guardT > 0 or P.boostSkillT > 0 then return false end
    return P.effectCd <= 0 and P.airborneT <= 0 and P.flyT <= 0
end

function P:applyEffect(kind)
    if not canEffect() then return false end
    P.effectCd = E.reuseCd
    if kind == "confuse" then P.confuseT = E.confuseDur
    elseif kind == "jump" then P:airborne(E.jumpDur, true)
    end
    return true
end

function P:airborne(dur, push)
    P.airborneT = dur
    P.airMax = dur
    if push then P.pushT = dur end
end

function P:fly(dur)
    P.flyT = dur
    P.flyMax = dur
end

function P:charge(dur, mul)
    P.chargeT = dur
    P.chargeMul = mul
end

function P:guard(dur)
    P.guardT = dur
end

function P:boostSkill(dur, mul)
    P.boostSkillT = dur
    P.boostSkillMul = mul or 2.2
end

function P:collectLightning()
    P.lightningT = Config.lightning.dur
end

-- ------------------------------------------------------------------ archery
local function releaseArrow()
    P.arrows = P.arrows - 1
    P.shootPoseT = Config.rider.shootPoseTime
    if P.arrows == A.max - 1 then P.arrowT = A.regen end
    fxSound(Config.juice.shootSound, .5)
end

function P:shoot()
    if P.stunned or not P.alive or P.arrows < 1 then return false end
    local a = headingAngle() * U.rad
    if P.spriteSet.featherShot then
        if P.tailWhip then
            -- Reserve one follow-up without restarting the swing or spending
            -- ammunition for a shot cancelled by a mount swap.
            if P.nextFan or (not P.tailWhip.released and P.arrows < 2) then return false end
            P.nextFan = a
        else
            Dino.startTailWhip(P, a, -P.visualAngle)
        end
    else
        releaseArrow()
        Dino.spawnArrow(P.x, P.y + .4, math.sin(a), math.cos(a))
    end
    return true
end

local function mountedWhip(dt, mountY, scale, tilt, pose)
    local whip = P.tailWhip
    if not whip then return tilt, pose, 0 end

    local released = whip.released
    local angle, frame = Dino.stepTailWhip(P, dt, P.x, mountY, scale, tilt, false)
    if whip.released and not released then releaseArrow() end
    if not frame and P.nextFan then
        -- Join consecutive swings at the trailing pose without flashing a
        -- single running frame between them.
        Dino.startTailWhip(P, P.nextFan, angle)
        P.nextFan = nil
        return angle, P.spriteSet.fire[2], P.tailWhip.curl
    end
    if frame then return angle, P.spriteSet.fire[frame], whip.curl end
    return angle, pose, 0
end

-- Draw the club aside as the jaws approach. Contact commits the swing even
-- when the player is braking and the running animation is stationary.
local function tailGuard(dt)
    local c = Config.trex
    local swat = P.swat
    if swat then
        swat.time = swat.time + dt
        -- The club crosses the pursuit line halfway through its swing.
        local contact = c.swingTime * .5
        if swat.time >= contact and swat.time - dt < contact then
            local angle = P.visualAngle * U.rad
            local back = groundScale() * .85
            fx.event(swat.side > 0 and "club_right" or "club_left",
                P.x - math.sin(angle) * back, P.y - math.cos(angle) * back, 1.35)
            fx.shake(.27, .19)
            fx.sound(Config.juice.hurtSound, .6)
        end
        if swat.time < c.swingTime then
            return U.lerp(swat.from, swat.side, fx.ease.sine_in_out(swat.time / c.swingTime))
        end
        local t = (swat.time - c.swingTime) / c.recoveryTime
        if t < 1 then return swat.side * (1 - fx.ease.sine_in_out(t)) end
        P.swat, P.windup = nil, 0
    end
    local rex = Dino.chaser
    local draw = 0
    if rex and not rex.still then
        local gap = U.dist(P.x, P.y, rex.x, rex.y) - P.radius - rex.radius
        draw = (rex.x >= P.x and -1 or 1) * U.clamp01(1 - gap / c.windupRange)
    end
    P.windup = U.lerp(P.windup, draw, U.expSmooth(18, dt))
    return P.windup
end

function P:collectEgg()
    P.eggs = P.eggs + 1
end

function P:heal()
    if P.hp < R.hpMax then P.hp = P.hp + 1 end
end

-- A wingbeat starts after the wings open, independently of the last footfall.
-- Reverse the opening poses on approach and lower the rider with the mount.
local function flightPose()
    local fly, unfold = P.spriteSet.fly, P.spriteSet.unfold
    local elapsed = P.flyMax - P.flyT
    local edge = math.max(0, math.min(elapsed, P.flyT)) / fly.frameTime
    if edge < #unfold then
        local t = edge / #unfold
        return unfold[1 + math.floor(edge)], t * t * (3 - 2 * t)
    end
    local beat = math.floor(elapsed / fly.frameTime) - #unfold
    return fly[1 + beat % #fly], 1
end

-- ------------------------------------------------------------------ update
function P.update(dt)
    if not P.alive then return end

    -- S held: stand still (nuisance dinos still come find you, 1113 反馈)
    P.braking = I.stop() and true or false

    -- steer / shoot edges
    if P.stunned then P.tailWhip, P.nextFan = nil, nil end
    steerEdge()
    P.shootPoseT = math.max(0, P.shootPoseT - dt)
    if I.shoot() then P:shoot() end

    -- timers
    local dec = function(t) return math.max(0, t - dt) end
    P.invulnT = dec(P.invulnT)
    P.lightningT = dec(P.lightningT)
    P.confuseT = dec(P.confuseT)
    P.turnStarT = dec(P.turnStarT)
    P.airborneT = dec(P.airborneT)
    P.flyT = dec(P.flyT)
    P.chargeT = dec(P.chargeT)
    P.guardT = dec(P.guardT)
    P.guardHitT = dec(P.guardHitT)
    P.boostSkillT = dec(P.boostSkillT)
    P.pushT = dec(P.pushT)
    P.blockT = dec(P.blockT)
    P.effectCd = dec(P.effectCd)
    if P.blockT > 0 then P.invulnT = math.max(P.invulnT, R.treeInvuln) end
    if P.stunned then P.invulnT = math.max(P.invulnT, R.postHit) end

    -- arrow regen (max 3 stored)
    if P.arrows < A.max then
        P.arrowT = P.arrowT - dt
        if P.arrowT <= 0 then
            P.arrows = P.arrows + 1
            P.arrowT = A.regen
        end
    else
        P.arrowT = A.regen
    end

    -- auto-forward along the heading state
    local speed = currentSpeed()
    local a = headingAngle() * U.rad
    P.x = P.x + speed * math.sin(a) * dt
    P.y = P.y + speed * math.cos(a) * dt
    if P.y < 0 then P.y = 0 end
    P.distance = P.distance + speed * dt

    local frames = P.spriteSet.run
    if speed > .1 and P.flyT <= 0 then
        local rate = frames.frameTime or Config.player.animRate
        -- Match the planted foot to ground travel. Preserve fractional strides
        -- across speed changes and let boosts lengthen the stride at the cap.
        local cadence = frames.cadenceMax and math.min(speed / R.speed0, frames.cadenceMax) or 1
        P.animT = P.animT + dt * cadence
        local advance = math.floor(P.animT / rate)
        P.animT = P.animT % rate
        P.frame = (P.frame + advance) % #frames
    end

    -- 1113 反馈：技能/受幻状态要有明显特效
    P.fxT = P.fxT - dt
    if P.fxT <= 0 then
        if P.boostSkillT > 0 or P.lightningT > 0 or (P.flyT > 0 and speed > .1) then
            P.fxT = .09
            fx.event("boost", P.x, P.y, .45)
        elseif P.flyT > 0 then
            P.fxT = .18
            fx.event("splash", P.x, P.y - .5, .35)
        end
    end

    -- visual state: tilt to the heading, jump arc, invuln blink
    local visualAngle, poses = turnPose(dt, frames)
    local tilt = -visualAngle
    local flying = P.flyT > 0
    local air = math.max(P.airborneT, P.flyT)
    local airScale = 1
    local lift = air > 0 and 1 or 0
    local pose = poses[1 + P.frame % #poses]
    if air > 0 then
        if flying then
            if P.spriteSet.fly then pose, lift = flightPose() end
            airScale = 1 + (Config.mount.flightScale - 1) * lift
        else
            local prog = U.clamp01(1 - P.airborneT / math.max(.001, P.airMax))
            lift = math.sin(math.pi * prog)
            airScale = 1 + Config.player.jumpScale * lift
            -- Play takeoff through landing once, even when braking in the air.
            local jump = P.spriteSet.jump
            if jump then
                pose = jump[math.min(#jump, 1 + math.floor(prog * #jump))]
            end
        end
    end
    local mountY = P.y + Config.player.jumpLift * lift
    local scale = groundScale() * airScale
    local curl
    tilt, pose, curl = mountedWhip(dt, mountY, scale, tilt, pose)
    setSprite(pose)
    local bend = P.spriteSet.bend
    local neck, tail, wing = 0, 0, 0
    if bend and not P.tailWhip then
        neck, tail = P.neck * bend.neck, P.tail * bend.tail
        if flying and bend.wing then wing = P.neck * bend.wing * lift end
    end
    if P.onChaseCatch then
        local swing = tailGuard(dt)
        tilt = tilt + 15 * swing
        neck, tail = neck + .055 * swing, tail + .19 * swing
    end
    -- Only a grounded stun flashes, and the mount and rider flash together.
    local blink = P.invulnT > 0 and P.stunned and air <= 0
    local visible = not blink or math.floor(Host.time() / R.blinkRate) % 2 == 0
    if P.id then
        Host.entity.setPos(P.id, P.x, mountY, -0.2)
        Host.entity.setOrder(P.id, mountOrder(mountY))
        Host.entity.setRot(P.id, 0, 0, tilt)
        Host.entity.setScale(P.id, scale, scale, 1)
        if bend then
            Host.entity.setLean(P.id, neck, tail, wing, curl, P.guardT)
        end
        Host.entity.setVisible(P.id, visible)
    end
    syncRider(mountY, tilt, airScale, visible)
    syncChargeImpact(mountY, tilt, scale, neck, speed * dt)

    cameraFollow(dt)
end

-- Sync after ground contacts so a forced turn shows stars immediately.
function P.syncStars()
    if not P.alive or (P.confuseT <= 0 and P.turnStarT <= 0) then
        fx.clearStars(P)
        return
    end
    local x, y = Host.entity.getPos(P.riderId)
    local time = Host.time()
    y = y + 1.19 + .06 * math.sin(time * 9)
    fx.syncStars(P, x, y, time, math.min(32765, mountOrder(P.y) + 3))
end

-- Title-screen breathing (keeps the default mount sprite alive looking busy).
function P.idleAnim(dt)
    P.animT = P.animT + dt
    if P.animT >= .45 then
        P.animT = 0
        P.frame = (P.frame + 1) % #P.spriteSet.run
        setSprite(P.spriteSet.run[P.frame + 1])
    end
    if P.id then Host.entity.setRot(P.id, 0, 0, 0) end
    P.syncVisual()
end

function P.stop()
    P.stunned = true
    clearChargeImpact()
    setSprite(P.spriteSet.idle)
end

return P
