-- DINO IMPACT - hand-edited tuning table. Entity tables live in dino_data.lua.
-- All the "你来定" parameters from the design doc are collected here.
local C = {}

C.title = "DINO IMPACT"
C.subtitle = "JURASSIC RUN"

C.colors = {
    ink       = "#091008",
    panel     = "#101C0FEE",
    button    = "#1E321CF0",
    buttonHi  = "#F2C14E",
    accent    = "#F2C14E",
    accent2   = "#9BD65A",
    white     = "#F7F1D8",
    muted     = "#B9AE8C",
    red       = "#E05A47",
    gold      = "#F2C14E",
    darkText  = "#1A2412",
    grass     = "#3B692C",
    heart     = "#E05A47",
}

-- 1.2.1 heading: five discrete states. -2 左, -1 微左, 0 中, 1 微右, 2 右.
-- The angle is where the dinosaur keeps running; W snaps back to 0.
C.heading = {
    min = -2,
    max = 2,
    angleDeg = { [-2] = -48, [-1] = -20, [0] = 0, [1] = 20, [2] = 48 },
}

-- 1.2.2 run / life: auto-forward cruise, invuln after a hit.
C.run = {
    speed0     = 6.0,   -- base cruise speed (units/s)
    rampStart  = 60,    -- leave the opening pickups and first swap at base speed
    rampEnd    = 900,   -- distance where cruise and obstacle density plateau
    rampMax    = 1.50,
    speedLimit = 24,    -- hard limit even when combining sprint, lightning and launch
    hpStart    = 3,
    hpMax      = 5,
    invuln     = .9,    -- minimum invulnerability after losing a heart
    postHit    = 1.0,   -- 1113 反馈：碰撞判定结束后追加的无敌缓冲
    blinkRate  = .09,   -- sprite flicker period while invulnerable
    -- 撞进树/小树林：不进入停顿，无敌并降速，直到走出树冠
    treeSlow   = .35,   -- 在树上/树林里时的前进速度倍率
    treeHold   = .18,   -- 离开后仍保持减速的时间，防止边界抖动
    treeInvuln = .25,   -- 在树里每帧续的无敌时间
}

-- 1.2.3 archery: max 3 stored arrows, one refills every regen seconds.
C.arrow = {
    max   = 3,
    regen = 2.0,        -- 2 秒补一根（原 1.15 太慷慨）
    speed = 17,
    radius = .35,
    -- 射程无限（暂定）：不再有 life 时限，飞出世界存在范围的箭才消失
}

C.feather = {
    windup = .16, hold = .10, recovery = .14,
    riderWindup = .18, riderHold = .05, riderRecovery = .19,
    coilAt = .4, -- fraction of windup spent drawing the tail back
    counterTurn = 9, -- degrees opposite the swing
    tailRight = 116 / 64, tailUp = 16 / 64, -- release tip relative to the sprite pivot
    spreadDeg = 16,
    enemySpreadDeg = 12.6,
    enemySpeed = 6.5,
    enemyRadius = .4,
    enemyLife = 1.6,
}

-- 1.2.5 obstacle effect durations / multipliers (all "你来定" values).
C.effects = {
    pondMul   = .65,                    -- 只在池塘水面上减速
    turnStarDur = .5,
    confuseDur = 2.5,                   -- 蘑菇丛：A/D 对调
    jumpDur   = .8,                     -- 弹簧草：滞空时间（期间无视一切障碍）
    jumpPush  = 1.45,                   -- 跳板滞空期间的前进 burst 倍率
    reuseCd   = .9,                     -- 同一次效果不重复触发的冷却
}

C.lightning = { radius = .85, dur = 1.9, mul = 1.75 }

C.skills = { flySpeedMul = C.effects.jumpPush }
C.skills.chargeSpeedMul = 1 + (C.skills.flySpeedMul - 1) * .5   -- 冲锋的默认倍率（三角龙有单独的 chargeMul）
C.skills.guardSpeedMul = .5                                        -- 甲龙 guard：减速无敌

C.para = {
    strafeMul = .32,
    babyScale = 3,
    babyTriggerRadius = 5,
    babyChargeSpeed = 7,
}

