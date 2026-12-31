-- Obstacles, collectibles, fruits and sleeping mount dinosaurs placed ahead
-- of the player on the endless plain, plus the nuisance-dino event director.
-- Design doc 1.2.4 / 1.2.5 / 1.2.6.
local Config = require("dino_config")
local Data = require("dino_data")
local Dino = require("dino_dinos")
local World = require("dino_world")
local U = require("util")
local fx = require("fx")

local S = Config.spawn
local GF = Config.groveField

local T = {
    items = {},          -- obstacles / items / sleeping dinos
    fields = {},         -- 小树林的树冠占地范围
    crossings = {},
    nextObstacle = 0,
    nextEgg = 0,
    nextEnemy = 0,
    nextChase = 0,
    nextGrove = 0,
    lastMountY = 0,
    eggSoundT = 0,
    brakeT = 0,          -- 刹车时干扰龙的上门计时（1113）
}

-- ------------------------------------------------------------------ add
local function addObstacle(kind, x, y)
    local def = Data.obstacles[kind]
    if not def then return nil end
    local id = Host.entity.new(def.sprite, x, y, 0)
    if def.tint then Host.entity.setColor(id, def.tint) end
    local it = {
        type = "obstacle", kind = kind, class = def.class, low = def.low,
        x = x, y = y, radius = def.radius, depth = def.depth, id = id, dead = false,
    }
    if def.halfLength then
        local angle = def.rotZ * U.rad
        it.axisX, it.axisY = math.cos(angle), math.sin(angle)
        it.halfLength = def.halfLength
        it.halfX = math.abs(it.axisX) * it.halfLength
        it.halfY = math.abs(it.axisY) * it.halfLength
        Host.entity.setRot(id, 0, 0, def.rotZ)
    end
    if def.mist then
        it.mist = Host.entity.new("spores_0", x, y, -.1)
        Host.entity.setColor(it.mist, def.mist)
        if def.mistScaleX then Host.entity.setScale(it.mist, def.mistScaleX, def.mistScaleY, 1) end
        Host.entity.setOrder(it.mist, math.floor(-y * 8 + .5) + 1)
    end
    T.items[#T.items + 1] = it
    return it
end

local function addItem(sprKey, x, y, itemType)
    local def = Data.items[sprKey]
    local id = Host.entity.new(def.sprite, x, y, 0)
    local it = {
        type = itemType, kind = sprKey, class = sprKey,
        x = x, y = y, baseY = y, radius = def.radius, id = id,
        phase = math.random() * 6.28, dead = false,
    }
    T.items[#T.items + 1] = it
    return it
end

local function addTrackObject(kind, x, y)
    if Data.items[kind] then return addItem(kind, x, y, kind) end
    return addObstacle(kind, x, y)
end

function T.addEgg(x, y)
    if T.isBlocked(x, y) then return nil end
    -- Egg rows are planned after obstacles. Never lead a rider into a log or rock.
    for _, it in ipairs(T.items) do
        if not it.dead and it.class == "block" then
            local ix, iy = T.closestPoint(it, x, y)
            if U.dist2(ix, iy, x, y) < (it.radius + Config.player.radius) ^ 2 then return nil end
        end
    end
    return addItem("egg", x, y, "egg")
end

function T.addFruit(kind, x, y)
    if T.isBlocked(x, y) then return nil end
    return addItem(kind, x, y, "fruit")
end

function T.addLightning(x, y)
    if T.isBlocked(x, y) then return nil end
    return addItem("lightning", x, y, "lightning")
end

function T.addObstacle(kind, x, y)
    return addTrackObject(kind == "bush" and "turn_pickup" or kind, x, y)
end

-- The swap ring is larger than the physical contact area.
function T.addSleepDino(mountKey, x, y)
    local m = Data.mounts[mountKey]
    local id = Host.entity.new(m.sleep, x, y, 0)
    local scale = Config.dinoScale * Config.mount.groundScale * (m.visualScale or 1)
    Host.entity.setScale(id, scale, scale, 1)
    local height = m.artistPose and Host.entity.getSpriteHeight(id)
    local range = Config.mount.range * (height and height / Config.mount.referenceHeight or 1)
    -- Artist mounts pivot 40% above their tail. Place the marker past the head.
    local markerHeight = height and height * .60 + .18 or 1.1 * Config.dinoScale
    local markerX = x + .78 * scale
    local zid = Host.entity.new(Config.sprites.zzz, markerX, y + markerHeight, -.4)
    Host.entity.setOrder(zid, math.floor(-y * 8 + .5) + 1)
    -- 换乘范围圈（反馈1）：圈内按 K 就能换，玩家一眼看到可换位置
    local rid = Host.entity.new(Config.sprites.ring, x, y, -.15)
    local rd = range * 2
    Host.entity.setScale(rid, rd, rd, 1)
    -- Ground marker stays behind animals crossing its far edge.
    Host.entity.setOrder(rid, math.floor(-(y + range) * 8) - 1)
    local it = {
        type = "mount", range = range, markerHeight = markerHeight, markerX = markerX,
        kind = mountKey, class = "mount", mount = true,
        x = x, y = y, radius = .95, id = id, zzz = zid, ring = rid, dead = false,
    }
    T.items[#T.items + 1] = it
    -- 1113 反馈：睡觉龙可被弓箭射杀（防值同 1.2.6 物种）、会被暴龙吞掉
    it.target = Dino.addSleepTarget(it, m.def)
    return it
end

-- ------------------------------------------------------------------ spawning

local function removeItemAt(i)
    local it = T.items[i]
    if it.id and Host.entity.exists(it.id) then Host.entity.kill(it.id) end
    if it.zzz and Host.entity.exists(it.zzz) then Host.entity.kill(it.zzz) end
    if it.ring and Host.entity.exists(it.ring) then Host.entity.kill(it.ring) end
    if it.mist and Host.entity.exists(it.mist) then Host.entity.kill(it.mist) end
    table.remove(T.items, i)
end

-- Reserve the crown footprints for the landmark. The concave edges and
-- clearings between separate woods stay available to the track director.
local function insideGrove(field, x, y)
    for _, crown in ipairs(field.crowns) do
        local clearance = crown.radius + .65
        if U.dist2(x, y, crown.x, crown.hitY) <= clearance * clearance then return true end
    end
    return false
end

-- Painted wood shares the terrain's lifetime and has no Host.entity sprite.
function T.woodAt(x, y, radius)
    local deepest, depth = nil, 0
    for _, wood in pairs(World.wood) do
        local ix, iy = T.closestPoint(wood, x, y)
        local overlap = (wood.radius + radius) ^ 2 - U.dist2(ix, iy, x, y)
        if overlap > depth then deepest, depth = wood, overlap end
    end
    return deepest, depth
end

function T.isBlocked(x, y)
    if T.woodAt(x, y, Config.player.radius) then return true end
    for _, field in ipairs(T.fields) do
        if insideGrove(field, x, y) then return true end
    end
    for _, zone in ipairs(T.crossings) do
        if math.abs(x - zone.x) < S.crossingHalfWidth
            and y >= zone.y - S.crossingNear and y <= zone.y + S.crossingFar then return true end
    end
    return false
end

local function blocksFruitLane(it, x, y)
    return math.abs(it.x - x) < it.radius + (it.halfX or 0) + 1.4
        and math.abs((it.hitY or it.y) - y) < it.radius + (it.halfY or 0) + 4
end

function T.spawnGroveField(cx, y)
    local layout = U.choice(GF.layouts)
    local facing = U.chance(.5) and -1 or 1
    local stretch = .92 + math.random() * .16
    local field = { x = cx, y = y, crowns = {}, depth = 0 }
    for _, node in ipairs(layout) do
        local sprite, scale = node[3], node[4]
        local px, py = cx + facing * node[1] * stretch, y + node[2]
        local crown = {
            type = "obstacle", kind = sprite, class = "block", low = false,
            x = px, y = py, hitY = py + GF.hitOffset[sprite] * scale,
            radius = GF.radius * scale, scale = scale, dead = false, field = true,
        }
        field.crowns[#field.crowns + 1] = crown
        field.depth = math.max(field.depth, crown.hitY + crown.radius + .65 - y)
    end
    -- Validate the footprint before spawning any part of the grove.
    for _, crown in ipairs(field.crowns) do
        if T.woodAt(crown.x, crown.hitY, crown.radius) then return end
    end
    for _, zone in ipairs(T.crossings) do
        for _, crown in ipairs(field.crowns) do
            if math.abs(crown.x - zone.x) < S.crossingHalfWidth + crown.radius
                and crown.hitY > zone.y - S.crossingNear - crown.radius
                and crown.hitY < zone.y + S.crossingFar + crown.radius then return end
        end
    end
    for _, it in ipairs(T.items) do
        if it.type == "fruit" or it.guide then
            for _, crown in ipairs(field.crowns) do
                if blocksFruitLane(crown, it.x, it.y) then return end
            end
        end
    end
    for i = #T.items, 1, -1 do
        local it = T.items[i]
        if not it.field and it.type ~= "mount" and insideGrove(field, it.x, it.y) then
            removeItemAt(i)
        end
    end
    for _, crown in ipairs(field.crowns) do
        crown.id = Host.entity.new(crown.kind, crown.x, crown.y, 0)
        Host.entity.setScale(crown.id, crown.scale, crown.scale, 1)
        Host.entity.setFlip(crown.id, facing < 0, false)
        T.items[#T.items + 1] = crown
    end
    T.fields[#T.fields + 1] = field
    return field
end

local function eggNear(x, y)
    for i = 1, #T.items do
        local it = T.items[i]
        if it.type == "egg" and not it.dead then
            if U.dist2(it.x, it.y, x, y) < 7.5 then return true end
        end
    end
    return false
end

-- 1113 反馈：线形原来只有横向，补上"纵线"（顺着预测路线排，直跑连吃）；
-- 多边形补 圆形/菱形 两种阵列（3-4-3 团保留）
local function spawnEggRow(P, y)
    local cx = P:futureX(y)
    for _, it in ipairs(T.items) do
        if it.guide and math.abs(it.y - y) < 4 and math.abs(it.x - cx) < 6 then return end
    end
    local mode = U.pick({ { "line", 26 }, { "vert", 24 }, { "blob", 20 },
                          { "diamond", 16 }, { "circle", 14 } })
    if mode == "line" then
        local count = math.random(4, 6)
        local x0 = cx + (math.random() * 2 - 1) * 3.8
        local start = x0 - (count - 1) * 1.15 * .5
        for i = 1, count do
            T.addEgg(start + (i - 1) * 1.15, y)
        end
    elseif mode == "vert" then
        local count = math.random(5, 7)
        for i = 1, count do
            local yy = y + (i - 1) * 1.7
            T.addEgg(P:futureX(yy), yy)
        end
    elseif mode == "blob" then
        cx = cx + (math.random() * 2 - 1) * 1.5
        local rows = { { n = 4, dy = 1.2 }, { n = 5, dy = 0 }, { n = 4, dy = -1.2 } }
        for r = 1, #rows do
            local row = rows[r]
            for i = 1, row.n do
                T.addEgg(cx + (i - 1) * 1.15 - (row.n - 1) * .575, y + row.dy)
            end
        end
    elseif mode == "diamond" then
        local s = 1.35
        local pts = { { 0, 2 }, { -1, 1 }, { -2, 0 }, { -1, -1 },
                      { 0, -2 }, { 1, -1 }, { 2, 0 }, { 1, 1 } }
        for _, p in ipairs(pts) do
            T.addEgg(cx + p[1] * s, y + p[2] * s * .85)
        end
        T.addEgg(cx, y)   -- 菱形中心再补一枚
    else   -- circle：圆环十枚
        for i = 1, 10 do
            local ang = (i / 10) * U.tau
            T.addEgg(cx + math.cos(ang) * 2.1, y + math.sin(ang) * 1.7)
        end
        T.addEgg(cx, y)
    end
end

-- Reserve a straight approach and exit for fruit and marked gates.
local function laneBlocked(x, y)
    for _, wood in pairs(World.wood) do
        if blocksFruitLane(wood, x, y) then return true end
    end
    for _, it in ipairs(T.items) do
        if not it.dead and (it.class == "block" or it.mount) and blocksFruitLane(it, x, y) then return true end
    end
    return false
end

local function spawnFruitRow(cx, y)
    local x = cx + (math.random() * 2 - 1) * 3.5
    if laneBlocked(x, y) then return end
    if not T.addFruit(U.chance(.55) and "fruit_energy" or "fruit_life", x, y) then return end
    local side = U.chance(.5) and 1 or -1
    for _, node in ipairs(U.choice(Data.fruitLayouts)) do
        local ox, oy = x + side * node[2], y + node[3]
        if not T.isBlocked(ox, oy) then addObstacle(node[1], ox, oy) end
    end
end

local function addTuft(x, y, hiding)
    local tuft = addObstacle("grass_tuft", x, y)
    if hiding or U.chance(.5) then Host.entity.setSprite(tuft.id, "grass_broad") end
    local scale = hiding and S.grassShelterScale or .78 + math.random() * .43
    tuft.scale, tuft.hiding = scale, hiding
    Host.entity.setScale(tuft.id, scale, scale, 1)
    if hiding then Host.entity.setColor(tuft.id, "#DEEAA8") end
    Host.entity.setFlip(tuft.id, U.chance(.5), false)
    return tuft
end

local function spawnGrass(x, y)
    addTuft(x, y, U.chance(S.grassDinoChance))
    if not U.chance(S.grassClusterChance) then return end
    local angle = math.random() * U.tau
    for i = 1, math.random(2, 9) do
        -- Scatter around a single hiding spot, with more room on the outer ring.
        angle = angle + 2.4 + math.random() * .35
        local r = math.sqrt(i) * 1.34
        local ox, oy = x + math.cos(angle) * r, y + math.sin(angle) * r * .7
        if not T.isBlocked(ox, oy) and not eggNear(ox, oy) then addTuft(ox, oy) end
    end
end

function T.spawnGrassAmbush(x, y)
    if T.isBlocked(x, y) or eggNear(x, y) or World.onPond(x, y) then return end
    return addTuft(x, y, "dein")
end

local function spawnEnemyEvent(kind, P, y)
    if kind == "dein" and U.chance(.5) then
        local x = P:futureX(y) + (U.chance(.5) and 2.8 or -2.8)
        if T.spawnGrassAmbush(x, y) then return end
    end
    Dino.spawnEvent(kind, P, y)
end

function T.spawnSpringCrossing(x, y)
    -- Reserve the launch lane and landing area before placing either row.
    local function inCrossing(it)
        return math.abs(it.x - x) < S.crossingHalfWidth + it.radius + (it.halfX or 0)
            and (it.hitY or it.y) > y - S.crossingNear - it.radius - (it.halfY or 0)
            and (it.hitY or it.y) < y + S.crossingFar + it.radius + (it.halfY or 0)
    end
    for _, wood in pairs(World.wood) do
        if inCrossing(wood) then return end
    end
    for _, it in ipairs(T.items) do
        if not it.dead and inCrossing(it) then return end
    end
    for _, dx in ipairs({ -8, -4, 0, 4, 8 }) do
        for _, dy in ipairs({ -1, 1.8, 3.5, 5 }) do
            if T.isBlocked(x + dx, y + dy) or World.onPond(x + dx, y + dy) then return end
        end
    end
    local zone = { x = x, y = y }
    T.crossings[#T.crossings + 1] = zone
    for i = -1, 1 do addObstacle("spring", x + i * 2.4, y) end
    for i = -2, 2 do
        local stagger = i % 2 * .24
        local near = addObstacle("log_h", x + i * 3.48, y + 1.8 + stagger)
        local far = addObstacle("log_h", x + i * 3.48 + .42, y + 3.5 - stagger)
        Host.entity.setFlip(near.id, i % 2 == 0, false)
        Host.entity.setFlip(far.id, i % 2 ~= 0, false)
    end
    addObstacle("rock_pair", x - 5.8, y + 2.7)
    addObstacle("rock_pair", x + 5.8, y + 2.7)
    return zone
end

local function spawnRocks(kind, x, y)
    local rock = addObstacle(kind, x, y)
    Host.entity.setFlip(rock.id, U.chance(.5), false)
    if not U.chance(S.rockClusterChance) then return end
    local angle = math.random() * U.tau
    for i = 1, math.random(1, 2) do
        local ox, oy = x + math.cos(angle) * 1.1, y + math.sin(angle) * .86
        if not T.isBlocked(ox, oy) and not eggNear(ox, oy) then
            local small = addObstacle("rock_small", ox, oy)
            local scale = .69 + math.random() * .3
            Host.entity.setScale(small.id, scale, scale, 1)
            small.radius = small.radius * scale
        end
        angle = angle + 1.6 + math.random()
    end
end

local function spawnGate(cx, y)
    local layout = U.choice(Data.gateLayouts)
    local side = U.chance(.5) and -1 or 1
    local lane = cx + side * layout.lane
    if laneBlocked(lane, y) then return end
    for i = -1, 1 do
        if T.isBlocked(lane, y + i * 1.65) then return end
    end
    for _, node in ipairs(layout) do
        local x, oy = cx + side * node[2], y + node[3]
        if T.isBlocked(x, oy) or eggNear(x, oy) then return end
    end
    for _, node in ipairs(layout) do
        local kind = node[1]
        if side < 0 then
            if kind == "log_up" then kind = "log_down"
            elseif kind == "log_down" then kind = "log_up" end
        end
        addObstacle(kind, cx + side * node[2], y + node[3])
    end
    for i = -1, 1 do
        local egg = T.addEgg(lane, y + i * 1.65)
        if egg then egg.guide = true end
    end
    return true
end

local function spawnObstacleRow(P, y, difficulty, spacing)
    local cx = P:futureX(y)
    -- 睡觉的恐龙：换乘点（也当阻拦物处理）
    local due = y - T.lastMountY >= S.mountGapLimit
    if due or U.chance(S.sleepChance * spacing) then
        local key = U.pick(Data.mountWeights)
        local sx = cx + (math.random() * 2 - 1) * 3.5
        if due then
            -- Keep the guaranteed swap near the predicted route, outside tree crowns.
            for _, offset in ipairs({ 2.5, -2.5, 0, 4, -4 }) do
                if not T.isBlocked(cx + offset, y) then
                    sx = cx + offset
                    break
                end
            end
        end
        if not T.isBlocked(sx, y) then
            T.addSleepDino(key, sx, y)
            T.lastMountY = y
        end
        return
    end
    if U.chance(S.fruitChance) then
        spawnFruitRow(cx, y)
        return
    end
    if y >= S.crossingStart and U.chance(S.crossingChance) and T.spawnSpringCrossing(cx, y) then
        return S.landingGap
    end
    if difficulty > 0 and U.chance(S.lateGateChance * difficulty) and spawnGate(cx, y) then return end
    local count = math.random(2, U.chance(.45) and 4 or 3)
    for i = 1, count do
        local lightning = U.chance(S.lightningChance)
        local kind = lightning and "lightning" or U.pick(Data.obstacleWeights)
        local obstacle = Data.obstacles[kind]
        local spread = lightning and 5 or (obstacle and obstacle.class == "block" and 6.5 or 10)
        local x = cx + (math.random() * 2 - 1) * spread
        local oy = y + (i - 1) * .9
        if not T.isBlocked(x, oy) and not eggNear(x, oy) then
            if kind == "grass_tuft" then spawnGrass(x, oy)
            elseif kind == "rock" or kind == "rock_small" or kind == "rock_pair" then spawnRocks(kind, x, oy)
            elseif kind ~= "mushroom" or (not T.isBlocked(x, oy - obstacle.depth)
                and not T.isBlocked(x, oy + obstacle.depth)
                and not T.isBlocked(x - obstacle.radius, oy) and not T.isBlocked(x + obstacle.radius, oy)) then
                addTrackObject(kind, x, oy)
            end
        end
    end
end

function T.clear()
    for i = 1, #T.items do
        local it = T.items[i]
        if Host.entity.exists(it.id) then Host.entity.kill(it.id) end
        if it.mist then Host.entity.kill(it.mist) end
        if it.zzz and Host.entity.exists(it.zzz) then Host.entity.kill(it.zzz) end
        if it.ring and Host.entity.exists(it.ring) then Host.entity.kill(it.ring) end
    end
    T.items = {}
    T.fields = {}
    T.crossings = {}
end

function T.reset(P)
    T.clear()
    T.eggSoundT = 0
    T.nextObstacle = P.y + S.safeStart
    T.nextEgg = P.y + 4.5
    T.nextEnemy = P.y + S.safeStart + 14
    T.nextChase = P.distance + Config.trex.firstAt
    T.nextGrove = P.y + GF.firstAt
    T.brakeT = S.brakeEventGap[1]
    for i = 1, 3 do T.addEgg(P.x - 1.2 + (i - 1) * 1.2, P.y + 5.5) end
    T.addLightning(P.x, P.y + S.safeStart - 3)
    -- 开局默认骑乘似鸟龙在 UI 上说明；路上先给一只睡觉的三角龙当教学换乘点
    T.lastMountY = P.y + S.safeStart + 6
    T.addSleepDino("trike", P.x + 3.2, T.lastMountY)
end

-- ------------------------------------------------------------------ collisions
local function isTreeBlock(it)
    return it.field or it.kind == "tree"
end

function T.closestPoint(it, x, y)
    local cx, cy = it.x, it.hitY or it.y
    if it.halfLength then
        local along = (x - cx) * it.axisX + (y - cy) * it.axisY
        along = U.clamp(along, -it.halfLength, it.halfLength)
        cx, cy = cx + along * it.axisX, cy + along * it.axisY
    end
    return cx, cy
end

local function hitObstacle(it, P)
    if it.class == "block" then
        -- 滞空/飞行期间无视一切障碍：既不受伤，也不能被碰撞圈推回去，
        -- 否则翼龙技能会被小树林的大片碰撞圈挡住。
        if P.airborneT > 0 or P.flyT > 0 then return end
        if P.chargeT > 0 then
            -- 三角龙/甲龙技能：撞飞普通阻拦型障碍。
            -- 树、小树林和画在湿地上的木头不会消失，冲锋可以穿过。
            if isTreeBlock(it) or it.terrain then return end
            it.dead = true
            local x, y = T.closestPoint(it, P.chargeX or P.x, P.chargeY or P.y)
            fx.event(it.halfLength and "splinter" or "crush", x, y, 1)
            fx.shake(.17, .13)
            fx.sound(Config.juice.hurtSound, .4)
            return
        end
        local res = P:hurt(false)
        if res == "died" then return end
        if res == "hurt" then
            fx.sound(Config.juice.hurtSound, .8)
            fx.event("impact", it.x, it.y, 1)
            fx.shake(Config.juice.hurtShake, .25)
        end
        -- 树/小树林：不硬推出去，也不停跑。扣完这一下后保持无敌 + 减速，
        -- 玩家自己（或自动）慢慢走出树冠，离开后恢复速度。
        if isTreeBlock(it) and P.airborneT <= 0 and P.flyT <= 0 then
            P.stunned = false
            P.blockT = Config.run.treeHold
            P:extendInvuln(Config.run.treeInvuln)
            return
        end
        -- 其他阻拦型障碍不消失，但把玩家沿法线推出，避免卡在碰撞体里
        local ix, iy = T.closestPoint(it, P.x, P.y)
        local d = U.dist(P.x, P.y, ix, iy)
        local rr = it.radius + P.radius
        if d < rr then
            local k = (rr - d) / math.max(d, .001)
            P.x = P.x + (P.x - ix) * k
            P.y = P.y + (P.y - iy) * k
            P:extendInvuln(Config.run.postHit)
        end
    end
end

-- ------------------------------------------------------------------ update
function T.update(dt, P)
    T.eggSoundT = math.max(0, T.eggSoundT - dt)
    local difficulty = P.difficulty()
    local ahead = P.y + S.ahead
    while T.nextGrove < ahead do
        local cx = P:futureX(T.nextGrove)
            + (math.random() * 2 - 1) * GF.offset
        T.spawnGroveField(cx, T.nextGrove)
        T.nextGrove = T.nextGrove + GF.gapMin
            + math.random() * (GF.gapMax - GF.gapMin)
    end
    while T.nextObstacle < ahead do
        local lo = U.lerp(S.obstacleGapMin, S.lateGapMin, difficulty)
        local hi = U.lerp(S.obstacleGapMax, S.lateGapMax, difficulty)
        local spacing = (lo + hi) / (S.obstacleGapMin + S.obstacleGapMax)
        local clearance = spawnObstacleRow(P, T.nextObstacle, difficulty, spacing)
        T.nextObstacle = T.nextObstacle + math.max(clearance or 0, U.lerp(lo, hi, math.random()))
    end
    while T.nextEgg < ahead do
        spawnEggRow(P, T.nextEgg)
        T.nextEgg = T.nextEgg + S.eggGapMin + math.random() * (S.eggGapMax - S.eggGapMin)
    end
    -- 干扰恐龙事件（1.2.6）
    while T.nextEnemy < ahead do
        local ex = P:futureX(T.nextEnemy)
        if U.chance(U.lerp(S.enemyChance, S.lateEnemyChance, difficulty)) and not T.isBlocked(ex, T.nextEnemy) then
            spawnEnemyEvent(U.pick(Data.enemyWeights), P, T.nextEnemy)
        end
        T.nextEnemy = T.nextEnemy + 11 + math.random() * 9
    end

    local chase = Config.trex
    if P.alive and P.distance >= T.nextChase and Dino.spawnEvent("trex", P, P.y) then
        local gap = U.lerp(chase.gapMax - chase.gapRange, chase.gapMin, difficulty)
        T.nextChase = P.distance + gap + math.random() * chase.gapRange
    end

    -- 1113 反馈：刹车停住不等于安全区，干扰龙照样上门来找（可射可躲）
    local g = S.brakeEventGap
    if P.braking and P.alive then
        T.brakeT = T.brakeT - dt
        if T.brakeT <= 0 then
            T.brakeT = g[1] + math.random() * (g[2] - g[1])
            local by = P.y + 5 + math.random() * 7
            if not T.isBlocked(P:futureX(by), by) then
                spawnEnemyEvent(U.pick(Data.enemyWeights), P, by)
            end
        end
    else
        T.brakeT = g[1] + math.random() * (g[2] - g[1])
    end

    local now = Host.time()
    local cull = P.y - Config.world.cullBack
    for i = #T.fields, 1, -1 do
        local f = T.fields[i]
        if f.y + f.depth < cull then table.remove(T.fields, i) end
    end
    local cullX = Config.world.cullX
    for j = #T.crossings, 1, -1 do
        local zone = T.crossings[j]
        if zone.y + S.crossingFar < cull or math.abs(zone.x - P.x) > cullX then table.remove(T.crossings, j) end
    end
    local i = 1
    local deepest, deepestOver = T.woodAt(P.x, P.y, P.radius)
    local treeOverlap = false
    local canCollect = P.alive and P.flyT <= 0
    while i <= #T.items do
        local it = T.items[i]
        local remove = it.dead or it.y < cull or it.y > P.y + S.ahead + 30
            or math.abs(it.x - P.x) > cullX
            or not Host.entity.exists(it.id)

        if not remove then
            if it.mist then
                local frame = math.floor(now * 14 + it.x * 3 + it.y) % 24
                if frame ~= it.mistFrame then
                    it.mistFrame = frame
                    Host.entity.setSprite(it.mist, "spores_" .. frame)
                end
            end
            local ix, iy = T.closestPoint(it, P.x, P.y)
            local dist2 = U.dist2(P.x, P.y, ix, iy)
            -- Breakable props meet the charging horns before they reach the saddle.
            if P.chargeX and it.class == "block" and not isTreeBlock(it) then
                local hx, hy = T.closestPoint(it, P.chargeX, P.chargeY)
                dist2 = math.min(dist2, U.dist2(P.chargeX, P.chargeY, hx, hy))
            end
            local overlap = dist2 < (P.radius + it.radius) ^ 2
            if it.depth then
                overlap = ((P.x - ix) / (it.radius + P.radius)) ^ 2
                    + ((P.y - iy) / (it.depth + P.radius)) ^ 2 < 1
            end
            if it.hiding then
                if canCollect and P.airborneT <= 0 and dist2 < S.grassTrigger ^ 2 then
                    it.warningT = it.warningT or 0
                end
                if it.warningT then
                    it.warningT = it.warningT + dt
                    Host.entity.setRot(it.id, 0, 0, 8 * math.sin(it.warningT * 37))
                    if it.warningT >= S.grassWarning then
                        Host.entity.setRot(it.id, 0, 0, 0)
                        if canCollect and dist2 > S.grassMinDistance ^ 2 then
                            Dino.flushGrass(it.x, it.y, P, it.hiding == "dein" and "dein" or nil)
                        end
                        it.hiding, it.warningT = nil, nil
                    end
                end
            end
            if overlap and isTreeBlock(it) then treeOverlap = true end
            if it.type == "mount" and it.zzz and Host.entity.exists(it.zzz) then
                local frame = math.floor((now + it.y * .13) * 10) % 18
                if it.sleepFrame ~= frame then
                    it.sleepFrame = frame
                    Host.entity.setSprite(it.zzz, "zzz_" .. frame)
                end
            end
            if it.type == "mount" and it.ring and Host.entity.exists(it.ring) then
                local k = it.range * 2 * (1 + .008 * math.sin(now * 2.2 + it.y))
                Host.entity.setScale(it.ring, k, k, 1)
            end
            if it.baseY then
                local dy = it.baseY + math.sin(now * 2.6 + it.phase) * .12
                it.y = dy
                Host.entity.setPos(it.id, it.x, dy, 0)
            end
            if it.class == "turn" or it.class == "confuse" or it.class == "jump" then
                -- Latch proximity even while airborne so braking on a spring
                -- cannot launch the rider again on landing.
                if overlap and not it.touching and canCollect and P.airborneT <= 0 then
                    if it.class == "turn" then
                        P:forceTurn()
                        fx.sound("tick", .5)
                    elseif P:applyEffect(it.class) then
                        fx.sound(it.class == "jump" and "jump" or "tick", .5)
                    end
                end
                it.touching = overlap
            elseif overlap then
                if it.type == "egg" and canCollect then
                    it.dead = true
                    remove = true
                    P:collectEgg()
                    if T.eggSoundT <= 0 then
                        fx.sound(Config.juice.eggSound, .52)
                        T.eggSoundT = Config.juice.eggSoundGap
                    end
                    fx.event("sparkle", it.x, it.baseY, .8)
                    fx.shake(Config.juice.eggShake, .15)
                elseif it.type == "lightning" and canCollect then
                    it.dead = true
                    remove = true
                    P:collectLightning()
                    fx.sound(Config.juice.lightningSound, .72)
                    fx.event("boost", P.x, P.y, 1.1)
                elseif it.type == "fruit" and canCollect then
                    it.dead = true
                    remove = true
                    fx.sound(Config.juice.fruitSound, .72)
                    if it.kind == "fruit_life" then
                        P:heal()
                        fx.event("sparkle", it.x, it.y, 1.1)
                    else
                        fx.event("boost", it.x, it.y, 1)
                    end
                    if T.onPickup then T.onPickup(it.kind) end
                elseif it.type == "obstacle" and it.class ~= "grass" then
                    -- Only resolve the deepest solid contact.
                    local rr = P.radius + it.radius
                    local over = rr * rr - dist2
                    if over > deepestOver then
                        deepest, deepestOver = it, over
                    end
                end
            end
        end

        if remove then
            Host.entity.kill(it.id)
            if it.mist then Host.entity.kill(it.mist) end
            if it.zzz and Host.entity.exists(it.zzz) then Host.entity.kill(it.zzz) end
            if it.ring and Host.entity.exists(it.ring) then Host.entity.kill(it.ring) end
            table.remove(T.items, i)
        else
            i = i + 1
        end
    end
    if deepest and P.alive then
        hitObstacle(deepest, P)
        if deepest.dead then
            if Host.entity.exists(deepest.id) then Host.entity.kill(deepest.id) end
            -- 按对象本身删除：循环里可能已经删过其他 item，索引会变
            for k = #T.items, 1, -1 do
                if T.items[k] == deepest then table.remove(T.items, k); break end
            end
        end
    end
    -- 还在树/小树林里：保持无敌 + 减速，直到真正走出去
    if treeOverlap and P.alive and P.airborneT <= 0 and P.flyT <= 0
        and P.chargeT <= 0 then
        P.blockT = Config.run.treeHold
        P.invulnT = math.max(P.invulnT, Config.run.treeInvuln)
    end
    Dino.update(dt, P, T)
end

function T.findMountsNear(x, y, r)
    local out = {}
    for i = 1, #T.items do
        local it = T.items[i]
        if it.type == "mount" and not it.dead and U.dist2(it.x, it.y, x, y) < (r or it.range) ^ 2 then
            out[#out + 1] = it
        end
    end
    return out
end

function T.removeMount(it)
    it.dead = true
end

return T
