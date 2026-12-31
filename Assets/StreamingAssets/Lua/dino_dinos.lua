-- DINO IMPACT - nuisance dinosaurs (1.2.6), arrows and enemy projectiles.
--
-- Every behaviour from the design doc, kept data-driven through dino_data.
-- The module owns: enemy entities, arrow projectiles, feathers, poop,
-- sauropod crossings and the T-Rex chase. The track director calls
-- Dino.spawnEvent() to start an event; Game calls Dino.update(dt, P, T).
local Config = require("dino_config")
local Data = require("dino_data")
local U = require("util")
local fx = require("fx")

local E = Config.effects
local rexConfig = Config.trex
local rexScale = Config.dinoScale * rexConfig.visualScale
local jawOffset = rexConfig.jawOffset * rexScale
local OVERHEAD_ORDER = 300

local Dino = {
    enemies = {},     -- nuisance dinos
    shots = {},       -- arrows and mounted feather shots
    their = {},       -- enemy projectiles (feathers, poop)
    fallen = {},      -- tail strikes leave a visual only, outside combat
    kills = 0,
}

-- ------------------------------------------------------------------ helpers
local function add(list, kind, x, y, radius, data)
    local d = data or {}
    d.kind = kind
    d.x, d.y = x, y
    d.radius = radius
    d.t = d.t or 0
    d.id = Host.entity.new(d.sprite or kind, x, y, 0)
    if list == Dino.enemies then
        local species = Data.enemies[kind]
        d.run = d.run or (species and species.run)
        local mountArt = d.run and d.run[1]:match("^mount_")
        local visualScale = d.visualScale or (species and species.visualScale)
            or (mountArt and Config.mount.groundScale or 1)
        local scale = Config.dinoScale * visualScale
        Host.entity.setScale(d.id, scale, scale, 1)
        if d.run then
            d.rotZ = d.rotZ or -math.deg(U.atan2(d.vx or 0, d.vy or 0))
            d.pose = d.run[1]
        end
    end
    if d.rotZ then Host.entity.setRot(d.id, 0, 0, d.rotZ) end
    list[#list + 1] = d
    return d
end

local function moveEnt(it, z)
    if it.id and Host.entity.exists(it.id) then
        Host.entity.setPos(it.id, it.x, it.y, z or 0)
    end
end

local function removeAt(list, i)
    local it = list[i]
    if it == Dino.chaser then Dino.chaser = nil end
    if it.starsId then fx.clearStars(it) end
    -- 睡觉的骑乘龙被射杀/吞掉：通知 track 清掉本体和 zzz
    if it.sleepMount and it.item then it.item.dead = true end
    if it.id and Host.entity.exists(it.id) then Host.entity.kill(it.id) end
    if it.shadowId and Host.entity.exists(it.shadowId) then Host.entity.kill(it.shadowId) end
    if it.flock then
        for _, bird in ipairs(it.flock) do Host.entity.kill(bird.id) end
    end
    if it.bombs then
        for i = 1, #it.bombs do
            local spot = it.bombs[i]
            if spot.sid and Host.entity.exists(spot.sid) then
                Host.entity.kill(spot.sid)
            end
            spot.sid = nil
        end
    end
    table.remove(list, i)
end

-- 1113 反馈：睡着的可驾驭恐龙也能被弓箭射杀、被暴龙一口吞。track 摆放时
-- 注册一条可射击目标，共用 track 实体。接触伤害在换乘判定时处理。
function Dino.addSleepTarget(it, defVal)
    if not defVal or defVal <= 0 then return nil end
    local e = { kind = it.kind, x = it.x, y = it.y, radius = it.radius,
                def = defVal, hp = defVal, still = true, sleepMount = true,
                item = it, id = it.id, t = 0 }
    table.insert(Dino.enemies, e)
    return e
end

-- 成功换乘：目标条目撤下（实体归 track 处理），不计击杀
function Dino.dropSleepMount(item)
    for i = #Dino.enemies, 1, -1 do
        local e = Dino.enemies[i]
        if e.sleepMount and e.item == item then
            e.id = nil
            table.remove(Dino.enemies, i)
            return
        end
    end
end

local function overlaps(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    local rr = a.radius + b.radius
    return dx * dx + dy * dy < rr * rr
end

-- Is there a blocking obstacle at (x,y)? Used by T-Rex / Ankylo / Dein.
local function blockingAt(T, x, y)
    if not T then return false end
    local wood = T.woodAt(x, y, 1)
    if wood then return true, wood end
    local items = T.items
    for i = 1, #items do
        local it = items[i]
        if not it.dead and it.class == "block" then
            local ix, iy = T.closestPoint(it, x, y)
            if U.dist2(ix, iy, x, y) < (it.radius + 1) ^ 2 then
                return true, it
            end
        end
    end
    return false
end

-- The sprite and the feet share a torso pivot. Work in the original
-- left-facing drawing so a horizontal flip mirrors all four contacts.
local saur = Data.enemies.sauropod
local crossing = Config.sauropod
local function sauropodLocal(e, x, y)
    local pixels = saur.ppu / Config.dinoScale
    return (x - e.x) * -e.dir * pixels, (y - e.y) * pixels
end

local function underFoot(pose, x, y)
    for _, foot in ipairs(pose.feet) do
        local dx, dy = (x - foot[1]) / foot[3], (y - foot[2]) / foot[4]
        if dx * dx + dy * dy <= 1 then return true end
    end
    return false
end

-- Only an adult in pursuit is too tall to pass beneath the neck or tail.
local function blockedByHerd(herd, x, y, tall)
    if not herd then return false end
    for _, e in ipairs(herd) do
        local dx, dy = sauropodLocal(e, x, y)
        if underFoot(e.pose, dx, dy) then return true end
        if tall and dx >= saur.headX and dx <= saur.tailX and math.abs(dy) <= saur.bodyHalfHeight then
            return true
        end
    end
    return false
end

local function walkSauropod(e, dt, P)
    e.t = e.t + dt
    e.x = e.x + e.dir * crossing.speed * dt
    moveEnt(e)
    Host.entity.setOrder(e.id, OVERHEAD_ORDER)
    local pose = e.walk[1 + math.floor(e.t / crossing.frameTime) % #e.walk]
    if e.pose ~= pose then
        e.pose = pose
        Host.entity.setSprite(e.id, pose.sprite)
    end

    local x, y = sauropodLocal(e, P.x, P.y)
    if P.alive and P.flyT <= 0 and underFoot(pose, x, y) then
        P:hurt(true, "Stomped flat by a passing sauropod.")
    end
    -- Keep the rider and nearby ground hazards legible through the body.
    local edge = math.max(math.abs(y) - saur.bodyHalfHeight, saur.headX - x, x - saur.tailX)
    local fade = U.clamp01(edge * Config.dinoScale / saur.ppu / crossing.fadeDistance)
    Host.entity.setColor(e.id, P.flyT > 0 and 1 or U.lerp(crossing.underAlpha, 1, fade))
end

-- ------------------------------------------------------------------ spawns
-- pattern briefs from 1.2.6 — spawnEvent(kind, P, y) puts one happening
-- about `y` metres ahead.
local function strafeVelocity(side, scale)
    return -side * (U.chance(.5) and 2.2 or 4) * scale,
        (U.chance(.4) and -1.2 or 0) * scale
end

function Dino.flushGrass(x, y, P, kind)
    kind = kind or U.choice(Data.grassDinos)
    local def = Data.enemies[kind]
    local side = x < P.x and -1 or 1
    local attacker = kind == "dein"
    local e = add(Dino.enemies, kind, x, y, def.radius, {
        sprite = def.sprite, def = def.def, hp = def.def,
        vx = attacker and -side * 5.6 or side * Config.spawn.grassRunX,
        vy = attacker and -1.4 or Config.spawn.grassRunY,
        blocker = attacker, shootT = .85, emergeT = .55,
    })
    Host.entity.setColor(e.id, 0)
    return e
end

function Dino.spawnEvent(kind, P, y)
    local def = Data.enemies[kind]
    if not def then return end
    local r = math.random

    if kind == "sauropod" or kind == "ptero" then
        -- Avoid overlapping encounters while a carpet still lies ahead.
        for _, e in ipairs(Dino.enemies) do
            if e.ptero or e.walk then return end
        end
        for _, shot in ipairs(Dino.their) do
            if shot.kind == "poop" and shot.y >= P.y then return end
        end
    end

    if kind == "comps" then
        local cx = P:futureX(y)
        if U.chance(.5) then
            -- 闲逛的：单只横向(或斜向)溜达
            local side = U.chance(.5) and 1 or -1
            local vx, vy = strafeVelocity(side, 1)
            add(Dino.enemies, kind, cx + side * 10, y, def.radius, {
                sprite = def.sprite, def = def.def, hp = def.def,
                vx = vx, vy = vy,
            })
        else
            -- 连绵一排（1113：排面要够宽、间距别太密，逼玩家射开缺口穿过）
            local n = 9 + math.floor(r() * 4)
            local x0 = cx - n * .95
            for i = 1, n do
                add(Dino.enemies, kind, x0 + (i - 1) * 1.9, y + (i % 2) * .7,
                    def.radius, {
                    sprite = def.sprite, def = def.def, hp = def.def,
                    vx = -2.4, wall = true,
                })
            end
        end

    elseif kind == "trike" then
        -- 1113 反馈：成群设定同似鸟龙（横排留缺口），单只则纵向冲锋、
        -- 速度放慢、几乎不跟人（与横移的似鸟龙区分开）
        local cx = P:futureX(y)
        if U.chance(.4) then
            local n = 4 + math.floor(r() * 3)
            local x0 = cx - n * 1.05
            for i = 1, n do
                add(Dino.enemies, kind, x0 + (i - 1) * 2.1, y + (i % 2) * 1.2,
                    def.radius, {
                    sprite = def.sprite, def = def.def, hp = def.def,
                    charge = true, vy = -2.4, wall = true,
                })
            end
        else
            local pack = U.chance(.3) and 2 or 1
            for i = 1, pack do
                add(Dino.enemies, kind, cx + (i - 1) * 2.6 - pack * 1.3
                    + (r() * 2 - 1) * 2, y + 7 + i * 2, def.radius, {
                    sprite = def.sprite, def = def.def, hp = def.def,
                    charge = true, vy = -(2.4 + r() * .8),
                })
            end
        end

    elseif kind == "trex" then
        -- 追逐的暴龙：从身后出现；玩家保持方向不变才会越追越快（1.2.6）
        if Dino.chaser then return end
        local rex = add(Dino.enemies, kind, P.x, P.y - 8, def.radius, {
            sprite = def.sprite, def = 0, chase = true,
            life = def.dwell, vx = 0, vy = P.cruiseSpeed() * Config.trex.speedMin,
            steerT = 0, lastH = P.heading, stride = 0,
        })
        Dino.chaser = rex
        rex.hipX = rex.x
        rex.hipY = rex.y - jawOffset
        Host.entity.setPos(rex.id, rex.hipX, rex.hipY, 0)
        fx.shake(.15, .3)
        return rex

    elseif kind == "para" then
        local side = U.chance(.5) and 1 or -1
        local vx, vy = strafeVelocity(side, Config.para.strafeMul)
        local x0 = P:futureX(y) + side * 3.5
        add(Dino.enemies, kind, x0, y, def.radius, {
            sprite = def.sprite, def = def.def, hp = def.def, vx = vx, vy = vy,
        })
        local bd = def.babies
        local nb = r(0, 2)
        local flank = U.chance(.5) and 1 or -1
        for i = 1, nb do
            add(Dino.enemies, kind .. "_baby",
                x0 + side * .9, y + flank * (i == 1 and 2 or -2), bd.radius, {
                sprite = bd.sprite, run = bd.run, def = bd.def, hp = bd.def, baby = true,
                visualScale = Config.para.babyScale, vx = vx, vy = vy,
            })
        end

    elseif kind == "ankylo" then
        local n = 2 + math.floor(r() * 2)
        for i = 1, n do
            add(Dino.enemies, kind, P.x + (i - 1) * 2 - n, P.y - 6, def.radius, {
                sprite = def.sprite, def = def.def, hp = def.def,
                overtaker = true, leadOff = def.lead[1] + i * .8 + r() * 2,
            })
        end

    elseif kind == "dein" then
        -- Front ambushes are placed by the track director as visible grass patches.
        local side = U.chance(.5) and 1 or -1
        add(Dino.enemies, kind, P:futureX(y) + side * 11, y, def.radius, {
            sprite = def.sprite, def = def.def, hp = def.def,
            vx = -side * 3.2, shooter = true, shootT = .4 + r(),
        })

    elseif kind == "sauropod" then
        local count = r(1, crossing.maxHerd)
        local firstY = math.max(y, P.y + crossing.minAhead)
        if count > 1 and U.chance(crossing.compsChance) then
            Dino.spawnEvent("comps", P, firstY + crossing.rowGap * .5)
        end
        -- Place the torso near the predicted lane at arrival. Once spawned
        -- it walks on its own even when the player brakes or changes lanes.
        for row = count - 1, 0, -1 do
            local dir = U.chance(.5) and 1 or -1
            local cy = firstY + row * crossing.rowGap
            local travel = (cy - P.y) / P.cruiseSpeed() * crossing.speed
            local cx = P:futureX(cy) - dir * travel + (r() * 2 - 1) * crossing.staggerX
            local phase = r(1, #def.walk)
            local pose = def.walk[phase]
            local e = add(Dino.enemies, kind, cx, cy, def.radius, {
                sprite = pose.sprite, def = def.def, walk = def.walk, dir = dir,
                pose = pose, t = (phase - 1) * crossing.frameTime,
            })
            Host.entity.setFlip(e.id, dir > 0, false)
        end

    elseif kind == "ptero" then
        -- 拉屎翼龙：整片战场排好落点，但按行列错峰前摇、落下。
        local c = Config.ptero
        local bombs = {}
        local dir = U.chance(.5) and 1 or -1
        local x0 = P.x - dir * c.width * .5
        local dx = dir * c.width / math.max(1, c.columns - 1)
        local lastAt = 0
        for row = 1, c.rows do
            for col = 1, c.columns do
                local at = .15 + (row - 1) * c.rowStagger
                    + (col - 1) * c.columnStagger
                bombs[#bombs + 1] = {
                    x = x0 + (col - 1) * dx + (r() * 2 - 1) * .35,
                    y = P.y + c.startAhead + (row - 1) * c.rowGap
                        + (r() * 2 - 1) * .25,
                    at = at,
                }
                lastAt = math.max(lastAt, at)
            end
        end
        local leader = add(Dino.enemies, kind, P.x - dir * 13, P.y + 9, def.radius, {
            sprite = def.sprite, ptero = true, flock = {}, bombs = bombs, dropClock = 0,
            finishedAt = lastAt + 1.5, speed = dir * c.speed, rotZ = -90 * dir,
        })
        local flightScale = Config.dinoScale * Config.mount.groundScale * Config.mount.flightScale
        Host.entity.setScale(leader.id, flightScale, flightScale, 1)
        for rank = 1, c.flockPairs do
            for side = -1, 1, 2 do
                local dx, dy = -dir * rank * c.flockBack, side * rank * c.flockSide
                local id = Host.entity.new(def.sprite, leader.x + dx, leader.y + dy, -.6)
                Host.entity.setScale(id, flightScale, flightScale, 1)
                Host.entity.setRot(id, 0, 0, leader.rotZ)
                leader.flock[#leader.flock + 1] = { id = id, dx = dx, dy = dy, pose = def.sprite }
            end
        end
        fx.shake(.25, .6)
    end
end

-- ------------------------------------------------------------------ arrows
function Dino.spawnArrow(x, y, sx, sy)
    local a = Config.arrow
    add(Dino.shots, "arrow", x, y, a.radius, {
        sprite = Config.sprites.arrow, vx = sx * a.speed, vy = sy * a.speed,
        -- 箭头是横着画的（默认指向 +x）：逆时针转到速度方向，
        -- 飞行姿态与玩家偏转朝向一致
        rotZ = U.atan2(sy, sx) * U.deg,
    })
end

local function spawnFeatherFan(x, y, heading, hostile, actorX, actorY, firstStep)
    local f = Config.feather
    local shots = hostile and Dino.their or Dino.shots
    local spread = (hostile and f.enemySpreadDeg or f.spreadDeg) * U.rad
    local speed = hostile and f.enemySpeed or Config.arrow.speed
    local radius = hostile and f.enemyRadius or Config.arrow.radius
    for i = -1, 1 do
        local angle = heading + i * spread
        add(shots, "feather", x, y, radius, {
            sprite = "feather_hostile",
            vx = math.sin(angle) * speed, vy = math.cos(angle) * speed,
            rotZ = -angle * U.deg, life = f.enemyLife,
            firstStep = firstStep,
            -- The centre feather can hit a nearby enemy crossed by the tail.
            fromX = i == 0 and actorX or nil, fromY = i == 0 and actorY or nil,
        })
    end
end

function Dino.startTailWhip(actor, heading, restRot)
    actor.tailWhip = { time = 0, heading = heading, restRot = restRot, curl = 2 }
end

local function ease(t)
    return t * t * (3 - 2 * t)
end

local function turnTowards(from, to, t)
    return from + ((to - from + 180) % 360 - 180) * ease(t)
end

-- The painted extended tail bends continuously from trailing (2), through
-- a tight coil (1), to the exact release drawing (0).
local function drawTail(whip, releaseRot, t)
    local f = Config.feather
    local drawn = whip.restRot - f.counterTurn
    if t < f.coilAt then
        local pull = ease(t / f.coilAt)
        whip.curl = 2 - pull
        return U.lerp(whip.restRot, drawn, pull), 2
    end
    local sweep = (t - f.coilAt) / (1 - f.coilAt)
    -- Let the hips lead so the tip catches up just as the feathers leave.
    whip.curl = 1 - ease(sweep * sweep)
    return U.lerp(drawn, releaseRot, ease(sweep)), 2
end

function Dino.stepTailWhip(actor, dt, x, y, scale, restRot, hostile)
    local whip = actor.tailWhip
    if not whip then return restRot end
    local f = Config.feather
    whip.time = whip.time + dt
    local releaseRot = 90 - whip.heading * U.deg
    local windup = hostile and f.windup or f.riderWindup
    if whip.time < windup - 1e-6 then
        if not hostile then return drawTail(whip, releaseRot, whip.time / windup) end
        return turnTowards(whip.restRot, releaseRot, whip.time / windup), 1
    end
    if not whip.released then
        local angle = releaseRot * U.rad
        local dx = f.tailRight * math.cos(angle) - f.tailUp * math.sin(angle)
        local dy = f.tailRight * math.sin(angle) + f.tailUp * math.cos(angle)
        -- The projectile update runs later in this same tick. Only move the
        -- player's fan for the part of the tick after the tip straightens.
        local firstStep = not hostile and math.max(0, whip.time - windup) or nil
        spawnFeatherFan(x + dx * scale, y + dy * scale, whip.heading, hostile,
            not hostile and x or nil, not hostile and y or nil, firstStep)
        whip.released, whip.curl = true, 0
    end
    local hold = hostile and f.hold or f.riderHold
    local recovery = (whip.time - windup - hold) / (hostile and f.recovery or f.riderRecovery)
    if recovery <= 1e-6 then return releaseRot, 2 end
    if recovery < 1 - 1e-6 then
        if hostile then return turnTowards(releaseRot, restRot, recovery), 1 end
        -- A forced reversal can take the moving saddle past the 180 degree
        -- boundary. Always unwind in the same direction, even across that seam.
        whip.curl = 2 * ease(recovery)
        return U.lerp(releaseRot, restRot, ease(recovery)), 2
    end
    actor.tailWhip = nil
    return restRot
end

-- Kill every shootable nuisance within r; returns how many died.
-- Used by the T-Rex devour passive.
function Dino.killNear(x, y, r, countAsKill)
    local n = 0
    local i = 1
    while i <= #Dino.enemies do
        local e = Dino.enemies[i]
        local dx, dy = e.x - x, e.y - y
        if (e.def or 0) > 0 and dx * dx + dy * dy < (r + e.radius) * (r + e.radius) then
            fx.event("sparkle", e.x, e.y, 1)
            Dino.kills = Dino.kills + (countAsKill ~= false and 1 or 0)
            removeAt(Dino.enemies, i)
            n = n + 1
        else
            i = i + 1
        end
    end
    return n
end

local function playerShotHits(shot, enemy, fromX, fromY)
    if (enemy.def or 0) <= 0 then return false end
    if shot.kind ~= "feather" then return overlaps(shot, enemy) end

    local dx, dy = shot.x - fromX, shot.y - fromY
    local length2 = dx * dx + dy * dy
    local along = length2 > 0 and U.clamp(
        ((enemy.x - fromX) * dx + (enemy.y - fromY) * dy) / length2, 0, 1) or 0
    local radius = shot.radius + enemy.radius
    return U.dist2(fromX + along * dx, fromY + along * dy, enemy.x, enemy.y) < radius * radius
end

local function hurtEnemy(e)
    e.hp = e.hp - 1
    fx.event("impact", e.x, e.y, .6)
    if e.hp <= 0 then
        Dino.kills = Dino.kills + 1
        fx.sound("coin", .6)
        return true
    end
    return false
end

local function advanceChase(e, dt, P, T, herd)
    local c = rexConfig
    e.life = math.max(0, e.life - dt)
    local targetX, speedMul = 0, c.speedMax
    if e.life > 0 then
        if P.heading ~= e.lastH then
            e.steerT, e.lastH = 0, P.heading
        end
        e.steerT = e.steerT + dt
        local ramp = math.min(1, e.steerT / Data.enemies.trex.rampTime)
        speedMul = U.lerp(c.speedMin, c.speedMax, ramp)
        targetX = U.clamp((P.x - e.x) * c.lateralGain, -c.lateralLimit, c.lateralLimit)
    end
    e.vx = U.lerp(e.vx, targetX, U.expSmooth(c.steeringRate, dt))
    e.vy = U.lerp(e.vy, P.cruiseSpeed() * speedMul, U.expSmooth(c.speedRate, dt))
    local x, y = e.x + e.vx * dt, e.y + e.vy * dt
    if blockingAt(T, x, y + 1) or blockedByHerd(herd, x, y + 1, true) then
        e.still = true
        fx.event("impact", e.x, e.y + 1, 1.2)
        fx.shake(.25, .3)
        return
    end
    e.x, e.y = x, y

    -- Accumulate travel so acceleration never skips back to an earlier step.
    local speed = math.sqrt(e.vx * e.vx + e.vy * e.vy)
    local cadence = math.min(speed / Config.run.speed0, c.cadenceMax)
    e.stride = (e.stride + dt * cadence / e.run.frameTime) % #e.run
    local pose = e.run[1 + math.floor(e.stride)]
    if e.pose ~= pose then
        e.pose = pose
        Host.entity.setSprite(e.id, pose)
    end

    -- Steer the jaws first. The hips follow the new path with a delay.
    local heading = -U.atan2(e.vx, e.vy) * U.deg
    e.rotZ = U.lerp(e.rotZ, heading, U.expSmooth(c.bodyTurnRate, dt))
    local bend = U.clamp((e.rotZ - heading) / 25, -1, 1)
    local phase = e.stride * U.tau / #e.run
    local neck = .055 * bend + .009 * math.sin(phase)
    local angle = e.rotZ * U.rad
    e.hipX = x + jawOffset * math.sin(angle)
    e.hipY = y - jawOffset * math.cos(angle)
    Host.entity.setPos(e.id, e.hipX, e.hipY, 0)
    Host.entity.setRot(e.id, 0, 0, e.rotZ)
    Host.entity.setLean(e.id, neck, .095 * bend, 0)
end

local function updateFalls(dt)
    local c = rexConfig
    local fadeAt = c.fallTime + c.skidTime + c.groundTime
    for i = #Dino.fallen, 1, -1 do
        local e = Dino.fallen[i]
        e.fallT = e.fallT + dt
        local t = e.fallT
        if t >= fadeAt + c.fadeTime then
            removeAt(Dino.fallen, i)
        else
            local drop = U.clamp01(t / c.fallTime)
            local skid = U.clamp01((t - c.fallTime) / c.skidTime)
            local bounce = math.sin(math.pi * skid) * (1 - skid)
            local roll = ease(drop) - .1 * bounce
            local x = e.hipX + e.side * (.95 * drop + .36 * fx.ease.quad_out(skid))
            local y = e.hipY + 1.3 * fx.ease.quad_out(drop) + .25 * bounce
            local pose = Data.enemies.trex.fall[drop < .4 and 1 or drop < .83 and 2 or 3]
            if pose ~= e.pose then
                e.pose = pose
                Host.entity.setSprite(e.id, pose)
                Host.entity.setFlip(e.id, e.side > 0, false)
            end
            Host.entity.setPos(e.id, x, y, 0)
            local angle = U.lerp(e.rotZ, -e.side * 83, roll)
            Host.entity.setRot(e.id, 0, 0, angle)
            Host.entity.setScale(e.id, rexScale * (1 - .25 * roll), rexScale, 1)
            local recoil = math.sin(math.pi * drop) * e.side
            Host.entity.setLean(e.id, .065 * recoil, .15 * roll * e.side * (1 - skid), 0)
            if t >= c.fallTime and t - dt < c.fallTime then
                fx.event("stomp", x + e.side, y, 1.35)
                fx.shake(.13, .18)
                fx.sound(Config.juice.hurtSound, .45)
            end
            if drop == 1 then
                local headX = x - jawOffset * math.sin(angle * U.rad)
                local headY = y + jawOffset * math.cos(angle * U.rad)
                fx.syncStars(e, headX, headY + .85, t, math.floor(-y * 8) + 2)
            end
            if t > fadeAt then
                local alpha = 1 - (t - fadeAt) / c.fadeTime
                Host.entity.setColor(e.id, alpha)
                Host.entity.setColor(e.starsId, alpha)
                for _, star in ipairs(e.stars) do Host.entity.setColor(star, alpha) end
            end
        end
    end
end

-- ------------------------------------------------------------------ update
function Dino.update(dt, P, T)
    updateFalls(dt)
    local cull = P.y - Config.world.cullBack

    -- player projectiles ----------------------------------------------
    local i = 1
    while i <= #Dino.shots do
        local s = Dino.shots[i]
        local fromX, fromY = s.fromX or s.x, s.fromY or s.y
        local travelTime = s.firstStep or dt
        s.fromX, s.fromY, s.firstStep = nil, nil, nil
        s.t = s.t + travelTime
        s.x = s.x + s.vx * travelTime
        s.y = s.y + s.vy * travelTime
        moveEnt(s)
        -- 射程无限（用户定）：没有飞行时限，飞出世界存在范围才消失
        local dead = math.abs(s.x - P.x) > Config.world.cullX
            or s.y > P.y + 60 or s.y < P.y - Config.world.cullBack
        if not dead then
            for j = #Dino.enemies, 1, -1 do
                local e = Dino.enemies[j]
                if playerShotHits(s, e, fromX, fromY) then
                    if hurtEnemy(e) then removeAt(Dino.enemies, j) end
                    dead = true
                    break
                end
            end
        end
        if dead then removeAt(Dino.shots, i) else i = i + 1 end
    end

    -- Advance all four contacts before checking any other dinosaur,
    -- independent of whether the chase or the crossing spawned first.
    local herd
    for j = #Dino.enemies, 1, -1 do
        local e = Dino.enemies[j]
        if e.walk then
            -- Later rows can start beyond the regular forward cull,
            -- and the tail remains visible long after the torso exits.
            if e.y < cull or math.abs(e.x - P.x) >
                Config.world.cullX + saur.tailX * Config.dinoScale / saur.ppu then
                removeAt(Dino.enemies, j)
            else
                walkSauropod(e, dt, P)
                herd = herd or {}
                herd[#herd + 1] = e
            end
        end
    end

    -- enemies ----------------------------------------------------------
    i = 1
    while i <= #Dino.enemies do
        local e = Dino.enemies[i]
        local oldX, oldY = e.x, e.y
        local gone = e.y < cull or e.y > P.y + Config.spawn.ahead + 16
            or math.abs(e.x - P.x) > Config.world.cullX
        if e.walk then
            i = i + 1
            goto continue
        end
        e.t = e.t + dt

        if e.baby and not e.charge and P.alive
            and U.dist2(e.x, e.y, P.x, P.y) < Config.para.babyTriggerRadius ^ 2 then
            e.charge = true
            e.vx = 0
            e.vy = P.y > e.y and Config.para.babyChargeSpeed or -Config.para.babyChargeSpeed
            Host.entity.setRot(e.id, 0, 0, e.vy > 0 and 0 or 180)
        end

        if e.emergeT then
            e.x, e.y = e.x + e.vx * dt, e.y + e.vy * dt
            e.emergeT = e.emergeT - dt
            Host.entity.setColor(e.id, U.clamp01((.55 - e.emergeT) / .32))
            if e.emergeT <= 0 then e.emergeT = nil end
        elseif e.ptero then
            -- The flock shares one staggered schedule of warning shadows and drops.
            local c = Config.ptero
            e.x = e.x + e.speed * dt
            e.y = P.y + 9
            for i, bird in ipairs(e.flock) do
                Host.entity.setPos(bird.id, e.x + bird.dx, e.y + bird.dy, -.6)
                Host.entity.setOrder(bird.id, OVERHEAD_ORDER)
                local frame = 1 + math.floor(e.t / e.run.frameTime + i * .65) % #e.run
                if bird.pose ~= e.run[frame] then
                    bird.pose = e.run[frame]
                    Host.entity.setSprite(bird.id, bird.pose)
                end
            end
            e.dropClock = e.dropClock + dt
            for i = 1, #e.bombs do
                local spot = e.bombs[i]
                if not spot.sid and not spot.dropped
                    and e.dropClock >= spot.at - c.shadowLead then
                    spot.sid = Host.entity.new("poop_shadow", spot.x, spot.y, .3)
                    Host.entity.setScale(spot.sid, c.dropScale, c.dropScale, 1)
                end
                if not spot.dropped and e.dropClock >= spot.at then
                    if spot.sid and Host.entity.exists(spot.sid) then
                        Host.entity.kill(spot.sid)
                    end
                    spot.sid = nil
                    spot.dropped = true
                    local s = {
                        kind = "poop", x = spot.x, y = spot.y,
                        radius = c.radius, t = 0,
                        id = Host.entity.new("poop", spot.x, spot.y, 0),
                    }
                    Host.entity.setScale(s.id, c.dropScale, c.dropScale, 1)
                    table.insert(Dino.their, s)
                    fx.event("splash", spot.x, spot.y, .5)
                end
            end
            gone = e.dropClock >= e.finishedAt

        elseif e.chase then
            if not e.still and not gone then advanceChase(e, dt, P, T, herd) end
            local pursuing = not e.still and e.life > 0
            if not gone and pursuing then
                for j = #Dino.enemies, 1, -1 do
                    local o = Dino.enemies[j]
                    if o ~= e and not o.walk and not o.ptero and not o.chase
                        and U.dist2(o.x, o.y, e.x, e.y) < 3.2 then
                        fx.event("impact", o.x, o.y, .8)
                        removeAt(Dino.enemies, j)
                        if j < i then i = i - 1 end
                    end
                end
            end
            if not gone and P.alive and P.flyT <= 0 and overlaps(e, P) then
                -- 甲龙被动：尾巴拍飞追上来的暴龙（本次追杀结束，算一次击杀）
                local side = P.onChaseCatch and P.onChaseCatch(e)
                if side then
                    table.remove(Dino.enemies, i)
                    Dino.chaser = nil
                    e.fallT, e.side = 0, side
                    Dino.fallen[#Dino.fallen + 1] = e
                    goto continue
                end
                P:hurt(true, "The chasing T-Rex caught you.")   -- 一口吞掉
            end

        elseif e.overtaker then
            -- Ankylosaurus herd: overtake, then sit in front, mirror steering,
            -- dodge blocking obstacles.
            -- 1113：超车与跟随都放慢（原来太快来不及反应）
            -- 追击使用自己的巡航速度，玩家按 S 或受到减速不会拖住它。
            local pursuitSpeed = P.cruiseSpeed()
            local targetY = P.y + e.leadOff
            if e.y < targetY then
                e.y = e.y + (pursuitSpeed * 1.05) * dt
            else
                e.y = e.y + pursuitSpeed * dt
                e.x = e.x + U.clamp((P.x - e.x) * 1.2, -2.2, 2.2) * dt
            end
            local ahead = blockingAt(T, e.x, e.y + 1.4)
            if ahead then
                local away = (e.x >= P.x) and 1 or -1
                e.x = e.x + away * 2.4 * dt
            end

        elseif e.blocker or e.shooter then
            if e.blocker then
                e.y = e.y + U.clamp(P.y + 5 - e.y, -6, 6) * dt
                e.x = e.x + U.clamp((P.x - e.x) * 1.4, -3, 3) * dt
                local ahead = blockingAt(T, e.x, e.y + 1.2)
                if ahead then e.x = e.x + ((e.x >= P.x) and 1 or -1) * 2 * dt end
            else
                e.x = e.x + e.vx * dt
            end
            e.shootT = e.shootT - dt
            if e.shootT <= 0 then
                e.shootT = e.blocker and 1.6 or 2.4
                local heading = U.atan2(P.x - e.x, P.y - e.y)
                Dino.startTailWhip(e, heading, e.rotZ)
                fx.sound("tick", .35)
            end
            if e.shooter and not e.blocker then e.y = e.y - 1 * dt end
            local rot, frame = Dino.stepTailWhip(e, dt, e.x, e.y,
                Config.dinoScale * Config.mount.groundScale, e.rotZ, true)
            e.fireFrame = frame
            Host.entity.setRot(e.id, 0, 0, rot)

        elseif e.still then
            -- Sleeping mounts share the target list but stay in place.

        elseif e.charge then
            -- 三角龙：路径偏纵、几乎不跟人（1113：与横移的似鸟龙区分）
            e.y = e.y + e.vy * dt
            e.x = e.x + U.clamp((P.x - e.x) * .3, -.6, .6) * dt

        else
            if e.vx then e.x = e.x + e.vx * dt end
            if e.vy then e.y = e.y + e.vy * dt end
        end

        -- Smaller ground dinosaurs wait only until the foot moves away.
        if herd and not e.chase and not e.still and blockedByHerd(herd, e.x, e.y) then
            e.x, e.y = oldX, oldY
        end
        if e.run and not e.still and not e.chase then
            local poses = e.fireFrame and Data.enemies[e.kind].fire or e.run
            local rate = poses.frameTime or Config.player.animRate
            local frame = e.fireFrame or (1 + math.floor(e.t / rate) % #poses)
            if poses[frame] ~= e.pose then
                e.pose = poses[frame]
                Host.entity.setSprite(e.id, e.pose)
            end
        end
        if e.ptero then
            moveEnt(e, -.6)
            Host.entity.setOrder(e.id, OVERHEAD_ORDER)
        elseif not gone and not e.chase then
            moveEnt(e)
        end

        -- Sleepers resolve contact after the K swap check in dino_mount.
        if P.alive and not gone and not e.chase and not e.ptero
            and not e.sleepMount and not e.emergeT
            and P.airborneT <= 0 and P.flyT <= 0 then
            if overlaps(e, P) then
                if P.chargeT > 0 and (e.def or 0) > 0 then
                    -- 三角龙冲刺：撞飞可击杀的恐龙（甲龙 guard 不撞碎，只挡伤害）
                    Dino.kills = Dino.kills + 1
                    fx.event("stomp", e.x, e.y, 1.1)
                    fx.shake(.14, .12)
                    removeAt(Dino.enemies, i)
                    goto continue
                end
                P:hurt(false)
            end
        end

        if gone then removeAt(Dino.enemies, i) else i = i + 1 end
        ::continue::
    end

    -- enemy projectiles ------------------------------------------------
    i = 1
    while i <= #Dino.their do
        local s = Dino.their[i]
        s.t = s.t + dt
        if s.vx then
            s.x = s.x + s.vx * dt
            s.y = s.y + s.vy * dt
        end
        local dead
        if s.kind == "poop" then
            dead = s.y < cull or math.abs(s.x - P.x) > Config.world.cullX
            local touching = not dead and P.alive and P.airborneT <= 0 and P.flyT <= 0 and overlaps(s, P)
            if touching and not s.touching then P:hurt(false) end
            s.touching = touching
        else
            moveEnt(s)
            dead = s.t > s.life
            if not dead and P.alive and P.airborneT <= 0 and P.flyT <= 0 and overlaps(s, P) then
                -- 甲龙被动：羽毛子弹被尾巴弹开，不掉血（子弹照样消失）
                if not (P.onBullet and P.onBullet(s)) then P:hurt(false) end
                dead = true
            end
        end
        if dead then removeAt(Dino.their, i) else i = i + 1 end
    end
end

function Dino.clear()
    for i = #Dino.fallen, 1, -1 do removeAt(Dino.fallen, i) end
    for i = #Dino.shots, 1, -1 do removeAt(Dino.shots, i) end
    for i = #Dino.their, 1, -1 do removeAt(Dino.their, i) end
    for i = #Dino.enemies, 1, -1 do removeAt(Dino.enemies, i) end
    Dino.kills = 0
end

function Dino.reset()
    Dino.clear()
end

function Dino.countEnemies()
    return #Dino.enemies
end

return Dino
