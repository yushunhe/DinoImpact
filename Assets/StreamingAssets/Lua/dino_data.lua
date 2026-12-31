-- DINO IMPACT - static entity tables from the design doc (1.2.4 ~ 1.2.7).
-- Behaviour parameters live here, timing/tuning lives in dino_config.lua.
local Config = require("dino_config")
local D = {}

-- ---------------------------------------------------------------- obstacles
-- class: block   阻拦型（撞掉 1 心）
--        confuse / turn / jump / grass  地面效果
-- low:  "矮，可被跳过" — only meaningful while airborne (jump pad / skills),
--       which ignores everything anyway; kept for future jump input.

-- 半径按贴图主体取内圈。横、竖倒木用线段加两端圆帽。
D.obstacles = {
    rock_small  = { sprite = "rock_small", radius = .36, class = "block", low = true },
    rock        = { sprite = "rock", radius = .58, class = "block", low = false },
    rock_pair   = { sprite = "rock_pair", radius = .55, class = "block", low = false },
    log_h       = { sprite = "log", radius = .34, halfLength = 1.47, class = "block", low = true, rotZ = 0 },
    log_v       = { sprite = "log", radius = .34, halfLength = 1.47, class = "block", low = false, rotZ = 90 },
    log_up      = { sprite = "log", radius = .34, halfLength = 1.47, class = "block", low = true, rotZ = 45 },
    log_down    = { sprite = "log", radius = .34, halfLength = 1.47, class = "block", low = true, rotZ = -45 },
    tree        = { sprite = "tree",        radius = 1.4, class = "block", low = false },
    grass_tuft  = { sprite = "grass_tuft",  radius = .55, class = "grass", low = true, tint = "#AFDAAA" },
    mushroom    = { sprite = "mushroom",    radius = 3.9, depth = 1.5, class = "confuse", low = true,
        mist = "#F8A7C9CE", mistScaleX = 2.65, mistScaleY = 1.35 },
    turn_pickup = { sprite = "turn_pickup", radius = .96, class = "turn", low = true, mist = "#A3DAF5CE" },
    spring      = { sprite = "spring",      radius = .88, class = "jump", low = true },
}

-- tools/art/make_floodplain.py 的 384×384 原图坐标。只取倒木主干和树桩根部，避开倒影。
D.floodplainWood = {
    [0] = { x = 84, y = 252, endX = 162, endY = 232, radius = 7 },
    [2] = { x = 139, y = 94, radius = 14 },
    [3] = { x = 251, y = 121, radius = 18 },
}

D.grassDinos = { "comps", "trike", "ankylo", "para" }

-- Offsets from each fruit. Even the narrowest gate has a straight exit.
D.fruitLayouts = {
    { { "rock_small", 3.2, 0 } },
    { { "rock", -2.5, -1 }, { "log_v", 2.4, 1 } },
    { { "log_v", -1.65, -1.6 }, { "rock", 1.8, -.7 },
      { "rock", -1.8, 1.1 }, { "log_v", 1.65, 1.9 } },
}

-- Mirrored late-run gates. The opening sits just off the predicted line.
D.gateLayouts = {
    { lane = 2.65, { "log_h", -.8, 0 }, { "rock_pair", 5.1, .6 }, { "rock", -4.8, 1.3 } },
    { lane = 2.4, { "rock_pair", 0, -.7 }, { "log_up", 5.5, .4 }, { "log_down", -3.6, 1.3 } },
}

-- weighted pick for ordinary obstacle rows (1.2.5)
D.obstacleWeights = {
    { "rock_small", 14 }, { "rock", 12 }, { "rock_pair", 6 },
    { "log_h", 6 }, { "log_v", 7 }, { "log_up", 8 }, { "log_down", 8 },
    { "grass_tuft", 12 },
    { "turn_pickup", 12 }, { "mushroom", 7 },
}

-- ---------------------------------------------------------------- items
D.items = {
    egg           = { sprite = "egg",           radius = .55 },
    fruit_energy  = { sprite = "fruit_energy",  radius = .6 },
    fruit_life    = { sprite = "fruit_life",    radius = .6 },
    lightning     = { sprite = "lightning",     radius = Config.lightning.radius },
}

