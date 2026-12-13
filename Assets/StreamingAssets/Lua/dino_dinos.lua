-- DINO IMPACT - nuisance dinosaurs (1.2.6), arrows and enemy projectiles.
--
-- Every behaviour from the design doc, kept data-driven through dino_data.
-- The module owns: enemy entities, arrow projectiles, feathers, poop,
-- sauropod footsteps and the T-Rex chase. The track director calls
-- Dino.spawnEvent() to start an event; Game calls Dino.update(dt, P, T).
local Config = require("dino_config")
local Data = require("dino_data")
local U = require("util")
local fx = require("fx")

local E = Config.effects
local FLOCK_ORDER = 300

local Dino = {
    enemies = {},     -- nuisance dinos
    shots = {},       -- arrows and mounted feather shots
    their = {},       -- enemy projectiles (feathers, poop, stomps)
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
    if it.legs then
        for i = 1, #it.legs do
            local leg = it.legs[i]
            if leg.sid and Host.entity.exists(leg.sid) then
                Host.entity.kill(leg.sid)
            end
            leg.sid = nil
        end
    end
    table.remove(list, i)
end

-- 1113 反馈：睡着的可驾驭恐龙也能被弓箭射杀、被暴龙一口吞。track 摆放时
-- 注册一条"可射击目标"，共用 track 实体的 id；接触伤害另行排除（不伤人）。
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
    local items = T.items
    for i = 1, #items do
        local it = items[i]
        if not it.dead and it.class == "block" then
            local dx, dy = it.x - x, (it.hitY or it.y) - y
            if dx * dx + dy * dy < (it.radius + 1) * (it.radius + 1) then
                return true, it
            end
        end
    end
    return false
end

-- ------------------------------------------------------------------ spawns
-- pattern briefs from 1.2.6 — spawnEvent(kind, P, y) puts one happening
-- about `y` metres ahead.
local function strafeVelocity(side, scale)
    return -side * (U.chance(.5) and 2.2 or 4) * scale,
        (U.chance(.4) and -1.2 or 0) * scale
end

function Dino.spawnEvent(kind, P, y)
    local def = Data.enemies[kind]
    if not def then return end
    local r = math.random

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
        for _, enemy in ipairs(Dino.enemies) do
            if enemy.chase then return end
        end
        local rex = add(Dino.enemies, kind, P.x, P.y - 8, def.radius, {
            sprite = def.sprite, def = 0, chase = true,
            life = def.dwell, vx = 0,
            steerT = 0, lastH = P.heading,
        })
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
        if U.chance(.5) then
            -- 横向移动发射羽毛后跑掉
            local side = U.chance(.5) and 1 or -1
            add(Dino.enemies, kind, P:futureX(y) + side * 9, y, def.radius, {
                sprite = def.sprite, def = def.def, hp = def.def,
                vx = -side * 3.2, shooter = true, shootT = .4 + r(),
            })
        else
            -- 正面挡路扭头挑衅，持续发射羽毛
            add(Dino.enemies, kind, P.x + (r() * 2 - 1) * 2, P.y + 5, def.radius, {
                sprite = def.sprite, def = def.def, hp = def.def,
                blocker = true, shootT = 1.2,
            })
        end

    elseif kind == "sauropod" then
        -- 路过蜥脚类（1113 重做）：巨大身影在前方横向穿过、只露腿；
        -- 三只巨脚横向铺满战场，留出窄缝；影子前摇后踩下，踩到即死
        local dir = U.chance(.5) and 1 or -1
        add(Dino.enemies, kind, P.x - dir * 18, P.y + 10, .1, {
            sprite = def.sprite, walk = true, dir = dir,
            legs = {}, stepT = .1, speed = 3.4 + r(),
        })
        fx.shake(.25, .6)

    elseif kind == "ptero" then
        -- 拉屎翼龙：整片战场排好落点，但按行列错峰前摇、落下。
        local c = Config.ptero
        local bombs = {}
        local x0 = P.x - c.width * .5
        local dx = c.width / math.max(1, c.columns - 1)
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
        local leader = add(Dino.enemies, kind, P.x - 13, P.y + 9, def.radius, {
            sprite = def.sprite, ptero = true, flock = {}, bombs = bombs, dropClock = 0,
            finishedAt = lastAt + 1.5, speed = c.speed, rotZ = -90,
        })
        local flightScale = Config.dinoScale * Config.mount.groundScale * Config.mount.flightScale
        Host.entity.setScale(leader.id, flightScale, flightScale, 1)
        for rank = 1, c.flockPairs do
            for side = -1, 1, 2 do
                local dx, dy = -rank * c.flockBack, side * rank * c.flockSide
                local id = Host.entity.new(def.sprite, leader.x + dx, leader.y + dy, -.6)
                Host.entity.setScale(id, flightScale, flightScale, 1)
                Host.entity.setRot(id, 0, 0, -90)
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

local function spawnFeatherFan(x, y, heading, hostile, actorX, actorY)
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
            -- The centre feather can hit a nearby enemy crossed by the tail.
            fromX = i == 0 and actorX or nil, fromY = i == 0 and actorY or nil,
        })
    end