-- Distance between adult chases and speed relative to normal cruise.
C.trex = {
    firstAt = 165, gapMin = 105, gapMax = 180, gapRange = 35,
    speedMin = .86, speedMax = 1.36, visualScale = 1.90,
    lateralGain = 2.2, lateralLimit = 4, steeringRate = 8, speedRate = 9,
    bodyTurnRate = 6, cadenceMax = 1.55,
    jawOffset = 126 / 96, -- running sprite pivot to bite centre, before scaling
    cameraPullback = 2.3, -- widen behind the player while keeping the forward view
    windupRange = 1.5, swingTime = .12, recoveryTime = .24,
    fallTime = .34, skidTime = .24, groundTime = .52, fadeTime = .28,
}

-- 拉屎翼龙：覆盖整个可视战场，但按行列错峰落下，不瞬间铺满。
C.ptero = {
    columns = 11,
    rows = 4,
    width = 38,
    startAhead = 4,
    rowGap = 3.8,
    columnStagger = .12,
    rowStagger = .85,
    shadowLead = .55,
    speed = 8,
    flockPairs = 4,
    flockBack = 2.5,
    flockSide = 2.55,
    dropScale = 1.45,
    radius = .36,
}

-- 蜥脚龙从前方横穿，每排独立选方向，玩家可从四个脚掌之间穿过。
C.sauropod = {
    speed = 1.8,
    frameTime = .55 / 4, -- four poses per footfall, 2.2 seconds per stride
    maxHerd = 3,
    rowGap = 16,
    staggerX = 5,
    minAhead = 19,
    compsChance = .35,
    underAlpha = .40,
    fadeDistance = 2,
}

C.camera = {
    size = 9.6,         -- 1113 反馈：视野放大 ~1.55 倍，给足判断时间
    yOffset = 3.6,
    followRate = 9,
    sizeLerp = 3.5,
    zoomRun = .6,
}

-- 光照（docs/lighting-plan.md 第 0/1 步）：全局时段色调。
-- tint 乘到所有精灵/地面上，lift 加到暗部，bg 是相机背景色。
-- 白天必须保持中性（tint=1, lift=0），让默认画面与改动前一致。
-- 色值为占位，待基线截图后调整。
C.light = {
    enabled = false,      -- 默认用贴图原色，开启后恢复日照、光晕和暗角
    zone = "day",         -- 启动时段
    transition = 2.0,     -- 时段切换的过渡秒数（0 = 瞬切）
    -- 局部光源（第 2 步）。maxLights 必须与 Surf/Sprite 里的数组长度一致（8）。
    maxLights = 8,
    pickRange = 30,       -- 只取离玩家这个距离内的发光道具（玩家光永远在）
    sources = {
        player = { radius = 6,   color = { 1, .86, .60 },  intensity = .52, flicker = .04 },
        fruit  = { radius = 3,   color = { .70, 1, .60 },  intensity = .7, flicker = .10 },
    },
    -- 光晕（第 3 步）：每盏光一个柔光圆盘，直径 = 半径 * scale，不透明度 = 强度 * alpha。
    halo = { alpha = .14, scale = 1.8 },
    -- 暗角（第 3 步）：屏幕边缘压暗的强度，0 关闭。
    vignette = .25,
    -- 接触阴影（第 3 步）：玩家脚下阴影随太阳方向偏移。sunDir 指向光来的方向的反方向。
    sunDir = { -.84, -.54 },   -- 阴影投向的方向（会自动归一化）
    clouds = { windX = .80, windY = .28, tileSize = 86, shafts = .085 },
    castLength = .94,       -- projected length per unit of canopy height
    timeZones = {
        dawn  = { sun = .82, tint = { 1.00, .86, .72 }, lift = { .10, .08, .14 }, bg = { .16, .14, .18 } },
        day   = { sun = 1, tint = { 1, 1, 1 },        lift = { 0, 0, 0 },       bg = { .09, .15, .08 } },
        dusk  = { sun = .72, tint = { 1.00, .74, .58 }, lift = { .14, .06, .10 }, bg = { .20, .10, .12 } },
        night = { sun = .05, tint = { .52, .60, .86 },  lift = { .08, .10, .18 }, bg = { .04, .05, .10 } },
    },
}

C.world = {
    decorRadius = 2,       -- 植物群落与地貌共用 18 单位的格子
    meadowCover = .82,     -- 有植株簇的草地格比例，其余整格留白
    companionPatch = .72,  -- 地块另一侧再长一小簇
    largePatchChance = .52,
    smallPatch = { count = 3, width = .38, depth = .26, scale = .57 },
    largePatch = { count = 6, width = .90, depth = .55, scale = .86 },
    cullX = 44,        -- sideways existence cull (relative to the player)
    cullBack = 20,     -- behind the player
    cullFore = 55,     -- unused (spawn-ahead limit), kept for clarity
}