-- ---------------------------------------------------------------- enemies
-- def: arrows needed (0 = cannot be shot).  contact: how it hurts the player.
-- The two original poses sit half a cycle apart. Some enemy sprites use
-- the bare species name for their first pose.
local function eightPoses(prefix, frameTime, first)
    return {
        frameTime = frameTime,
        first or prefix .. "0", prefix .. "0a", prefix .. "0b", prefix .. "0c",
        prefix .. "1", prefix .. "1a", prefix .. "1b", prefix .. "1c",
    }
end

local compsRun = eightPoses("mount_comps_run", Config.player.compsFrameTime)
compsRun.cadenceMax = Config.player.compsCadenceMax
local trikeRun = eightPoses("mount_trike_run", Config.player.trikeFrameTime)
local ankyloRun = eightPoses("mount_ankylo_run", Config.player.ankyloFrameTime)
local trexChase = eightPoses("enemy_trex_run", Config.player.trexChaseFrameTime, "enemy_trex")
local trexRun = eightPoses("mount_trex_run", Config.player.trexFrameTime)
local paraRun = eightPoses("mount_para_run", Config.player.paraFrameTime)
-- Each bend has the entire running cycle, so a turn never resets a footfall.
local paraTurns = { [-1] = {}, [1] = {} }
for side, direction in pairs({ [-1] = "left", [1] = "right" }) do
    for i, stage in ipairs({ "reach", "bank", "follow", "settle" }) do
        paraTurns[side][i] = eightPoses("mount_para_turn_" .. direction .. "_" .. stage)
    end
end
local paraBabyRun = eightPoses("enemy_para_baby_run", Config.player.chickFrameTime, "enemy_para_baby")
local deinRun = eightPoses("mount_dein_run", Config.player.deinFrameTime)
local deinJump = eightPoses("mount_dein_jump")
local deinFire = { "mount_dein_fire0", "mount_dein_fire1" }
local pterFlight = eightPoses("mount_pter_fly", Config.player.wingFrameTime)

-- Left-facing foot ellipses {x, y, rx, ry} relative to the torso, Y up.
-- The advancing foot swings out while the other stays closer to the body.
local frontA = { {-120, 145, 52, 35}, {-212, -145, 66, 41} }
local frontB = { {-212, 145, 66, 41}, {-120, -145, 52, 35} }
local hindA = { {228, 155, 54, 35}, {96, -165, 62, 33} }
local hindB = { {96, 165, 62, 33}, {228, -155, 54, 35} }
local frontStep = {
    { {-138, 153, 52, 35}, {-194, -142, 66, 41} },
    { {-166, 157, 52, 35}, {-166, -141, 66, 41} },
    { {-194, 153, 66, 41}, {-138, -142, 52, 35} },
}
local hindStep = {
    { {202, 165, 54, 35}, {122, -160, 62, 33} },
    { {162, 172, 54, 35}, {162, -156, 62, 33} },
    { {122, 171, 62, 33}, {202, -154, 54, 35} },
}
local sauropodWalk = {}
local function addPose(name, front, hind)
    sauropodWalk[#sauropodWalk + 1] = {
        sprite = "enemy_sauropod_walk" .. name,
        feet = { front[1], front[2], hind[1], hind[2] },
    }
end
local function oppositeStep(pair)
    local a, b = pair[1], pair[2]
    return { {b[1], -b[2], b[3], b[4]}, {a[1], -a[2], a[3], a[4]} }
end
local suffixes = { "a", "b", "c" }
addPose("1", frontA, hindA)
for i, suffix in ipairs(suffixes) do addPose("1" .. suffix, frontA, hindStep[i]) end
addPose("2", frontA, hindB)
for i, suffix in ipairs(suffixes) do addPose("2" .. suffix, frontStep[i], hindB) end
addPose("4", frontB, hindB)
for i, suffix in ipairs(suffixes) do addPose("4" .. suffix, frontB, oppositeStep(hindStep[i])) end
addPose("3", frontB, hindA)
for i, suffix in ipairs(suffixes) do addPose("3" .. suffix, oppositeStep(frontStep[i]), hindA) end