end

function Dino.startTailWhip(actor, heading, restRot, elapsed)
    actor.tailWhip = { time = elapsed or 0, heading = heading, restRot = restRot }
end

local function turnTowards(from, to, t)
    return from + ((to - from + 180) % 360 - 180) * t * t * (3 - 2 * t)
end

function Dino.stepTailWhip(actor, dt, x, y, scale, restRot, hostile)
    local whip = actor.tailWhip
    if not whip then return restRot end
    local f = Config.feather
    whip.time = whip.time + dt
    local releaseRot = 90 - whip.heading * U.deg
    if whip.time < f.windup then
        return turnTowards(whip.restRot, releaseRot, whip.time / f.windup), 1
    end
    if not whip.released then
        local angle = releaseRot * U.rad
        local dx = f.tailRight * math.cos(angle) - f.tailUp * math.sin(angle)
        local dy = f.tailRight * math.sin(angle) + f.tailUp * math.cos(angle)
        spawnFeatherFan(x + dx * scale, y + dy * scale, whip.heading, hostile,
            not hostile and x or nil, not hostile and y or nil)
        whip.released = true
    end
    local recovery = (whip.time - f.windup - f.hold) / f.recovery
    if recovery <= 0 then return releaseRot, 2 end
    if recovery < 1 then return turnTowards(releaseRot, restRot, recovery), 1 end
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