-- 地貌（参考 Assets/Art/地貌.jpg）：底图永远是草地，蕨叶地/沼泽地按格子
-- 用确定性哈希盖上去。每格先掷"蕨叶地"，没中再掷"沼泽地"，都没中就是
-- 纯草地——所以大部分地方是草地，蕨叶地是小部分，沼泽地时不时出现。
-- 每块地的尺寸、长宽比、中心偏移都随机；再叠 1~2 块小"卫星地"拼出海星
-- 状边缘，避免一眼看出是矩形。
C.terrain = {
    cell      = 18,      -- 地貌判定格边长（世界单位）
    radius    = 2,       -- 玩家周围生成几圈地貌格
    fern      = { chance = .30, minFrac = .34, maxFrac = .78 },
    swamp     = { chance = .10, minFrac = .26, maxFrac = .58 },
    floodplain = {
        firstAt = 270,  -- 湿地入口按跑过的里程对齐到最近一行地块
        gapMin = 360, gapMax = 540, -- 两次入口之间的里程
        rows = 1,       -- 直行约 18 米
        patchSize = 24,
        bankGroups = 4,
        bankPatch = { count = 3, width = 1.1, depth = .68, scale = 1.15 },
        colonyScale = { .85, 1.22 },
    },
    aspectMin = .72,     -- 地块高/宽
    aspectMax = 1.30,
    jitter    = .14,     -- 中心在格内抖动（格边长的比例）
    satelliteChance = .55,          -- 再拼一块小地块的概率
    satelliteSize   = { .30, .60 }, -- 小地块相对主地块的尺寸
}

C.juice = {
    chargeFrameTime = .025, -- 16 帧角尖气流
    hoofGap = 1.05,        -- 两次扬尘之间的行进距离
    guardHitGap = .32,     -- 持续接触时限制甲片受击反馈
    hitStop = .14,
    shake = .42,
    shakeTime = .4,
    hurtStop = .1,      -- smaller freeze for losing one heart
    hurtShake = .22,
    eggShake = .05,
    eggSound = "egg",
    eggSoundGap = .065, -- one shell pop for simultaneous pickups
    fruitSound = "fruit",
    lightningSound = "lightning",
    hurtSound = "impact",
    shootSound = "bow",
    mountSound = "mount",
    skillSound = "roar",
}

-- spawn director
C.spawn = {
    safeStart = 16,
    obstacleGapMin = 14, obstacleGapMax = 21,
    lateGapMin = 10, lateGapMax = 14,
    lateGateChance = .65, -- replace some scattered rows with a marked gap
    landingGap = 16,     -- distance from a spring to the next obstacle row
    eggGapMin = 8,
    eggGapMax = 16,
    ahead = 30,            -- how far ahead rows are placed (~5 s of travel)
    anchorLimit = 36,      -- a row's anchor never sits further than this from
                           -- the player sideways (>= tan 48deg * ahead, so the
                           -- steepest heading still lands exactly on-path)
    eggValue = 25,
    killValue = 60,
    mountValue = 120,
    fruitChance = .20,
    grassDinoChance = .30,
    grassClusterChance = .45,
    rockClusterChance = .38,
    grassTrigger = 8,
    grassMinDistance = 2,
    grassShelterScale = 1.9,
    grassWarning = .38,
    grassRunX = 3.5, grassRunY = 1.2,
    crossingChance = .25,
    crossingStart = 24,
    crossingHalfWidth = 9.8,
    crossingNear = 2.4,
    crossingFar = 5,
    mountGapLimit = 60,    -- After this many forward units, reserve the next clear row for a mount.
    sleepChance = .34,     -- per opening row, scaled with spacing to preserve swaps per metre
    lightningChance = .18, -- chance per obstacle slot to place a lightning pickup
    enemyChance = .10, lateEnemyChance = .29, -- separate from obstacle rows
    brakeEventGap = { 7, 12 },  -- 刹车停住时，干扰龙仍会隔这段时间来找你
}