D.enemies = {
    comps = {
        label = "ORNITHOMIMUS", sprite = compsRun[1], run = compsRun, radius = .55, def = 1,
        contact = "hit",
        patterns = { "strafe", "wall" },
    },
    trike = {
        -- 1113 反馈：体型更大、速度放慢、路径偏纵（少跟人），成群同似鸟龙
        label = "TRICERATOPS", sprite = trikeRun[1], run = trikeRun, radius = 1.15, def = 2,
        contact = "hit",
        patterns = { "charge", "wall" },
    },
    trex = {
        label = "T-REX", sprite = trexChase[1], run = trexChase, radius = 1.3, def = 0,
        fall = { "enemy_trex_fall0", "enemy_trex_fall1", "enemy_trex_fall2" },
        visualScale = Config.trex.visualScale,
        contact = "lethal",
        dwell = 12,        -- runs straight ahead after this many seconds
        rampTime = 5.5,    -- 1113 反馈：加速过程拉长，配合大视野给反应时间
    },
    para = {
        label = "PARASAUROLOPHUS", sprite = paraRun[1], run = paraRun, radius = 1.1, def = 2,
        visualScale = Config.mount.paraAdultScale * Config.mount.groundScale,
        contact = "hit",
        babies = { sprite = paraBabyRun[1], run = paraBabyRun, radius = .65, def = 1 },
    },
    ankylo = {
        label = "ANKYLOSAURUS", sprite = ankyloRun[1], run = ankyloRun, radius = .85, def = 3,
        contact = "hit",
        lead = { 6, 9 },   -- 1113 反馈：超车后保持更远距离，别贴脸
    },
    dein = {
        label = "DEINONYCHUS", sprite = deinRun[1], run = deinRun, fire = deinFire,
        radius = .65, def = 1,
        contact = "hit",
    },
    sauropod = {
        label = "SAUROPOD", sprite = sauropodWalk[1].sprite, walk = sauropodWalk,
        ppu = 48, radius = 0, def = 0,
        headX = -972, tailX = 1187, bodyHalfHeight = 135,
        contact = "lethal",
        crosses = true,
    },
    ptero = {
        label = "PTERANODON", sprite = pterFlight[1], run = pterFlight, radius = .5, def = 0,
        contact = "hit",   -- the poop hurts, the bird itself flies overhead
        crosses = true,
    },
}

-- one spawn entry per weighted enemy event (1.2.6)
D.enemyWeights = {
    { "comps", 24 }, { "trike", 20 }, { "dein", 16 }, { "ankylo", 12 },
    { "para", 16 }, { "sauropod", 12 }, { "ptero", 8 },
}

-- ---------------------------------------------------------------- mounts
-- 1.2.7 + 1113 反馈：睡觉恐龙可用 K 换乘、可被弓箭射杀（def 同 1.2.6 对应
-- 物种）、会被追逐暴龙一口吞掉。Space 发动技能；uses 由能量果实/换乘重置。
D.starters = { "comps", "trike", "ankylo", "dein", "trex", "pter", "para" }
-- 速度/耐力按四档取值（Config.mount.speedTiers / staminaTiers），同档数值相同。
local speedTiers, staminaTiers = Config.mount.speedTiers, Config.mount.staminaTiers