-- ------------------------------------------------------------------ update
function Dino.update(dt, P, T)
    local cull = P.y - Config.world.cullBack

    -- player projectiles ----------------------------------------------
    local i = 1
    while i <= #Dino.shots do
        local s = Dino.shots[i]
        local fromX, fromY = s.fromX or s.x, s.fromY or s.y
        s.fromX, s.fromY = nil, nil
        s.t = s.t + dt
        s.x = s.x + s.vx * dt
        s.y = s.y + s.vy * dt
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

    -- enemies ----------------------------------------------------------
    i = 1
    while i <= #Dino.enemies do
        local e = Dino.enemies[i]
        e.t = e.t + dt
        local gone = e.y < cull or e.y > P.y + Config.spawn.ahead + 16
            or math.abs(e.x - P.x) > Config.world.cullX

        if e.baby and not e.charge and P.alive
            and U.dist2(e.x, e.y, P.x, P.y) < Config.para.babyTriggerRadius ^ 2 then
            e.charge = true
            e.vx = 0
            e.vy = P.y > e.y and Config.para.babyChargeSpeed or -Config.para.babyChargeSpeed
            Host.entity.setRot(e.id, 0, 0, e.vy > 0 and 0 or 180)
        end

        if e.walk then
            -- 蜥脚类横穿；脚落在玩家预测路线上（刹车停住也照样被瞄准）
            e.x = e.x + e.speed * e.dir * dt
            e.stepT = e.stepT - dt
            if e.stepT <= 0 then
                local c = Config.sauropod
                e.steps = (e.steps or 0) + 1
                if e.steps <= c.maxSteps then
                    local slot = e.steps
                    local ly = P.y + c.lead + (slot - 1) * c.rowGap
                    local lx = P.x + (c.footOffsetsX[slot] or 0) * e.dir
                    local leg = {
                        x = lx, y = ly, phase = 0, r = c.footRadius,
                        sid = Host.entity.new("footprint", lx, ly, .3),
                    }
                    table.insert(e.legs, leg)
                    Host.entity.setScale(leg.sid, c.shadowScale[1], c.shadowScale[2], 1)
                    e.stepT = c.stepInterval
                else
                    e.stepT = 1e9
                end
            end
            for _, leg in ipairs(e.legs) do
                leg.phase = leg.phase + dt
                if leg.phase > .55 and not leg.stomped then
                    leg.stomped = true
                    if leg.sid and Host.entity.exists(leg.sid) then
                        local c = Config.sauropod
                        Host.entity.setScale(leg.sid, c.footScale[1], c.footScale[2], 1)
                    end
                    fx.shake(.35, .25)
                end
                if leg.stomped and leg.phase < 1.0 and P.alive
                    and P.flyT <= 0 then
                    local dx, dy = leg.x - P.x, leg.y - P.y
                    if dx * dx + dy * dy < leg.r * leg.r then
                        -- 被踩到：游戏结束
                        P:hurt(true, "Stomped flat by a passing sauropod.")
                    end
                end
                if leg.phase > 1.3 and leg.sid then
                    if Host.entity.exists(leg.sid) then Host.entity.kill(leg.sid) end
                    leg.sid = nil
                end
            end
            gone = gone or math.abs(e.x - P.x) > 20

        elseif e.ptero then
            -- The flock shares one staggered schedule of warning shadows and drops.
            local c = Config.ptero
            e.x = e.x + e.speed * dt
            e.y = P.y + 9
            for i, bird in ipairs(e.flock) do
                Host.entity.setPos(bird.id, e.x + bird.dx, e.y + bird.dy, -.6)
                Host.entity.setOrder(bird.id, FLOCK_ORDER)
                local frame = 1 + math.floor(e.t / Config.player.animRate + i * .65) % #e.run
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
                        radius = c.radius, t = 0, life = c.poopLife,
                        id = Host.entity.new("poop", spot.x, spot.y, 0),
                    }
                    Host.entity.setScale(s.id, c.dropScale, c.dropScale, 1)
                    table.insert(Dino.their, s)
                    fx.event("splash", spot.x, spot.y, .5)
                end
            end
            gone = e.dropClock >= e.finishedAt

        elseif e.chase then
            if not e.still and not gone then
                local c = Config.trex
                e.life = math.max(0, e.life - dt)
                local x, speedMul = e.x, c.speedMax
                if e.life > 0 then
                    if P.heading ~= e.lastH then
                        e.steerT = 0
                        e.lastH = P.heading
                    end
                    e.steerT = e.steerT + dt
                    local ramp = math.min(1, e.steerT / Data.enemies.trex.rampTime)
                    speedMul = c.speedMin + (c.speedMax - c.speedMin) * ramp
                    x = x + U.clamp((P.x - x) * 2.2, -4, 4) * dt
                end
                local y = e.y + P.cruiseSpeed() * speedMul * dt
                if blockingAt(T, x, y + 1) then
                    e.still = true
                    fx.event("impact", e.x, e.y + 1, 1.2)
                    fx.shake(.25, .3)
                else
                    e.x, e.y = x, y
                end
            end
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
            local caught = pursuing and e.y > P.y - .6 and math.abs(e.x - P.x) < e.radius + P.radius
            if not gone and P.alive and P.flyT <= 0 and (caught or overlaps(e, P)) then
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
                e.y = P.y + 5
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

        if e.run and not e.still then
            local poses = e.fireFrame and Data.enemies[e.kind].fire or e.run
            local frame = e.fireFrame or (1 + math.floor(e.t / Config.player.animRate) % #poses)
            if poses[frame] ~= e.pose then
                e.pose = poses[frame]
                Host.entity.setSprite(e.id, e.pose)
            end
        end
        if e.ptero then
            moveEnt(e, -.6)
            Host.entity.setOrder(e.id, FLOCK_ORDER)
        elseif e.walk or not gone then
            moveEnt(e)
        end

        -- contact damage (chase/walk/ptero handled above; sleepMount = 睡着的
        -- 骑乘龙，可射杀但本身无害，1113)
        if P.alive and not gone and not e.chase and not e.walk and not e.ptero
            and not e.sleepMount
            and P.airborneT <= 0 and P.flyT <= 0 then
            if overlaps(e, P) then
                if P.chargeT > 0 and (e.def or 0) > 0 then
                    -- 三角龙/甲龙冲锋：撞飞可击杀的恐龙
                    Dino.kills = Dino.kills + 1
                    fx.event("impact", e.x, e.y, 1)
                    removeAt(Dino.enemies, i)
                    goto continue
                elseif P.chargeT > 0 then
                    P:hurt(false)
                else
                    P:hurt(false)
                end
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
        moveEnt(s)
        local dead = s.t > s.life
        if not dead and P.alive and P.airborneT <= 0 and P.flyT <= 0
            and overlaps(s, P) then
            P:hurt(false)
            dead = true
        end
        if dead then removeAt(Dino.their, i) else i = i + 1 end
    end
end

function Dino.clear()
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