-- Grove layouts describe overlapping crowns from the near edge into the woods.
-- Each entry is { sideways offset, forward offset, sprite, scale }.
C.groveField = {
    firstAt = 60,
    gapMin = 90,
    gapMax = 150,
    offset = 5,
    radius = 2.65,
    hitOffset = { grove = 3.3, grove_2 = 3.1, grove_3 = 2.05, grove_4 = 2.65 },
    layouts = {
        { {0, 0, "grove_3", .80}, {-2.1, 1.9, "grove_4", .94},
          {.9, 3.6, "grove", 1.13}, {3.9, 5.1, "grove_2", 1.04}, {5.5, 7.8, "grove_4", .86} },
        { {0, 0, "grove_4", .85}, {2.7, 1.7, "grove_3", .88},
          {-1.7, 3.6, "grove_2", 1.06}, {1.6, 5.6, "grove", 1.15}, {-.4, 8.6, "grove_4", .90} },
        { {0, 0, "grove_3", .85}, {2.5, 2.1, "grove", 1.08},
          {-2.3, 2.7, "grove_4", .91}, {-4.2, 5.4, "grove_2", 1.10} },
    },
}

-- 换乘判定：睡觉恐龙可被射杀，撞到本体受伤；
-- 进入 range 即出绳索提示，按 K 就能换（不看朝向）。
C.mount = {
    -- 速度四档（快→慢）：T1 似鸟龙 / T2 驰龙、暴龙 / T3 鸭嘴龙、三角龙、甲龙 / T4 翼龙
    speedTiers   = { 1.08, 1.00, .92, .85 },
    -- 耐力四档（高→低）：T1 三角龙、甲龙 / T2 鸭嘴龙、似鸟龙 / T3 暴龙、驰龙 / T4 翼龙
    staminaTiers = { 40, 30, 22, 18 },   -- 翼龙飞行期间不耗耐力
    warningFrac  = .25,   -- 剩余耐力低于上限的这个比例时报警（换乘回满）
    groundScale = 1.08,
    flightScale = 1.4,
    referenceHeight = 4.5,  -- world height at which the ring uses the base range
    paraAdultScale = 1.55,
    chickSide = 1.10,
    chickBehind = .75,
    chickLaneAngle = .63,    -- keep the outside chick behind on diagonals
    chickLaneWidth = .48,    -- extra clearance on steep turns, scaled by sin²
    chickLookAhead = 1.8,    -- steering distance in world units
    chickTurnRate = 300,     -- maximum degrees per second at base speed
    chickSteerTime = .135,
    chickPivotStep = .20,    -- fraction of a step while turning across the path
    chickSpeedRange = .42,   -- inside / outside speed change relative to parent
    chickResponse = .10,     -- seconds to reach the full speed adjustment
    chickCadenceMax = 1.45,
    range = 5.5,        -- 1113 反馈：判断距离再放大，且有绳索实体特效提示
}

-- Linear sprite scale: 1.5 gives dinosaurs 2.25 times their previous area.
C.dinoScale = 1.5

-- player body / animation
C.player = {
    radius = .55,
    animRate = .11,
    compsFrameTime = .05, -- 0.40 s per stride at base speed
    compsCadenceMax = 1.4, -- keep each pose readable during a sprint
    deinFrameTime = .04,
    trikeFrameTime = .05, -- eight poses per full stride
    trexFrameTime = .04,
    trexChaseFrameTime = .055,
    paraFrameTime = .05,
    turnTime = .12,           -- 20 degree step, visual only
    turnMax = .18,            -- cap for centering or a forced reversal
    jumpLift = .5,
    jumpScale = .45,
    chickFrameTime = .035,
    ankyloFrameTime = .06,
    pterFrameTime = .055,
    wingFrameTime = .075, -- 0.60 s per wingbeat
}

C.rider = {
    shootPoseTime = .16,
    scale = .88,  -- relative to dinoScale
    artistMountScale = .51,  -- shared rider size from the artist's scale references
    seat = .30,
}

C.sprites = {
    riderIdle = { [0] = "rider_idle_0", "rider_idle_1", "rider_idle_2", "rider" },
    riderShoot = { [0] = "rider_shoot_0", "rider_shoot_1", "rider_shoot_2", "rider_shoot_3" },
    arrow = "arrow",
    zzz = "zzz_0",
    rope = "rope_prompt",
    ring = "mount_ring",  -- 睡觉龙脚下的换乘范围圈（反馈1）
}

return C