D.mounts = {
    comps = {
        label = "ORNITHOMIMUS", speedMul = speedTiers[1], staminaSeconds = staminaTiers[2],
        uses = 1, def = 1,
        skillName = "Quick Sprint",
        summary = "Run at %sx speed for %s seconds.\nAim for an open lane before\nyou hit the gas.",
        riderSeat = .54, artistPose = true,
        active = "boost",  passive = nil,
        -- Peak lateral travel as fractions of sprite height, relative to the saddle.
        bend = { neck = .085, tail = .075 },
        run = compsRun,
        idle = "mount_comps_run0", sleep = "mount_comps_sleep",
        boostMul = 2.2, boostDur = 2.5,     -- 1113：持续加长（配特效见 player）
    },
    trike = {
        label = "TRICERATOPS", speedMul = speedTiers[3], staminaSeconds = staminaTiers[1],
        uses = 2, def = 2,
        skillName = "Horn Dash",
        summary = "Dash at %sx speed for %s seconds.\nSmash rocks and logs with your horns\nand pass straight through trees.",
        riderSeat = .30, artistPose = true,
        -- 加速冲刺沿用冲锋机制（撞碎岩石/木头、撞飞可击杀敌龙、免非致死伤害），
        -- 但比似鸟龙加速（2.2x）慢，比原冲锋（1.225x）快。
        active = "dash", passive = nil,
        chargeHead = 1.55,
        bend = { neck = .048, tail = .055 },
        run = trikeRun,
        idle = "mount_trike_run0", sleep = "mount_trike_sleep",
        chargeMul = 1.7, chargeDur = 3.5,
    },
    ankylo = {
        label = "ANKYLOSAURUS", speedMul = speedTiers[3], staminaSeconds = staminaTiers[1],
        uses = 1, def = 3,
        skillName = "Armored Guard",
        summary = "Brace for %s seconds. Slow down\nand shrug off ordinary hits.\nTail swats T-Rex and feathers.",
        riderSeat = .59, artistPose = true,
        -- 主动：减速无敌（不撞碎任何东西）。被动：甩尾拍飞追逐暴龙、弹开驰龙羽毛。
        active = "guard", passive = "tailguard",
        bend = { neck = .036, tail = .095 },
        run = ankyloRun,
        idle = "mount_ankylo_run0", sleep = "mount_ankylo_sleep",
        guardDur = 3.5,
    },
    trex = {
        label = "T-REX HATCHLING", speedMul = speedTiers[2], staminaSeconds = staminaTiers[3],
        uses = 5, def = 3,
        skillName = "Predator Leap",
        summary = "Leap over danger for %s seconds.\nYour hatchling also eats nearby\nprey automatically.",
        riderSeat = .27, artistPose = true,
        active = "jump", passive = "devour",
        bend = { neck = .06, tail = .085 },
        run = trexRun, jump = eightPoses("mount_trex_jump"),
        idle = "mount_trex_run0", sleep = "mount_trex_sleep",
        jumpDur = .7, devourR = 1.7,
    },
    dein = {
        label = "DEINONYCHUS", speedMul = speedTiers[2], staminaSeconds = staminaTiers[3],
        uses = 5, def = 1,
        skillName = "Feather Leap",
        summary = "Leap over danger for %s seconds.\nPress J to fire three feathers\nin a fan instead of one arrow.",
        riderSeat = .70, artistPose = true,
        active = "jump", featherShot = true,
        bend = { neck = .08, tail = .115 },
        run = deinRun, fire = deinFire,
        jump = deinJump,
        idle = "mount_dein_run0", sleep = "mount_dein_sleep",
        jumpDur = .7,
    },
    para = {
        label = "PARASAUROLOPHUS", speedMul = speedTiers[3], staminaSeconds = staminaTiers[2],
        uses = 2, def = 2,
        skillName = "Family Guard",
        summary = "Each hatchling takes one hit\nfor you. You still stop on impact.\nSteer to start running again.",
        riderSeat = .40, artistPose = true, visualScale = Config.mount.paraAdultScale,
        active = nil, passive = "shield",
        run = paraRun, turns = paraTurns,
        idle = paraRun[1], sleep = "mount_para_sleep",
    },
    pter = {
        label = "PTERANODON", speedMul = speedTiers[4], staminaSeconds = staminaTiers[4],
        uses = 1, def = 1,
        skillName = "Take Flight",
        summary = "Fly over ground hazards for\n%s seconds. Line up a clear path\nbefore you land.",
        riderSeat = .32, artistPose = true,
        active = "fly", passive = nil,
        bend = { neck = .075, tail = .015, wing = .13 },
        run = eightPoses("mount_pter_run", Config.player.pterFrameTime), fly = pterFlight,
        unfold = { "mount_pter_fly_open0", "mount_pter_fly_open1" },
        idle = "mount_pter_run0", sleep = "mount_pter_sleep",
        flyDur = 4.5,                         -- 1113：滞空加长
    },
}

D.mountWeights = { { "comps", 3 }, { "trike", 1 }, { "ankylo", 1 }, { "trex", 1 },
                   { "dein", 1 }, { "para", 1 }, { "pter", 1 } }

return D
