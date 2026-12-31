-- Forever Floating Text: your own damage above enemy nameplates, for WoW Forever.
--
-- What the game gives addons on Forever:
--   UNIT_COMBAT(unit, action, flag, amount, schoolMask) for every unit with a token
--   (target, nameplateN...). It says what happened to the mob, but not who did it.
--   UnitDetailedThreatSituation("player", "nameplateN") - your threat on that mob. Blizzard
--   documents player-vs-nameplate threat queries as generally not secret, also in instances.
--
-- How "only my hits" works (1.15): the game's own Combat Log, with the addon's own filter, sends
-- a line for each of your (and your pet's and totems') actions in the moment it happens. Its text
-- can't be read, but its moment and color can: a hit is yours when one of your lines came with it
-- (see "Combat Log mode"). Your swings are matched by PLAYER_SWING.
-- When the Combat Log can't be used, the older ways take over: your threat on that mob rising
-- with the hit (readable solo), and your own swings, casts, DoT beats and totem attacks.
--
-- Heals are in Heals.lua.

local ADDON, ns = ...
local FFT = {}
ns.FFT = FFT
-- (1.31.11) plate -> when a crit of yours there was last shown. (1.31.18) Weak keys: a target with
-- no nameplate has a key of its own, a new one at each target change (FFT.TargetPseudo)
FFT.critAt = setmetatable({}, {__mode = "k"})

FFT.DEFAULTS = {
    enabled = true,
    font = "Fonts\\FRIZQT__.TTF", -- (1.27.2) the author's choices for new installs: Friz Quadrata,
    size = 20,                    -- thin outline, 20, crits 2x, interrupts 1.2x
    outline = "OUTLINE",
    critScale = 2,
    glancingScale = 0.75,  -- glancing swings, times the text size (Blizzard's own: 0.75); 1 = off
    tickScale = 0.8,       -- (1.31.65) your damage-over-time ticks, times the text size; 1 = off
    markBlocked = true,    -- a partly blocked hit reads "123 (Block)", as Blizzard's does
    interruptScale = 1.2,  -- "Interrupted" size, times the text size
    duration = 1.2,
    distance = 40,
    offsetY = 10,
    style = "up",          -- "up" or "fountain"
    stickyCrits = true,    -- (1.33.0) crits burst in, settle and hold still, wherever they show (FFT.StickyStep)
    stickyTime = 1.7,      -- for this long, seconds
    schoolColors = true,
    showMisses = false,
    shortNumbers = true,
    showPet = true,
    showInterrupts = true,
    showHeals = true,
    showHotTicks = true,
    showIncoming = true,   -- damage you take, at its own spot
    showIncomingHeals = true, -- heals others cast on you, at the same spot
    showHealerNames = true,   -- (1.26.0) "+420 [Name]": who healed you, from the combat text feed
    showAlerts = true,     -- the game's spell alerts ("Overpower!", procs) as text
    -- (1.23.1) alerts' own text, like the other fixed positions. Before: the nameplate font, outline
    -- and size times alertScale (1.4), so the nameplate size moved them too. An older DB is carried
    -- over at load. (1.27.2) Friz Quadrata, thin outline, as every text's default now.
    alertFont = "Fonts\\FRIZQT__.TTF",
    alertOutline = "OUTLINE",
    alertSize = 20,
    showCombatState = true, -- (1.22.1) "Entering Combat" / "Leaving Combat" at the alerts spot
    showKills = false,      -- (1.22.1) "Killing Blow!" at the alerts spot (yours and your pet's); (1.31.0) off
    showAuras = true,       -- (1.25.0) "<Ghost Wolf>" / "<Ghost Wolf> fades"; (1.31.0) at the buffs spot
    -- (1.31.0) the author, 2026-11-12, "its getting quite spammy": buffs at their own spot, their
    -- fades and your own totems' buffs off unless chosen (the totem was just placed), a hide list
    showAuraFades = false,
    showTotemBuffs = false,
    hiddenBuffs = {},      -- name -> true: /fft hide <buff>
    buffFont = "Fonts\\FRIZQT__.TTF",
    buffOutline = "OUTLINE",
    buffSize = 16,
    buffsX = -320,         -- left of the alerts (0, 240), a little lower
    buffsY = 200,
    showPeriodicPower = false, -- (1.31.0) Mana Spring and Blessing of Wisdom ticks every 2 s: off unless chosen
    layout2 = false,       -- (1.31.0) set once the new layout's defaults were put on an older DB
    showInsight = true, -- (1.32.0) "Insight!" alert, a weapon enchant's proc (Procs.lua)
    showStormstrikeReset = true, -- (1.28.0) "Stormstrike!" when a dodge resets its cooldown
    showWindfury = true,    -- (1.30.1) "Windfury!" when a Windfury proc's first attack is shown as yours
    showHandOfJustice = true, -- (1.31.39) "Hand of Justice!" when the trinket gives you an extra attack
    showStunProc = true, -- (1.33.0) "BONK!" over the enemy your weapon's proc stuns (FFT.OnStunProc)
    showLowWarnings = true, -- (1.28.7) "Health Low" / "Mana Low" (the game's words) at the alerts spot
    alertsX = 0,
    -- (1.30.4) 240, was 120: a mob in melee range has its plate mid-screen and its numbers rose
    -- through the alerts at 120 (the author's screenshot, 2026-11-11). Numbers start 10 above the
    -- plate and rise up to ~150 (distance 40, four stacked rows, crits); the plate's top was ~60
    -- above center there, so they reach ~210. Alerts at 240 rise to ~355, under a 768-high UI's 384.
    alertsY = 240,
    alertsSpot2 = false,   -- (1.30.4) set once the old default position (0, 120) has been moved up
    procColors2 = false,   -- (1.31.0) set once a 1.31.0 draft's saved green procs color has been moved on
    -- (1.31.0) procs kept still at their own spot until used (Procs.lua): "Stormstrike!" (above)
    -- and the game's own proc notices ("Maelstrom Ready!"). (1.31.5) At 120, below the alerts, where
    -- the author dragged them after playing (it was 350, above the alerts' rise from 240).
    showGameProcs = true,
    showReactives = true,  -- Overpower, Execute...: the game's "Reactives" notice, and while it says they can be cast
    -- (1.31.0) Notices.lua, at the alerts spot (gains with your loot)
    -- crowd control off: the game's own loss-of-control frame shows it, with its icon (the author,
    -- 2026-11-12, rooted: "now i just have duplicate")
    showCrowdControl = false, showDispels = true, showEmotes = true,
    ccOff2 = false,        -- set once an earlier 1.31.0 draft's saved "on" was turned off
    -- seconds a cooldown must last to be told when it's over; (1.31.3) 5, the author's choice after
    -- playing with it (10 before: Shocks and Stormstrike, ~6 s, weren't told)
    showCooldowns = true, cooldownMin = 5,
    cooldownMin5 = false,  -- set once a saved 10 (the old default) became 5
    showExperience = true, showHonor = true, showReputation = true, showSkills = true, showCurrency = true,
    showIcons = true,      -- an icon before procs and notices whose spell or item is known
    damageIcons = true,    -- (1.31.62) an icon before your damage numbers whose spell is known (FFT.DamageIcon)
    healIcons = true,      -- (1.31.65) the same before your heals (Heals.lua), a setting of its own
    procFont = "Fonts\\FRIZQT__.TTF",
    procOutline = "OUTLINE",
    procSize = 22,
    procsX = 0,
    procsY = 120,
    critSound = "none",    -- a SOUNDKIT key, or "none"
    showIncomingMisses = true,
    showPetIncoming = true, -- (1.31.66) damage your pet takes, at the incoming position (Incoming.lua)
    incomingSchoolColors = false,
    incomingX = -220,      -- (1.31.5) the author's places, rounded: incoming, damage, procs, loot
    incomingY = -30,
    incomingFont = "Fonts\\FRIZQT__.TTF",
    incomingOutline = "OUTLINE",
    incomingSize = 16,
    -- (1.30.0) items and money you loot (Loot.lua), at their own spot, where the power spot was
    showLoot = true,
    showMoney = true,
    lootMinQuality = "1",  -- the lowest item quality shown: "0" Poor (gray) ... "4" Epic; quest items always
    lootX = 0,
    lootY = -180,
    lootFont = "Fonts\\FRIZQT__.TTF",
    lootOutline = "OUTLINE",
    lootSize = 16,
    -- (1.22.0) mana, rage and energy you gain (1.30.3: at the incoming spot)
    showPower = true,
    powerNames = true,     -- "+30 Mana": the name of your power bar now (UNIT_COMBAT doesn't say which)
    scope = "mine",        -- "mine", "target" or "all"
    -- (1.30.0) where your damage shows: "plates" (over the enemy's nameplate) or "spot" (a fixed
    -- scrolling area, in the nameplate text's font). Your target's damage when it has no nameplate
    -- always shows at the spot.
    damageWhere = "plates",
    damageX = 230,         -- right of your character (an older DB's heal spot place carries over)
    damageY = -30,
    hideBlizzard = true,
    matchWindow = 0.6,     -- seconds a hit and a threat rise may be apart
    useCombatLog = true,   -- tell your hits by the game's Combat Log when it can (1.15.0)
    ownClogFilter = true,  -- give the Combat Log a filter of the addon's own (1.15.1)
    fallbackV2 = true,     -- (1.21.0) without the Combat Log: only what it taught for sure (no guessing in groups)
    -- Colors, as the game's color swatches store them: "ffRRGGBB" (alpha, red, green, blue)
    colorPhysical = "ffffff00",
    colorHoly = "ffffe680",
    colorFire = "ffff8000",
    colorNature = "ff4dff4d",
    colorFrost = "ff80ffff",
    colorShadow = "ff994dff",
    colorArcane = "ffff80ff",
    colorAuto = "ffc7c7c7",
    colorMiss = "ffb3b3b3",
    colorHeal = "ff4dff4d",
    colorInterrupt = "ffff4d4d",
    colorIncoming = "ffff3333",
    colorPet = "ffffbf66",
    colorAlert = "ffffd100",
    colorPower = "ff69ccf0", -- Blizzard's own for ENERGIZE: 0.41 0.8 0.94 (CombatFeedback.lua)
    colorCombat = "ffff1a1a", -- Blizzard's own for ENTERING/LEAVING_COMBAT: 1 0.1 0.1 (CombatTextConstants.lua)
    colorKill = "ffffffff",
    colorBuff = "ff1aff1a",   -- Blizzard's own for SPELL_AURA_START / _END: 0.1 1 0.1 (CombatTextConstants.lua)
    colorDebuff = "ffff1a1a", -- and for the _HARMFUL ones: 1 0.1 0.1
    -- (1.31.0) the procs spot. Not Blizzard's green for SPELL_CAST (0.1 1 0.1): that is the buffs'
    -- green, and the author found the procs got lost among buff gains (2026-11-12). Stormstrike in
    -- the alerts' gold, as it was until 1.30.8; the game's notices a lightning blue.
    colorProc = "ff33bbff",
    colorStormstrike = "ffffd100",
    colorReactive = "ffffd100", -- Blizzard's own for SPELL_ACTIVE ("Reactives"): 1 0.82 0 (CombatTextConstants.lua)
    colorCrowdControl = "ffff4d4d", colorDispel = "ff4dd9ff", colorEmote = "ffffa64d", colorCooldown = "ffe6b3ff",
    colorExperience = "ffb380ff", colorHonor = "ffe6cc80", colorReputation = "ff8c8cff", colorSkill = "ff66b3ff",
}

-- (1.23.0) Settings the menu no longer offers: how the addon works, not a matter of taste (the author:
-- "aren't those kinda the core"). Put back to their defaults at every load, so a value changed
-- in an older version can't stay stuck where no menu reaches it.
--   useCombatLog, ownClogFilter: telling your hits by the Combat Log and its own filter. Off, the
--     fallback shows far fewer of yours in groups (NOTES.md "Fallback, measured"). "Enable" off
--     still gives the Combat Log its previous filter back (WriteOwnClogFilter).
--   fallbackV2: the fallback that shows only hits it's sure of (1.21.0); never was in the menu.
--   matchWindow: only the fallback's threat matching uses it; measured, not taste.
--   hideBlizzard: each feature already hides only its own Blizzard text while it's on, and
--     "Enable" off puts them all back, so this switch could only make numbers show twice.
FFT.LOCKED = {"useCombatLog", "ownClogFilter", "fallbackV2", "matchWindow", "hideBlizzard"}

-- schoolMask bit -> color setting
FFT.SCHOOL_KEYS = {
    [1] = "colorPhysical", [2] = "colorHoly", [4] = "colorFire", [8] = "colorNature",
    [16] = "colorFrost", [32] = "colorShadow", [64] = "colorArcane",
}
FFT.COLOR_KEYS = {"colorPhysical", "colorHoly", "colorFire", "colorNature", "colorFrost",
    "colorShadow", "colorArcane", "colorAuto", "colorMiss", "colorHeal", "colorInterrupt", "colorIncoming", "colorPet", "colorAlert", "colorPower", "colorCombat", "colorKill", "colorBuff", "colorDebuff", "colorProc", "colorStormstrike", "colorReactive",
    "colorCrowdControl", "colorDispel", "colorEmote", "colorCooldown", "colorExperience", "colorHonor", "colorReputation",
    "colorSkill"}

local WHITE = {1, 1, 1}
local db

-- A color setting as {r, g, b}; a broken value falls back to the default.
-- (1.23.3) Worked out once per saved value and kept: it was parsed from its text on every hit,
-- other players' too (9,738 times in a 300 s simulator fight with 39 others). A changed setting is
-- a different text, so it's worked out again. Callers only read the table, never change it.
local colorCache = {} -- key -> {hex = the saved text, c = {r, g, b}}
local function Color(key)
    local saved = db and db[key]
    local cached = colorCache[key]
    if cached and cached.hex == saved then return cached.c end
    local hex = saved
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x%x%x$") then hex = FFT.DEFAULTS[key] end
    local c = {tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255}
    colorCache[key] = {hex = saved, c = c}
    return c
end
FFT.Color = Color
-- An ability's hit arrives in the same frame as your cast (the author's logs); a physical hit with no cast of yours that moment is a swing.
local SAME_MOMENT = 0.05
local INTERRUPT_WINDOW = 0.5 -- your cast and the mob's interrupted cast this far apart
local lastCast = 0         -- when you last finished casting anything

-- UNIT_COMBAT actions that mean "it was attacked, but it didn't land"
local MISS_ACTIONS = {
    MISS = true, DODGE = true, PARRY = true, BLOCK = true, RESIST = true,
    IMMUNE = true, EVADE = true, ABSORB = true, DEFLECT = true, REFLECT = true,
}

local holder = CreateFrame("Frame", nil, UIParent)
holder:SetAllPoints()
holder:SetFrameStrata("HIGH")
-- (1.30.3) Texts at the fixed spots (alerts, incoming, loot, damage spot) draw in a child frame above
-- the numbers over nameplates: a mob in front of you has its plate mid-screen, and its numbers rose
-- through the alerts spot (the author's screenshot, 2026-11-11: "Windfury!" and buff names under two
-- damage numbers). One frame level for all made the order of overlapping texts undefined.
holder.top = CreateFrame("Frame", nil, holder)
holder.top:SetAllPoints()
holder.top:SetFrameLevel((holder:GetFrameLevel() or 0) + 10)
holder.top.pool = {}

local pool, active = {}, {}
local plateRecent = {}  -- key -> {t, n}: stack hits that land together
local plates = {}       -- nameplate frame -> {unit, last, rises = {}, pending = {}}

------------------------------------------------------------------------
-- Helpers. Comparing or doing math on a secret value throws, so check first.
------------------------------------------------------------------------
local function IsSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

local function Plain(v)
    if IsSecret(v) then return nil end
    return v
end

local function Print(msg)
    print("|cffff7f50Forever Floating Text|r: " .. msg)
end
FFT.Print = Print

-- (1.31.21) A field of the addon's .toc ("Version", "Author", "X-Website"), or nil:
-- C_AddOns.GetAddOnMetadata(name, variable) (AddOnsDocumentation.lua). For the About page of the
-- options, /fft status and the first line of a debug recording, so that a report says which
-- version made it (the kept logs carried it only in their file names, typed by hand).
function FFT.Meta(field)
    if not (C_AddOns and C_AddOns.GetAddOnMetadata) then return nil end
    local ok, value = pcall(C_AddOns.GetAddOnMetadata, ADDON, field)
    value = ok and Plain(value) or nil
    return type(value) == "string" and value ~= "" and value or nil
end

local function PlateOf(unit)
    return C_NamePlate.GetNamePlateForUnit(unit)
end

-- (1.30.0) Your target without a nameplate (enemy nameplates off, or out of their range): the game
-- reports its hits as UNIT_COMBAT "target" too (with a plate both come, and the plate's is used).
-- It stands in for the plate as a key, a new one at every target change: a swing at the last target never takes a hit
-- on the new one (that mob has no token left to report its hit by: dropped, never misplaced).
-- Its numbers show at the damage spot (FFT.DamagePlace). Fields, not locals (Lua's 200 a file).
FFT.TARGET_KEY = {__index = {
    IsShown = function() return true end,
    GetCenter = function() return nil end, -- no place on screen (PlatePlace gives nil)
    GetTop = function() return nil end,
    GetEffectiveScale = function() return 1 end,
}}
-- the key for your current target with no plate (made when first asked), or nil if not an enemy
function FFT.TargetPseudo()
    if not Plain(UnitExists("target")) or Plain(UnitCanAttack("player", "target")) ~= true then return nil end
    FFT.targetKey = FFT.targetKey or setmetatable({fftTarget = true}, FFT.TARGET_KEY)
    return FFT.targetKey
end
-- your target's nameplate, or the key above when it has none
function FFT.TargetPlate()
    return PlateOf("target") or FFT.TargetPseudo()
end

------------------------------------------------------------------------
-- Debug recorder: /fft debug, then /fft copy
------------------------------------------------------------------------
-- The recording is also kept in the saved variable ForeverFloatingTextLog, which the game writes to
-- WTF/Account/<account>/SavedVariables/ForeverFloatingText.lua on /reload or logout (addons can't
-- write files otherwise). Recording carries on after a /reload until /fft debug turns it off.
local log, logging = {}, false
-- (1.30.6) 20,000 lines, from 5,000: solo a recording writes about 3 lines a second (27 minutes),
-- in a dungeon about 12 (2026-11-10 15:25 log: 5,351 lines in 449 s), so 5,000 held 7 minutes there
-- (1.31.14) 60,000: a crowded dungeon writes 14 lines a second (the author's 2026-11-13 20:11 log:
-- 20,273 lines in 23.7 minutes), so 20,000 lost the first 12 minutes of a 35-minute run
local SAVED_LINES = 60000
local function Log(fmt, ...)
    if not logging then return end
    local ok, line = pcall(string.format, "%.3f " .. fmt, GetTime(), ...)
    if not ok then line = ("%.3f (unprintable)"):format(GetTime()) end
    log[#log + 1] = line
    if #log > 400 then table.remove(log, 1) end
    local saved = ForeverFloatingTextLog and ForeverFloatingTextLog.lines
    if saved then
        saved[#saved + 1] = line
        -- (1.17.0) trimmed 500 at a time: removing the first of the kept lines moved all the others
        -- on every line logged
        if #saved > SAVED_LINES + 500 then
            local keep = {}
            for i = #saved - SAVED_LINES + 1, #saved do keep[#keep + 1] = saved[i] end
            ForeverFloatingTextLog.lines = keep
        end
    end
end

-- (1.31.13) A probe, log only, counted anew in each recording (FFT.Probe below; a field, not a
-- local: the file is at Lua's limit of 200 locals)
FFT.probe = {lines = 0}
local function StartSavedLog(reason)
    FFT.probe.lines = 0
    FFT.probe.spells = nil -- (1.31.43) each spell's levels once per recording (FFT.Probe.Spell)
    ForeverFloatingTextLog = ForeverFloatingTextLog or {}
    ForeverFloatingTextLog.lines = ForeverFloatingTextLog.lines or {}
    ForeverFloatingTextLog.recording = true
    -- (1.32.3) what this character has learned, saved with the recording: it is in another file than the log,
    -- and a replay starts from it (as at the end of the recording)
    ForeverFloatingTextLog.learned = FFT.learned
    local lines = ForeverFloatingTextLog.lines
    local ok, totemPlates = pcall(C_CVar.GetCVar, "nameplateShowFriendlyPlayerTotems")
    -- (1.30.7) raid or not too: some rules are for a party but not a raid (ExtraAttackLine)
    lines[#lines + 1] = ("=== %s %s, in group: %s, raid: %s, totem nameplates: %s, version %s ==="):format(reason,
        date("%Y-%m-%d %H:%M:%S"), tostring(IsInGroup()), tostring(IsInRaid()), ok and tostring(totemPlates) or "?",
        FFT.Meta("Version") or "?") -- (1.31.21)
end
local function S(v) -- printable form of a maybe-secret value
    if IsSecret(v) then return "<secret>" end
    return tostring(v)
end
-- which hit a "show" / "drop" log line is about: its nameplate, moment, school and kind (a swing's is
-- decided up to a second later, several hits at once in another order, and two hits on one plate in
-- one moment needed their school and kind to be told apart)
function FFT.Which(hit) -- (a field, not a local: the file is at Lua's limit of 200 locals)
    if not hit.unit then return "" end
    local kind = hit.crit and " CRITICAL" or hit.glancing and " GLANCING" or hit.blocked and " BLOCK_REDUCED" or ""
    return (" [%s %.3f %s%s]"):format(hit.unit, hit.at, tostring(hit.school), kind)
end

-- times: seconds after a cast. Finds the period P that puts the most of them on whole
-- beats (k*P, k >= 1). Needs at least 2 ticks on the beat, and 60% of what was seen.
-- Used for your HoTs (Heals.lua) and DoTs (below).
function ns.FindPeriod(times, minPeriod, tolerance)
    if #times < 2 then return nil end
    local candidates = {times[1]}
    for i = 2, #times do candidates[#candidates + 1] = times[i] - times[i - 1] end
    local best
    for _, p in ipairs(candidates) do
        if p >= minPeriod then
            local fits, maxK, sumP, ks = 0, 0, 0, {}
            for _, d in ipairs(times) do
                local k = math.floor(d / p + 0.5)
                if k >= 1 and math.abs(d - k * p) <= tolerance and not ks[k] then
                    ks[k] = true
                    fits, sumP = fits + 1, sumP + d / k
                    if k > maxK then maxK = k end
                end
            end
            -- a real HoT/DoT ticks one period after its cast: without that first tick it's
            -- more likely some other stream of hits that happens to line up
            if fits >= 2 and fits >= 0.6 * #times and ks[1] and (not best or fits > best.fits) then
                best = {fits = fits, period = sumP / fits, ticks = maxK}
            end
        end
    end
    return best
end

-- shared with Heals.lua
ns.IsSecret, ns.Plain, ns.Print, ns.PlateOf, ns.Log, ns.S = IsSecret, Plain, Print, PlateOf, Log, S
function ns.IsLogging() return logging end -- (1.24.1) probes that only log skip their work otherwise

------------------------------------------------------------------------
-- Threat: how much of it is yours (and your pet's) on a mob
------------------------------------------------------------------------
-- Returns the threat (nil if hidden), and true when there's no value at all: you're not on
-- the mob's threat list (yet). Seen in game in a group: no value until you're on the list,
-- then hidden, so a rise is never seen there; no value means unknown, not "not yours".
local function RawThreat(who, unit)
    if not UnitDetailedThreatSituation then return nil end
    local _, _, _, _, raw = UnitDetailedThreatSituation(who, unit)
    if IsSecret(raw) then return nil end
    if raw == nil then return 0, true end
    return raw
end

-- Returns my + pet threat on the mob, or nil if it can't be read
local function MyThreat(unit)
    local mine = RawThreat("player", unit)
    if not mine then return nil end
    if db.showPet and Plain(UnitExists("pet")) then
        local pet = RawThreat("pet", unit)
        if pet then mine = mine + pet end
    end
    return mine
end

local function PetThreat(unit)
    if not (db.showPet and Plain(UnitExists("pet"))) then return nil end
    return RawThreat("pet", unit)
end

local function PlateState(plate, unit)
    local st = plates[plate]
    if not st or st.unit ~= unit then
        st = {unit = unit, last = RawThreat("player", unit) or 0, lastPet = PetThreat(unit) or 0,
            rises = {}, pending = {}}
        plates[plate] = st
    end
    return st
end

-- Reads the threat now. Returns whether yours or your pet's rose since the last reading,
-- and whose: "player" (yours, or both) or "pet". Yours and your pet's are read separately,
-- so a hit vouched only by your pet's threat is your pet's.
local function ThreatRose(st)
    local cur, noEntry = RawThreat("player", st.unit)
    st.noEntry = noEntry
    if cur == nil then
        if not st.unreadable then Log("  %s threat hidden", st.unit) end
        st.unreadable = true
        return false
    end
    st.unreadable = false
    local pet = PetThreat(st.unit)
    local mine = cur > st.last
    local pets = pet ~= nil and pet > st.lastPet
    if mine or pets then
        Log("  %s threat: you %s -> %s (+%s), pet %s -> %s", st.unit, tostring(st.last), tostring(cur),
            tostring(cur - st.last), tostring(st.lastPet), tostring(pet))
    end
    st.last = cur
    if pet ~= nil then st.lastPet = pet end
    if mine then return true, "player" end
    if pets then return true, "pet" end
    return false
end

-- (1.31.44) Threat isn't read while "Enable" is off, so a mob's last reading may be from before
-- it was turned off: every nameplate starts again from the threat now, as a new nameplate does.
-- Else the first update after it's turned on would be a rise since that old reading, and would
-- vouch for whatever hit came with it.
function FFT.FreshThreat()
    FFT.threatStale = nil
    local list = {}
    for plate, st in pairs(plates) do list[#list + 1] = {plate, st.unit} end
    for _, p in ipairs(list) do
        plates[p[1]] = nil
        PlateState(p[1], p[2])
    end
end

------------------------------------------------------------------------
-- Text display
------------------------------------------------------------------------
-- always: use the school colors even when "Use these colors for damage" is off (damage taken)
local function SchoolColor(mask, always)
    if not (db.schoolColors or always) then return WHITE end
    mask = Plain(mask)
    if not mask then return WHITE end
    if FFT.SCHOOL_KEYS[mask] then return Color(FFT.SCHOOL_KEYS[mask]) end
    local r, g, b, n = 0, 0, 0, 0 -- mixed schools: blend the colors
    for bitValue, key in pairs(FFT.SCHOOL_KEYS) do
        if bit.band(mask, bitValue) ~= 0 then
            local c = Color(key)
            r, g, b, n = r + c[1], g + c[2], b + c[3], n + 1
        end
    end
    if n == 0 then return WHITE end
    return {r / n, g / n, b / n}
end

ns.SchoolColor = SchoolColor

-- (1.33.1) UNIT_COMBAT's amount is always hidden (UnitDocumentation.lua: SecretValue), so whether it is
-- 10,000 or more can't be asked here: the game's AbbreviateNumbers takes a hidden number and tells it
-- by these rows, largest first (LocalizationDocumentation.lua: AllowedWhenTainted, CreateAbbreviateConfig;
-- LocalizationSharedDocumentation.lua: NumberAbbreviationBreakpoint). The last row leaves a smaller
-- number whole. Before, such an amount was drawn as it was and the option did nothing.
local FormatAmount
do
    local options -- nil: not made yet; false: the game took no rows
    local function Options()
        if options ~= nil then return options end
        options = false
        if not (AbbreviateNumbers and CreateAbbreviateConfig) then return false end
        local ok, config = pcall(function()
            -- K and M in every language: the letters can't be looked at in a hidden text, and the
            -- chosen font may have none of the Korean or Chinese ones (FFT.SetFont)
            return CreateAbbreviateConfig({
                {breakpoint = 1000000, abbreviation = "M", significandDivisor = 100000, fractionDivisor = 10, abbreviationIsGlobal = false},
                {breakpoint = 10000, abbreviation = "K", significandDivisor = 100, fractionDivisor = 10, abbreviationIsGlobal = false},
                {breakpoint = 1, abbreviation = "", significandDivisor = 1, fractionDivisor = 1, abbreviationIsGlobal = false},
            })
        end)
        if ok and config then options = {config = config} else Log("large numbers can't be abbreviated: %s", S(config)) end
        return options
    end
    function FormatAmount(amount)
        if not db.shortNumbers or (not IsSecret(amount) and amount < 10000) then return amount end
        local opts = Options()
        if not opts then return amount end
        local ok, text = pcall(AbbreviateNumbers, amount, opts)
        if ok then return text end
        return amount
    end
end
ns.FormatAmount = FormatAmount

-- onTop: a text at a fixed spot (holder.top, drawn above the nameplate numbers)
local function GetText(onTop)
    local t = table.remove(onTop and holder.top.pool or pool)
    if not t then
        t = (onTop and holder.top or holder):CreateFontString(nil, "OVERLAY")
        t.onTop = onTop
    end
    return t
end

local function Release(t)
    t:Hide()
    t:ClearAllPoints()
    t.plate, t.anchorX, t.anchorY = nil, nil, nil
    table.insert(t.onTop and holder.top.pool or pool, t)
end

------------------------------------------------------------------------
-- Names in other alphabets
------------------------------------------------------------------------
-- A text drawn with one font file shows squares for the letters the file lacks (a Russian
-- player's name in a heal's text with Friz Quadrata). So a readable text is looked at before its
-- font is set: with Cyrillic, Korean or Chinese letters in it, the whole text is set with that
-- alphabet's file (those files have Latin letters and digits too); every other text by the chosen
-- file. The files are the game's stock ones (Blizzard_Fonts_Shared, Shared/Fonts.xml and
-- Mainline/Fonts.xml: SystemFont_Med1 pairs FRIZQT__.TTF with 2002.TTF, ARKai_T.ttf, blei00d.TTF
-- and FRIZQT___CYR.TTF; the number fonts pair ARIALN.TTF with itself for Russian; the quest fonts
-- pair MORPHEUS with MORPHEUS_CYR.TTF; no family there uses Skurri, so it gets Friz Quadrata's).
-- Each file is tried once on a text never shown, and left out if the game can't use it. Not by a
-- font family of the addon's own (CreateFontFamily): in the author's game sizes changed and the
-- chosen font didn't stay. Nor are the files asked of the game's font objects (one had its Russian
-- file replaced by a font with no Cyrillic letters). A hidden name keeps the chosen file.
FFT.ALPHABETS = {"korean", "simplifiedchinese", "traditionalchinese", "russian"}
FFT.STOCK_FONTS = {korean = "Fonts\\2002.TTF", simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\blei00d.TTF", russian = "Fonts\\FRIZQT___CYR.TTF"}
-- the Russian file of a chosen font that has its own (by the font's path in capitals)
FFT.RUSSIAN_FONTS = {["FONTS\\ARIALN.TTF"] = "Fonts\\ARIALN.TTF", ["FONTS\\MORPHEUS.TTF"] = "Fonts\\MORPHEUS_CYR.TTF"}
-- A UTF-8 letter's first byte tells its alphabet: Cyrillic (U+0400-04FF) starts with 208-211,
-- Korean syllables (U+AC00-D7A3) with 234-237, Chinese characters (U+4E00-9FFF) with 228-233.
-- The two Chinese alphabets share their characters: the simplified file is used for both.
FFT.ALPHABET_BYTES = {{"russian", "[\208-\211]"}, {"korean", "[\234-\237]"}, {"simplifiedchinese", "[\228-\233]"}}
FFT.fonts = {files = {}, said = {}, ok = {}}

-- Can the game use this font file? Tried once a file, on a text that is never shown (SetFont is
-- RequiresValidFontAsset and returns `success`: SimpleFontStringAPIDocumentation). Good for the
-- game's own files, which are always in memory. A file in an addon's folder is another matter
-- (the author's 2026-12-07 recordings): the game reads it only for a text that is shown and has
-- a text, and SetFont says no on every text until then.
function FFT.FontFileOk(file)
    local F = FFT.fonts
    if F.ok[file] == nil then
        if not F.scratch then F.scratch = UIParent:CreateFontString(nil, "BACKGROUND") end
        local ok, set = pcall(F.scratch.SetFont, F.scratch, file, 12, "")
        F.ok[file] = (ok and set) and true or false
    end
    return F.ok[file]
end

-- The other alphabets' files to go with a chosen font, worked out once a font
function FFT.AlphabetFiles(font)
    local F = FFT.fonts
    local files = F.files[font]
    if files then return files end
    files = {}
    local said = {}
    for _, alphabet in ipairs(FFT.ALPHABETS) do
        local file = FFT.STOCK_FONTS[alphabet]
        if alphabet == "russian" then file = FFT.RUSSIAN_FONTS[font:upper()] or file end
        if FFT.FontFileOk(file) then
            files[alphabet] = file
            said[#said + 1] = alphabet .. " " .. file
        else
            said[#said + 1] = alphabet .. " " .. file .. " (the game can't use it)"
        end
    end
    F.files[font], F.said[font] = files, table.concat(said, ", ")
    Log("fonts for other alphabets, with %s: %s", font, F.said[font])
    return files
end

function FFT.FontsStatus()
    local font = db and db.font or FFT.DEFAULTS.font
    FFT.AlphabetFiles(font)
    return FFT.fonts.said[font]
end

-- The alphabet of a readable text's letters, when not the roman one. sample: a text, or the list
-- of a formatted text's values; a hidden one says nothing.
function FFT.AlphabetOf(sample)
    if IsSecret(sample) then return nil end
    if type(sample) == "table" then
        for i = 1, #sample do
            local alphabet = FFT.AlphabetOf(sample[i])
            if alphabet then return alphabet end
        end
        return nil
    end
    if type(sample) ~= "string" or not sample:find("[\208-\237]") then return nil end
    for _, a in ipairs(FFT.ALPHABET_BYTES) do
        if sample:find(a[2]) then return a[1] end
    end
end

-- Sets a text's font. sample (optional): the text about to be set, or its values: with letters of
-- another alphabet it's set with that alphabet's file. Else by the chosen file (the game's
-- standard font when that file can't be used), as before 1.31.46.
function FFT.SetFont(t, font, size, outline, sample)
    local alphabet = sample ~= nil and FFT.AlphabetOf(sample)
    if alphabet then
        local file = FFT.AlphabetFiles(font)[alphabet]
        if file and t:SetFont(file, size, outline) then return end
    end
    if not t:SetFont(font, size, outline) then
        t:SetFont(STANDARD_TEXT_FONT, size, outline)
    end
end

-- /fft names: "Name" in Russian, Korean and Chinese, each in a text of its own, to see the fonts
-- at work (as UTF-8 bytes: this file stays plain ASCII)
function FFT:TestNames()
    local names = {"\208\152\208\188\209\143", "\236\157\180\235\166\132", "\229\144\141\229\173\151"}
    for i, name in ipairs(names) do
        C_Timer.After((i - 1) * 0.5, function() self:Show(nil, "+500 " .. name, {0.2, 1, 0.2}) end)
    end
    Print("fonts for other alphabets: " .. FFT.FontsStatus())
end

-- (1.33.0) Sticky crits: a crit bursts in big where the other numbers of its place (a nameplate or a
-- fixed spot) start, over them, shrinks and holds still there. Damage, heals and what
-- happens to you. Several overlap: each newer one drawn over the others, on the lowest step no crit
-- there is on (over half its settled height up), so an older one is still seen behind it. Not for
-- ticks (opts.tick): they stay small and scroll.
FFT.STICKY_STEPS = 4
FFT.STICKY_BURST = 1.55 -- its size at first, of the critical size; for 0.12 s, then it shrinks until 0.4 s
-- its size at this age, of the critical size: settled at three quarters, but never under a plain number's
function FFT.StickyScale(age)
    local settled = math.max(0.75, math.min(1, 1 / (db.critScale or 1)))
    if age >= 0.4 then return settled, true end
    return FFT.STICKY_BURST - (FFT.STICKY_BURST - settled) * math.max(0, age - 0.12) / 0.28
end
-- the step (0 the lowest) and the layer over the others'; all steps taken: the oldest's. key: its place
function FFT.StickyStep(plate, key)
    local taken, layer, oldest = {}, 0, nil
    for _, t in ipairs(active) do -- oldest first
        if t.sticky and t.plate == plate and t.stickyKey == key then
            taken[t.sticky] = true
            layer = math.max(layer, t.layer)
            oldest = oldest or t.sticky
        end
    end
    local step = oldest or 0
    for i = 0, FFT.STICKY_STEPS - 1 do
        if not taken[i] then step = i break end
    end
    return step, math.min(layer + 1, 7) -- 7: the highest the game has
end

-- plate: a nameplate frame, or nil for mid-screen (test mode)
-- opts (optional): fmt + args for SetFormattedText (takes hidden values too),
--   anchorX/anchorY for a fixed spot on screen, key to stack texts by, scale for the size,
--   font/outline/size to use instead of the main text settings, tick: a crit that isn't to stick
function FFT:Show(plate, text, color, crit, opts)
    local key = plate or (opts and opts.key) or holder
    local step, layer = nil, 0
    if crit and db.stickyCrits and not (opts and opts.tick) then step, layer = FFT.StickyStep(plate, key) end
    local t = GetText(plate == nil)
    local font = opts and opts.font or db.font
    local outline = opts and opts.outline or db.outline
    local base = opts and opts.size or db.size
    local size = base * (crit and db.critScale or 1) * (opts and opts.scale or 1)
    -- (1.31.46) by the text's letters when they're another alphabet's (FFT.SetFont)
    local sample = text
    if opts and opts.fmt then sample = opts.args end
    FFT.SetFont(t, font, size, outline, sample)
    t:SetTextColor(color[1], color[2], color[3])
    if opts and opts.fmt then
        t:SetFormattedText(opts.fmt, unpack(opts.args))
    else
        t:SetText(text)
    end
    t:SetTextScale(step and FFT.STICKY_BURST or 1)
    t:SetAlpha(1)
    t.uses = (t.uses or 0) + 1 -- (1.31.9) Spots.lua SpotText: still the same text? (GetText can be hidden)
    if opts and opts.anchorX then t.anchorX, t.anchorY = opts.anchorX, opts.anchorY end

    -- a sticky one counts too, though it has its step: a number right after it starts above it
    local now = GetTime()
    local r = plateRecent[key]
    if r and now - r.t < 0.25 then r.n = r.n + 1 else r = {n = 0}; plateRecent[key] = r end
    r.t = now
    t.sticky, t.stickyKey = step, key
    if (t.layer or 0) ~= layer then t:SetDrawLayer("OVERLAY", layer) end -- texts are used again: back to 0 too
    t.layer = layer

    t.plate = plate
    t.age = 0
    t.crit = crit
    t.popping = crit and true or false -- its size still to be put back after the crit pop
    t.x0 = math.random(-15, 15)
    t.y0 = (plate and db.offsetY or 0) + (step and step * base * 0.85 or (r.n % 4) * base * 0.9)
    t.dir = (math.random(0, 1) == 0) and -1 or 1
    t:Show()
    table.insert(active, t)
    self:Position(t, 0)
    FFT.StartAnimating()
    return t -- (1.31.0) Spots.lua FFT:SpotText merges a repeat into it
end

function FFT:Position(t, p)
    local x, y = t.x0, t.y0
    if t.sticky then
        -- holds still
    elseif db.style == "fountain" then
        x = x + t.dir * p * db.distance * 0.8
        y = y + math.sin(p * math.pi) * db.distance * 0.6 + p * db.distance * 0.2
    else
        y = y + p * db.distance
    end
    if t.plate then
        t:SetPoint("BOTTOM", t.plate, "TOP", x, y)
    elseif t.anchorX then
        t:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", t.anchorX + x, t.anchorY + y)
    else
        t:SetPoint("BOTTOM", UIParent, "CENTER", x, y + 100)
    end
end

-- (1.23.3) Runs only while a text is up, and sets size and alpha only while they change: the crit
-- pop's first 0.15 s (then size 1 once), and the fade over the last 30%. Show puts both at 1.
-- Before, every text set both every frame, and the script ran every frame with nothing up.
local animating = false
local function Animate(_, elapsed)
    local duration = db and db.duration or 1.2
    for i = #active, 1, -1 do
        local t = active[i]
        t.age = t.age + elapsed
        local p = t.age / (t.sticky and db.stickyTime or duration)
        if p >= 1 then
            table.remove(active, i)
            Release(t)
        else
            FFT:Position(t, p)
            if t.popping then
                if t.sticky then
                    local scale, settled = FFT.StickyScale(t.age)
                    t:SetTextScale(scale)
                    if settled then t.popping = false end
                elseif t.age < 0.15 then
                    t:SetTextScale(1 + 0.6 * (1 - t.age / 0.15)) -- crit pop
                else
                    t:SetTextScale(1)
                    t.popping = false
                end
            end
            if p >= 0.7 then t:SetAlpha(1 - (p - 0.7) / 0.3) end
        end
    end
    if #active == 0 then
        holder:SetScript("OnUpdate", nil)
        animating = false
    end
end

function FFT.StartAnimating()
    if animating then return end
    animating = true
    holder:SetScript("OnUpdate", Animate)
end

-- A plate going away (mob died, out of range): keep its texts where they were
-- A nameplate's place on screen (center x, top, scale to UIParent), or nil when it can't be used.
-- GetCenter/GetTop are SecretWhenAnchoringSecret (SimpleScriptRegionAPIDocumentation, Forever
-- 1.60.1), and in a dungeon nameplates' were: math on them throws, and every hit was lost (the
-- author's 2026-11-06 dungeon log). One fixed function and plain ifs: it runs for every hit.
local function ReadPlace(plate)
    local x = plate:GetCenter()
    return x, plate:GetTop(), plate:GetEffectiveScale(), UIParent:GetEffectiveScale()
end

local function PlatePlace(plate)
    local ok, cx, top, scale, uiScale = pcall(ReadPlace, plate)
    if not ok then return nil end
    if IsSecret(cx) or IsSecret(top) or IsSecret(scale) or IsSecret(uiScale) then return nil end
    if cx == nil or top == nil or scale == nil or uiScale == nil then return nil end
    return cx, top, scale / uiScale
end

local function DetachPlate(plate)
    local cx, top, s = PlatePlace(plate)
    if not cx then return end -- (positions secret: the texts stay with the plate)
    for _, t in ipairs(active) do
        if t.plate == plate then
            t.plate = nil
            t.anchorX, t.anchorY = cx * s, top * s
            t:ClearAllPoints()
        end
    end
end

-- (1.33.1) The game gives a dead mob's nameplate to another one. A number still up on it, where its place
-- couldn't be read (dungeons), would go on over the new mob: it moves to the damage position.
function FFT.TextsToSpot(plate)
    for _, t in ipairs(active) do
        if t.plate == plate then
            t.plate = nil
            t.anchorX, t.anchorY = FFT:SpotAnchor("damage")
            t:ClearAllPoints()
        end
    end
end

------------------------------------------------------------------------
-- Matching hits with threat rises
------------------------------------------------------------------------
local lastCritSound = 0
function FFT:CritSound()
    local kit = db.critSound ~= "none" and SOUNDKIT and SOUNDKIT[db.critSound]
    if not kit or GetTime() - lastCritSound < 0.3 then return end
    lastCritSound = GetTime()
    C_Sound.PlaySound(kit)
end

-- (1.18.0) Glancing and partly blocked hits look the way Blizzard's own floating text draws them
-- (Blizzard_FrameXML/Mainline/CombatFeedback.lua): a glancing hit at 0.75 of the size, a blocked
-- one as COMBAT_TEXT_BLOCK_REDUCED ("%s (Block)", GlobalStrings enUS, Ketho's forever branch).
-- UNIT_COMBAT's flag stays readable in groups and dungeons (2026-11-06 logs: 70 GLANCING,
-- 10 BLOCK_REDUCED, never secret); the game doesn't say how much was blocked.
local function HitOpts(hit, opts)
    local gs = db.glancingScale or 1
    if hit.glancing and gs ~= 1 then
        opts = opts or {}
        opts.scale = gs
    end
    -- (1.31.65) a tick (the line it took is a periodic damage event's): smaller, set apart from
    -- direct hits, as asked 2026-12-09. A crit tick takes 3/4 of the crit bonus: with crits at 2x and
    -- ticks at 0.8x, 1.4x (the full bonus made it 1.6x, "a bit too big" in game)
    local ts = db.tickScale or 1
    if hit.periodic then
        opts = opts or {}
        opts.tick = true -- (1.33.0) its crit doesn't stick
    end
    if hit.periodic and ts ~= 1 then
        local cs = db.critScale or 1
        if hit.crit and cs > 1 then ts = ts * (1 + 0.75 * (cs - 1)) / cs end
        opts.scale = (opts.scale or 1) * ts
    end
    if hit.blocked and db.markBlocked and COMBAT_TEXT_BLOCK_REDUCED then
        opts = opts or {}
        opts.fmt, opts.args = COMBAT_TEXT_BLOCK_REDUCED, {hit.text} -- takes a hidden amount too
    end
    local icon = FFT.DamageIcon(hit)
    if icon then
        opts = opts or {}
        if opts.fmt then opts.fmt = icon .. opts.fmt
        else opts.fmt, opts.args = icon .. "%s", {hit.text} end -- SetFormattedText takes a hidden amount
    end
    return opts
end

-- (1.31.62) The spell a number of yours is from, where the match itself names it (FFT.SetIcon at
-- each match: your swing, your shot, your cast in the hit's frame or still on its way, your
-- totem's or pet's attack, a tick on your DoT's beat), as an icon before it ("|T<file>:0|t").
-- C_Spell.GetSpellTexture has no secrecy flag (SpellDocumentation.lua, Forever's API docs); it
-- returns nothing for a spell not found.
FFT.AUTO_ATTACK = 6603 -- AUTO_ATTACK_SPELL_ID in Blizzard's own UI code (MainActionBarFrame.lua)
-- (1.31.63) Windfury's attacks, by the way they come (ClogHit, ClogDecide). The game's files of the
-- author's recordings name only these: SPELL_DAMAGE "Windfury Weapon" 439440, and "Windfury Totem"
-- 10608 (rank 2) or 10610 (rank 3); one icon for the totem's.
FFT.WF_WEAPON, FFT.WF_TOTEM = 439440, 10610
function FFT.SetIcon(hit, spell, name)
    if spell == nil then return end
    hit.icon = spell
    hit.iconName = name or Plain(C_Spell.GetSpellName(spell)) or tostring(spell)
end
function FFT.DamageIcon(hit, key) -- key: the setting (default damageIcons; heals: healIcons)
    if not (db[key or "damageIcons"] and hit.icon) or not (C_Spell and C_Spell.GetSpellTexture) then return nil end
    local ok, texture = pcall(C_Spell.GetSpellTexture, hit.icon)
    texture = ok and Plain(texture)
    if type(texture) ~= "number" and type(texture) ~= "string" then return nil end
    return ("|T%s:0|t "):format(tostring(texture))
end
-- the log's mention of it: replays and the game's file then say whether it was that spell's hit
function FFT.IconNote(hit) return (hit.icon and ("; icon " .. hit.iconName) or "") .. (hit.periodic and "; tick" or "") end

-- A physical hit's color once it is known what it was: BuildHit picks it as the hit comes, before
-- anyone knows whose it is (the auto-attack color unless a cast of yours finished in the last
-- 0.05 s). Windfury attacks take the physical color (the author's choice). swing: true for a
-- swing's own hit.
function FFT.Recolor(hit, swing)
    if hit.miss or hit.school ~= 1 then return end
    hit.color = (swing and db.schoolColors) and Color("colorAuto") or SchoolColor(1)
end

-- (1.30.0) Where a damage number goes: over its nameplate, or at the damage spot (Spots.lua) when
-- that's chosen (db.damageWhere) or it has no plate (your target's key, FFT.TargetPseudo). Returns
-- the plate for FFT:Show (nil at the spot) and the options.
function FFT.ToSpot(plate) return db.damageWhere == "spot" or (plate ~= nil and plate.fftTarget == true) end
function FFT.DamagePlace(plate, opts)
    if not FFT.ToSpot(plate) then return plate, opts end
    opts = opts or {}
    opts.anchorX, opts.anchorY = FFT:SpotAnchor("damage")
    opts.key = "damage"
    return nil, opts
end

-- who: "pet" when only your pet's threat vouched for it
-- (1.33.1) Why this hit of yours isn't drawn, by the settings, or nil. Asked only here, once it's known
-- whose the hit is: before, a miss with "Show misses" off and a hit on another mob with "Current target
-- only" were left out before that, so the swing or the line they belonged to was free for a stranger's.
function FFT.NotDrawn(hit)
    if hit.miss and not db.showMisses then return "misses are off" end
    if hit.other and db.scope == "target" then return "not your target" end
end

local function ShowHit(plate, hit, why, who)
    local undrawn = FFT.NotDrawn(hit)
    if undrawn then Log("  yours, not shown %s (%s; %s)%s", S(hit.text), undrawn, why, FFT.Which(hit))
    else Log("  show %s (%s%s%s)%s", S(hit.text), why, who == "pet" and ", pet" or "", FFT.IconNote(hit), FFT.Which(hit)) end
    if hit.crit then FFT.critAt[plate] = GetTime() end -- (1.31.11) Flurry may start (SWING_QUICK.ExtraFit)
    local st = plates[plate]
    if st then st.lastMine = GetTime() end
    if who ~= "pet" and why:find("^threat") and FFT.LearnSchool then FFT.LearnSchool(plate, hit, GetTime()) end
    if undrawn then return end
    local color = hit.color
    if who == "pet" and db.schoolColors and not hit.miss then color = Color("colorPet") end
    local at, opts = FFT.DamagePlace(plate, HitOpts(hit))
    if not at or plate:IsShown() then
        FFT:Show(at, hit.text, color, hit.crit, opts)
        if hit.crit then FFT:CritSound() end
    else
        Log("  (not drawn: its nameplate isn't showing)")
    end
end

local function Prune(list, now)
    local w = db.matchWindow
    while list[1] and now - list[1].t > w do
        local old = table.remove(list, 1)
        if old.hit then Log("  drop %s (no threat rise)", S(old.hit.text)) end
    end
end

-- A threat rise arrived: it vouches the oldest waiting hit, and any hit from that same moment
local function OnRise(plate, st, now, who)
    Prune(st.pending, now)
    local first = st.pending[1]
    if first then
        local t0 = first.t
        while st.pending[1] and st.pending[1].t == t0 do
            ShowHit(plate, table.remove(st.pending, 1).hit, "threat after hit", who)
        end
    else
        st.rises[#st.rises + 1] = {t = now, who = who}
    end
end

-- Threat went hidden while hits waited for it to rise (seen in game: readable at the hit,
-- hidden a moment later). Then they get the same check as any hit while threat is hidden.
local function HandOver(plate, st)
    for _, p in ipairs(st.pending) do
        Log("  %s: threat went hidden, checking your actions", S(p.hit.text))
        FFT.CheckOwnActions(plate, p.hit, p.t, p.isTarget)
    end
    wipe(st.pending)
end

local function CheckLater(plate, st)
    C_Timer.After(db.matchWindow + 0.05, function()
        if plates[plate] ~= st then return end
        local rose, who = ThreatRose(st)
        if rose then OnRise(plate, st, GetTime(), who) end
        -- hidden, or still no value after your hit: threat can't tell, your actions can
        if st.unreadable or st.noEntry then return HandOver(plate, st) end
        Prune(st.pending, GetTime())
    end)
end

-- returns true if shown/queued, false if this hit can't be matched by threat
local function MatchByThreat(plate, st, hit, now, isTarget)
    local rose, who = ThreatRose(st)
    if rose then
        st.rises[#st.rises + 1] = {t = now, who = who}
    end
    if st.unreadable then return false end

    Prune(st.rises, now)
    local rise = st.rises[1]
    if rise then
        -- a rise from just before vouches this hit, and others from this same moment
        if rise.usedAt and rise.usedAt ~= now then
            table.remove(st.rises, 1)
            rise = st.rises[1]
        end
    end
    if rise then
        rise.usedAt = now
        ShowHit(plate, hit, "threat before hit", rise.who)
        return true
    end
    st.pending[#st.pending + 1] = {t = now, hit = hit, isTarget = isTarget}
    CheckLater(plate, st)
    return true
end


------------------------------------------------------------------------
-- Your own actions, for when threat is hidden (seen in a group: every amount and your
-- threat were secret) and for misses, which raise no threat anyway:
--   PLAYER_SWING (C_SwingTimer docs: "Auto attacks only ever apply to the current target")
--     - each swing accounts for one physical hit or miss on your target.
--   UNIT_SPELLCAST_SUCCEEDED for you - a hit in the same moment as your cast is the cast's
--     (instant abilities; the author's logs).
--   A spell that flies (Lightning Bolt) lands later: the next hit on the mob you cast at,
--     of the school that spell was seen to have, is its. Schools are learned from your
--     own hits while threat is readable.
------------------------------------------------------------------------
-- Your swing's hit arrives about 0.46s after PLAYER_SWING (0.43-0.47s in every confirmed case
-- seen in game, 1.60.1), never before. Hits sooner (0.17-0.38s) were a pet's.
local SWING_MIN, SWING_MAX = 0.40, 0.55
-- (1.28.0) from 0.39: Flurry's 0.415 s hits can show as 0.400 at 60 frames a second (the simulator
-- floored 9 of them to 0.3999 and dropped them); pets' hits were 0.38 s or sooner
SWING_MIN = 0.39
-- In a form the hit comes sooner: Ghost Wolf (GetShapeshiftFormID() 16 = SHAMAN_GHOST_WOLF_FORM,
-- Blizzard_FrameXMLBase/Constants.lua) 0.331 or 0.396 s after PLAYER_SWING, with Flurry 0.292
-- (the author's 2026-11-08 logs). A druid's forms learn theirs as a weapon does (SWING_QUICK.BODY).
-- The weapon's swing time doesn't set the delay: under an attack speed buff "weapon 2.54s" swings
-- still hit after 0.461 s (20 of 20, the 2026-11-09 09:59 log). Only Flurry shortens it (0.415),
-- and the normal window takes both.
local SWING_NORMAL = {min = SWING_MIN, max = SWING_MAX, expected = 0.46}
local SWING_BY_FORM = {
    [16] = {min = 0.28, max = 0.43, expected = 0.36}, -- Ghost Wolf
}
-- (1.28.11) Events reach addons once a frame, so a measured delay is off by up to a frame. The
-- windows here were measured at a high frame rate and checked in the simulator at 60. At 30 frames
-- a second (the author's 2026-11-10 12:55 log) delays came in steps of 0.033 s: swings 0.433 / 0.467,
-- a Windfury hit exactly 0.200 s after its lines (the slot's edge) and its swing 0.900 s (0.89-1.01).
-- So below 60 frames a second each swing and Windfury window is widened at both ends by how much
-- longer a frame is than 1/60 s (0.017 s at 30, 0.033 s at 20; never more than 0.035).
-- GetFramerate: ClientDocumentation.lua, returns a number.
local function FrameSlack()
    if not GetFramerate then return 0 end
    local fps = Plain(GetFramerate())
    if type(fps) ~= "number" or fps <= 0 then return 0 end
    return math.max(0, math.min(1 / fps - 1 / 60, 0.035))
end

-- Which swings hit sooner (Flurry) is learned by the weapon's swing time, as the swing time alone
-- can't say it (a +30% speed buff: 2.54 s and still 0.461, see above). A plain swing with one hit
-- in its window, no cast, no proc, puts its delay on one side; from 3 such swings with 4 of 5 on
-- one side, a swing at that time expects that delay, and its cast and Windfury windows are the
-- narrow ones around it. Kept for the session only. The author's 2026-11-10 15:25 dungeon log, the
-- game's file beside it: 23 of 23 swings at "weapon 2.95s" hit after 0.408-0.417 s, 22 of 22 at
-- 3.30 s after 0.459-0.468.
local SWING_QUICK = {own = 0.415, extra = 0.472, proc = 0.91, split = 0.438}
-- (1.31.69) Forms with a body of their own swing with its attack animations, whatever weapon is worn:
-- Bear Form (GetShapeshiftFormID() 5, 2.45 s swings) lands after 0.484-0.491 or 0.614-0.623 s, in no
-- order (the author's 2026-12-12 log, the game's file beside it: 50 of 50 with no cast). Nothing was
-- learned in a form before, so over half of those were dropped for good. Their delays are learned
-- as a weapon's are, under the form and swing time ("f5:2.45"), kept apart from the weapons'
-- (ForeverFloatingTextCharDB.formAnims). The IDs: Blizzard_FrameXMLBase/Constants.lua (cat 1, tree 2,
-- travel 3, aquatic 4, bear 5, flight 27, moonkin 31 and 35) and 8, Camelot's bear. Any other form ID (a
-- stance, stealth) leaves the body and its weapon as they are: the weapon's delays.
SWING_QUICK.BODY = {[1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [8] = true, [27] = true, [31] = true, [35] = true}
function SWING_QUICK.List(key) -- the delays seen at this key: {{d, n}, ..., seen = time}
    if not key or not db then return nil end
    local all = key:sub(1, 1) == "f" and FFT.learned.formAnims or key:sub(1, 1) ~= "f" and FFT.learned.swingAnims
    local list = all and all[key]
    return type(list) == "table" and list or nil
end
function SWING_QUICK.Seen(key) -- how many swings taught it
    local n = 0
    for _, c in ipairs(SWING_QUICK.List(key) or {}) do n = n + c.n end
    return n
end
SWING_QUICK.delays = {} -- "2.95" -> {quick = n, normal = n} (fields, not locals: Lua allows 200 a file)
function SWING_QUICK.Key(speed)
    speed = Plain(speed)
    return type(speed) == "number" and ("%.2f"):format(speed) or nil
end
-- true: hits sooner, false: at the usual delay, nil: not known yet
function SWING_QUICK.Is(key)
    local c = key and SWING_QUICK.delays[key]
    if not c then return nil end
    local n = c.quick + c.normal
    if n < 3 then return nil end
    if c.quick >= 0.8 * n then return true end
    if c.normal >= 0.8 * n then return false end
    return nil
end
function SWING_QUICK.Learn(sw, d)
    if not sw.speed or d < SWING_MIN or d > 0.49 then return end
    local c = SWING_QUICK.delays[sw.speed] or {quick = 0, normal = 0}
    SWING_QUICK.delays[sw.speed] = c
    local was = SWING_QUICK.Is(sw.speed)
    local side = d < SWING_QUICK.split and "quick" or "normal"
    c[side] = c[side] + 1
    if c.quick + c.normal > 40 then c.quick, c.normal = c.quick / 2, c.normal / 2 end -- newer swings count more
    local is = SWING_QUICK.Is(sw.speed)
    if is ~= was and is ~= nil then
        Log("  swings at weapon %ss hit after %s s (learned from %d)", sw.speed, is and "0.415" or "0.461", c.quick + c.normal)
    end
end

-- A weapon's swings may hit after more than one delay: the author's 2026-11-10 18:53 log (solo, a
-- new weapon, "weapon 3.10s", the game's file beside it) has plain swings at 0.360-0.373,
-- 0.464-0.468 and 0.728-0.734 s in no order; the outer two fell outside the swing window. So the
-- delays are learned per swing time (in a group more strictly, GROUP_WEIGHT), from a plain swing whose only physical
-- hit on its mob came 0.15-0.80 s after it (no cast, no proc, the swing's own line agreeing hit or
-- miss: Sight), and from a plain swing taken in its window (ResolveSwing). One seen 3 times is a
-- delay of that weapon (`ForeverFloatingTextCharDB.swingAnims`, kept across sessions; /fft forget
-- clears it): a hit within 0.025 s of it is the swing's, in a group too.
SWING_QUICK.ANIM_TOL = 0.025
SWING_QUICK.ANIM_SEEN = 3
-- (1.31.71) In a group too, but there a delay takes 5 swings, all within 0.01 s of each other: a swing's
-- own hits come within 0.005 s, strangers' anywhere. Before, nothing was learned in a group, and a weapon
-- first used in a dungeon cost nearly half the swings: the author's 13 group logs with the game's file,
-- replayed with nothing learned, showed 933 of his 2187 swings, and 1652 with his weapons learned;
-- with this, 1537.
SWING_QUICK.GROUP_WEIGHT = 0.6
SWING_QUICK.GROUP_NEAR = 0.01
-- With a learned delay of 0.6 s or more ("long"), from the same log: a cast before the hit moves
-- it to 1.495 s (the others' to 0.995 as before); after a Windfury proc the second attack comes
-- 0.755 s after the lines and the swing's own hit 0.755 s plus that delay after them (else 0.50
-- plus the swing's delay); the first attack at half of a learned delay. With Flurry the
-- cast-delayed moment scales as the delays do: 0.651 x 1.495 / 0.732 = 1.330, seen 1.334 / 1.338
-- (the 2026-11-10 19:58 log, solo, the game's file beside it).
SWING_QUICK.CAST_LONG = 1.495
SWING_QUICK.CAST_LONG_RATIO = 1.495 / 0.732
SWING_QUICK.SLOT_LONG = 0.755
SWING_QUICK.LINES_LATE = 0.08 -- (1.31.13) a proc's lines this long after its swing may time its hits from the swing (ExtraAttackLine)
-- Windfury's attacks don't speed up with Flurry, the swing's own hit does (with Flurry up a proc's
-- attacks came at half of the plain 0.732 and at 0.50, the 2026-11-10 19:58 log). So the slots go
-- by the slowest delays learned for a swing time seen in the last minute: SWING_QUICK.BaseAnims.
SWING_QUICK.recent = {} -- swing time -> when last seen
-- Or of a slower swing time of the weapon that those are a scaled copy of, seen lately or not: a
-- long haste buff leaves only hasted swing times in the last minute, and the slot at half of a
-- hasted delay let strangers' hits 0.15-0.18 s after the lines in, each costing the proc's own
-- attack at 0.21-0.22 s (the author's 2026-11-30 battleground log, the game's file beside it).
function SWING_QUICK.BaseAnims()
    local now, best, bestKey = GetTime(), nil, nil
    for key, t in pairs(SWING_QUICK.recent) do
        local anims = now - t <= 60 and SWING_QUICK.Anims(key)
        if anims and (not best or anims[#anims] > best[#best]) then best, bestKey = anims, key end
    end
    -- In a group only: alone no stranger's hit can be in the slot, and the wider one keeps a first
    -- attack timed from the swing when the lines came late (the 2026-11-13 08:08 solo log,
    -- 174038.337: lines 0.043 s after the swing, the attack 0.187 s after them, 0.230 after it)
    local s = best and tonumber(bestKey)
    if not s or not FFT.learned.swingAnims or not IsInGroup() then return best end
    local slow, slowS = best, s
    for key, list in pairs(FFT.learned.swingAnims) do
        local ks = tonumber(key)
        local anims = ks and ks > slowS and ks / s <= 2.5 and type(list) == "table" and SWING_QUICK.Anims(key)
        if anims and #anims == #best then
            local copy = true
            for i, d in ipairs(best) do
                if math.abs(anims[i] - d * ks / s) > 0.012 then copy = false end
            end
            if copy then slow, slowS = anims, ks end
        end
    end
    return slow
end
-- learned delays for this swing time (sorted), or nil. Callers only read the list.
-- (1.31.17) Kept until a delay is learned or the saved list is another (SWING_QUICK.AddAnim wipes
-- `sorted`): it was built and sorted anew for each swing and each Windfury look.
SWING_QUICK.sorted = {} -- swing time -> {list = the saved list it was made from, out = the delays or false}
function SWING_QUICK.Anims(key)
    local list = SWING_QUICK.List(key)
    if not list then return nil end
    local kept = SWING_QUICK.sorted[key]
    if kept and kept.list == list then return kept.out or nil end
    local out = {}
    for _, c in ipairs(list) do if c.n >= SWING_QUICK.ANIM_SEEN then out[#out + 1] = c.d end end
    table.sort(out)
    SWING_QUICK.sorted[key] = {list = list, out = #out > 0 and out}
    return #out > 0 and out or nil
end
-- The delays for a swing time not learned yet, from those learned at another swing time seen in the
-- last minute (the same weapon, faster or slower), scaled by the swing times: Flurry and a 15% haste
-- buff scale the delay as they scale the swing (each within 0.002 of 0.464 x its swing time / 3.60,
-- the author's 2026-11-13 08:08 log, the game's file beside it). Not every speed-up does (a +30%
-- buff kept 0.461), and that one stays in the plain window. Learned ones always win.
function SWING_QUICK.DelaysFor(key)
    local own = SWING_QUICK.Anims(key)
    local s = tonumber(key)
    if own or not s then return own end
    local now, out = GetTime(), {}
    for k, t in pairs(SWING_QUICK.recent) do
        local ks = tonumber(k)
        if k ~= key and ks and now - t <= 60 and s / ks >= 0.6 and s / ks <= 1.6 then
            for _, d in ipairs(SWING_QUICK.Anims(k) or {}) do
                local scaled, dup = d * s / ks, false
                for _, o in ipairs(out) do if math.abs(o - scaled) <= 0.01 then dup = true end end
                if not dup then out[#out + 1] = scaled end
            end
        end
    end
    -- None seen lately: from the weapon's nearest slower learned swing time (the saved delays are
    -- the main-hand weapon's own, swingWeapon). Haste and Flurry scale the delay, while a slow
    -- lengthens the swing and leaves it (SWING_QUICK.LateInWindow), so never from a faster one.
    -- The author's 2026-12-06 log, a new weapon whose delays were learned only under a haste buff
    -- since gone: 0 of 43 Flurry swings took their hit before this. Not without a weapon's item ID:
    -- the list may then hold several weapons' swings.
    if #out == 0 and FFT.learned.swingWeapon and FFT.learned.swingAnims then
        local near, nearS
        for k, list in pairs(FFT.learned.swingAnims) do
            local ks = tonumber(k)
            if ks and ks > s and type(list) == "table" and s / ks >= 0.6
                and SWING_QUICK.Anims(k) and (not nearS or ks < nearS) then
                near, nearS = k, ks
            end
        end
        for _, d in ipairs(near and SWING_QUICK.Anims(near) or {}) do out[#out + 1] = d * s / nearS end
    end
    if #out == 0 then out[1] = SWING_QUICK.Start(s) end
    table.sort(out)
    return #out > 0 and out or nil
end
-- (1.31.71) Nothing learned for this weapon yet, at a swing time faster than its slowest seen: 0.464 s
-- there, less by as much as the swing is faster. Every one of the author's 20 weapons hit after 0.464 s (or
-- that and 0.364 / 0.731) at its own speed, and haste scaled it. His 13 group logs with nothing
-- learned: 1537 of 2187 swings shown with this, 1490 without, strangers' 303 and 316.
SWING_QUICK.START = 0.464
function SWING_QUICK.Start(s)
    local slowest
    for k in pairs(SWING_QUICK.recent) do
        local ks = tonumber(k)
        if ks and (not slowest or ks > slowest) then slowest = ks end
    end
    if not slowest or s > slowest * 0.97 then return nil end
    return SWING_QUICK.START * s / slowest
end
-- A swing time whose learned delays all lie outside the plain window goes by them alone: the plain
-- hit only at a learned delay, a cast-delayed one at the delay + CastAdd (x 2.15), after a proc at
-- 0.50 + the delay, and "expected" is a learned delay. Kept to the plain window (0.39-0.55,
-- expected 0.46), such swings lost their cast-delayed hits (0.763-0.769 s, 12 of 12) to
-- strangers', tied with strangers' hits at +0.46, and took a stranger's at the lines + 0.96 after a
-- proc (the author's 2026-11-13 10:28 dungeon log, the game's file beside it). Only once the delays
-- are well known: 10 sightings or more, and less than 2 of any delay not yet learned (a weapon with
-- several delays learns them one by one). A swing time with a learned delay inside the plain
-- window is as before, and so is one whose delays are only scaled from another's (DelaysFor).
function SWING_QUICK.Only(sw)
    local list = SWING_QUICK.List(sw.speed)
    local own = list and SWING_QUICK.Anims(sw.speed)
    if not own then return end
    local seen, pending = 0, 0
    for _, c in ipairs(list) do
        if c.n >= SWING_QUICK.ANIM_SEEN then
            if c.d >= SWING_MIN and c.d <= SWING_MAX then return end
            seen = seen + c.n
        else
            pending = pending + c.n
        end
    end
    if seen < 10 or pending >= 2 then return end
    sw.only = true
    sw.expected, sw.own = own[1], own[1]
    sw.lateCenters = {}
    for _, a in ipairs(own) do sw.lateCenters[#sw.lateCenters + 1] = a + SWING_QUICK.CastAdd(a) end
end
function SWING_QUICK.Long(anims)
    return anims and anims[#anims] >= 0.6 and anims[#anims] or nil
end
-- A learned delay inside the plain window has its cast-delayed moment too: the delay x 2.15
-- (SWING_QUICK.CastAdd). The late window around 0.46 s' moment (0.862-1.060) missed a hasted
-- weapon's: in the author's 2026-11-30 battleground log a 0.403 delay's own crit came at +0.862,
-- just under its edge, and a stranger's at +1.043 was shown. So these moments are late centers: a
-- hit within ANIM_TOL of one is a late candidate, and the nearest to one wins (ResolveSwing). Added
-- after the long delay's, which stays first (AddSwingCandidate waits for it). Also for a delay
-- outside the plain window, scaled from another swing time's or not yet well known. Scaled delays
-- only for a swing time faster than one learned (haste scales the delay): a slow lengthens the
-- swing and leaves the delay, so a slowed swing's scaled late moment is wrong (a center at 1.244
-- made a stranger's hit "as close" to the author's own at +0.999, the 2026-11-22 dungeon log).
function SWING_QUICK.LateInWindow(sw)
    local s = tonumber(sw.speed)
    if not sw.learnedHere then
        local hasted = false
        for key, list in pairs(s and FFT.learned.swingAnims or {}) do
            local ks = tonumber(key)
            if ks and ks > s and type(list) == "table" and SWING_QUICK.Anims(key) then hasted = true end
        end
        if not hasted then return end
    end
    local long = SWING_QUICK.Long(sw.anims)
    for _, a in ipairs(sw.anims or {}) do
        if a ~= long then
            sw.lateCenters = sw.lateCenters or {}
            sw.lateCenters[#sw.lateCenters + 1] = a + SWING_QUICK.CastAdd(a)
        end
    end
end
-- the learned delay nearest d, if one is within tol
function SWING_QUICK.Near(anims, d, tol)
    local best
    for _, a in ipairs(anims or {}) do
        if math.abs(d - a) <= tol and (not best or math.abs(d - a) < math.abs(d - best)) then best = a end
    end
    return best
end
-- The learned delays are a weapon's (its attack animations set them), so they are kept by weapon:
-- by swing time alone one swing time held two weapons' delays, and a replaced weapon's stayed for
-- the next one to inherit. ForeverFloatingTextCharDB.swingAnims holds the delays of the main-hand
-- weapon in use (swingWeapon: its item ID); another weapon's are put away by item ID
-- (swingAnimsBy, the 8 last used) and come back with it. The first weapon seen takes what was
-- learned before. GetInventoryItemID("player", 16): Blizzard's own UI reads the main hand this
-- way (EquipmentManager.lua); it isn't in the generated API docs, so whether it can be hidden
-- isn't known: nothing readable, nothing changes, and each fight's start logs what it gave. A
-- swing time not swung at for 30 days is forgotten (CleanLearned).
SWING_QUICK.KEEP_WEAPONS, SWING_QUICK.KEEP_SECONDS = 8, 30 * 86400
function SWING_QUICK.MainHand()
    if not GetInventoryItemID then return nil end
    local ok, id = pcall(GetInventoryItemID, "player", 16)
    id = ok and Plain(id) or nil
    return type(id) == "number" and id or nil
end
function SWING_QUICK.Weapon()
    local id = db and SWING_QUICK.MainHand()
    if not id or id == FFT.learned.swingWeapon then return end
    if FFT.learned.swingWeapon == nil then
        Log("main-hand weapon: item %d; the swing delays learned so far count as its own", id)
    else
        local by = FFT.learned.swingAnimsBy or {}
        FFT.learned.swingAnimsBy = by
        if FFT.learned.swingAnims and next(FFT.learned.swingAnims) then
            by[FFT.learned.swingWeapon] = {anims = FFT.learned.swingAnims, seen = time and time() or 0}
        end
        FFT.learned.swingAnims = by[id] and by[id].anims or nil
        by[id] = nil
        local n, oldest, oldestAt = 0, nil, nil
        for item, kept in pairs(by) do
            n = n + 1
            if not oldestAt or (kept.seen or 0) < oldestAt then oldest, oldestAt = item, kept.seen or 0 end
        end
        if n > SWING_QUICK.KEEP_WEAPONS then by[oldest] = nil end
        SWING_QUICK.delays, SWING_QUICK.recent = {}, {} -- what this session saw was the other weapon's
        Log("main-hand weapon: item %d (was %d), %s", id, FFT.learned.swingWeapon,
            FFT.learned.swingAnims and "its learned swing delays are back" or "no swing delays learned for it yet")
    end
    FFT.learned.swingWeapon = id
end
function SWING_QUICK.Forget(now) -- swing times not swung at for KEEP_SECONDS
    for _, all in ipairs({FFT.learned.swingAnims or {}, FFT.learned.formAnims or {}}) do
        for key, list in pairs(all) do
            if type(list) == "table" then
                if type(list.seen) ~= "number" then list.seen = now
                elseif now - list.seen > SWING_QUICK.KEEP_SECONDS then all[key] = nil end
            end
        end
    end
end

function SWING_QUICK.AddAnim(key, d, why)
    if not key or not db then return end
    local group = IsInGroup()
    local weight = group and SWING_QUICK.GROUP_WEIGHT or 1
    local near = group and SWING_QUICK.GROUP_NEAR + FrameSlack() or 0.02
    local where = key:sub(1, 1) == "f" and "formAnims" or "swingAnims"
    local all = FFT.learned[where] or {}
    FFT.learned[where] = all
    local list = all[key] or {}
    all[key] = list
    list.seen = time and time() or 0
    SWING_QUICK.sorted[key] = nil -- its sorted delays are made again (SWING_QUICK.Anims)
    local best
    for _, c in ipairs(list) do
        if math.abs(c.d - d) <= near and (not best or math.abs(c.d - d) < math.abs(best.d - d)) then best = c end
    end
    if not best then best = {d = d, n = 0}; list[#list + 1] = best end
    local was = best.n >= SWING_QUICK.ANIM_SEEN
    best.d = (best.d * best.n + d * weight) / (best.n + weight)
    best.n = best.n + weight
    local total = 0
    for _, c in ipairs(list) do total = total + c.n end
    if total > 60 then -- newer swings count more
        for i = #list, 1, -1 do
            list[i].n = list[i].n / 2
            if list[i].n < 0.5 then table.remove(list, i) end
        end
    end
    if not was and best.n >= SWING_QUICK.ANIM_SEEN then
        Log("  swings at weapon %ss hit after %.3f s too (seen %d times, last as %s)", key, best.d, best.n, why)
    end
end

local function CurrentForm()
    if not GetShapeshiftFormID then return nil end
    local ok, form = pcall(GetShapeshiftFormID)
    form = ok and Plain(form) or nil
    return type(form) == "number" and form or nil
end
local FLIGHT_WINDOW = 2.5                    -- a spell this long in the air at most
local swings = {}                            -- {t, used}
local ownCasts = {}                          -- {t, name, plate, landed}
local anyCasts = {}                          -- (1.26.3) {t, name}: every cast of yours, harmful or not
local dots = {}                              -- plate -> spell name -> {t0, used, times, bySchool}
local DOT_TOLERANCE = 0.3                    -- a tick may be this far off its beat
local DOT_WATCH = 40                         -- seconds a cast's ticks are looked for

-- (1.30.0) Your target's nameplate came or went: what you
-- did at it under one key carries on under the other, so a swing made while it had no plate takes
-- its hit on the plate, and the killing blow reported after the plate went (a killed
-- target's plate can go before the blow is reported) still finds its swing.
function FFT.Rekey(from, to)
    if not from or not to or from == to then return end
    for _, sw in ipairs(swings) do if sw.plate == from then sw.plate = to end end
    for _, c in ipairs(ownCasts) do if c.plate == from then c.plate = to end end
    if dots[from] and not dots[to] then
        dots[to], dots[from] = dots[from], nil
        FFT.plateGuid[to], FFT.plateGuid[from] = FFT.plateGuid[from], nil -- (1.32.3) whose they are
    end
    FFT.sharedAt[to], FFT.sharedAt[from] = FFT.sharedAt[from], nil
end
function FFT.IsTarget(unit)
    local ok, same = pcall(UnitIsUnit, unit, "target")
    return ok and Plain(same) == true
end

-- A killing swing's number does come: through your target, once the dead mob's nameplate is gone
-- (the author's 2026-11-14 11:20 log, the game's file beside it: 5 such numbers in 12 minutes, all
-- dropped before). So each swing and cast remembers whom it was at (the target's GUID where
-- readable, else the count of target changes), and a hit reported for your target with no
-- nameplate first takes over what you did at that same target under its plate (FFT.Adopt).
-- Another target never does: its GUID, or the count, differs.
FFT.targetEpoch = 0
function FFT.TargetMark()
    local ok, guid = pcall(UnitGUID, "target")
    guid = ok and Plain(guid) or nil
    return type(guid) == "string" and guid or nil, FFT.targetEpoch
end
function FFT.Adopt(key)
    local guid, epoch = FFT.TargetMark()
    local function Same(x)
        if x.plate == key or x.plate == nil then return false end
        if guid and x.guid then return x.guid == guid end
        return x.epoch == epoch
    end
    for _, sw in ipairs(swings) do
        if Same(sw) then
            if dots[sw.plate] and not dots[key] then dots[key], dots[sw.plate] = dots[sw.plate], nil end
            Log("  your swing %.3f s ago was at this target under its nameplate: it goes on under your target", GetTime() - sw.t)
            FFT.sharedAt[key] = FFT.sharedAt[key] or sw.sharedAt
            sw.plate = key
        end
    end
    for _, c in ipairs(ownCasts) do
        if Same(c) then
            if dots[c.plate] and not dots[key] then dots[key], dots[c.plate] = dots[c.plate], nil end
            c.plate = key
        end
    end
end

-- Windfury Totem's extra swing (since the 2026-11-11 patch, beside the weapon enchant): its proc is
-- SPELL_EXTRA_ATTACKS 8516 and an ordinary extra swing, a second PLAYER_SWING with a plain swing
-- line and the feed's EXTRA_ATTACKS notice, 0.10-0.12 s after the first swing or in its frame. Of
-- the pair's two hits one comes at the plain delay and one ~1.46 s after the first swing (Flurry
-- 1.30, 0.89 of it, as its delays are; a cast in between adds 0.534), solo and in a group alike
-- (the author's 2026-11-11 logs, the game's file beside them). The first number is the first
-- swing's (a crit swing's came as a crit), so the extra swing takes the late one. Never timed as a
-- plain swing: none of the pair's hits came 0.39-0.55 s after the extra, so only a stranger's
-- could (sim/tests.lua). Main hand only (a dual wielder's off-hand swing isn't an extra one),
-- shamans only (other extra attacks, a trinket's, aren't measured). On a killing swing the extra
-- swing never comes, or its hit isn't taken.
SWING_QUICK.EXTRA = {gap = 0.15, at = 1.46, flurry = 1.30, before = 0.07, after = 0.05}
function SWING_QUICK.MarkExtra(sw, now)
    if sw.ranged or sw.form or sw.hand ~= 0 then return end
    local ok, _, class = pcall(UnitClass, "player")
    if not ok or Plain(class) ~= "SHAMAN" then return end
    for i = #swings - 1, 1, -1 do
        local first = swings[i]
        if now - first.t > SWING_QUICK.EXTRA.gap then return end
        if first.plate == sw.plate and first.hand == 0 and not first.form and not first.extraOf
            and not first.extra then
            first.extra = sw
            sw.extraOf = first
            local E, off = SWING_QUICK.EXTRA, now - first.t
            -- its delay from the first swing: Flurry's when the weapon's is learned as Flurry's,
            -- the plain one when learned plain, either when not learned
            local lo = (first.quick == false and E.at or E.flurry) - E.before
            local hi = (first.quick == true and E.flurry or E.at) + E.after
            local expected = first.quick and E.flurry or E.at
            sw.min, sw.max, sw.expected, sw.own = lo - off, hi - off, expected - off, expected - off
            sw.ownAnims, sw.ownSpeed = sw.anims, sw.speed -- (1.31.10) its own delays, for SWING_QUICK.ExtraFit
            sw.speed, sw.anims, sw.centers, sw.lateCenters = nil, nil, nil, nil -- nothing to learn
            sw.only, sw.learnedHere = nil, nil -- (1.31.13) the extra swing goes by SWING_QUICK.ExtraFit alone
            -- (1.31.39) or Hand of Justice's: the same extra swing, its timing taken as the totem's
            -- (not yet in an addon log). With the trinket on, rank 3 totem, it's the trinket's (Alerts.lua).
            local hoj = FFT.ExtraIsHandOfJustice and FFT.ExtraIsHandOfJustice()
            Log("  the extra swing of your swing %.3f s before (%s)", off, hoj and "Hand of Justice" or "Windfury Totem")
            if hoj then FFT:OnHandOfJustice("a second swing")
            elseif FFT.OnWindfury then FFT:OnWindfury() end
            return
        end
    end
end

function FFT:OnSwing(swingType, swingDuration)
    local now = GetTime()
    -- the swing goes to the target you have now, even if you switch before it lands.
    -- PLAYER_SWING(swingDuration, swingType) (SwingTimerDocumentation): swingType is
    -- Enum.PlayerSwingType MainHand 0, OffHand 1, Ranged 2. The matching goes by the swing's moment,
    -- not a timer, so the weapon's speed needs no setting.
    -- (1.23.2) the hit's timing goes by the form you swing in (SWING_BY_FORM)
    local form = CurrentForm()
    local timing = (form and SWING_BY_FORM[form]) or SWING_NORMAL
    swings[#swings + 1] = {t = now, plate = FFT.TargetPlate(), ranged = (Plain(swingType) == 2),
        form = form, min = timing.min, max = timing.max, expected = timing.expected,
        own = timing.expected, -- its own delay, for SWING_AFTER_CAST
        hand = Plain(swingType)}
    local sw = swings[#swings]
    sw.guid, sw.epoch = FFT.TargetMark() -- (1.31.22) whom it was at (FFT.Adopt)
    if not (form and SWING_BY_FORM[form]) and not sw.ranged then
        local body = form and SWING_QUICK.BODY[form]
        if not body then SWING_QUICK.Weapon() end -- (1.31.16) the learned delays are the weapon's in your main hand
        sw.speed = SWING_QUICK.Key(swingDuration)
        if body and sw.speed then sw.speed = ("f%d:%s"):format(form, sw.speed) end -- (1.31.69) the form's own
        local learned = SWING_QUICK.List(sw.speed)
        if learned then learned.seen = time and time() or 0 end -- still swung at (SWING_QUICK.Forget)
        sw.quick = SWING_QUICK.Is(sw.speed)
        if sw.quick then sw.expected, sw.own = SWING_QUICK.own, SWING_QUICK.own end
        -- (1.29.0) the delays this weapon's swings were seen to hit after (SWING_QUICK.Anims)
        sw.anims = SWING_QUICK.DelaysFor(sw.speed) -- (1.31.11) or scaled from another swing time
        sw.learnedHere = SWING_QUICK.Anims(sw.speed) ~= nil -- (1.31.42) learned at this very swing time
        sw.centers = sw.anims
        local long = SWING_QUICK.Long(sw.anims)
        sw.lateCenters = long and {long * SWING_QUICK.CAST_LONG_RATIO} or nil
        SWING_QUICK.LateInWindow(sw) -- (1.31.41) and a delay in the plain window x 2.15
        SWING_QUICK.Only(sw)
        if sw.speed then SWING_QUICK.recent[sw.speed] = sw.t end -- for Windfury's slots (BaseAnims)
    end
    while swings[1] and now - swings[1].t > 3 do table.remove(swings, 1) end
    -- the weapon's swing time is logged: what moves the delay is still being learned.
    -- (1.28.0) And the target's plate ("at nameplate3"), so sim/replay.lua knows which mob you swung
    -- at (before, it guessed, and in fights with several mobs dropped swings the game showed).
    local speed = Plain(swingDuration)
    speed = type(speed) == "number" and ("%.2fs"):format(speed) or S(swingDuration)
    local at = swings[#swings].plate and plates[swings[#swings].plate]
    at = at and at.unit and (", at " .. at.unit) or (swings[#swings].plate and ", at your target (no nameplate)" or ", at no plate")
    if form then
        Log("your swing (%s, weapon %s, form %d%s)", S(swingType), speed, form, at)
    else
        Log("your swing (%s, weapon %s%s)", S(swingType), speed, at)
    end
    SWING_QUICK.MarkExtra(sw, now)
    if not sw.ranged then SWING_QUICK.NoteCastIn(sw) end
    FFT:NoteOwnAction()
end

-- Only spells the game calls harmful (C_Spell.IsSpellHarmful): a buff totem dropped just as
-- your Flame Shock ticked was once taken for the tick's cause (seen in game).
-- Casts you asked for come with UNIT_SPELLCAST_SENT first; a spell an item or a talent triggers
-- doesn't (an item's "Fireball" came with no SENT 14 of 14 times, the 2026-11-09 14:54 log), and
-- doesn't delay the swing as Stormstrike does. Entries go by age (a minute), never all at once:
-- wiping the list every 100 entries lost a long cast's SENT.
local sentGUIDs, sentN = {}, 0
function FFT:NoteCastSent(castGUID)
    castGUID = Plain(castGUID)
    if castGUID == nil then return end
    local now = GetTime()
    sentN = sentN + 1
    if sentN > 100 then
        sentN = 0
        for guid, t in pairs(sentGUIDs) do if now - t > 60 then sentGUIDs[guid] = nil end end
    end
    sentGUIDs[castGUID] = now
end

-- (1.32.3) the attack of yours in that frame that gives combo points, if any (Incoming.lua)
function FFT.ComboCast(t)
    for _, c in ipairs(anyCasts) do
        if math.abs(c.t - t) <= SAME_MOMENT and FFT.GivesCombo(c.name) then return c.name end
    end
end

function FFT:OnOwnCast(spellID, castGUID)
    spellID = Plain(spellID)
    if not spellID then return end
    -- (1.26.3) every cast of yours, for SWING_AFTER_CAST: a Totemic Recall delayed a swing too.
    -- sent: true, false (no SENT came: triggered), or nil (can't tell: no readable GUID)
    local castName = Plain(C_Spell.GetSpellName(spellID))
    local t = GetTime()
    local guid = Plain(castGUID)
    local sent
    if guid ~= nil then sent = sentGUIDs[guid] ~= nil end
    anyCasts[#anyCasts + 1] = {t = t, name = type(castName) == "string" and castName or "cast", sent = sent}
    while anyCasts[1] and t - anyCasts[1].t > 3 do table.remove(anyCasts, 1) end
    if sent == false then Log("your cast %s came with no UNIT_SPELLCAST_SENT (triggered?)", S(castName)) end
    if sent ~= false then FFT.NoteHaste(castName, nil, t) end -- (1.32.3) any cast of yours ends Wrack
    if not Plain(C_Spell.IsSpellHarmful(spellID)) then
        -- Log only, never matched. Helpful casts are logged by Heals.lua; the rest were missing:
        -- Searing Totem and Strength of Earth Totem left no cast line at all in the 1.13.0 log
        -- (2026-11-06, solo), while 7 regular Fire hits were dropped. Their times are needed to
        -- work out totem hits.
        if type(castName) == "string" then FFT.NoteUntargeted(t, spellID, castName) end -- (1.31.64) for icons
        if not Plain(C_Spell.IsSpellHelpful(spellID)) then
            Log("your cast %s (id %s, not harmful or helpful: not matched)",
                S(C_Spell.GetSpellName(spellID)), tostring(spellID))
            -- (1.31.61) a trap is such a cast: its damage comes when a mob walks in (FFT.PlacedVote)
            if type(castName) == "string" then FFT.SeedSpell(castName) end
            if type(castName) == "string" and sent ~= false then
                FFT.placed[#FFT.placed + 1] = {t = t, name = castName, spell = spellID}
                while FFT.placed[1] and t - FFT.placed[1].t > FFT.PLACED_WINDOW do table.remove(FFT.placed, 1) end
            end
        end
        return
    end
    local name = Plain(C_Spell.GetSpellName(spellID))
    if not name then return end
    FFT.SeedSpell(name, spellID) -- (1.31.70) what Spells.lua knows of it
    local now = GetTime()
    local plate = FFT.TargetPlate()
    local at = plate and plates[plate]
    Log("your cast %s%s", name, at and at.unit and (" at " .. at.unit) or "") -- (1.28.0) the target, for replays
    if spellID == FFT.STUN_PROC then FFT.OnStunProc(plate) end
    FFT:NoteOwnAction()
    ownCasts[#ownCasts + 1] = {t = now, name = name, plate = plate, sent = sent, spell = spellID} -- (1.31.62) spell: its icon (not `id`: ClogDecide tells minion casts by that)
    ownCasts[#ownCasts].guid, ownCasts[#ownCasts].epoch = FFT.TargetMark() -- (1.31.22) whom it was at (FFT.Adopt)
    while ownCasts[1] and now - ownCasts[1].t > FLIGHT_WINDOW + 1 do table.remove(ownCasts, 1) end
    -- any of your spells on a mob may tick on it (Flame Shock, Rend...): a recast starts over
    if plate then
        FFT.NoteHaste(name, plate, now) -- (1.32.3)
        dots[plate] = dots[plate] or {}
        -- a recast keeps the previous cast's ticks (its last tick can land with the recast)
        local prev = dots[plate][name]
        if prev then dots[plate][name .. "#prev"] = prev end
        dots[plate][name] = {name = name, t0 = now, used = {}, times = {}, bySchool = {}, spell = spellID}
        -- (1.32.3) cast again while it ran: when that run began (FFT.RunBeat)
        local info = prev and FFT.learned.dotPeriods and FFT.learned.dotPeriods[name] -- (DotInfo is further down)
        if info and now - prev.t0 <= info.period * info.ticks + DOT_TOLERANCE then
            dots[plate][name].first = prev.first or not prev.missed and prev.t0 or nil
        end
    end
end

-- (1.32.3) A plate that goes and comes back as the same mob gets that mob's DoTs back, so their
-- ticks keep their spell's icon. In the author's 2026-12-17 open-world log (the game's file beside
-- it) 12 of 36 plates that went came back as the same mob within 10 s, and 6 Flame Shock ticks
-- after that had no icon though on their beat. The token alone can't tell: as many came back as
-- another mob, one 0.15 s later (76758.148). So by the mob's GUID, read when its plate came.
-- UnitGUID is SecretWhenUnitIdentityRestricted (UnitDocumentation.lua): the addon's probe read a
-- nameplate's identity in the open world and found it hidden in dungeons and raids, where a gone
-- plate's DoTs are forgotten as before.
FFT.plateGuid, FFT.goneDots = {}, {} -- plate (or target key) -> its mob's GUID; GUID -> {list, t}
function FFT:ForgetPlateDots(plate)
    local guid, list = FFT.plateGuid[plate], dots[plate]
    FFT.plateGuid[plate], dots[plate] = nil, nil
    if not (list and next(list)) then return end
    if guid then FFT.goneDots[guid] = {list = list, t = GetTime()} end
    Log("  its DoTs (%s) %s", FFT.DotNames(list), guid and "kept for its mob" or "forgotten: its mob unknown")
end
function FFT.DotNames(list)
    local names = {}
    for name in pairs(list) do if not name:find("#prev$") then names[#names + 1] = name end end
    table.sort(names)
    return table.concat(names, ", ")
end
function FFT.PlateCame(plate, unit)
    local ok, guid = pcall(UnitGUID, unit)
    guid = ok and Plain(guid) or nil
    if type(guid) ~= "string" then guid = nil end
    FFT.plateGuid[plate] = guid
    local now = GetTime()
    for g, k in pairs(FFT.goneDots) do if now - k.t > DOT_WATCH then FFT.goneDots[g] = nil end end
    local kept = guid and FFT.goneDots[guid]
    if kept then
        FFT.goneDots[guid] = nil
        if not dots[plate] then
            dots[plate] = kept.list
            Log("%s came back as the same mob, %.2f s after its plate went: its DoTs (%s) go on", unit,
                now - kept.t, FFT.DotNames(kept.list))
        end
    end
end

------------------------------------------------------------------------
-- Your totems, guardians and pet
------------------------------------------------------------------------
-- With nameplateShowFriendlyPlayerTotems = 1 your Searing Totem gets a nameplate unit that
-- UnitIsOwnerOrControllerOfUnit("player", it) reads as yours, and each of its attacks fires
-- UNIT_SPELLCAST_SUCCEEDED for it with a readable spellID (3606), although the docs make cast info
-- secret for units other than you and your pet (seen in game, 2026-11-06, in a group). Your pet's
-- casts are readable by the docs (SecretWhenUnitSpellCastRestricted exempts the pet). Nothing here
-- is about one class: any unit you own that casts is matched the same way.
-- One cast claims one hit of its spell's learned school in the window after it: on the mob it
-- targets when the game lets that be read, otherwise one hit on any mob. Its hit came 0.10-0.66 s
-- after the cast (the totem's bolt flies), far below the 2.3-2.9 s between Searing Totem's
-- attacks, so one cast can't take the next one's hit.
local MINION_WINDOW = 1.0
local ownMinions = {}       -- nameplate unit token -> true: your totems/guardians with a plate
local minionCasts = {}      -- {t, id, name, unit, plate (its target's plate, or nil), claimed = {}, any}
local minionVotes = {}      -- spellID -> {school -> count, n = total}

-- Kept by spell ID, not name: Searing Totem's attack (3606) is just called "Attack" in
-- Forever (1.14.0 log), a name other minions' spells of other schools can have too.
local function MinionSchool(id) return FFT.learned.minionSchools and FFT.learned.minionSchools[id] end

function FFT:OnMinionPlateAdded(unit)
    local ok, owned = pcall(UnitIsOwnerOrControllerOfUnit, "player", unit)
    if ok and Plain(owned) == true then
        ownMinions[unit] = true
        Log("your minion %s: %s", unit, S(UnitName(unit)))
    else
        ownMinions[unit] = nil
    end
end

function FFT:OnMinionPlateRemoved(unit) ownMinions[unit] = nil end

-- The plate of the mob your minion targets, if the game lets that be read. Seen in game
-- (1.14.1 log, 16:47, open world): UnitIsUnit("nameplate3target", "target") read true while the
-- totem and you hit the same mob, but UnitIsUnit("nameplate3target", "nameplate2") read false
-- for that same mob, every time. So only "is it your target" can be told. The docs make
-- compound-token comparisons secret on addon-restricted maps (dungeons, raids).
-- Returns the plate, or nil and why not.
local function MinionTarget(unit)
    local tunit = unit .. "target"
    local ok, exists = pcall(UnitExists, tunit)
    if not ok then return nil, "error" end
    if IsSecret(exists) then return nil, "secret" end
    if not exists then return nil, "no target" end
    local ok2, same = pcall(UnitIsUnit, tunit, "target")
    if not ok2 then return nil, "error" end
    if IsSecret(same) then return nil, "secret" end
    local plate = same and FFT.TargetPlate()
    if plate then return plate, "your target" end
    local okName, tname = pcall(UnitName, tunit)
    return nil, ("not your target (it targets %s)"):format(okName and S(tname) or "?")
end

function FFT:OnMinionCast(unit, spellID)
    if unit ~= "pet" then
        if not ownMinions[unit] then return end
        -- your pet with a plate also casts as "pet": count it once
        local ok, isPet = pcall(UnitIsUnit, unit, "pet")
        if ok and Plain(isPet) == true then return end
    end
    spellID = Plain(spellID)
    if not spellID then
        Log("your minion %s cast <secret>: can't be matched", unit)
        return
    end
    -- for the log and the reason shown: "Searing Totem's Attack"
    local who = Plain(UnitName(unit)) or unit
    local name = who .. "'s " .. (Plain(C_Spell.GetSpellName(spellID)) or tostring(spellID))
    -- heals and buffs (Healing Stream Totem's ticks) aren't attacks
    if Plain(C_Spell.IsSpellHelpful(spellID)) == true then
        Log("your minion %s: %s (helpful, not matched)", unit, name)
        return
    end
    FFT.SeedMinion(spellID) -- (1.31.70)
    local now = GetTime()
    local plate, why = MinionTarget(unit)
    minionCasts[#minionCasts + 1] = {t = now, id = spellID, name = name, unit = unit, plate = plate, claimed = {}}
    while minionCasts[1] and now - minionCasts[1].t > MINION_WINDOW + 1 do table.remove(minionCasts, 1) end
    Log("your minion %s cast %s (id %s, school %s), target %s", unit, name, tostring(spellID),
        tostring(MinionSchool(spellID) or "not learned"), plate and why or ("unknown: " .. why))
end

-- A cast of your minion whose hit this can be (its school is known by now). Misses aren't
-- claimed: a miss comes as school 1 whoever caused it, and in the 1.14.1 log (16:47, 850.548)
-- someone's Miss took the totem's claim and its real Fire hit 0.06s later was dropped.
local function MinionFor(plate, hit, now)
    if hit.miss then return end
    for _, c in ipairs(minionCasts) do
        local dt = now - c.t
        if dt >= -SAME_MOMENT and dt <= MINION_WINDOW and not c.any and not c.claimed[plate]
            and (c.plate == nil or c.plate == plate) then
            local known = MinionSchool(c.id)
            if known and known == hit.school then return c, dt end
        end
    end
end

-- A minion spell's school is learned by votes, as for your flying spells: each cast votes with
-- the first hit after it that nothing else explained. 3 votes, at least 75% for one school.
-- Until then its hits are left out.
local function VoteMinion(plate, hit, now)
    if hit.miss or not hit.school then return end
    for _, c in ipairs(minionCasts) do
        local dt = now - c.t
        if not c.voted and not MinionSchool(c.id) and dt >= -SAME_MOMENT and dt <= MINION_WINDOW
            and (c.plate == nil or c.plate == plate) then
            c.voted = true
            local v = minionVotes[c.id] or {n = 0}
            minionVotes[c.id] = v
            v[hit.school] = (v[hit.school] or 0) + 1
            v.n = v.n + 1
            Log("  %s (minion): vote for school %d (%d of %d), %.2fs after its cast", c.name, hit.school,
                v[hit.school], v.n, dt)
            if v[hit.school] >= 3 and v[hit.school] >= 0.75 * v.n then
                FFT.learned.minionSchools = FFT.learned.minionSchools or {}
                FFT.learned.minionSchools[c.id] = hit.school
                Log("  learned: %s (minion, id %d) hits as school %d (from %d casts)", c.name, c.id, hit.school, v.n)
            end
            return
        end
    end
end

-- (1.32.3) What the addon learned is each character's own (ForeverFloatingTextCharDB, here FFT.learned);
-- the settings are shared. All of it was one table for the account until then: a druid kept a shaman's
-- totems (fire then always counted as a school of the druid's, FFT.SchoolPossible) and weapon procs, while
-- the schools and tick periods of the spells a character doesn't have were removed at its login (the game
-- doesn't call an unknown spell harmful by its name), so each change of character lost them. Every
-- character starts with nothing: whose the old entries were can't be told, and Spells.lua gives most of
-- them back at the first cast. These keys are taken out of the shared table.
FFT.LEARNED = {"spellSchools", "dotPeriods", "dotAges", "minionSchools", "placedSchools", "placedBeats", "momentStats",
    "swingProcs", "swingSpells", "swingAnims", "swingAnimsBy", "swingWeapon", "formAnims", "procSpell", "maelstromSeen",
    "castBarSpells", "auraCasts", "ssCooldown", "learnedHots", "healTickers", "healKinds", "learnVersion"}
function FFT.LoadLearned()
    if type(ForeverFloatingTextCharDB) ~= "table" then ForeverFloatingTextCharDB = {} end
    FFT.learned = ForeverFloatingTextCharDB
    for _, key in ipairs(FFT.LEARNED) do ForeverFloatingTextDB[key] = nil end
end
function FFT:CleanLearned()
    SWING_QUICK.Forget(time and time() or 0) -- (1.31.16) swing delays of swing times long unused
end
-- /fft forget. The table itself stays: a recording holds it too (StartSavedLog)
function FFT:ForgetLearned()
    wipe(FFT.learned)
    SWING_QUICK.delays, SWING_QUICK.recent, SWING_QUICK.sorted = {}, {}, {}
    SWING_QUICK.Weapon() -- the weapon in hand is looked at again
    FFT.ForgetVotes()
    FFT.ForgetHots()
    FFT.ForgetGiven()
    Print("forgot everything learned on this character: spell schools, damage and heal rhythms, totems, pets and traps, "
        .. "weapon procs, swing delays, buffs. Your settings and your other characters stay as they are.")
end

local function DotInfo(name) return FFT.learned.dotPeriods and FFT.learned.dotPeriods[name] end

-- Spells that fly (Lightning Bolt) learn their school while threat is hidden by votes: each
-- cast votes with the school of the first spell hit on its mob after it. 3 votes, at least
-- 75% of them for one school, and that's the spell's school.
-- (1.33.1) Votes go on after a school is learned: one learned wrongly is replaced by three of four
-- others (what Spells.lua says isn't voted on). Once learned, its votes start anew.
local flightVotes = {} -- spell name -> {school -> count, n = total}

local function VoteFlight(plate, school, now)
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        if c.plate == plate and not c.landed and not c.voted and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW
            and not (FFT.learned.spellSchools and FFT.learned.spellSchools[c.name]) then
            c.voted = true
            local v = flightVotes[c.name] or {n = 0}
            flightVotes[c.name] = v
            v[school] = (v[school] or 0) + 1
            v.n = v.n + 1
            Log("  %s: vote for school %d (%d of %d)", c.name, school, v[school], v.n)
            if v[school] >= 3 and v[school] >= 0.75 * v.n then
                FFT.learned.spellSchools = FFT.learned.spellSchools or {}
                FFT.learned.spellSchools[c.name] = school
                Log("  learned: %s hits as school %d (from %d casts)", c.name, school, v.n)
            end
            return
        end
    end
end

local function SpellSchool(name)
    return FFT.learned.spellSchools and FFT.learned.spellSchools[name]
end

-- (1.31.16) One vote of a cast for the school its spell hits as, counted with the votes above: 3
-- for one school, at least 75% of all, and it is learned. Given by the Combat Log's lines
-- (FFT.SchoolFromLine, FFT.UnlearnedFlight below). A field, not a local: Lua's 200 locals a file.
-- Can the spell's school still be voted on: not learned yet, or learned and not listed in Spells.lua
function FFT.SchoolOpen(c)
    return SpellSchool(c.name) == nil or FFT.SchoolFact(c.name, c.spell) == nil
end
function FFT.VoteSchool(c, school, why)
    if c.voted or not FFT.SchoolOpen(c) then return end
    local known, v = SpellSchool(c.name), flightVotes[c.name]
    if known == school and not v then return end -- as learned, and nothing says otherwise
    c.voted = true
    v = v or {n = 0}
    flightVotes[c.name] = v
    v[school] = (v[school] or 0) + 1
    v.n = v.n + 1
    Log("  %s: vote for school %d (%d of %d; %s)", c.name, school, v[school], v.n, why)
    if v[school] >= 3 and v[school] >= 0.75 * v.n then
        FFT.learned.spellSchools = FFT.learned.spellSchools or {}
        FFT.learned.spellSchools[c.name] = school
        flightVotes[c.name] = nil
        Log("  learned: %s hits as school %d (from %d casts%s)", c.name, school, v.n,
            known and known ~= school and (", was %d"):format(known) or "")
    end
end

-- A cast in this same moment, if any
-- A cast in this same moment whose hit this can be: a spell seen to hit as another school
-- isn't (a physical miss landing just as your Flame Shock does isn't the Flame Shock's)
-- plate given: one cast lands one hit per mob in its moment (two Nature hits in Earth Shock's
-- moment were seen in game: the other was someone's Serpent Sting tick)
local function SameMomentCast(now, school, plate)
    for i = #ownCasts, 1, -1 do
        local c = ownCasts[i]
        if math.abs(now - c.t) <= SAME_MOMENT and not (plate and c.claimed and c.claimed[plate]) then
            local known = SpellSchool(c.name)
            if not (known and school and known ~= school) then return c end
        end
    end
end

-- Your spell still in the air at this mob, whose known school matches
local function FlightFor(plate, school, now)
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        if not c.landed and c.plate == plate and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW
            and school and SpellSchool(c.name) == school then
            return c
        end
    end
end

-- The oldest of your swings at this mob whose hit could be this one
-- where your swing's hit lands: each swing's own `expected` (1.23.2, by form; 0.46 out of form)
local SWING_MARGIN = 0.008  -- (1.21.0) fallback: a rival hit this much farther still counts as as close

-- The oldest of your swings at this mob whose hit could be this one (not taken yet)
-- meleeOnly (Combat Log mode, 1.17.0): a ranged shot's hit isn't on the melee timing, and taken
-- here it would leave its own Combat Log line unused for someone else's hit; it goes by its line.
-- A cast of yours in the swing's frame or between it and its hit delays the hit by ~0.534 s,
-- however late the cast came: 0.995 s after the swing (Flurry 0.887), a Windfury swing's 1.49 s
-- after the proc (Flurry 1.385). Every cast counts (anyCasts: Stormstrike, Earth Shock, Totemic
-- Recall), up to just before the swing's normal hit. The window runs from Flurry's value to one
-- ~0.065 s step past 0.994 (the delays come in such steps, see SWING_BY_FORM), as Flurry can't be
-- told from the swing time (an attack speed buff shortens it, not the delay). The author's solo
-- logs of 2026-11-08 to 2026-11-10, the 13:50 one with the game's file beside it.
local SWING_AFTER_CAST = {extra = 0.534, before = 0.132, after = 0.066}
local SWING_CAST_FRAME = 0.002 -- events of one frame share one GetTime() (as SAME_FRAME below)
local SWING_CAST_AFTER = 0.45  -- seen up to 0.439; the swing's own hit comes at 0.46

-- your cast in this swing's frame or after it, up to `now`, if any (not a triggered one).
-- within (optional): how long after the swing it may come (a Windfury swing's hit comes later);
-- from (optional): and how long after it at the earliest
local function CastWithSwing(sw, now, within, from)
    for _, c in ipairs(anyCasts) do
        local d = c.t - sw.t
        if c.sent ~= false and d >= (from or -SWING_CAST_FRAME) and d <= (within or SWING_CAST_AFTER) and c.t <= now + SWING_CAST_FRAME then
            return c
        end
    end
end

-- Windfury: once a proc of this swing is spotted (SwingProc, below with the Combat Log's lines),
-- the swing's own hit comes ~0.96 s after the proc, not in its normal window: 0.956-0.963 s, with
-- Flurry 0.904-0.910 (the author's 2026-11-09 logs, solo and in a group). So 0.89-1.01.
local SWING_AFTER_PROC = {expected = 0.96, before = 0.07, after = 0.05}
-- (1.28.14) with the swing's own delay learned (sw.quick true or false, see SWING_QUICK) the cast
-- and Windfury windows are centered on its value and as narrow as their late side; not known, they
-- reach down to the Flurry value as before
function SWING_QUICK.CastExtra(sw) return sw.quick and SWING_QUICK.extra or SWING_AFTER_CAST.extra end
function SWING_QUICK.CastBefore(sw) return sw.quick == nil and SWING_AFTER_CAST.before or SWING_AFTER_CAST.after end
function SWING_QUICK.ProcExpected(sw) return sw.quick and SWING_QUICK.proc or SWING_AFTER_PROC.expected end
function SWING_QUICK.ProcBefore(sw) return sw.quick == nil and SWING_AFTER_PROC.before or SWING_AFTER_PROC.after end
local SwingProc -- function(sw, now): the proc's moment or nil (set in the Combat Log section)

-- Where Windfury Totem's extra swing hits when the weapon enchant procs with it. One rule fits
-- every pair measured on two weapons: the extra swing hits where the first swing's would if a cast
-- had delayed it (its delay x 2.15: 0.995 for 0.461, 0.887 for 0.415, SWING_AFTER_CAST), plus the
-- extra swing's own delay; with an enchant proc on the first swing, from 0.50 s after the proc, as
-- the first swing's own hit is (SwingFor). From the learned delays (SWING_QUICK.Anims), e.g. a
-- 3.60 s weapon at 0.464: plain 1.461 (seen 1.459), after an enchant proc 1.961 (seen 1.953,
-- 1.954), Flurry after a proc 0.50 + 0.355 x 3.15 = 1.619 (seen 1.612, 1.613); the author's
-- 2026-11-13 03:27 log, solo, the game's file beside it. The first swing's delay is the one its
-- hit showed when it has several (a cast-delayed one: any of them). A cast from 0.53 s before the
-- extra's hit delays it by its own delay x 1.15. Without learned delays, the fixed windows of
-- SWING_QUICK.EXTRA, moved by the proc too.
-- Returns "now" or "late" when the hit at d (after the extra swing) fits, false when not.
SWING_QUICK.CAST_RATIO = 1.15 -- a cast's added wait over the swing's delay (0.534 / 0.464, 0.472 / 0.415)
function SWING_QUICK.CastAdd(d)
    return d >= 0.6 and d * (SWING_QUICK.CAST_LONG_RATIO - 1) or d * SWING_QUICK.CAST_RATIO
end
-- Flurry started between the two swings (by a crit of yours on that mob: FFT.critAt, or this
-- hit's own): the extra hits on Flurry's delay while its PLAYER_SWING still reads the slow swing
-- time (1.180 = 0.403 x 2.15 + 0.309), so the delays of a swing time seen in the last minute at
-- 0.65-0.95 of the extra's are tried too. A first swing whose hit came late (a proc not seen:
-- Stormstrike's Windfury whose one attack missed) moves the extra too, so that moment as well.
-- The author's 2026-11-13 08:08 log, solo, the game's file beside it.
function SWING_QUICK.FlurryDelays(x)
    local s, now, out = tonumber(x.ownSpeed), GetTime(), {}
    if not s then return out end
    for k, t in pairs(SWING_QUICK.recent) do
        local r = (tonumber(k) or 0) / s
        if now - t <= 60 and r >= 0.65 and r <= 0.95 then
            for _, dd in ipairs(SWING_QUICK.DelaysFor(k) or {}) do out[#out + 1] = dd end
        end
    end
    return out
end
function SWING_QUICK.ExtraFit(x, now, d, slack, hit)
    local first, E = x.extraOf, SWING_QUICK.EXTRA
    local off = x.t - first.t
    local start = 0
    local procAt = SwingProc and SwingProc(first, now)
    if procAt then
        local fromSwing = first.hitsFromSwing and not first.hitsFromLines
        start = (fromSwing and 0 or (procAt - first.t)) + 0.50
    end
    local d1s, d2s = first.anims, x.ownAnims
    if d1s and first.hitD and not first.hitLate then
        local one = SWING_QUICK.Near(d1s, first.hitD - start, SWING_QUICK.ANIM_TOL + slack)
        if one then d1s = {one} end
    end
    local critAt = FFT.critAt[x.plate]
    if d2s and ((hit and hit.crit) or (critAt and critAt >= first.t - SWING_CAST_FRAME)) then
        local more = SWING_QUICK.FlurryDelays(x)
        if #more > 0 then
            local all = {}
            for _, dd in ipairs(d2s) do all[#all + 1] = dd end
            for _, dd in ipairs(more) do all[#all + 1] = dd end
            d2s = all
        end
    end
    -- each moment with 1.30.5's margins (0.07 before, 0.05 after): 1.408 in the 12:53 log (17943.139)
    -- is 0.044 s before 1.452; the 03:27 ones 0.002-0.008 s before theirs
    local function Near(list, at)
        for _, c in ipairs(list) do
            if at >= c - E.before - slack and at <= c + E.after + slack then return c end
        end
    end
    if d1s and d2s then
        local centers, lates = {}, {}
        for _, d1 in ipairs(d1s) do
            for _, d2 in ipairs(d2s) do
                local c = start + d1 + SWING_QUICK.CastAdd(d1) + d2 - off
                centers[#centers + 1] = c
                lates[#lates + 1] = {c = c, at = c + SWING_QUICK.CastAdd(d2)}
                if first.hitD and first.hitLate then -- from the first swing's own (late) hit
                    centers[#centers + 1] = first.hitD + SWING_QUICK.CastAdd(d1) + d2 - off
                end
            end
        end
        table.sort(centers)
        x.centers, x.expected, x.own = centers, centers[1], centers[1]
        x.min, x.max = centers[1] - E.before, centers[#centers] + E.after
        local nearC = Near(centers, d)
        for _, l in ipairs(lates) do
            local cast = CastWithSwing(x, now, l.c - 0.01, l.c - 0.53)
            if cast then
                x.waitLate, x.lateAt = x.waitLate or cast, l.at
                x.lateCenters = {l.at}
                if Near({l.at}, d) and (x.waitLate == cast or not x.cands) then return "late" end
            end
        end
        return nearC and "now" or false
    end
    -- not learned: 1.30.5's windows, from the proc when there is one
    local lo = (first.quick == false and E.at or E.flurry) - E.before + start - off
    local hi = (first.quick == true and E.flurry or E.at) + E.after + start - off
    local expected = (first.quick and E.flurry or E.at) + start - off
    x.min, x.max, x.expected, x.own = lo, hi, expected, expected
    local cast = CastWithSwing(x, now, expected - 0.01, expected - 0.53)
    if d >= lo - slack and d <= hi + slack then
        if cast then x.waitLate = x.waitLate or cast end
        return "now"
    end
    local late = expected + SWING_QUICK.CastExtra(x)
    if cast and (x.waitLate or not x.cands) and d >= late - SWING_QUICK.CastBefore(x) - slack
        and d <= late + SWING_AFTER_CAST.after + slack then
        x.waitLate = x.waitLate or cast
        return "late"
    end
    return false
end

-- A cast of yours before the swing's hit opens its late window too, and the swing waits for both:
-- a hit in the late window is the swing's (the cast delayed it), and then a hit in its normal
-- window goes on to the other checks; with none late, the normal one is the swing's. Not every
-- cast delays the hit (Fire Nova 0.364 s after a swing left it at 0.461 s), so the normal window
-- stays open. Returns the swing, the hit's delay, and whether it's the late window.
-- missed (optional): is the hit asked about a miss; a swing whose own line says otherwise isn't
-- looked at (SWING_QUICK.Missed)
local function SwingFor(now, plate, meleeOnly, missed, hit)
    local slack = FrameSlack()
    for _, sw in ipairs(swings) do
        local d = now - sw.t
        local fits = not SWING_QUICK.ByCast(sw) -- (1.31.69) a Maul's has no hit of its own to come
        if fits and missed ~= nil and SWING_QUICK.Missed and not sw.used and sw.plate == plate then
            local swMissed = SWING_QUICK.Missed(sw)
            fits = swMissed == nil or swMissed == missed
        end
        -- (1.31.10) Windfury Totem's extra swing goes by its own rule (SWING_QUICK.ExtraFit), never
        -- by the plain or proc windows: the enchant's lines are in its frame too
        local extraFit = sw.extraOf and fits and not sw.used and sw.plate == plate
            and SWING_QUICK.ExtraFit(sw, now, d, slack, hit)
        if extraFit then return sw, d, extraFit == "late" end
        local procAt = not sw.extraOf and fits and not sw.used and sw.plate == plate and not (meleeOnly and sw.ranged)
            and SwingProc and SwingProc(sw, now)
        if procAt then
            -- (1.28.11) from the swing itself when this proc's Windfury hits were all timed from
            -- the swing, not from its lines (see ExtraAttackLine)
            local fromSwing = sw.hitsFromSwing and not sw.hitsFromLines
            local late = (fromSwing and 0 or (procAt - sw.t)) + SWING_QUICK.ProcExpected(sw)
            -- a cast of yours before that hit delays it again, as it does a plain swing's: only one
            -- from when that wait starts, 0.46 s before the hit (0.50 s after the proc; the two seen
            -- came 0.808 and 0.826 s after it). With learned delays: 0.50 s plus one of them after
            -- the proc, or 0.755 plus the long one (SWING_QUICK.SLOT_LONG)
            local alt
            if sw.anims then
                local base = fromSwing and 0 or (procAt - sw.t)
                alt = {}
                for _, a in ipairs(sw.anims) do
                    alt[#alt + 1] = base + (a >= 0.6 and SWING_QUICK.SLOT_LONG or 0.50) + a
                end
            end
            -- (1.31.13) a swing time that goes by its learned delays alone (SWING_QUICK.Only): only
            -- those moments, and a cast from 0.50 s after the proc up to the hit they give
            local only = sw.only and alt
            local cast
            if only then cast = CastWithSwing(sw, now, alt[#alt] - 0.01, alt[1] - sw.anims[1] - 0.07)
            -- (1.31.42) 0.43 s after the proc, whichever delay the swing has (it was the hit's
            -- moment less 0.53: 0.38 for a swing counted as quick). The 2026-11-30 18:09 log,
            -- 767472.345: an Earth Shock 0.414 s after the proc's lines left the swing's hit at
            -- the lines + 0.890, and a stranger's shot 1.47 s after the swing was shown for it.
            else cast = CastWithSwing(sw, now, late - 0.01, late - SWING_QUICK.ProcExpected(sw) + 0.43) end
            local altHit = alt and SWING_QUICK.Near(alt, d, SWING_QUICK.ANIM_TOL + slack)
            if (not only and d >= late - SWING_QUICK.ProcBefore(sw) - slack and d <= late + SWING_AFTER_PROC.after + slack) or altHit then
                -- (1.31.42) with delays learned at this very swing time the hit is chosen by them,
                -- not by 0.96 s: the 2026-11-30 17:43 log, a hasted 3.22 s swing (0.403), proc
                -- lines 0.040 s after it (765464.015): its own hit at +0.920 (lines + 0.50 + 0.403
                -- less 0.023) and a stranger's at +0.988, nearer to lines + 0.96
                sw.min, sw.max, sw.expected = late - SWING_QUICK.ProcBefore(sw), late + SWING_AFTER_PROC.after,
                    (only or sw.learnedHere and alt) and alt[1] or late
                if alt then
                    sw.centers = alt
                    for _, c in ipairs(alt) do sw.max = math.max(sw.max, c + SWING_QUICK.ANIM_TOL) end
                end
                sw.afterCast = "Windfury"
                if cast then
                    sw.waitLate = sw.waitLate or cast
                    sw.lateAt = only and (alt[1] + SWING_QUICK.CastAdd(sw.anims[1])) or late + SWING_QUICK.CastExtra(sw)
                end
                return sw, d, false
            end
            local later = only and (alt[1] + SWING_QUICK.CastAdd(sw.anims[1])) or late + SWING_QUICK.CastExtra(sw)
            if cast and (sw.waitLate or not sw.cands)
                and d >= later - (only and SWING_QUICK.ANIM_TOL or SWING_QUICK.CastBefore(sw)) - slack
                and d <= later + (only and SWING_QUICK.ANIM_TOL or SWING_AFTER_CAST.after) + slack then
                sw.min, sw.max, sw.expected = late - SWING_QUICK.ProcBefore(sw), late + SWING_AFTER_PROC.after, late
                sw.waitLate = sw.waitLate or cast
                sw.lateAt = later
                return sw, d, true
            end
        elseif not sw.extraOf and fits and not sw.used and sw.plate == plate and not (meleeOnly and sw.ranged) then
            -- (1.29.0) a cast up to the weapon's longest learned delay delays it too (Stormstrike
            -- +0.570 before a 0.73 s swing, 30282.250)
            local long = SWING_QUICK.Long(sw.anims)
            -- (1.31.13) going by its learned delays alone (SWING_QUICK.Only): a cast up to the last of
            -- them, a hit only at one of them, a late hit only at one's cast-delayed moment
            local cast = not sw.ranged and CastWithSwing(sw, now, long and long - 0.01 or (sw.only and sw.anims[#sw.anims]) or nil)
            local anim = sw.anims and SWING_QUICK.Near(sw.anims, d, SWING_QUICK.ANIM_TOL + slack)
            if (not sw.only and d >= sw.min - slack and d <= sw.max + slack) or anim then
                if cast then sw.waitLate = sw.waitLate or cast end
                return sw, d, false
            end
            -- (1.23.4) the later window, when your cast came before its hit (and before any hit in
            -- its normal window)
            local late = sw.own + SWING_QUICK.CastExtra(sw)
            local lateLong = cast and sw.lateCenters
                and SWING_QUICK.Near(sw.lateCenters, d, SWING_QUICK.ANIM_TOL + slack)
            -- a swing time learned here: in a raid a late hit only at one of its own late moments
            -- (SWING_QUICK.LateInWindow): the wide window beside them took strangers' hits, while
            -- every cast-delayed hit of the author's came within 0.006 s of its delay x 2.15 (the
            -- 2026-11-30 battleground logs). In a party and alone the wide window still finds swings
            -- the rules don't time, and few strangers' hits come there
            local wide = not (sw.only or (sw.learnedHere and sw.lateCenters and IsInRaid()))
            if cast and (sw.waitLate or not sw.cands) and (lateLong or wide and d >= late - SWING_QUICK.CastBefore(sw) - slack
                and d <= late + SWING_AFTER_CAST.after + slack) then
                sw.waitLate = sw.waitLate or cast
                return sw, d, true
            end
            if SWING_QUICK.Stretch(sw, now, d, hit) then return sw, d, false, true end
        end
    end
end

-- A tick of one of your DoTs on this mob: its learned school, on its learned beat.
-- tolerance: how far off the beat (DOT_TOLERANCE if not given)
local DOT_ON_BEAT = 0.12 -- Flame Shock ticks were 0.02-0.08s off the learned beat (in-game logs, 2026-11-06)
-- (1.21.0) Measured against the cast itself, a DoT ticks on an exact beat: all 29 Flame Shock tick
-- lines in the 2026-11-07 16:45 dungeon log came -0.011..+0.016 s from 3, 6, 9, 12 s after
-- UNIT_SPELLCAST_SUCCEEDED (13 casts). The "0.02-0.08 s off" above was off a learned period that
-- wasn't exact. A period learned from the Combat Log's tick lines is kept as exact.
local DOT_EXACT = 0.03
-- exactOnly: only DoTs whose period was learned exactly (from Combat Log lines), on that beat
local function DotFor(plate, school, now, tolerance, exactOnly)
    local list = dots[plate]
    if not list or not school then return end
    for _, d in pairs(list) do
        local name = d.name
        local info = DotInfo(name)
        local age = now - d.t0
        if info and info.school == school and age <= DOT_WATCH and (info.exact or not exactOnly) then
            local tol = info.exact and math.min(tolerance or DOT_TOLERANCE, DOT_EXACT) or (tolerance or DOT_TOLERANCE)
            local k = math.floor(age / info.period + 0.5)
            if k >= 1 and k <= info.ticks and math.abs(age - k * info.period) <= tol
                and not d.used[k] then
                d.used[k] = true
                return name, k
            end
        end
    end
end

------------------------------------------------------------------------
-- What the Combat Log teaches for when it's gone (1.21.0)
------------------------------------------------------------------------
-- While the Combat Log works, its lines say for sure which hits are yours. From those the addon
-- keeps two things about you, so that the fallback (no Combat Log, threat hidden in a group) can
-- go by facts instead of guesses:
--   - each DoT's exact period and tick count, from its tick lines (see DOT_EXACT, DOT_LEARN);
--   - which school procs off your swing and how long after PLAYER_SWING its hit comes. Dungeon log
--     2026-11-07 16:45: 80 Flametongue hits 0.02-0.09 s after the swing (78 of them 0.02-0.05 s),
--     while only 3 Fire hits of others' landed in 0.02-0.05 s after one of the author's 93 swings.
-- Nothing is learned from guesses in a group: in the simulator that "learned" Earth Shock as a DoT
-- from a hunter's Serpent Sting ticks, and 16-21% of what the fallback showed in a 5-man wasn't yours.

-- The longest period that fits at least 90% of a DoT's tick ages (4 or more), snapped to half
-- seconds (tick periods are whole or half seconds); with the most ticks seen at it.
-- (1.31.67) Fitted within DOT_LEARN, not DOT_EXACT: the game's files of the author's logs (30 of
-- them, anyone's 3 s DoTs and HoTs from their caster's cast) put every tick inside an instance
-- -0.016..+0.036 s off its beat, but in the open world -0.097..+0.115 s (about half within 0.03),
-- so outdoors no period was ever learned (the 2026-12-11 druid log: Moonfire's ticks +0.092,
-- +0.098, +0.105 off; its saved ages fit 3 s 49% at 0.03, 100% at 0.12). The 90% rule is what
-- keeps another spell's ticks out: Stormstrike's ages (the weapon proc's physical ticks) fit no
-- period at 0.12 either. A tick is matched as before (DOT_EXACT for the fallback's decisions).
local DOT_LEARN = 0.12
local function SnapHalf(p)
    local s = math.floor(p * 2 + 0.5) / 2
    if s > 0 and math.abs(s - p) <= DOT_LEARN then return s end
end

local function ExactPeriod(ages)
    if #ages < 4 then return end
    local best, bestTicks
    local tried = {}
    for _, a in ipairs(ages) do
        for k = 1, 8 do
            local p = SnapHalf(a / k)
            if p and p >= 1 and not tried[p] then
                tried[p] = true
                local fit, ticks = 0, 0
                for _, b in ipairs(ages) do
                    local kb = math.floor(b / p + 0.5)
                    if kb >= 1 and math.abs(b - kb * p) <= DOT_LEARN then
                        fit = fit + 1
                        if kb > ticks then ticks = kb end
                    end
                end
                if fit >= 0.9 * #ages and (not best or p > best) then best, bestTicks = p, ticks end
            end
        end
    end
    return best, bestTicks
end

local function LearnExactDot(name, school, age)
    if FFT.NeverTicks(name) then return end -- (1.32.3)
    FFT.learned.dotAges = FFT.learned.dotAges or {}
    local ages = FFT.learned.dotAges[name] or {}
    FFT.learned.dotAges[name] = ages
    ages[#ages + 1] = math.floor(age * 1000 + 0.5) / 1000
    while #ages > 40 do table.remove(ages, 1) end
    local period, ticks = ExactPeriod(ages)
    if not period then return end
    FFT.learned.dotPeriods = FFT.learned.dotPeriods or {}
    local old = FFT.learned.dotPeriods[name]
    if not (old and old.exact and old.period == period and old.ticks >= ticks) then
        FFT.learned.dotPeriods[name] = {period = period, ticks = math.max(ticks, (old and old.exact and old.period == period) and old.ticks or 0),
            school = school, exact = true}
        Log("  learned from the Combat Log: %s ticks every %.1fs, %d ticks (school %d)", name, period,
            FFT.learned.dotPeriods[name].ticks, school)
    end
end

local PROC_MAX = 0.2 -- a swing's proc: its hit this soon after PLAYER_SWING (seen 0.02-0.16 s)
local function NoteSwingProc(school, dt)
    FFT.learned.swingProcs = FFT.learned.swingProcs or {}
    local p = FFT.learned.swingProcs[school] or {}
    FFT.learned.swingProcs[school] = p
    p[#p + 1] = math.floor(dt * 1000 + 0.5) / 1000
    while #p > 40 do table.remove(p, 1) end
end

-- The window after PLAYER_SWING where your proc of this school lands: the middle 90% of the
-- delays seen (at least 5), with a frame's room each side. nil while not known.
local function ProcWindow(school)
    local p = FFT.learned.swingProcs and FFT.learned.swingProcs[school]
    if not p or #p < 5 then return end
    local s = {}
    for i, v in ipairs(p) do s[i] = v end
    table.sort(s)
    local lo = s[math.max(1, math.floor(#s * 0.05 + 1))]
    local hi = s[math.max(1, math.ceil(#s * 0.95))]
    return math.max(0, lo - 0.01), hi + 0.01
end

-- Your swing at this mob whose proc this hit can be (one proc per swing)
local function ProcSwingFor(plate, school, now, hit)
    local lo, hi = ProcWindow(school)
    if not lo then return end
    for _, sw in ipairs(swings) do
        local dt = now - sw.t
        if not sw.ranged and not sw.procUsed and sw.plate == plate and dt >= lo and dt <= hi then
            return sw, dt
        end
    end
end

-- Not by your totem's attack rhythm: another shaman's totem keeps the same beat, and two
-- identical totems can't be told apart by it (tried and dropped).

-- Called for each hit a Combat Log line of yours stood for (not one taken while something was
-- in the air). line.periodic: the line's color is a periodic damage event's.
local function LearnFromLine(plate, hit, now, line)
    local school = (not hit.miss) and hit.school or nil
    if not school then return end
    if line.periodic then
        local list = dots[plate]
        if not list then return end
        -- (1.31.64) a tick no spell of yours of its school on that mob explains, with one spell of
        -- yours there whose school isn't learned: a vote for that school (FFT.VoteSchool), one an
        -- application. A weapon's proc that only ticks ("Bigger Rock to the Face", physical, every
        -- 2 s: the game's files of the author's 2026-11 dungeon logs) never learned one, so it
        -- stood for any hit on its mob for 2.5 s as a spell on its way, and took icons from all.
        local known, unknown, nUnknown = false, nil, 0
        for key, d in pairs(list) do
            local age, s = now - d.t0, SpellSchool(d.name)
            if not key:find("#prev", 1, true) and age > 0.5 and age <= DOT_WATCH then
                if s == school then known = true elseif s == nil then nUnknown, unknown = nUnknown + 1, d end
            end
        end
        if not known and nUnknown == 1 then FFT.VoteSchool(unknown, school, "a tick on its mob") end
        -- (1.31.67) two spells of yours of this school begun in one frame (one GetTime) give a tick
        -- the same age: it teaches neither. The weapon proc "Bigger Rock to the Face" (a physical
        -- DoT, every 2 s) procs on Stormstrike's hit in its cast's frame, so its ticks fall on
        -- Stormstrike's beat: at DOT_LEARN's wider fit the 2026-11-14 08:47 replay learned
        -- "Stormstrike ticks every 2.0s, 3 ticks" and named 2 of the proc's ticks Stormstrike
        -- (a spell whose school isn't learned yet may be of this one: the proc's often isn't)
        local function Twin(d)
            for key, e in pairs(list) do
                local s = SpellSchool(e.name)
                if e ~= d and not key:find("#prev", 1, true) and (s == school or s == nil)
                    and math.abs(e.t0 - d.t0) <= 0.002 then return true end
            end
        end
        for key, d in pairs(list) do
            local age = now - d.t0
            if not key:find("#prev", 1, true) and SpellSchool(d.name) == school and age > 0.5 and age <= DOT_WATCH
                and not Twin(d) then
                LearnExactDot(d.name, school, age)
            end
        end
        return
    end
    if school == 1 then return end
    for _, c in ipairs(ownCasts) do
        if math.abs(now - c.t) <= SAME_MOMENT then return end -- your cast's own hit
    end
    for _, sw in ipairs(swings) do
        local dt = now - sw.t
        if not sw.ranged and sw.plate == plate and dt >= 0 and dt <= PROC_MAX then
            return NoteSwingProc(school, dt)
        end
    end
end
FFT.LearnFromLine = LearnFromLine

-- While threat is readable: a hit of yours that no cast explains may be a tick of a spell you
-- cast on that mob. On a steady beat after the cast, it's learned as that spell's DoT.
-- hidden: threat is hidden, so anyone's hit could be among these. Then only a spell whose own
-- hit on this mob was seen (same moment, its school) learns, and it takes 3 ticks on the beat.
-- Returns the spell's name if this hit itself is one of those ticks (to show it).
local function LearnDot(plate, hit, now, hidden)
    local list = dots[plate]
    if not list then return end
    local tickOf
    for _, d in pairs(list) do
        local name = d.name
        local age = now - d.t0
        if age > 0.5 and age <= DOT_WATCH and (not hidden or d.confirmed) and not FFT.NeverTicks(name) then
            local known = SpellSchool(name)
            local times
            if known then
                if known == hit.school then times = d.times end
            elseif not hidden then
                d.bySchool[hit.school] = d.bySchool[hit.school] or {}
                times = d.bySchool[hit.school]
            end
            if times then
                times[#times + 1] = age
                local found = ns.FindPeriod(times, 0.5, 0.2)
                if found and hidden and found.fits < 3 then found = nil end
                if found then
                    local k = math.floor(age / found.period + 0.5)
                    if k >= 1 and math.abs(age - k * found.period) <= 0.2 and not d.used[k] then
                        d.used[k] = true
                        tickOf = name
                    end
                    FFT.learned.dotPeriods = FFT.learned.dotPeriods or {}
                    local old = FFT.learned.dotPeriods[name]
                    -- (1.21.0) a period learned from the Combat Log is a fact: a guess doesn't replace it
                    if not (old and old.exact) and (not old or math.abs(old.period - found.period) > 0.2 or found.ticks > old.ticks) then
                        FFT.learned.dotPeriods[name] = {period = found.period, ticks = math.max(found.ticks, old and old.ticks or 0),
                            school = hit.school}
                        Log("  learned: %s ticks every %.2fs (school %d)%s", name, found.period, hit.school,
                            hidden and ", while threat was hidden" or "")
                    end
                end
            end
        end
    end
    return tickOf
end

-- While threat is readable: note which school your spells hit with, for the hidden times
local function LearnSchool(plate, hit, now)
    local school = hit.school
    if not school then return end
    -- right after your minion's cast the hit may be the minion's (your threat rises from your
    -- totem's damage too): too unclear to learn from
    for _, c in ipairs(minionCasts) do
        if now - c.t >= -SAME_MOMENT and now - c.t <= MINION_WINDOW then return end
    end
    local c = SameMomentCast(now, school)
    if not c then
        for _, f in ipairs(ownCasts) do
            local dt = now - f.t
            local known = SpellSchool(f.name)
            if not f.landed and f.plate == plate and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW and school ~= 1
                and (known == nil or known == school) then
                c = f
                break
            end
        end
    end
    if not c then return LearnDot(plate, hit, now) end
    c.landed = true
    if c.plate == plate and dots[plate] and dots[plate][c.name] then dots[plate][c.name].confirmed = true end
    FFT.learned.spellSchools = FFT.learned.spellSchools or {}
    if FFT.learned.spellSchools[c.name] ~= school then
        FFT.learned.spellSchools[c.name] = school
        Log("  learned: %s hits as school %d", c.name, school)
    end
end
FFT.LearnSchool = LearnSchool

-- Is this hit (or miss) one of your own actions? Decided at the end of the frame, since a
-- cast and its hit can arrive in either order within one frame.
-- While threat is hidden: learn a spell's school from its own moment, but only when every hit
-- of that moment on the mob you cast at has the same school (Earth Shock landing with a
-- Flame Shock tick teaches nothing)
local function NoteMoment(c, plate, school)
    if c.plate ~= plate or not school then return end
    if dots[plate] and dots[plate][c.name] then dots[plate][c.name].confirmed = true end
    if not FFT.SchoolOpen(c) then return end
    if not c.momentSchools then
        c.momentSchools = {}
        C_Timer.After(0.05, function()
            local only, count = nil, 0
            for sch in pairs(c.momentSchools) do only, count = sch, count + 1 end
            -- (1.33.1) a vote, as everywhere else: one groupmate's hit in that moment had taught it for good
            if count == 1 then FFT.VoteSchool(c, only, "its own moment") end
        end)
    end
    c.momentSchools[school] = true
end

-- Not a cast's or a swing's: a flying spell landing, a DoT tick, or someone else's
local function MatchRest(plate, hit, now)
    local school = hit.school
    -- (1.21.0, setting fallbackV2) only what the Combat Log taught for sure: see "What the Combat
    -- Log teaches for when it's gone"
    local v2 = db.fallbackV2
    -- (1.32.2) not in a raid or battleground: there someone's fire, holy or nature hit lands just
    -- after nearly every swing of yours. The author's 2026-12-06 AV recording, a 40-player boss with
    -- no Combat Log lines for 2 minutes (1233578-1233718): 2 of his procs shown and 14 strangers'
    -- hits (Flame Shock, Consecration, Serpent Sting, Seals); off in a raid, replayed with the game's
    -- files: 13 fewer strangers' hits shown, 1 fewer of his
    if v2 and not hit.miss and school and school ~= 1 and not IsInRaid() then
        local sw, dt = ProcSwingFor(plate, school, now, hit)
        if sw then
            sw.procUsed = true
            return ShowHit(plate, hit, ("your swing's proc, %.2fs after it"):format(dt))
        end
    end
    if school and school ~= 1 then
        local f = FlightFor(plate, school, now)
        if f then
            f.landed = true
            FFT.SetIcon(hit, f.spell, f.name) -- (1.31.62) the fallback names it
            return ShowHit(plate, hit, ("your %s, %.1fs in flight"):format(f.name, now - f.t))
        end
    end
    -- A DoT tick right on its beat first: in the 1.14.1 log (16:47) a Flame Shock tick 0.04s off
    -- its beat landed inside the totem's window and was taken as the totem's, and the totem's
    -- real hit then was taken as the tick. Ticks further off the beat are checked after.
    if not hit.miss then
        local name, k = DotFor(plate, school, now, DOT_ON_BEAT, v2)
        if name then FFT.SetIcon(hit, (dots[plate][name] or {}).spell, name); return ShowHit(plate, hit, ("your %s tick %d"):format(name, k)) end
    end
    -- before the flight votes, so your totem's hits don't teach your flying spells a school
    local m, dt = MinionFor(plate, hit, now)
    if m then
        if m.plate then m.claimed[plate] = true else m.any = true end
        if not db.showPet then
            Log("  drop %s (your %s, but pets are off)", S(hit.text), m.name)
            return
        end
        FFT.SetIcon(hit, m.id)
        -- totems and guardians show in their spell's school color (the author's choice, 1.14.3); your
        -- pet keeps the pet color, as its other hits do
        return ShowHit(plate, hit, ("your %s (%s), %.2fs after its cast%s"):format(m.name, m.unit, dt,
            m.plate and ", its target" or ""), m.unit == "pet" and "pet" or nil)
    end
    if school and school ~= 1 then VoteFlight(plate, school, now) end
    if not hit.miss and not v2 then
        local name, k = DotFor(plate, school, now)
        if name then FFT.SetIcon(hit, (dots[plate][name] or {}).spell, name); return ShowHit(plate, hit, ("your %s tick %d"):format(name, k)) end
        VoteMinion(plate, hit, now)
        -- not known yet: maybe it's teaching one of your DoTs its beat
        local learned = school and LearnDot(plate, hit, now, true)
        if learned then return ShowHit(plate, hit, ("your %s tick, just learned"):format(learned)) end
    end
    Log("  drop %s (not one of your actions)", S(hit.text))
end

------------------------------------------------------------------------
-- Combat Log mode: the game's own Combat Log says when you acted
------------------------------------------------------------------------
-- From Blizzard's Forever code (wow-ui-source forever 1.60.1.70790): Blizzard_CombatLogProcessor
-- turns every combat event that passes the Combat Log's current filter into
-- COMBAT_LOG_MESSAGE(text, r, g, b, order). The text can't be read, but r, g, b are plain numbers
-- (CombatLogSecureDocumentation), and the line's color comes from the filter's settings
-- (GenerateMessage: by source unit, or by event with lineColorPriority 3). The filters are
-- Blizzard_CombatLog's saved variable Blizzard_CombatLog_Filters, which addons can read.
-- Seen in game (2026-11-06, in a group): with a filter of only your and your pet's actions a line
-- came for each of your casts, ticks, totem attacks and heals, none for others', within 0.039 s
-- of its hit; a swing's comes with PLAYER_SWING, 0.46 s before its hit.
-- So: a hit is yours when one of your Combat Log messages came with it. Swings keep using
-- PLAYER_SWING. One message stands for one hit. Which mob it was can't be told: if two hits
-- land in the very same moment and only one is yours, either may be shown.
local CLOG_WINDOW = 0.06 -- a message and its hit: the same moment, or up to 0.039s apart (seen)
-- A line never comes after its hit: in every log a matched line came in its hit's frame or before
-- it. Taking lines from after a hit let someone else's hit a frame or more before yours take your
-- line (most of the simulator's wrong numbers). If a line ever does come after its hit, that hit
-- is dropped (precision over recall).
local LINE_AFTER_HIT = 0.001 -- the same frame (one GetTime) counts as with the hit
local clogMsgs = {}      -- {t, kind = "damage" | "swing" | "other" | "any", used}
-- 1.15.2: a projectile's line comes when the game decides the hit, its number when it lands:
-- Searing Totem's lines came 0.07-0.37s before their hits (1.15.1 log, 18:30). A hit with no line
-- in its moment may take an earlier unused line, but only while something of yours of its school
-- is in the air (see InTheAir), so a groupmate's hit of another school can't take it.
local CLOG_LOOKBACK = 0.5
local clog = {why = "not checked yet", ownSinceMsg = 0}
local SAME_FRAME = 0.002 -- events of one frame share one GetTime()

-- (1.20.0) When each of your casts finished (UNIT_SPELLCAST_SUCCEEDED "player", any spell), to tell
-- your cast lines from your totem's or pet's: the filter sends SPELL_CAST_SUCCESS for both. In the
-- dungeon log (2026-11-07 16:31) every cast of yours came in the same frame as its cast line (27 of
-- 27); the other 36 cast lines came with none, every ~2.4 s: Searing Totem's attacks.
local ownCastTimes = {}
function FFT:NoteCastFinished()
    local now = GetTime()
    ownCastTimes[#ownCastTimes + 1] = now
    while ownCastTimes[1] and now - ownCastTimes[1] > 3 do table.remove(ownCastTimes, 1) end
end

-- What a Combat Log event name means for matching
local function EventKind(event)
    -- melee: a swing's own miss is kept apart from its hit (1.17.0, for pets' and extra attacks' lines)
    if event:find("^SWING_MISSED") then return "swingMiss" end
    if event:find("^SWING_") then return "swing" end
    if event:find("CAST_SUCCESS") then return "cast" end -- (1.17.0) never stands for a hit
    -- (1.31.0) your dispels and broken crowd control (OWN_EVENTS): never stand for a hit
    if event:find("DISPEL_FAILED") then return "dispelFailed" end
    if event:find("STOLEN") then return "steal" end
    if event:find("AURA_BROKEN") then return "broke" end
    if event:find("DISPEL_DEBUFF") then return "cleanse" end
    if event:find("DISPEL") then return "purge" end
    if event:find("MISSED") then return "miss" end   -- SPELL_MISSED_RESIST, DAMAGE_SHIELD_MISSED...
    if event:find("DURABILITY") then return "other" end
    if event:find("DAMAGE") or event:find("LEECH") then return "damage" end -- LEECH: Drain Life-type (1.17.0)
    if event:find("INTERRUPT") then return "interrupt" end -- (1.16.0)
    if event:find("PERIODIC_HEAL") then return "hot" end -- (1.15.6)
    if event:find("HEAL") then return "heal" end
    if event == "PARTY_KILL" then return "kill" end -- (1.22.1) your killing blow; never stands for a hit
    return "other"
end

-- Can a line of this kind stand for this hit? A miss line only for a miss, a damage line only
-- for a hit that did damage ("any" when the filter's colors can't tell the kinds). Never a
-- glancing hit: only white swings glance (the game's file of the author's 2026-11-11 dungeon run:
-- 0 of 12,167 spell, DoT and ranged damage events, 462 of 4,275 swings).
local function KindFits(kind, hit)
    if kind == "any" then return true end
    if hit.miss then return kind == "miss" end
    return kind == "damage" and not hit.glancing
end

-- Which schools each line color has stood for, learned this session from moments with just one
-- hit and one line of yours: Thorns' "damage shield" color was always Nature, for example.
-- Used only to choose when hits outnumber your lines in a moment. Kept per session: it depends on
-- the character's spells.
local lineSchools = {} -- color key -> school -> count
-- (1.33.1) for /fft forget: what this session's votes said so far goes too, not only what they taught
function FFT.ForgetVotes()
    for _, t in ipairs({flightVotes, minionVotes, lineSchools, FFT.placedVotes, FFT.placedSeen}) do wipe(t) end
end

local function LineKnows(m, school)
    local s = school and lineSchools[m.key]
    return s and (s[school] or 0) >= 2 or false
end

local function SameColor(c, r, g, b)
    return type(c) == "table" and type(c.r) == "number" and math.abs(c.r - r) < 0.02
        and math.abs(c.g - g) < 0.02 and math.abs(c.b - b) < 0.02
end

-- Works out, from the Combat Log's current filter, whether its messages can tell yours:
-- "mine" when it only passes your and your pet's/guardians' actions, "color" when it also passes
-- what's done to you but colors each line by its source, otherwise not usable. With lines colored
-- by event, the color also tells what kind of event it was.
function FFT:ClogCheckFilter()
    clog.mode, clog.byEvent, clog.mineColors = nil, nil, nil
    local all = _G.Blizzard_CombatLog_Filters
    -- (1.33.1) the one the game applied last (FFT:ClogHook), when it was heard: the Combat Log's
    -- right-click menu on a unit applies a temporary one and leaves currentFilter as it was
    local f = clog.applied or type(all) == "table" and type(all.filters) == "table" and all.filters[all.currentFilter]
    local mine, pet = _G.COMBATLOG_FILTER_MINE, _G.COMBATLOG_FILTER_MY_PET
    if type(f) ~= "table" or type(f.filters) ~= "table" or not mine or not pet then
        clog.why = "the game's Combat Log isn't loaded"
        return
    end
    local sourceOnly = true
    for _, sub in pairs(f.filters) do
        if type(sub) == "table" then
            local hasSource, hasDest = false, false
            for flag, on in pairs(type(sub.sourceFlags) == "table" and sub.sourceFlags or {}) do
                if on then
                    hasSource = true
                    if flag ~= mine and flag ~= pet then
                        clog.why = "the Combat Log filter shows other people's actions too"
                        return
                    end
                end
            end
            for _, on in pairs(type(sub.destFlags) == "table" and sub.destFlags or {}) do
                if on then hasDest = true end
            end
            -- (1.17.0) a part whose flag lists are there but all off passes no one else's actions:
            -- Blizzard's ApplyFilterSettings gives zero flags an empty event list with
            -- COMBATLOG_FILTER_MINE (its "HACK", Blizzard_CombatLogProcessor.lua). "My actions" has
            -- such a part. Only a part with no flag lists at all passes everyone's.
            if not hasSource and not hasDest and type(sub.sourceFlags) ~= "table" and type(sub.destFlags) ~= "table" then
                clog.why = "the Combat Log filter shows everyone's actions"
                return
            end
            if hasDest then sourceOnly = false end
        end
    end
    local settings = type(f.settings) == "table" and f.settings or {}
    local colors = type(f.colors) == "table" and f.colors or {}
    if sourceOnly then
        clog.mode = "mine"
    elseif settings.lineColoring and settings.lineColorPriority == 1 and type(colors.unitColoring) == "table" then
        local mc = {colors.unitColoring[mine], colors.unitColoring[pet]}
        for flag, c in pairs(colors.unitColoring) do
            if flag ~= mine and flag ~= pet and type(c) == "table" then
                for _, m in ipairs(mc) do
                    if SameColor(m, c.r, c.g, c.b) then
                        clog.why = "in the Combat Log your lines have the same color as others'"
                        return
                    end
                end
            end
        end
        clog.mode, clog.mineColors = "color", mc
    else
        clog.why = "the Combat Log filter also shows what's done to you, and its colors can't tell whose"
        return
    end
    -- lines colored by event: their color tells the event (with highlighting as the game does it)
    if sourceOnly and settings.lineColoring and settings.lineColorPriority == 3 and type(colors.eventColoring) == "table" then
        local byEvent = {}
        for event, c in pairs(colors.eventColoring) do
            if type(event) == "string" and type(c) == "table" and type(c.r) == "number" then
                local r, g, b = c.r, c.g, c.b
                if settings.lineHighlighting and type(colors.highlightedEvents) == "table" and colors.highlightedEvents[event] then
                    r, g, b = math.min(r * 1.5, 1), math.min(g * 1.5, 1), math.min(b * 1.5, 1)
                end
                byEvent[#byEvent + 1] = {r = r, g = g, b = b, kind = EventKind(event),
                    periodic = event:find("PERIODIC") ~= nil, -- (1.21.0) a DoT's tick
                    shield = event:find("^DAMAGE_SHIELD") ~= nil} -- (1.31.23) Thorns and the like
            end
        end
        clog.byEvent = byEvent
    end
    clog.why = nil
end

-- Turns the messages on (they go off whenever the Combat Log window hides)
function FFT:ClogStart()
    if not db.useCombatLog then clog.mode = nil; clog.why = "turned off in the options"; return end
    if not db.enabled then clog.mode = nil; clog.why = "the addon is off"; return end -- (1.33.1)
    self:ClogCheckFilter()
    if not clog.mode then return end
    if Plain(C_CombatLog.AreFilteredEventsEnabled()) ~= true then
        local ok = pcall(C_CombatLog.SetFilteredEventsEnabled, true)
        Log("Combat Log messages turned on (%s)", ok and "ok" or "error")
    end
end

-- 1.17.0: kept on. Before, only at login and as a fight started: a Combat Log window hidden
-- mid-fight (a chat tab clicked) turned the lines off until the next fight, and every hit in
-- between went to the fallback.
-- seenBy: what noticed, for the log ("the switch": FFT:ClogHook, "the fight's check": FFT:ClogFight)
function FFT:ClogKeepOn(seenBy)
    if not (db and db.enabled and db.useCombatLog and clog.mode) then return end
    if Plain(C_CombatLog.AreFilteredEventsEnabled()) == false then
        local ok = pcall(C_CombatLog.SetFilteredEventsEnabled, true)
        Log("Combat Log messages had gone off (its window hid?): turned back on (%s), seen by %s",
            ok and "ok" or "error", seenBy or "a check")
    end
end

-- (1.31.44) No look every 2 seconds all session any more (1.17.0 - 1.31.43). The lines go off by a
-- call: the game's own code turns them off as the Combat Log window hides (Blizzard_CombatLog.lua,
-- the window's OnHide: C_CombatLog.SetFilteredEventsEnabled(false), its only caller with false).
-- So that call is heard, after it as hooksecurefunc does, and the lines are turned on again a
-- frame later, once the game's own script is through. Not yet seen in game: until a log shows
-- every "had gone off" line "seen by the switch", a fight keeps the old look (FFT:ClogFight), and
-- a fight's start still checks (FFT:ClogStart).
-- (1.33.1) And a filter picked (its button on the Combat Log tab) or changed while playing is checked
-- at once: the game's own code hands each one it uses to C_CombatLog.ApplyFilterSettings
-- (Blizzard_CombatLog.lua, Blizzard_CombatLog_QuickButton_OnClick). Before, only as the next fight began:
-- with "What happened to me?" picked in a fight your spells had no lines any more, and a line about a
-- hit on you gave someone else's hit to you.
function FFT:ClogHook()
    if clog.hooked or not hooksecurefunc or type(C_CombatLog.SetFilteredEventsEnabled) ~= "function" then return end
    clog.hooked = true
    if type(C_CombatLog.ApplyFilterSettings) == "function" then
        hooksecurefunc(C_CombatLog, "ApplyFilterSettings", function(settings)
            if IsSecret(settings) or type(settings) ~= "table" then return end
            clog.applied = settings
            if clog.checking then return end
            clog.checking = true
            C_Timer.After(0, function()
                clog.checking = false
                if not (db and db.enabled) then return end
                FFT:ClogStart()
                Log("the Combat Log's filter was changed: %s", FFT:ClogStatus())
            end)
        end)
    end
    hooksecurefunc(C_CombatLog, "SetFilteredEventsEnabled", function(on)
        if (not IsSecret(on) and on) or clog.pending then return end
        clog.pending = true
        C_Timer.After(0, function()
            clog.pending = false
            FFT:ClogKeepOn("the switch")
        end)
    end)
end

-- The old look every 2 seconds, only while a fight lasts (see FFT:ClogHook)
function FFT:ClogFight(on)
    if clog.ticker then clog.ticker:Cancel(); clog.ticker = nil end
    if on and db and db.enabled and db.useCombatLog and clog.mode then
        clog.ticker = C_Timer.NewTicker(2, function() FFT:ClogKeepOn("the fight's check") end)
    end
end

-- (1.31.18) The addon's own Combat Log filter (written at logout, FFT:WriteOwnClogFilter) is in
-- Filter.lua, and Blizzard's combat text settings (FFT:ApplyBlizzardText) in GameSettings.lua: this
-- file was at Lua's limit of 200 local variables.
FFT.DISPEL_KINDS = {purge = true, cleanse = true, steal = true, dispelFailed = true, broke = true}
-- The game loads a file new to the .toc only when it starts, not on /reload: updated while the
-- game runs, this file would call what isn't there yet. So each of those files' functions
-- called from outside it starts as one that does nothing, and login says to restart the game.
function FFT.NotLoaded() end
for _, name in ipairs({"OwnFilterInUse", "OwnFilterReady", "SetupReminder", "WriteOwnClogFilter", -- Filter.lua
    "ApplyBlizzardText", "ApplyBlizzardCombatTextFrame", "CombatTextState", "RestoreBlizzardTextForLogout",
    "LogCombatTextCVars", "ResetBlizzardCVars", "TotemPlatesReminder", "EnemyPlatesNotice", "ListCVars",
    "FeedWanted", -- GameSettings.lua
    "SeedSpell", "SchoolFact", "SeedMinion", "NoDamage", "NoDirectHit", "GivesCombo", "MomentFact", "TrapFor", "UnseenSearing",
    "FixedBeat", "NeverTicks", "NoteHaste", "HastenedOff",
    "BuffStrikes", "SpellStatus", -- Spells.lua (1.31.70)
    "ClassProc", "NoteProc", -- Classes.lua (1.31.71)
    "ForgetHots", "ForgetGiven"}) do -- Heals.lua, Alerts.lua (1.32.3)
    FFT[name] = FFT.NotLoaded
end

function FFT:ClogActive()
    if not clog.mode then return false end
    if Plain(C_CombatLog.AreFilteredEventsEnabled()) ~= true then return false end
    -- messages stopped (somewhere the game restricts them?): 4 of your swings and attack casts in a
    -- row brought none, so the other ways of matching take over until one comes. Counted, not
    -- timed: in the 1.15.1 log a fight opened with Purge (no damage line) after a long quiet
    -- spell, and a time rule wrongly switched over. Your swings always bring a line.
    if clog.ownSinceMsg >= 4 then return false end
    return true
end

function FFT:ClogStatus()
    local pending = ""
    if db.useCombatLog and db.ownClogFilter and self:OwnFilterInUse() == false then
        pending = " The addon's own Combat Log filter (Forever Floating Text) takes over after your next /reload or login."
    end
    if not clog.mode then return "not used: " .. tostring(clog.why) .. "." .. pending end
    if not self:ClogActive() then
        if Plain(C_CombatLog.AreFilteredEventsEnabled()) ~= true then return "its messages are off (/fft clog turns them on)" end
        return "your last swings and casts brought no lines: matching by your swings, casts and threat meanwhile"
    end
    -- (1.17.1) say whether lines are colored by event: "only your actions" alone read like
    -- Blizzard's "My actions" filter in the 2026-11-07 log, though Forever Floating Text was in use
    local mode = clog.mode == "mine" and "the filter shows only your actions" or "your lines are told apart by their color"
    if clog.byEvent then mode = mode .. ", colored by event" end
    return ("in use (%s).%s"):format(mode, pending)
end

-- (1.21.2) Said in chat once per session, the first time a hit in a group goes to the fallback
-- while the Combat Log is meant to be used. Since 1.21.0 the fallback shows only hits it's sure of,
-- so fewer numbers show, and without a word that looks like the addon broke (the author chose this).
-- Not solo: there your threat still tells your hits. Not with the Combat Log turned off in the
-- options: that was chosen. The reason is ClogStatus's, the same /fft status gives.
local fallbackNoticed = false
function FFT:FallbackNotice()
    if fallbackNoticed or not db.useCombatLog or not IsInGroup() then return end
    fallbackNoticed = true
    local status = self:ClogStatus()
    Print("Combat Log: " .. status)
    Print("  " .. (db.fallbackV2 and "Until it's back, only hits that are surely yours show, so fewer numbers show, and heals go by your casts."
        or "Until it's back, your hits are matched by your swings, casts and threat, less surely in a group.")
        .. " /fft clog checks it again, /fft status says more. (Said once per session.)")
    Log("fallback notice said: %s", status)
end

-- A Combat Log message: keep it if it's one of yours
-- Second value (1.21.0): true when every event of that color is periodic (a DoT's tick)
-- Third value (1.31.23): true when every event of that color is a damage shield's
-- (1.33.1) nil: a color none of the filter's events has, so not a line of it (another filter's, picked
-- just now). Before, "any": it could stand for any hit. The grey the game gives an event with no color
-- of its own (CombatLogProcessor) still can be one of yours in a filter of the player's.
local function ClogKind(r, g, b)
    if not clog.byEvent then return "any", false, false end
    local kind, periodic, shield
    for _, e in ipairs(clog.byEvent) do
        if SameColor(e, r, g, b) then
            if kind and kind ~= e.kind then return "any", false, false end
            kind = e.kind
            periodic = (periodic == nil or periodic) and e.periodic
            shield = (shield == nil or shield) and e.shield
        end
    end
    if not kind and not SameColor({r = 0.5, g = 0.5, b = 0.5}, r, g, b) then return nil end
    return kind or "any", periodic == true, shield == true
end

-- 1.17.0: Blizzard replays old lines into its Combat Log window (Blizzard_CombatLog loading at login
-- or /reload, a filter button clicked, chat settings changed: RefilterEntries) as COMBAT_LOG_MESSAGE
-- too, one per frame, with order = Oldest (CombatLogSecureDocumentation: payload message, r, g, b,
-- order; CombatLogProcessor:ProcessCurrentEntry). They're history: taken as new, someone else's hit
-- could take one, so they're skipped. A secret order can't be told, so such a line counts as new (logged once).
local ORDER_OLDEST = (Enum and Enum.CombatLogMessageOrder and Enum.CombatLogMessageOrder.Oldest) or 1
local lastReplay = 0

-- What is a Combat Log line's text to an addon? COMBAT_LOG_MESSAGE's message is "a preformatted
-- combat log message protected by a |K string wrapper" (CombatLogSecureDocumentation.lua). In the
-- author's logs: a plain string, not a secret value, 6 to 9 characters (`|Ky1018|k`), a token the
-- game fills in when it draws it. So a line's text can't be read. Still logged, in case the game
-- changes it: the first 5 lines of a recording and the first 2 of every fight after.
-- Groupmates' casts do reach an addon in a dungeon (UNIT_SPELLCAST_SUCCEEDED for party1-4), but
-- only spells with a cast time, and with the spell hidden: nothing that tells a groupmate's melee
-- hit from yours.
-- Nothing reads an amount from a drawn line, its width or its glyphs: that would be reading what
-- the game hides (tried and shelved, the author's call: a number that is only drawn can't be
-- shortened, summed or styled).
FFT.Probe = {}
function FFT.Probe.Line(text)
    local probe = FFT.probe
    if not logging or probe.lines >= 5 then return end
    probe.lines = probe.lines + 1
    local secret = IsSecret(text)
    local what = ""
    if not secret and type(text) == "string" then
        what = (", length %d, starts %q"):format(#text, text:sub(1, 60))
    end
    if not probe.fs then
        probe.fs = holder:CreateFontString(nil, "OVERLAY")
        probe.fs:SetFont(STANDARD_TEXT_FONT, 12, "")
        probe.fs:Hide()
    end
    local drawn = pcall(probe.fs.SetText, probe.fs, text)
    Log("probe: line text is a %s, secret %s%s; SetText %s", type(text), tostring(secret), what, drawn and "took it" or "refused it")
end

-- (1.31.43) What the game says it hides, log only and in /fft status. C_Secrets answers "would
-- this be hidden" without a read (SecretPredicateAPIDocumentation.lua: ShouldAurasBeSecret,
-- ShouldUnitPowerBeSecret(unit, powerType), ShouldUnitThreatValuesBeSecret(unit, mobUnit) ...,
-- and the fixed level of a power type or spell: GetPowerTypeSecrecy, GetSpellCastSecrecy,
-- GetSpellCooldownSecrecy, GetSpellAuraSecrecy -> Enum.SecrecyLevel, SecretWrapperConstants-
-- Documentation.lua: NeverSecret 0, AlwaysSecret 1, ContextuallySecret 2). Until now each such
-- fact came from a read that failed in one of the author's logs, in the place that log was made;
-- these lines put the game's own answer into every recording. No rule uses them.
-- Every call is guarded: a function this client lacks, an error or a hidden answer is "not
-- answered", never an error and never taken for a no.
function FFT.Probe.Ask(name, ...)
    local fn = C_Secrets and C_Secrets[name]
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return Plain(v)
end

FFT.Probe.LEVELS = {[0] = "never", [1] = "always", [2] = "by context"}
function FFT.Probe.Level(name, id)
    local v = FFT.Probe.Ask(name, id)
    return FFT.Probe.LEVELS[v] or "?"
end

-- An enum's names in the order of their values ({Mana = 0, Rage = 1} -> {"Mana", "Rage"})
function FFT.Probe.Names(enum)
    local list = {}
    if type(enum) ~= "table" then return list end
    for name, value in pairs(enum) do
        if type(name) == "string" and type(value) == "number" then list[#list + 1] = name end
    end
    table.sort(list, function(a, b) if enum[a] ~= enum[b] then return enum[a] < enum[b] end return a < b end)
    return list
end

function FFT.Probe.Exists(unit)
    local ok, there = pcall(UnitExists, unit)
    return ok and Plain(there) == true
end

-- The addon restrictions in effect, with their state (RestrictedActionsDocumentation.lua:
-- GetAddOnRestrictionState; at PLAYER_REGEN_DISABLED the Combat one reads "activating")
function FFT.Probe.Restrictions()
    local types = Enum and Enum.AddOnRestrictionType
    if not (C_RestrictedActions and types) then return "not answered" end
    local states = {}
    for name, value in pairs(Enum.AddOnRestrictionState or {}) do states[value] = name:lower() end
    local on = {}
    for _, name in ipairs(FFT.Probe.Names(types)) do
        local state
        if C_RestrictedActions.GetAddOnRestrictionState then
            local ok, v = pcall(C_RestrictedActions.GetAddOnRestrictionState, types[name])
            v = ok and Plain(v) or nil
            if v ~= nil and v ~= 0 then state = states[v] or tostring(v) end
        elseif C_RestrictedActions.IsAddOnRestrictionActive then
            local ok, v = pcall(C_RestrictedActions.IsAddOnRestrictionActive, types[name])
            if ok and Plain(v) then state = "active" end
        end
        if state then on[#on + 1] = name .. " " .. state end
    end
    return #on > 0 and table.concat(on, ", ") or "none"
end

-- What would be hidden right now: your own values, your target's, a mob's with a nameplate, a
-- groupmate's, your pet's and the totem slots. One text: "hidden: ...; readable: ...".
function FFT.Probe.Hidden()
    local P = FFT.Probe
    if not C_Secrets then return "not answered (the game has no C_Secrets)" end
    local hidden, readable, unknown = {}, {}, {}
    local function Put(label, v)
        local list = v == nil and unknown or v and hidden or readable
        list[#list + 1] = label
    end
    Put("auras", P.Ask("ShouldAurasBeSecret"))
    Put("cooldowns", P.Ask("ShouldCooldownsBeSecret"))
    Put("stats", P.Ask("ShouldUnitStatsBeSecret"))
    Put("your power", P.Ask("ShouldUnitPowerBeSecret", "player"))
    Put("your power max", P.Ask("ShouldUnitPowerMaxBeSecret", "player"))
    Put("your health max", P.Ask("ShouldUnitHealthMaxBeSecret", "player"))
    Put("your casts", P.Ask("ShouldUnitSpellCastingBeSecret", "player"))
    -- a mob's nameplate: the one with the lowest number, so that two looks ask the same one
    local plateUnit
    for _, p in pairs(plates) do
        if type(p.unit) == "string" and (not plateUnit or p.unit < plateUnit) and P.Exists(p.unit) then
            plateUnit = p.unit
        end
    end
    for _, unit in ipairs({"target", plateUnit or false, "party1", "pet"}) do
        if unit and P.Exists(unit) then
            Put(unit .. " name", P.Ask("ShouldUnitIdentityBeSecret", unit))
            Put(unit .. " health max", P.Ask("ShouldUnitHealthMaxBeSecret", unit))
            Put(unit .. " casts", P.Ask("ShouldUnitSpellCastingBeSecret", unit))
            if unit == "target" or unit == plateUnit then
                Put("your threat on " .. unit, P.Ask("ShouldUnitThreatValuesBeSecret", "player", unit))
                Put("your threat state on " .. unit, P.Ask("ShouldUnitThreatStateBeSecret", "player", unit))
            end
        end
    end
    if plateUnit and P.Exists("target") then
        Put("is target " .. plateUnit, P.Ask("ShouldUnitComparisonBeSecret", "target", plateUnit))
        local can = P.Ask("CanCompareUnitTokens", "target", plateUnit)
        if can == false then unknown[#unknown + 1] = "target and " .. plateUnit .. " can't be compared" end
    end
    local slots, same = {}, true
    for slot = 1, 4 do
        slots[slot] = P.Ask("ShouldTotemSlotBeSecret", slot)
        if slots[slot] ~= slots[1] then same = false end
    end
    if same then
        Put("totem slots", slots[1])
    else
        for slot = 1, 4 do Put("totem slot " .. slot, slots[slot]) end
    end
    local text = ("hidden: %s; readable: %s"):format(#hidden > 0 and table.concat(hidden, ", ") or "nothing",
        #readable > 0 and table.concat(readable, ", ") or "nothing")
    if #unknown > 0 then text = text .. "; not answered: " .. table.concat(unknown, ", ") end
    return text
end

-- The power types by their fixed level: UnitPower is hidden "for power types not explicitly
-- flagged as being never secret" (SecretPredicatesDocumentation.lua, SecretWhenUnitPowerRestricted).
-- A type's level is its own, whoever asks: a shaman's log answers for rage and combo points too.
function FFT.Probe.PowerTypes()
    if not (C_Secrets and C_Secrets.GetPowerTypeSecrecy and Enum and Enum.PowerType) then return "not answered" end
    local by = {}
    for _, name in ipairs(FFT.Probe.Names(Enum.PowerType)) do
        local level = FFT.Probe.Level("GetPowerTypeSecrecy", Enum.PowerType[name])
        by[level] = by[level] or {}
        table.insert(by[level], name)
    end
    local parts = {}
    for _, level in ipairs({"never", "by context", "always", "?"}) do
        if by[level] then
            parts[#parts + 1] = (level == "?" and "not answered" or level) .. ": " .. table.concat(by[level], ", ")
        end
    end
    return #parts > 0 and table.concat(parts, "; ") or "not answered"
end

-- A spell's name for a log line: "?" when the game gives none
function FFT.Probe.SpellName(id)
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if not ok or name == nil then return "?" end
    return S(name)
end

-- A spell's fixed levels, as a cast, a cooldown and an aura
function FFT.Probe.SpellLevels(id)
    local P = FFT.Probe
    return ("as a cast %s, as a cooldown %s, as an aura %s"):format(P.Level("GetSpellCastSecrecy", id),
        P.Level("GetSpellCooldownSecrecy", id), P.Level("GetSpellAuraSecrecy", id))
end

-- Once per recording: what never changes. The buffs are the ones the procs are told by (Procs.lua).
FFT.Probe.BUFFS = {408505, 408501, 16246} -- Maelstrom Weapon, Maelstrom Ready!, Clearcasting
function FFT.Probe.Fixed()
    if not logging then return end
    local P = FFT.Probe
    local has = P.Ask("HasSecretRestrictions")
    Log("probe: the game hides values in this client: %s; power types hidden: %s",
        has == nil and "not answered" or tostring(has), P.PowerTypes())
    if not C_Secrets then return end
    for _, id in ipairs(P.BUFFS) do
        Log("probe: %s (%d) hidden %s", P.SpellName(id), id, P.SpellLevels(id))
    end
end

-- At a fight's start, and a second into it when the answer has changed by then (the Combat
-- restriction is only "activating" at PLAYER_REGEN_DISABLED, and a target or a nameplate may come)
function FFT.Probe.Fight()
    if not logging then return end
    local P = FFT.Probe
    local first = P.Hidden() .. "; restrictions: " .. P.Restrictions()
    Log("probe: the game says %s", first)
    C_Timer.After(1, function()
        if not logging then return end
        local again = P.Hidden() .. "; restrictions: " .. P.Restrictions()
        if again ~= first then Log("probe: a second into the fight the game says %s", again) end
    end)
end

-- Each spell of yours at its first cast in a recording: its fixed levels
function FFT.Probe.Spell(id)
    if not logging then return end
    id = Plain(id)
    if type(id) ~= "number" or not C_Secrets then return end
    local seen = FFT.probe.spells
    if not seen then seen = {}; FFT.probe.spells = seen end
    if seen[id] then return end
    seen[id] = true
    Log("probe: %s (%d) hidden %s", FFT.Probe.SpellName(id), id, FFT.Probe.SpellLevels(id))
end

function FFT:OnClogMessage(r, g, b, order)
    if not clog.mode then return end
    if IsSecret(order) then
        if not clog.orderSecretSeen then Log("Combat Log line with a secret order: can't tell replayed ones") end
        clog.orderSecretSeen = true
    elseif order == ORDER_OLDEST then
        clog.replayed = (clog.replayed or 0) + 1
        local now = GetTime()
        if now - lastReplay > 2 then Log("Combat Log is replaying old lines (skipped)") end
        lastReplay = now
        return
    end
    r, g, b = Plain(r), Plain(g), Plain(b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return end
    if clog.mode == "color" and not (SameColor(clog.mineColors[1], r, g, b) or SameColor(clog.mineColors[2], r, g, b)) then
        return
    end
    local now = GetTime()
    local kind, periodic, shield = ClogKind(r, g, b)
    if not kind then
        if logging then Log("a Combat Log line of a color the filter doesn't use (%.2f %.2f %.2f): left out", r, g, b) end
        return
    end
    clog.ownSinceMsg = 0
    local proc = kind == "cast" and FFT.procCastAt and math.abs(now - FFT.procCastAt) <= SAME_FRAME or nil
    if proc then FFT.procCastAt = nil end -- (1.31.0) one line for one notice (FFT.NoteProcCast)
    clogMsgs[#clogMsgs + 1] = {t = now, kind = kind, periodic = periodic, key = ("%.2f %.2f %.2f"):format(r, g, b),
        proc = proc, shield = shield}
    while clogMsgs[1] and now - clogMsgs[1].t > 2 do table.remove(clogMsgs, 1) end
    -- (1.31.42) a direct damage line just now: the hit of it is the next event (SWING_QUICK.NotAfterLine)
    if kind == "damage" and not periodic and not shield then FFT.lineJust = now end
    Log("your Combat Log line: %s (%.2f %.2f %.2f, order %s)", kind, r, g, b, S(order))
    -- (1.22.1) only when the color says PARTY_KILL for sure (filter colored by event): replayed
    -- lines were skipped above, and "any" (colors can't tell) never counts
    if kind == "miss" then FFT.MissLine(now) end -- (1.31.16) an instant spell that missed has landed
    if kind == "kill" and self.OnKillingBlow then self:OnKillingBlow() end
    if kind == "kill" then SWING_QUICK.KillProc(now) end -- (1.31.20) Windfury on a swing that kills
    if FFT.DISPEL_KINDS[kind] and self.OnDispelLine then self:OnDispelLine(kind) end -- (1.31.0) Notices.lua
end

function FFT:NoteOwnAction() clog.ownSinceMsg = clog.ownSinceMsg + 1 end

-- (1.31.0) The game's proc notice (Procs.lua) at t: the game also logs the proc as a cast of yours
-- (SPELL_CAST_SUCCESS "Maelstrom Ready!", 408501, the author's 2026-11-12 09:01 file), so a cast line
-- comes in that frame with no cast of yours: what a totem's attack looks like in a dungeon
-- (MinionCastLine, TotemLinesOwed). That line is marked as the proc's, whichever comes first.
FFT.NoteProcCast = function(t)
    for i = #clogMsgs, 1, -1 do
        local m = clogMsgs[i]
        if math.abs(m.t - t) > SAME_FRAME then break end
        if m.kind == "cast" and not m.proc then m.proc = true; return end
    end
    FFT.procCastAt = t -- its line hasn't come yet
end

-- When the kind of a message can't be told, a swing's own message (it comes with PLAYER_SWING)
-- is set aside so it can't stand for someone else's hit in that moment
local function SetAsideSwingMessages()
    for _, sw in ipairs(swings) do
        if not sw.clogDone then
            sw.clogDone = true
            for _, m in ipairs(clogMsgs) do
                if not m.used and m.kind == "any" and math.abs(m.t - sw.t) <= 0.02 then
                    m.used = true
                    break
                end
            end
        end
    end
end

-- Heals.lua asks (1.15.6): is there an unused heal line of yours with this heal? Returns how far
-- apart they were and the line's kind ("heal", "hot", or "any" when colors can't tell), or nil.
-- A heal's line came 0.006-0.007s before its UNIT_COMBAT in the logs (2026-11-06, Healing Wave and
-- First Aid ticks), so the same window as for damage.
-- (1.32.1) refuse (optional): {heal = true} or {hot = true}, kinds this heal can't take (Heals.lua)
function FFT:ClogTakeHealLine(now, refuse)
    SetAsideSwingMessages()
    local best, bestD
    for _, m in ipairs(clogMsgs) do
        local d = math.abs(m.t - now)
        if not m.used and d <= CLOG_WINDOW and (m.kind == "heal" or m.kind == "hot" or m.kind == "any")
            and not (refuse and refuse[m.kind]) and (not best or d < bestD) then
            best, bestD = m, d
        end
    end
    if not best then return nil end
    best.used = true
    return best.t - now, best.kind
end
-- (1.32.1) Were heal lines of both kinds ("heal" and "hot") of yours within `within` s of this moment,
-- taken or not? Then a heal that could be either took one of them by its time alone (Heals.lua).
function FFT:ClogHealMixed(now, within)
    local heal, hot = false, false
    for _, m in ipairs(clogMsgs) do
        if math.abs(m.t - now) <= within then
            if m.kind == "heal" then heal = true elseif m.kind == "hot" then hot = true end
        end
    end
    return heal and hot
end
-- (1.33.1) How many heal lines of yours of this moment no heal has taken yet: at once (or of a kind the
-- colors can't tell), and ticks
function FFT:ClogHealLines(now)
    local heals, ticks = 0, 0
    for _, m in ipairs(clogMsgs) do
        if not m.used and math.abs(m.t - now) <= CLOG_WINDOW then
            if m.kind == "heal" or m.kind == "any" then heals = heals + 1 elseif m.kind == "hot" then ticks = ticks + 1 end
        end
    end
    return heals, ticks
end
FFT.CLOG_WINDOW = CLOG_WINDOW

-- Can the Combat Log's line colors tell event kinds apart (the filter colors lines by event)?
function FFT:ClogKindsKnown() return clog.byEvent ~= nil end

-- An unused interrupt line of yours near this moment (1.16.0); how far apart, or nil
function FFT:ClogTakeInterruptLine(now)
    local best, bestD
    for _, m in ipairs(clogMsgs) do
        local d = math.abs(m.t - now)
        if not m.used and d <= CLOG_WINDOW and m.kind == "interrupt" and (not best or d < bestD) then
            best, bestD = m, d
        end
    end
    if not best then return nil end
    best.used = true
    return best.t - now
end

-- Something of yours of this school still on its way: your totem's or pet's attack (its cast up
-- to 1.5s before: Searing Totem's cast-to-hit was up to 1.11s in the 1.15.1 log) or a spell of
-- yours not landed yet. Instant casts are marked landed when their hit is matched (MarkLanded).
-- (1.20.0) Is this school one your totems or pet were seen to attack with (learned by spell ID)?
local function IsMinionSchool(school)
    for _, s in pairs(FFT.learned.minionSchools or {}) do
        if s == school then return true end
    end
    return false
end

-- A cast line of yours with no cast of yours in its frame: your totem's or pet's attack, seen
-- without its nameplate (in dungeons there is none). Cast line to damage line 0-0.53 s, damage line
-- to hit 0-0.18 s (the author's 2026-11-07 dungeon log). One such line stands for one late hit.
-- Returns the line, or nil.
local function MinionCastLine(now)
    for _, m in ipairs(clogMsgs) do
        local dt = now - m.t
        if m.kind == "cast" and not m.airUsed and not m.proc and dt > 0 and dt <= 1.5 then
            local lines, own, used = 0, 0, 0
            for _, x in ipairs(clogMsgs) do
                -- (1.31.0) a game proc's cast line is neither yours nor a totem's (FFT.NoteProcCast)
                if x.kind == "cast" and not x.proc and math.abs(x.t - m.t) <= SAME_FRAME then
                    lines = lines + 1
                    if x.airUsed then used = used + 1 end
                end
            end
            for _, t in ipairs(ownCastTimes) do
                if math.abs(t - m.t) <= SAME_FRAME then own = own + 1 end
            end
            if lines - own > used then
                m.name = m.name or "totem's or pet's attack"
                return m
            end
        end
    end
end

local function InTheAir(school, now, plate)
    if not school or school == 1 then return nil end
    for _, c in ipairs(minionCasts) do
        local dt = now - c.t
        if not c.clogUsed and dt >= 0 and dt <= 1.5 and MinionSchool(c.id) == school then return c end
    end
    -- only a school your totem or pet was seen to use: anyone's Fire hit could otherwise take it
    if IsMinionSchool(school) then
        local line = MinionCastLine(now)
        if line then return line end
    end
    -- (1.31.16) at the mob it was cast at (plate given): with every spell's school learned now, a
    -- spell that missed stays "on its way" its whole 2.5 s, and a stranger's hit of its school on
    -- another mob could take an unused line of yours meanwhile
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        if not c.landed and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW and SpellSchool(c.name) == school
            and (plate == nil or c.plate == nil or c.plate == plate) then return c end
    end
end

-- A hit of yours was matched: what it was the hit of is no longer on its way
-- In the cast's own moment only a hit that can be the cast's, not one of another school than the
-- spell was learned to hit as (a Flame Shock tick in an instant Lightning Bolt's frame marked the
-- bolt landed, and its own hit was dropped: the author's 2026-11-13 10:28 dungeon log).
-- momentOnly: the hit came in the frame of your pet's or totem's own attack of its school, so it
-- says nothing of a spell cast earlier (a hunter's 2026-11-20 log: the pet's Claw marked Summon
-- Hawk landed).
-- miss (1.31.68): the hit was a miss; one in its moment isn't a cast's with a cast bar, whose miss
-- comes when it lands (FFT.HadCastBar: Thorns resisted as Wrath's cast ended marked Wrath landed)
-- plate (1.31.71): a spell in the air at another mob hasn't landed: a Multi-Shot's hit on a second mob
-- marked the hunter's Auto Shot landed, whose own hit was dropped
local function MarkLanded(school, now, momentOnly, miss, plate)
    for _, c in ipairs(ownCasts) do
        if not c.landed and math.abs(now - c.t) <= SAME_MOMENT and not (miss and FFT.HadCastBar(c.name)) then
            local known = SpellSchool(c.name)
            if not (school and known and known ~= school) then c.landed = true; return end
        end
    end
    if not school or momentOnly then return end
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        if not c.landed and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW and SpellSchool(c.name) == school
            and not (c.plate and plate and c.plate ~= plate) then
            c.landed = true
            return
        end
    end
    -- (a totem's attack is only used up by a late match: a DoT tick of its school in its line's
    -- moment can't be told from the totem's own hit, and mustn't use it up)
end

-- The unused line of yours that can stand for this hit: one in its moment (the closest), or else
-- an earlier one while something of yours of its school is in the air (the oldest, as lines come
-- in the order of their hits). Returns the line, and what was in the air if that was needed.
-- (in its moment, a line whose color has stood for this hit's school goes first)
-- A line from an earlier frame counts only while something of yours of the hit's school is in the
-- air: in the author's 2026-11-10 15:25 dungeon log (the game's file beside it) 249 of 262 hits
-- shown by a line had it in their own frame, and of the 13 with an older one 7 were strangers',
-- most taking a Windfury proc's lines, which wait 0.23 s for their own hits.
-- shieldOnly: only a damage shield's line (FFT.SchoolPossible); notAfter: the hit didn't come
-- right after a damage line, so no direct damage line of its frame is its (ClogDecide)
local function ClogFind(now, hit, plate, shieldOnly, notAfter)
    SetAsideSwingMessages()
    local school = (not hit.miss) and hit.school or nil
    local best, bestD, bestKnows, bestEarly
    local air, asked
    for _, m in ipairs(clogMsgs) do
        local d = math.abs(m.t - now)
        if not m.used and d <= CLOG_WINDOW and m.t - now <= LINE_AFTER_HIT and KindFits(m.kind, hit)
            and (not shieldOnly or m.shield)
            and not (notAfter and d <= SAME_FRAME and m.kind == "damage" and not m.periodic and not m.shield) then
            local early = now - m.t > SAME_FRAME
            if early and not asked then
                asked = true
                air = (not hit.miss) and InTheAir(hit.school, now, plate) or nil
            end
            if not early or air then
                local knows = LineKnows(m, school)
                if not best or (bestEarly and not early)
                    or (early == bestEarly and ((knows and not bestKnows) or (knows == bestKnows and d < bestD))) then
                    best, bestD, bestKnows, bestEarly = m, d, knows, early
                end
            end
        end
    end
    if best then return best, bestEarly and air or nil end
    if hit.miss then return nil end
    if not asked then air = InTheAir(hit.school, now, plate) end
    if not air then return nil end
    for _, m in ipairs(clogMsgs) do
        local d = now - m.t
        -- (1.20.0) never a line from before that cast: it was some other hit's
        if not m.used and d > CLOG_WINDOW and d <= CLOG_LOOKBACK and KindFits(m.kind, hit)
            and (not shieldOnly or m.shield) and not (air.t and m.t < air.t - SAME_FRAME) then
            return m, air
        end
    end
end

-- How many of your unused lines in this hit's moment could stand for it, and does one of them
-- know its school (for choosing, see ClogResolveFrame)
local function LinesInMoment(now, hit, plate)
    local n, knows = 0, false
    local school = (not hit.miss) and hit.school or nil
    local air, asked
    for _, m in ipairs(clogMsgs) do
        local fits = not m.used and math.abs(m.t - now) <= CLOG_WINDOW and m.t - now <= LINE_AFTER_HIT
            and KindFits(m.kind, hit)
        if fits and now - m.t > SAME_FRAME then -- (1.28.14) from an earlier frame: see ClogFind
            if not asked then
                asked = true
                air = (not hit.miss) and InTheAir(hit.school, now, plate) or nil
            end
            fits = air ~= nil
        end
        if fits then
            n = n + 1
            if LineKnows(m, school) then knows = true end
        end
    end
    return n, knows
end

------------------------------------------------------------------------
-- Lines that come long before their hits (1.17.0)
------------------------------------------------------------------------
-- Melee lines come when the game decides the blow, its hit with the animation later (your swing:
-- 0.46 s, these logs). So each melee line gets a role once its frame is over. One per PLAYER_SWING of
-- yours in that frame is your swing's (matched by the swing timer, as before); any other is an
-- "orphan": your pet's swing or an extra attack of yours (Windfury, Sword Specialization), which
-- send no PLAYER_SWING. Seen there: a Succubus's blows came 0.57-1.0 s after their lines; extra
-- attacks are predicted to land like swings (not yet seen in any log).
-- Also from there: a shot's (Auto Shot, wand) hit comes after its PLAYER_SWING (an estimate: not in the author's
-- logs yet). A proc on your swing could land with the swing's hit; the 1.17.0 solo log (2026-11-07 08:39, 382728-382741) says no for Flametongue: all 5 of its
-- hits came in the same frame as their line (4 in the swing's own frame, 1 at +0.12 s), 0.46 s
-- before the swing's hit, and matched by the plain rule. So late lines are taken only from shots.
local ORPHAN_MIN = 0.38         -- an estimate (no such hit in the author's logs yet)
local ORPHAN_LATE = 0.65        -- an extra attack: like your swing's 0.43-0.47 s, with room
local PET_LATE = 1.2            -- your pet's blow: an estimate
local SHOT_LATE = 2.0           -- a shot flies: an estimate

local function IsMelee(m) return m.kind == "swing" or m.kind == "swingMiss" end

local function MeleeRole(m)
    if m.role then return m.role end
    local own = 0
    for _, sw in ipairs(swings) do
        if not sw.ranged and math.abs(sw.t - m.t) <= SAME_FRAME then own = own + 1 end
    end
    for _, x in ipairs(clogMsgs) do
        if IsMelee(x) and math.abs(x.t - m.t) <= SAME_FRAME then
            if own > 0 then x.role, own = "own", own - 1 else x.role = "orphan" end
        end
    end
    return m.role or "orphan"
end

-- An unused line of yours from the frame of one of your shots at this mob, for a later hit on it.
-- Only ranged shots (1.17.1): a melee proc's hit comes with its line (Flametongue, see above).
-- Never a melee line and never one the hit's own moment could still claim.
local function SwingFrameLine(plate, hit, now)
    for _, sw in ipairs(swings) do
        local dt = now - sw.t
        if sw.ranged and sw.plate == plate and dt > CLOG_WINDOW and dt <= SHOT_LATE then
            for _, m in ipairs(clogMsgs) do
                if not m.used and not IsMelee(m) and KindFits(m.kind, hit) and math.abs(m.t - sw.t) <= 0.05
                    and now - m.t > CLOG_WINDOW then
                    return m, sw
                end
            end
        end
    end
end

-- Is your pet out and on this mob? Its target can be read as "your target", or by comparing tokens
-- where the game allows (compound tokens are secret on restricted maps: then only your target).
local function PetOn(plate, unit)
    if not Plain(UnitExists("pet")) then return false end
    if plate == FFT.TargetPlate() then return true end
    if not unit then return false end
    local ok, same = pcall(UnitIsUnit, "pettarget", unit)
    return ok and Plain(same) == true
end

-- An orphan melee line for a physical hit or a miss with no line of its own: the oldest one far
-- enough back. Returns the line and "pet" when it was your pet's, or nil for your extra attack.
-- Only on your target or your pet's: a pet's or an extra swing is at one of those.
local function OrphanSwingLine(plate, unit, hit, now)
    if not clog.byEvent then return nil end -- melee lines can only be told by their color
    if not (hit.miss or hit.school == 1) then return nil end
    local pet = PetOn(plate, unit)
    if not pet and plate ~= FFT.TargetPlate() then return nil end
    -- (1.31.61) in a raid or battleground others hit the pet's mob too, and the hit after its line
    -- was mostly theirs (a hunter's 2026-12-08 logs, the game's file beside them: the pet's 144 times
    -- of 147 in a party of two, 58 of 173 in a battleground)
    if pet and IsInRaid() then return nil end
    local late = pet and PET_LATE or ORPHAN_LATE
    local want = hit.miss and "swingMiss" or "swing"
    for _, m in ipairs(clogMsgs) do
        local gap = now - m.t
        if not m.used and m.kind == want and gap >= ORPHAN_MIN and gap <= late and MeleeRole(m) == "orphan" then
            return m, pet and "pet" or nil
        end
    end
end

-- Has something of yours hit with this school just now? Your spell in flight or its cast,
-- your DoT on this mob, your totem's attack. Schools as learned before (spellSchools, minionSchools).
-- A cast counts at the mob it was cast at, in its own moment or while still on its way, and a
-- spell on the mob only once it was seen to tick (a learned beat). Any cast of the school on any
-- mob put every stranger's hit of it first (the author's 2026-11-13 20:11 dungeon log, the game's
-- file beside it: a rogue's hit took a Lightning Bolt's line, a hunter's a Flame Shock tick's).
local function RecentSchool(plate, school, now)
    if not school then return false end
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        if dt <= FLIGHT_WINDOW and SpellSchool(c.name) == school and (c.plate == nil or c.plate == plate)
            and (not c.landed or dt <= SAME_MOMENT) then return true end
    end
    for _, c in ipairs(minionCasts) do
        local dt = now - c.t
        if dt >= -SAME_MOMENT and dt <= MINION_WINDOW and MinionSchool(c.id) == school then return true end
    end
    for _, d in pairs(dots[plate] or {}) do -- a recast's previous cast ("#prev") may still tick too
        if now - d.t0 <= DOT_WATCH and SpellSchool(d.name) == school and DotInfo(d.name) then return true end
    end
    return false
end

-- Hits are decided together in batches: all that come within CLOG_WINDOW of the first one. When
-- there are more hits than your lines, a hit whose school matches something of yours goes first
-- (a totem's Fire hit and a hunter's Nature hit in one frame with one line of yours). Each batch
-- is decided once, CLOG_WINDOW after its first hit (no second look, see ClogDecide).
local clogPending = {}
-- (1.33.1) A nameplate's frame comes with another mob: what you did at the old one, and hits still being
-- decided, no longer count for this frame. Before, a groupmate's hit on the new mob at the moment your
-- swing at the old one would have landed was shown as yours. The same mob back (its GUID, hidden in
-- dungeons) keeps them.
FFT.goneGuid = setmetatable({}, {__mode = "k"}) -- plate -> the GUID of the mob it had last
function FFT.NewMob(plate, unit)
    local ok, guid = pcall(UnitGUID, unit)
    guid = ok and Plain(guid) or nil
    if guid and FFT.goneGuid[plate] == guid then return end
    FFT.TextsToSpot(plate)
    local gone = {IsShown = function() return false end} -- stands for the old mob's plate
    FFT.critAt[gone], FFT.critAt[plate] = FFT.critAt[plate], nil
    local function Untie(list)
        for _, x in ipairs(list) do if x.plate == plate then x.plate = gone end end
    end
    for _, sw in ipairs(swings) do if sw.cands then Untie(sw.cands) end end
    for _, list in ipairs({swings, ownCasts, minionCasts, clogPending}) do Untie(list) end
end

-- (1.31.68) A spell seen with a cast bar (Procs.lua keeps FFT.learned.castBarSpells): a bolt, whose miss
-- comes when it lands, not in its cast's frame. The game's files: 58 of 58 misses of Frostbolt and
-- Lightning Bolt came 0.05 s or more after the cast. The author's 2026-12-11 19:50 druid log,
-- 20:04:22.202: his Thorns, fully resisted, in the frame his Wrath's cast ended was taken as
-- Wrath's miss, showed with Wrath's icon, and Wrath's hit 0.163 s later was dropped.
function FFT.HadCastBar(name)
    local bars = FFT.db and FFT.learned.castBarSpells
    return bars ~= nil and name ~= nil and bars[name] == true
end

-- A spell's miss line in its cast's own frame: an instant spell that missed, so its cast is over.
-- Not while a hit on the cast's mob from that frame waits to be decided: the cast landed, and the
-- miss line is something else's (Windfury Totem's attack, the author's 2026-11-14 08:47 log).
-- Not for a spell with a cast bar (FFT.HadCastBar): its miss comes later.
function FFT.MissLine(t)
    C_Timer.After(0, function()
        for _, c in ipairs(ownCasts) do
            if not c.landed and math.abs(c.t - t) <= SAME_FRAME and not FFT.HadCastBar(c.name) then
                for _, p in ipairs(clogPending) do
                    if p.plate == c.plate and not p.hit.miss and math.abs(p.now - t) <= SAME_FRAME then return end
                end
                c.landed = true
                if logging then Log("  a miss line in your %s's frame and no hit of it: missed, not on its way", c.name) end
                return
            end
        end
    end)
end

-- Where a hit's nameplate was when the hit came. Deciding takes up to CLOG_WINDOW; if the plate is
-- gone by then (the mob died: plates go when units do), the number shows where it was, as
-- DetachPlate does for numbers already up.
local function PlateAnchor(plate)
    local cx, top, s = PlatePlace(plate)
    if not cx then return nil end -- secret in dungeons: such a number is then only logged
    return cx * s, top * s + (db.offsetY or 0)
end

-- who: "pet" for your pet's hit (its color)
local function ShowClogHit(p, why, who)
    if p.hit.crit then FFT.critAt[p.plate] = GetTime() end -- (1.31.11) also when not drawn
    if plates[p.plate] == p.st or FFT.ToSpot(p.plate) or FFT.NotDrawn(p.hit) then return ShowHit(p.plate, p.hit, why, who) end
    -- (1.31.16) Where the plate's place couldn't be read (dungeons: positions are secret), at the
    -- damage position: before, such a number was only logged. The author's two dungeon logs of
    -- 2026-11-13 lost 9 that way, all swings decided 0.2 s or more after the hit, the mob dead by then.
    local ax, ay, key, where = p.ax, p.ay, p.plate, "shown where it was"
    if not ax then
        ax, ay = FFT:SpotAnchor("damage")
        key, where = "damage", "shown at the damage position"
    end
    Log("  show %s (%s; its nameplate went away, %s%s)%s", S(p.hit.text), why, where, FFT.IconNote(p.hit), FFT.Which(p.hit))
    local color = p.hit.color
    if who == "pet" and db.schoolColors and not p.hit.miss then color = Color("colorPet") end
    FFT:Show(nil, p.hit.text, color, p.hit.crit, HitOpts(p.hit, {anchorX = ax, anchorY = ay, key = key}))
    if p.hit.crit then FFT:CritSound() end
end

-- A killing blow brings the numbers of your swings still on their way at once (5 of 5 physical
-- hits 0.101-0.114 s after your kill line, the author's 2026-11-13 08:08 log, the game's file). So
-- such a hit, 0.04-0.15 s after a kill line, is the oldest of those swings'. Outside a group only:
-- there others' swings end the same way. (1.32.3: 0.08-0.13 before; in Cat Form 4 of 4 came at 0.051,
-- 0.058, 0.063 and 0.134 s, all dropped, the author's 2026-12-23 log with the game's file.)
function SWING_QUICK.AfterKill(p)
    if IsInGroup() or p.hit.school ~= 1 then return nil end
    local kill
    for _, m in ipairs(clogMsgs) do
        local dt = p.now - m.t
        if m.kind == "kill" and dt >= 0.04 and dt <= 0.15 then kill = m end
    end
    if not kill then return nil end
    for _, sw in ipairs(swings) do
        if sw.plate == p.plate and not sw.used and not sw.cands and not sw.ranged and sw.t <= kill.t + SAME_FRAME then
            sw.used = true
            return sw, p.now - kill.t
        end
    end
end

-- Windfury's hit that comes with its line: Windfury Totem's own, mostly. From rank 2 the totem
-- also strikes as a spell, SPELL_DAMAGE "Windfury Totem" (10608, physical) with no
-- SPELL_EXTRA_ATTACKS: to the addon a "damage" line and a physical hit at the swing's mob in the
-- frame of the swing or of a Stormstrike that landed, or up to 0.15 s after it. In a cast's frame
-- the cast's own hit comes first; the next physical hit there with a line is Windfury's. The
-- weapon enchant's attack looks the same when it kills (its number then comes with its line, not
-- 0.22 s later). Told as "Windfury!". Not a tick's line, not a miss (a triggered spell's miss
-- comes there too), not while a cast you sent could still be this hit's own; shamans only. The
-- author's logs of 2026-11-11 to 2026-11-14, the game's files beside them.
SWING_QUICK.TOTEM_HIT = {to = 0.15}
function SWING_QUICK.TotemHit(p, m)
    local hit, W = p.hit, SWING_QUICK.TOTEM_HIT
    if hit.miss or hit.school ~= 1 or m.kind ~= "damage" or m.periodic or math.abs(m.t - p.now) > SAME_FRAME then return false end
    local after = false
    for _, c in ipairs(ownCasts) do
        local dt = p.now - c.t
        if not c.landed and c.sent ~= false and math.abs(dt) <= SAME_MOMENT then
            local known = SpellSchool(c.name)
            if not (known and known ~= 1) then return false end -- this hit can be that cast's own
        end
        if c.landed and c.plate == p.plate and dt >= -SAME_FRAME and dt <= W.to then
            local known = SpellSchool(c.name) -- (a physical spell's school may not be learned: Stormstrike's isn't)
            if not known or known == 1 then after = true end
        end
    end
    for i = #swings, 1, -1 do
        local sw = swings[i]
        local dt = p.now - sw.t
        if dt > W.to then break end
        if dt >= -SAME_FRAME and sw.plate == p.plate and sw.hand == 0 and not sw.ranged and not sw.form then after = true end
    end
    if not after then return false end
    local ok, _, class = pcall(UnitClass, "player")
    return ok and Plain(class) == "SHAMAN"
end

-- (1.31.16) Which school each of your spells hits as, learned from your Combat Log lines. Until
-- now only the ways used without the Combat Log taught it (your threat rising with the hit, your
-- own actions), so with the Combat Log in use from the first login nothing did: the author's
-- saved schools held one spell after two weeks of play, with 113 Earth Shocks in two dungeon logs
-- (2026-11-13). The school is what tells a spell still on its way (InTheAir), a hit that can't be
-- a cast's own (MarkLanded, SameMomentCast), and which of several hits in one moment is yours
-- (RecentSchool); a damage-over-time spell's exact beat needs it too (LearnFromLine).
-- A lesson is a hit alone in its moment with one damage line of yours in its own frame, not a
-- tick's, and either one cast of yours at that mob in that frame (an instant spell), or none in
-- the frame and one spell of yours at that mob still on its way. Not just after your swing (its
-- proc's hit comes there) nor after your totem's or pet's attack (its hit comes with its line).
-- Counted as votes (FFT.VoteSchool): one coincidence teaches nothing.
function FFT.NoMinionNow(now)
    for _, c in ipairs(minionCasts) do
        local dt = now - c.t
        if dt >= -SAME_MOMENT and dt <= 1.5 then return false end
    end
    return MinionCastLine(now) == nil
end
function FFT.SchoolFromLine(p, m, lonely)
    local school = (not p.hit.miss) and p.hit.school or nil
    if not (lonely and school and clog.byEvent and m.kind == "damage" and not m.periodic) then return end
    -- (1.31.69) nor a damage shield's hit: it comes as a mob strikes you. Thorns had taught that
    -- Demoralizing Roar hits as nature (the author's 2026-12-12 log, 1710820.775)
    if m.shield then return end
    if math.abs(m.t - p.now) > SAME_FRAME then return end
    for _, sw in ipairs(swings) do
        local dt = p.now - sw.t
        if not sw.ranged and dt >= -SAME_FRAME and dt <= PROC_MAX
            and not (dt <= SAME_FRAME and SWING_QUICK.ByCast(sw)) then return end
    end
    if not FFT.NoMinionNow(p.now) then return end
    local inFrame, flying, nFrame, nFlying = nil, nil, 0, 0
    for _, c in ipairs(ownCasts) do
        local dt = p.now - c.t
        if math.abs(dt) <= SAME_FRAME then
            nFrame, inFrame = nFrame + 1, c
        elseif not c.landed and c.sent ~= false and c.plate == p.plate and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW then
            nFlying, flying = nFlying + 1, c
        end
    end
    if nFrame == 1 and inFrame.plate == p.plate then
        FFT.VoteSchool(inFrame, school, "its hit and line in its cast's frame")
    elseif nFrame == 0 and nFlying == 1 then
        FFT.VoteSchool(flying, school, "its hit and line while it was on its way")
    end
end
-- A spell that flies brings its line before its hit most of the time (Lightning Bolt: 34 of 39 in
-- the author's 2026-11-13 20:11 log, 0.007-0.118 s before), and such a hit is taken only while a
-- spell of its school is on its way: with the school not learned yet, never, so the lesson above
-- would come from one cast in eight. Outside a group, where a hit on the mob you cast at is
-- yours, the hit is taken and counts as a vote when it is alone in its moment, not physical, one
-- spell of yours whose school isn't learned is on its way to that mob, and one unused damage line
-- of yours (not a tick's) came since that cast, up to CLOG_LOOKBACK before the hit.
-- Returns the line and the cast, or nil.
function FFT.UnlearnedFlight(p)
    local school = (not p.hit.miss) and p.hit.school or nil
    if not (p.alone and school and school ~= 1 and clog.byEvent) or IsInGroup() then return nil end
    local cast, casts = nil, 0
    for _, c in ipairs(ownCasts) do
        local dt = p.now - c.t
        -- (1.33.1) or learned as another school than this hit's, not from Spells.lua: this hit is a vote
        -- against it (FFT.VoteSchool)
        if not c.landed and c.sent ~= false and c.plate == p.plate and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW
            and SpellSchool(c.name) ~= school and FFT.SchoolOpen(c) then
            casts, cast = casts + 1, c
        end
    end
    if casts ~= 1 or not FFT.NoMinionNow(p.now) then return nil end
    local line, lines = nil, 0
    for _, m in ipairs(clogMsgs) do
        local before = p.now - m.t
        if not m.used and m.kind == "damage" and not m.periodic and not m.shield and before > SAME_FRAME
            and before <= CLOG_LOOKBACK and m.t >= cast.t - SAME_FRAME then
            lines, line = lines + 1, m
        end
    end
    if lines ~= 1 then return nil end
    return line, cast
end

-- A physical spell whose hit comes long after its cast. A physical hit takes a line of its own
-- frame only (any stranger's physical hit would take an older one). But outside a group it takes
-- the one unused damage line of yours (not a tick's) from up to 0.15 s before it, while a spell
-- you sent at that mob, learned to hit as physical, hasn't landed and the line came after that
-- cast's own moment (a line in the cast's moment is an instant hit's or a proc's). A shot (Auto
-- Shot: a ranged PLAYER_SWING, no UNIT_SPELLCAST_SENT) counts as such a spell. A hunter's
-- 2026-11-20 16:48 log, alone: Summon Hawk's hit and an Auto Shot's came up to 0.103 s after
-- their line.
-- Returns the line and the cast or shot (the oldest such), or nil.
SWING_QUICK.PHYS_LINE_BEFORE = 0.15
function FFT.PhysicalFlight(p)
    if p.hit.miss or p.hit.school ~= 1 or not clog.byEvent or IsInGroup() then return nil end
    local cast
    for _, c in ipairs(ownCasts) do
        local dt = p.now - c.t
        if not c.landed and c.sent ~= false and c.plate == p.plate and dt > SAME_MOMENT and dt <= FLIGHT_WINDOW
            and SpellSchool(c.name) == 1 then
            cast = c
            break
        end
    end
    if not cast then
        for _, sw in ipairs(swings) do
            local dt = p.now - sw.t
            if sw.ranged and not sw.landed and sw.plate == p.plate and dt > SAME_MOMENT and dt <= SHOT_LATE then
                cast = sw
                break
            end
        end
    end
    if not cast then return nil end
    local line, lines = nil, 0
    for _, m in ipairs(clogMsgs) do
        local before = p.now - m.t
        if not m.used and m.kind == "damage" and not m.periodic and before > SAME_FRAME
            and before <= SWING_QUICK.PHYS_LINE_BEFORE and m.t > cast.t + SAME_MOMENT then
            lines, line = lines + 1, m
        end
    end
    if lines ~= 1 then return nil end
    return line, cast
end

-- A hit of a school you aren't known to deal takes no line of yours: a line's color says the kind
-- of event, never the school, so any hit in a line's frame could take it (the author's 2026-11-14
-- 11:55 log, the game's file beside it: a paladin's Holy Strike took a Windfury line; the dungeon
-- logs, a hunter's arcane and a priest's shadow hits).
-- Known: physical, and every school a spell of yours or an attack of your totems and pet was
-- learned to hit as (spellSchools, minionSchools). Another school still counts while something of
-- yours could be teaching it: a cast of yours with no school learned (in its own moment, or one
-- you sent still on its way to that mob), your totem's or pet's attack with none learned (or, with
-- no totem school learned at all, a cast line with no cast of yours), a hit on the mob you swung at
-- up to 0.2 s after the swing (a proc of the swing), or a damage shield's own line (Thorns: no
-- cast, any school), or a tick's line while a spell of yours with no school learned is on that mob.
-- Needs event colors.
function FFT.SchoolPossible(p, school, m)
    if not clog.byEvent then return true end
    local known = 1
    for _, s in pairs(FFT.learned.spellSchools or {}) do
        if type(s) == "number" then known = bit.bor(known, s) end
    end
    for _, s in pairs(FFT.learned.minionSchools or {}) do
        if type(s) == "number" then known = bit.bor(known, s) end
    end
    for _, s in pairs(FFT.learned.placedSchools or {}) do -- (1.31.61) traps (FFT.PlacedVote)
        if type(s) == "number" then known = bit.bor(known, s) end
    end
    if bit.band(school, known) ~= 0 then return true end
    -- (1.31.70) a buff on you that strikes by itself: Lightning Shield, cast before you logged in
    if FFT.BuffStrikes(school) then return true end
    if (FFT.ClassProc(p, m) or 0) > 0 then return true end -- (1.31.71) a poison, a seal (Classes.lua)
    -- a tick's line, with a spell of yours on that mob whose school isn't learned (one that only
    -- ticks never teaches it: its ticks count as long as it was cast there in the last 40 s)
    if m and m.periodic then
        for _, d in pairs(dots[p.plate] or {}) do
            if SpellSchool(d.name) == nil and p.now - d.t0 <= DOT_WATCH then return true end
        end
    end
    for _, c in ipairs(ownCasts) do
        local dt = p.now - c.t
        if SpellSchool(c.name) == nil and dt >= -SAME_MOMENT and (dt <= SAME_MOMENT
            or (dt <= FLIGHT_WINDOW and c.sent ~= false and not c.landed and (c.plate == nil or c.plate == p.plate))) then
            return true
        end
    end
    for _, c in ipairs(minionCasts) do
        local dt = p.now - c.t
        if MinionSchool(c.id) == nil and dt >= -SAME_MOMENT and dt <= 1.5 then return true end
    end
    if not next(FFT.learned.minionSchools or {}) and MinionCastLine(p.now) then return true end
    for _, sw in ipairs(swings) do
        local dt = p.now - sw.t
        if not sw.ranged and sw.plate == p.plate and dt >= -SAME_FRAME and dt <= PROC_MAX then return true end
    end
    return false
end

-- (1.31.61) A trap: a cast the game calls neither harmful nor helpful, whose damage comes when a
-- mob walks in, and ticks on after (a hunter's 2026-12-08 log, the game's file beside it:
-- Explosive Trap's blast 1.1-1.6 s after the cast on every mob in it, then a tick every 2 s, each
-- with its own line). Its school is never seen in its cast's moment, so it was never learned and
-- its hits took no line. A hit of a school you aren't known to deal, with a damage line of yours
-- in its own frame, while no cast of yours is in its moment and no totem or pet attack is near,
-- is a vote for the school of each such cast up to PLACED_WINDOW old: one vote a cast, and 3 for
-- one school, at least 75% of the votes, teach it. The hit itself still takes no line.
FFT.placed, FFT.placedVotes = {}, {}
FFT.PLACED_WINDOW = 80 -- a trap waits up to a minute, then ticks (Explosive Trap's ticked 14 s)
function FFT.PlacedVote(p, m)
    local school = p.hit.school
    if p.hit.miss or not school or school == 1 or not clog.byEvent then return end
    if m.kind ~= "damage" or m.shield or math.abs(m.t - p.now) > SAME_FRAME then return end
    if not FFT.NoMinionNow(p.now) then return end
    for _, c in ipairs(ownCasts) do
        if math.abs(p.now - c.t) <= SAME_MOMENT then return end
    end
    FFT.learned.placedSchools = FFT.learned.placedSchools or {}
    for _, c in ipairs(FFT.placed) do
        local age = p.now - c.t
        if not c.voted and age >= 0 and age <= FFT.PLACED_WINDOW and FFT.learned.placedSchools[c.name] == nil then
            c.voted = true
            local v = FFT.placedVotes[c.name] or {n = 0}
            FFT.placedVotes[c.name] = v
            v[school], v.n = (v[school] or 0) + 1, v.n + 1
            Log("  %s, placed %.1fs before: vote for school %d (%d of %d)", c.name, age, school, v[school], v.n)
            if v[school] >= 3 and v[school] >= 0.75 * v.n then
                FFT.learned.placedSchools[c.name] = school
                Log("  learned: %s hits as school %d (from %d placed)", c.name, school, v.n)
            end
        end
    end
end

-- The same for a physical hit: it takes a line in its own frame only while something physical of
-- yours can be landing there. In the author's 2026-11-14 14:18 dungeon log (the game's file beside
-- it) 12 of the 25 strangers' hits shown by a line of their own frame took one with nothing
-- physical of the author's going on (Magma Totem's lines, a Lightning Bolt's, a totem's).
-- Something physical of yours: a cast of yours that hits as physical or has no school learned
-- (in its own moment on any mob, as an area attack; up to 0.2 s after it at its mob, where
-- Windfury's hit comes; or sent and still on its way there), a swing of yours (in its own frame
-- anywhere, up to 0.2 s after it at its mob, a shot within the flight window), a tick's line
-- while such a spell of yours is on that mob (or none of yours is known there at all), a damage
-- shield's own line, or a pet's or totem's
-- attack that is physical or not learned (a pet out counts: its swings are lines too).
-- Needs event colors.
-- (1.31.71) Also a cast of yours at no mob that hits as physical in its moment: the game calls Thunder
-- Clap and Whirlwind, like Fire Nova, not harmful, and 13 of 161 Thunder Claps of a warrior in the
-- author's 2026-11-11 18:29 file would have been shown. And what your class deals with no cast at all
-- (Classes.lua: Deep Wound, Blade Flurry).
function FFT.PhysicalPossible(p, m)
    if not clog.byEvent or m.shield then return true end
    if not m.periodic then
        for _, u in ipairs(FFT.untargeted) do
            if math.abs(p.now - u.t) <= FFT.MOMENT_SPELL and (FFT.MomentSchool(u.name) == 1 or FFT.MomentFact(u.name) == 1) then return true end
        end
    end
    if (FFT.ClassProc(p, m) or 0) > 0 then return true end
    if m.periodic then
        local any = false
        for _, d in pairs(dots[p.plate] or {}) do
            if p.now - d.t0 <= DOT_WATCH then
                any = true
                local known = SpellSchool(d.name)
                if known == nil or known == 1 then return true end
            end
        end
        -- no spell of yours known on that mob: one cast before a /reload (28058.577 in that log,
        -- a bleed's tick 0.3 s after the reload) or put there by no cast of yours; as before
        if not any then return true end
    end
    for _, c in ipairs(ownCasts) do
        local known = SpellSchool(c.name)
        if known == nil or known == 1 then
            local dt = p.now - c.t
            if dt >= -SAME_MOMENT and (dt <= SAME_MOMENT
                or ((c.plate == nil or c.plate == p.plate)
                    and (dt <= PROC_MAX or (dt <= FLIGHT_WINDOW and c.sent ~= false and not c.landed)))) then
                return true
            end
        end
    end
    for _, sw in ipairs(swings) do
        local dt = p.now - sw.t
        if dt >= -SAME_FRAME and (dt <= SAME_FRAME or (sw.plate == p.plate and dt <= PROC_MAX)
            or (sw.ranged and dt <= FLIGHT_WINDOW)) then
            return true
        end
    end
    for _, c in ipairs(minionCasts) do
        local dt = p.now - c.t
        local known = MinionSchool(c.id)
        if (known == nil or known == 1) and dt >= -SAME_MOMENT and dt <= 1.5 then return true end
    end
    if not next(FFT.learned.minionSchools or {}) and MinionCastLine(p.now) then return true end
    local ok, pet = pcall(UnitExists, "pet")
    return ok and Plain(pet) == true
end

-- (1.31.71) How long ago your last swing or cast at this hit's mob was, and at any (nil: over 1 s): what a
-- weapon's proc goes by (Classes.lua)
function FFT.StruckAgo(p)
    local here, any
    for _, list in ipairs({swings, ownCasts}) do
        for _, x in ipairs(list) do
            local dt = p.now - x.t
            if not x.ranged and dt >= -SAME_FRAME and dt <= 1 then
                if not any or dt < any then any = dt end
                if x.plate == p.plate and (not here or dt < here) then here = dt end
            end
        end
    end
    return here, any
end

-- your cast of that spell at another mob, up to that long ago
function FFT.CastAtAnother(name, p, seconds)
    for _, c in ipairs(ownCasts) do
        local dt = p.now - c.t
        if name and c.name == name and c.plate ~= p.plate and dt >= -SAME_FRAME and dt <= seconds + SAME_FRAME then return true end
    end
    return false
end

-- A proc's lines come just after your swing or cast, and of the physical hits in their frame at
-- most one is yours: Windfury Totem's own (SWING_QUICK.TotemHit); the enchant's attacks land 0.21
-- and 0.47 s later. Within a frame your hit is the very next event after your damage line: 290 of
-- 291 totem hits and 427 of 428 other physical hits with their line in their frame, while of 97
-- strangers' there 37 came before the lines and 28 after another hit (the game's files of the
-- author's 2026-11-30 battleground logs and two dungeon runs). So the hit that would be Windfury's
-- with its line takes one only right after a damage line of yours (FFT.lineJust, hit.afterLine);
-- the lines it leaves wait for the enchant's attacks.
function SWING_QUICK.NotAfterLine(p, m)
    if p.hit.afterLine or not SWING_QUICK.TotemHit(p, m) then return false end
    if logging then Log("  not the event right after your damage line: no Windfury line for it") end
    return true
end

-- (1.31.64) Icons for what you cast at no mob (FFT.IconFor).
-- A spell whose hits come in its cast's own moment: Fire Nova, which the game calls helpful (so it
-- was never among your attacks: 4 of its 396 shown numbers had an icon), its hits 0.000-0.011 s
-- after its cast on every mob around (the game's file of the author's 2026-11-22 18:29 log, 23
-- casts). Every cast of yours that isn't an attack counts (FFT.learned.momentStats, by name): one whose casts
-- bring a hit of yours in their moment 75% of the time or more, of one school for 75% of them, is
-- such a spell of that school; 25% or less, it isn't one (Healing Wave, a totem), and from 5 casts.
-- Until then, a hit in its moment could be it: no icon.
-- A totem's pulse: Magma Totem's hits come every 2 s from its cast, on every mob in reach at once,
-- each a little late or early: -0.003 to +0.019 s in the game's files of the author's 2026-11
-- dungeon logs, -0.041 to +0.099 s in his 2026-12-09 14:11 open-world one (2.094, 4.089, 6.099,
-- 8.035 s after a cast). A placed cast's (FFT.placed: a totem, a trap) beat is learned from hits
-- of yours nothing else explains, not where your swing's proc of that school lands (FFT.AfterSwing):
-- the longest whole or half second P (DoT periods are such too) on whose steps, PLACED_EARLY to
-- PLACED_LATE off, 3 or more of a cast's pulses of one school fall, its first step among them, at
-- most one pulse off it; the same P from two casts (FFT.learned.placedBeats: period and school). A hit of
-- that school on the newest such cast's beat, up to PLACED_WATCH after it, then counts as it. (The first draft took
-- the first pulse's time as P, within 0.03 s: in the open world it learned nothing.)
-- Searing Totem's attacks keep no beat (2.31, 4.74, 7.17 s...): none. Totem slots can't tell:
-- GetTotemInfo is secret under combat restrictions (TotemDocumentation.lua,
-- SecretWhenTotemSlotSecret).
FFT.untargeted = {}       -- your casts that aren't attacks, of the last PLACED_WATCH s: {t, spell, name}
FFT.BEAT_APART = 0.06      -- ticks of two spells: the nearer beat by this much has it
FFT.MOMENT_SPELL = 0.02   -- a hit this near its cast is in its moment
FFT.PLACED_EARLY = -0.06  -- a pulse this early on its step still on it
FFT.PLACED_LATE = 0.12    -- and this late
FFT.PLACED_WATCH = 60     -- seconds after a placed cast its beat is looked at
FFT.placedSeen = {}       -- spell name -> the period one cast showed (learned when another agrees)

-- (1.31.66) Your channel: a channeled spell's hits come while it runs, not in its cast's moment
-- (Volley: its waves 1.0, 1.9, 2.9 s after its cast on every mob in it, the hunter's 2026-12-08
-- 17:35 log and its game file; in his two recordings 35 of 36 shown, none with its icon). UNIT_SPELLCAST_CHANNEL_
-- START / _STOP for you (UnitDocumentation.lua: the same SecretWhenUnitSpellCastRestricted as
-- UNIT_SPELLCAST_SUCCEEDED, which is read for your casts). A hit of yours from just after its start
-- to CHANNEL_AFTER past its stop, of its learned school, counts as it (FFT.IconFor). Its school
-- not learned yet: the hit could be it (no icon), and when nothing else of yours explains it, a
-- vote for that school (one a channel, FFT.VoteSchool).
FFT.CHANNEL_AFTER = 0.3
function FFT.OnChannel(started, spellID)
    spellID = Plain(spellID)
    local now = GetTime()
    if started then
        local name = spellID and Plain(C_Spell.GetSpellName(spellID))
        if type(name) ~= "string" then FFT.channel = nil; return end
        FFT.channel = {t = now, spell = spellID, name = name}
        Log("your channel %s started (id %d)", name, spellID)
    elseif FFT.channel and not FFT.channel.stop then
        FFT.channel.stop = now
        Log("your channel %s stopped", FFT.channel.name)
    end
end

function FFT.NoteUntargeted(t, spell, name)
    local u = FFT.untargeted
    u[#u + 1] = {t = t, spell = spell, name = name}
    while u[1] and t - u[1].t > FFT.PLACED_WATCH do table.remove(u, 1) end
    FFT.learned.momentStats = FFT.learned.momentStats or {}
    local s = FFT.learned.momentStats[name] or {casts = 0, hits = 0, schools = {}}
    FFT.learned.momentStats[name] = s
    s.casts = s.casts + 1
end

-- the school a cast's hits come with in its moment; false: it brings none; nil: not known yet
function FFT.MomentSchool(name)
    if FFT.MomentFact(name) == false then return false end -- (1.31.71) Consecration's are pulses
    local s = FFT.learned.momentStats and FFT.learned.momentStats[name]
    if not s or s.casts < 5 then return FFT.MomentFact(name) end -- (1.31.70) Spells.lua
    -- (1.31.71) a listed one whose hits were all dropped (Thunder Clap, before) isn't one that brings none
    if s.hits <= 0.25 * s.casts then
        if FFT.MomentFact(name) then return nil end
        return false
    end
    if s.hits < 0.75 * s.casts then return nil end
    for school, k in pairs(s.schools) do
        if k >= 0.75 * s.hits then return school end
    end
    return nil
end

function FFT.NewestPlaced() -- (FFT.*: this file is at Lua's 200 locals)
    local newest = {}
    for i = #FFT.placed, 1, -1 do
        local c = FFT.placed[i]
        if not newest[c.name] then newest[c.name] = c end
    end
    return newest
end

-- a hit of yours where your swing at its mob procs its school (ProcWindow, learned): a weapon's
-- proc can be it. Not any hit up to PROC_MAX after a swing: a Magma Totem pulse 0.14 s after one,
-- with no fire proc of the swing's known, kept its beat from being learned (2026-12-09 14:11 log).
function FFT.AfterSwing(p)
    local lo, hi = ProcWindow(p.hit.school)
    if not lo then return false end
    for _, sw in ipairs(swings) do
        local dt = p.now - sw.t
        if not sw.ranged and sw.plate == p.plate and dt >= lo and dt <= hi then return true end
    end
    return false
end

-- how far a pulse is from step k of a beat P after its cast: inside [EARLY, LATE] it's on it
function FFT.OnBeat(off, period)
    local k = math.floor(off / period + 0.5)
    local d = off - k * period
    return k >= 1 and d >= FFT.PLACED_EARLY and d <= FFT.PLACED_LATE
end

function FFT.PlacedCandidates(now, school, Add)
    for name, c in pairs(FFT.NewestPlaced()) do
        local b = FFT.learned.placedBeats and FFT.learned.placedBeats[name]
        local off = now - c.t
        if b and (school == nil or b.school == school) and off > 0 and off <= (b.lasts or FFT.PLACED_WATCH) and FFT.OnBeat(off, b.period) then
            Add(c.spell, c.name)
        end
    end
end

-- the longest whole or half second beat (1 s or more) on which 3 steps or more of a cast's pulses
-- fall, its first step among them, with at most one of its pulses off it; nil if none. The first
-- step: Windfury Totem, put down 2 s before Magma Totem, learned Magma's beat from its 2nd step on,
-- and their pulses then had two spells (Maraudon replay: 71 of them)
function FFT.PlacedPeriod(offs)
    for p = 5, 1, -0.5 do
        local steps, on, n = {}, 0, 0
        for _, o in ipairs(offs) do
            if FFT.OnBeat(o, p) then
                on = on + 1
                local k = math.floor(o / p + 0.5)
                if not steps[k] then steps[k] = true; n = n + 1 end
            end
        end
        if n >= 3 and steps[1] and on >= #offs - 1 then return p end
    end
end

function FFT.LearnPlaced(now, school)
    for name, c in pairs(FFT.NewestPlaced()) do
        local off = now - c.t
        if off > 0 and off <= FFT.PLACED_WATCH and not c.period and not FFT.FixedBeat(name) -- (1.32.3)
            and not (FFT.learned.placedBeats and FFT.learned.placedBeats[name]) then
            -- by school: a Windfury hit 1.9 s after a Magma Totem, among its pulses, kept it from
            -- being learned (the author's 2026-12-09 14:11 log)
            c.offs = c.offs or {}
            local offs = c.offs[school] or {}
            c.offs[school] = offs
            local last = offs[#offs]
            if (not last or off - last > 0.2) and #offs < 8 then -- one pulse on many mobs: once
                offs[#offs + 1] = off
                local p = FFT.PlacedPeriod(offs)
                if p then
                    c.period = p
                    if FFT.placedSeen[name] == p then
                        FFT.learned.placedBeats = FFT.learned.placedBeats or {}
                        FFT.learned.placedBeats[name] = {period = p, school = school}
                        Log("  learned: %s's hits every %.1fs from its cast, school %d (for its icon)", name, p, school)
                    else
                        FFT.placedSeen[name] = p
                    end
                end
            end
        end
    end
end

-- (1.32.3) A tick on no beat of the last two casts: a DoT cast again and again may tick on from the
-- first of them. Lacerate at 0, 1.6 and 3.06 s ticked at 3.05 (the author's 2026-12-23 log with the
-- game's file, 571197.608), so a tick in the frame of the third cast had no icon.
function FFT.RunBeat(plate, school, now, Add)
    for _, d in pairs(dots[plate] or {}) do
        local info = d.first and DotInfo(d.name)
        if info and info.school == school and now - d.t0 <= info.period * info.ticks + DOT_TOLERANCE then
            local age = now - d.first
            local k = math.floor(age / info.period + 0.5)
            if k >= 1 and math.abs(age - k * info.period) <= DOT_ON_BEAT then Add(d.spell, d.name) end
        end
    end
end

-- (1.31.62) The spell a hit decided yours by a line of yours is from, for its icon (FFT.SetIcon):
-- only when one thing of yours can have made it. Each counts: a cast of yours at its mob in its
-- frame (an instant spell's hit comes in its cast's frame) or still on its way, a tick of your DoT
-- on its learned beat, your totem's or pet's attack of its school, a totem's cast line with no
-- totem plate (dungeons). Schools as learned; one not learned yet counts as could-be. A spell of
-- another school than the hit's doesn't. Two of them, or none: no icon. Asked before the match
-- marks what it used, as an earlier hit's marks still count. m: the line it took (a damage
-- shield's, or a melee line: no icon).
function FFT.IconFor(p, m)
    if m and m.periodic then p.hit.periodic = true end -- (1.31.65) a tick: drawn smaller (HitOpts)
    if m and (m.shield or IsMelee(m)) then return end
    -- (1.31.68) a damage shield's line in the frame of this one: either number may be the shield's
    -- (the author's 2026-12-11 20:38 druid log: Thorns and Wrath on one mob in one frame, Wrath's
    -- number first once of the 7 times they came together, of his 14 Wraths; one school, the amounts
    -- hidden)
    -- Not when the shield's color has stood only for other schools than this hit's (lineSchools):
    -- Moonfire's arcane hit with Thorns' line in its frame, Thorns on another mob (druid2, 1659320.230)
    -- (1.32.3) Nor when it was parried, dodged or missed: a damage shield's is only ever resisted or
    -- immune (518 of 518 in the game's files). A Claw's Parry had no icon (the author's 2026-12-23 log,
    -- 571220.186)
    if m and not p.hit.attack then
        for _, x in ipairs(clogMsgs) do
            if x ~= m and x.shield and math.abs(x.t - m.t) <= SAME_FRAME then
                local seen = x.key and lineSchools[x.key]
                local otherSchools = seen and next(seen) ~= nil and not p.hit.miss and p.hit.school
                    and not seen[p.hit.school]
                if not otherSchools then return end
            end
        end
    end
    local hit, now, plate = p.hit, p.now, p.plate
    local school = (not hit.miss) and hit.school or nil
    local why, src = {}, "cast" -- (1.31.64) what could be it, for the log
    local n, spell, name, seen = 0, nil, nil, {}
    local function Add(s, nm)
        why[#why + 1] = s == nil and ((nm or src) .. " ?") or (nm or tostring(s))
        if s == nil then n = n + 2; return end -- something of yours, spell unknown
        -- (1.31.71) by name too: Arcane Missiles' channel and its missiles are two spells of one name
        if seen[s] or (nm and seen[nm]) then return end
        seen[s], seen[nm or s] = true, true
        n, spell, name = n + 1, s, nm
    end
    -- a spell whose school isn't learned can be the hit but isn't named by it: the weapon proc
    -- "Bigger Rock to the Face" only ticks, never learns one, and alone took Magma Totem's numbers'
    -- icon (replays of the 2026-11 dungeon logs against the game's files)
    -- (1.31.68) a miss in the frame of a cast with a cast bar isn't that cast's (FFT.HadCastBar)
    -- (1.31.70) a tick's line is a spell's ticking, not a cast landing nor a totem's attack
    local tick = m and m.periodic
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        local known = SpellSchool(c.name)
        -- (1.31.70) a spell that never does damage has no number, only a miss: Demoralizing Roar kept
        -- Moonfire's ticks without an icon (the author's 2026-12-12 log, 1710782.739)
        -- (1.32.3) nor has one that only ticks, and the miss of either comes in its cast's own frame: a
        -- Rip, Rend or Faerie Fire up to 2.5 s before kept 6 Claws and Lacerates without an icon, and
        -- Thorns' "Resist" took Rip's (the author's 2026-12-23 log, 571080.851, 571233.393)
        local none = FFT.NoDirectHit(c.name) and not (hit.miss and math.abs(dt) <= SAME_FRAME)
        if c.plate == plate and not none and not (school and known and known ~= school)
            and not (hit.miss and math.abs(dt) <= SAME_FRAME and FFT.HadCastBar(c.name))
            and not tick and (math.abs(dt) <= SAME_FRAME or (dt > SAME_FRAME and dt <= FLIGHT_WINDOW and not c.landed)) then
            if school and not known then Add(nil, c.name) else Add(c.spell, c.name) end
        end
    end
    src = "totem or pet"
    for _, c in ipairs(minionCasts) do
        local dt = now - c.t
        local ms = MinionSchool(c.id)
        if dt >= -SAME_FRAME and dt <= 1.5 and not (tick and c.unit ~= "pet") and not (school and ms and ms ~= school) then
            if school and not ms then Add(nil) else Add(c.id) end
            -- (1.31.70) your Multi-Shot strikes other mobs than the one it was cast at
            for _, o in ipairs(ownCasts) do
                local od = now - o.t
                if school and o.plate ~= plate and SpellSchool(o.name) == school and od >= -SAME_FRAME and od <= 1.5 then
                    Add(o.spell, o.name)
                end
            end
        end
    end
    src = "a cast line with no cast of yours"
    local cm = school and not tick and IsMinionSchool(school) and MinionCastLine(now)
    if cm then
        -- (1.31.70) not the line of an attack counted above: the Searing Totem's own line kept its
        -- attacks without an icon (the author's 2026-11-10 19:58 log, 57 times)
        local counted = false
        for _, c in ipairs(minionCasts) do if math.abs(c.t - cm.t) <= SAME_FRAME then counted = true end end
        if not counted then
            local id = school == 4 and FFT.UnseenSearing(now)
            if id then Add(id) else Add(nil) end
        end
    end
    -- (1.31.64) not a hit a direct damage line took: a Magma Totem pulse 0.28 s after a Flame Shock
    -- tick took Flame Shock's icon (the author's 2026-12-09 14:11 log)
    if school and not (m and m.kind == "damage" and not m.periodic) then
        local beats = {}
        for _, d in pairs(dots[plate] or {}) do
            local info = DotInfo(d.name)
            local age = now - d.t0
            if info and info.school == school and age <= DOT_WATCH then
                local k = math.floor(age / info.period + 0.5)
                -- (1.31.71) one whose ticks count from its landing is late by its flight
                if info.late and k * info.period > age then k = k - 1 end
                local off = age - k * info.period
                if info.late and off <= info.late then off = 0 end
                local fast = age <= info.period * info.ticks + DOT_TOLERANCE and FFT.HastenedOff(plate, d, info.period, now)
                if fast then off, k = fast, 1 end -- (1.32.3) Wrack
                if k >= 1 and k <= info.ticks and math.abs(off) <= DOT_TOLERANCE then
                    beats[#beats + 1] = {off = math.abs(off), spell = d.spell, name = d.name}
                end
            end
        end
        -- (1.31.71) the nearest beat has it (a warlock's four curses on one mob: 9 of 10 ticks came within
        -- 0.1 s of their own); two as near: both could be it, so no icon
        table.sort(beats, function(a, b) return a.off < b.off end)
        for i, b in ipairs(beats) do
            if i == 1 or b.off - beats[1].off < FFT.BEAT_APART then Add(b.spell, b.name) end
        end
        if tick and #beats == 0 then FFT.RunBeat(plate, school, now, Add) end
    end
    -- (1.31.66) your channel running (FFT.OnChannel)
    local ch, chUnknown = FFT.channel, false
    if ch and school and now > ch.t + SAME_FRAME and (not ch.stop or now <= ch.stop + FFT.CHANNEL_AFTER) then
        local known = SpellSchool(ch.name)
        -- (1.31.71) one whose ticks on this mob keep a known beat was looked at with the other ticks
        local beat = DotInfo(ch.name) and dots[plate] and dots[plate][ch.name] and tick
        if known == nil then chUnknown = true elseif known == school and not beat then Add(ch.spell, ch.name) end
    end
    -- (1.31.64) your casts at no mob in the hit's moment (Fire Nova); a totem's pulse on its beat
    src = "a cast at no mob"
    for _, u in ipairs(FFT.untargeted) do
        if math.abs(now - u.t) <= FFT.MOMENT_SPELL then
            local s = FFT.learned.momentStats and FFT.learned.momentStats[u.name]
            if school and s and not u.counted then
                u.counted = true
                s.hits, s.schools[school] = s.hits + 1, (s.schools[school] or 0) + 1
            end
            local ms = FFT.MomentSchool(u.name)
            if ms == nil then Add(nil, u.name) elseif ms and (school == nil or ms == school) then Add(u.spell, u.name) end
        end
    end
    if school and not FFT.AfterSwing(p) then
        -- (1.31.71) not from your class's own: Deep Wound's every 3 s became Whirlwind's beat
        if n == 0 and (FFT.ClassProc(p, m) or 0) == 0 then FFT.LearnPlaced(now, school) end
        FFT.PlacedCandidates(now, school, Add)
    end
    if hit.miss and n == 0 and not tick then -- (1.31.71) a pulse's miss, or your channel's (Blizzard, "Immune")
        FFT.PlacedCandidates(now, nil, Add)
        if n == 0 and ch and now > ch.t + SAME_FRAME and not ch.stop then Add(ch.spell, ch.name) end
    end
    if chUnknown then
        if n == 0 then FFT.VoteSchool(ch, school, "a hit during its channel") end
        src = "your channel"; Add(nil, ch.name)
    end
    -- (1.31.70) nothing else of yours: the buff on you that strikes by itself (Lightning Shield)
    if n == 0 and school and not tick and m and m.kind == "damage" then
        local id = FFT.BuffStrikes(school)
        if id then Add(id) end
    end
    -- (1.31.71) nor a cast: the one thing your class deals without any that it can be (Classes.lua)
    if n == 0 and school and m then
        local could, id = FFT.ClassProc(p, m)
        if id then Add(id) end
        if could and not tick then FFT.NoteProc(p) end
    end
    if n == 0 and school and m then
        local c = FFT.TrapFor(now, school)
        if c then Add(c.spell, c.name) end
    end
    if n > 1 and logging then Log("  no icon: %s", table.concat(why, ", ")) end
    if n == 1 then FFT.SetIcon(hit, spell, name) end
    -- (1.32.3) a cast that missed started no ticks (the `first` of the next one, FFT.RunBeat)
    local d = n == 1 and hit.miss and name and dots[plate] and dots[plate][name]
    if d and math.abs(d.t0 - now) <= SAME_FRAME then d.missed = true end
end

-- (1.31.62) A swing's icon: Auto Attack; a ranged swing's, the one shot cast in its frame (the
-- hunter's 2026-11-10 21:15 log: "your cast Auto Shot" with each shot). A Windfury Totem's extra
-- swing gets none: its rank 3 makes the attack a "Windfury Totem" hit of its own (Alerts.lua).
function FFT.SwingIcon(hit, sw)
    if sw.extraOf then return end
    if not sw.ranged then return FFT.SetIcon(hit, FFT.AUTO_ATTACK) end
    local found
    for _, c in ipairs(ownCasts) do
        if math.abs(c.t - sw.t) <= SAME_FRAME then
            if found then return end
            found = c
        end
    end
    if found then FFT.SetIcon(hit, found.spell, found.name) end
end

-- (1.31.63) Windfury's hit with its line in its own frame (SWING_QUICK.TotemHit): Windfury Totem's
-- attack, unless a killing blow of yours came with it: the enchant's attack that kills comes the
-- same way (its number with its line). The 11 replays scored against the game's files, 2026-12-09:
-- 360 such hits of his "Windfury Totem", 39 "Windfury Weapon"; every enchant attack taken a slot
-- after its line (ClogHit) was the enchant's.
function FFT.TotemIcon(p)
    for _, x in ipairs(clogMsgs) do
        if x.kind == "kill" and x.t >= p.now - SAME_FRAME and x.t <= p.now + CLOG_WINDOW then return end
    end
    FFT.SetIcon(p.hit, FFT.WF_TOTEM)
end

-- (1.31.69) An attack that takes your next swing's place (Maul, Raptor Strike). All in one frame: its
-- cast, an empty physical report on the mob (no line for it), PLAYER_SWING with no swing line, its
-- damage line, its hit; one that misses has no empty report (the author's 2026-12-12 log, the
-- game's file beside it: 39 of 39 Mauls that landed, one event each; crit and block only on the
-- second report; a hunter's Raptor Strikes in two 2026-12-08 logs). Ordinary swings had their line
-- in their frame 5,458 of 5,512 times. So such a swing has no hit of its own to come: left open it
-- took a stranger's Whirlwind 0.99 s later (1711110.536). The empty report never takes a line, and
-- the hit teaches the attack's school (FFT.SchoolFromLine), which the swing and the second report in
-- its frame had kept it from: no icon. Noted as PLAYER_SWING comes (the order tells them apart: a
-- Stormstrike in a swing's frame comes after it, or its hit right after its own line), settled once
-- the frame is over. A name seen so twice (FFT.learned.swingSpells) is known by its cast alone: its misses.
function SWING_QUICK.NoteCastIn(sw)
    local c = ownCasts[#ownCasts]
    if not c or c.plate == nil or c.plate ~= sw.plate or math.abs(c.t - sw.t) > SAME_FRAME then return end
    sw.castIn = c
    local p = clogPending[#clogPending]
    if p and p.plate == sw.plate and math.abs(p.now - sw.t) <= SAME_FRAME and p.hit.school == 1
        and not p.hit.miss and not p.hit.afterLine then
        p.emptyOf, sw.empty = sw, true
    end
end
SWING_QUICK.ByCast = function(sw)
    if sw.byCast ~= nil then return sw.byCast end
    if not sw.castIn then return false end
    if not clog.byEvent or GetTime() - sw.t <= SAME_FRAME then return false end -- its frame isn't over
    local name, after = sw.castIn.name, false
    sw.byCast = false
    for _, m in ipairs(clogMsgs) do
        if math.abs(m.t - sw.t) <= SAME_FRAME then
            if m.kind == "swing" or m.kind == "swingMiss" then return false end
            if m.kind == "damage" and not m.periodic and not m.shield then after = true end
        end
    end
    local known = FFT.learned.swingSpells and (FFT.learned.swingSpells[name] or 0) or 0
    if not (sw.empty and after) and known < 2 then return false end
    if sw.empty and after and known < 2 then
        FFT.learned.swingSpells = FFT.learned.swingSpells or {}
        FFT.learned.swingSpells[name] = known + 1
    end
    sw.byCast, sw.used = true, true
    Log("  your %s took that swing's place", name)
    return true
end

-- (1.31.70) Outside a group, a mob only you are hitting: every number on it is yours, so a hit no rule
-- above could place still goes to what you have open there, at any delay. Bear Form swings 1.466 s
-- after a Demoralizing Roar, a swing begun before shifting, a swing under two haste buffs: each was
-- the mob's only hit with no owner while your swing's was still to come (the author's 2026-12-12
-- log and 11 other solo logs: 19 of the 30 swings still dropped). Only you: until a hit on it that nothing of
-- yours explains, and then not for SHARED_SECONDS. Not with a pet out, nor without event colors.
FFT.sharedAt = setmetatable({}, {__mode = "k"}) -- plate -> when a hit on it was someone else's
FFT.SHARED_SECONDS = 30
function FFT.OnlyYours(plate, now)
    if not clog.byEvent or IsInGroup() then return false end
    local at = FFT.sharedAt[plate]
    if at and now - at <= FFT.SHARED_SECONDS then return false end
    local ok, pet = pcall(UnitExists, "pet")
    return not (ok and Plain(pet) == true)
end
-- what of yours the hit must be, on a mob only you are hitting: why (for the log), or nil
function FFT.Owed(p)
    if not FFT.OnlyYours(p.plate, p.now) then return nil end
    local hit = p.hit
    -- its line a frame or a few after it; (1.33.1) a miss's before it too (your totem's bolt resisted): one
    -- left over was taken for someone else's, and your next swing at the mob dropped
    for _, m in ipairs(clogMsgs) do
        local d = m.t - p.now
        if not m.used and not m.shield and (d > 0 or hit.miss and d >= -CLOG_WINDOW) and d <= CLOG_WINDOW and KindFits(m.kind, hit)
            and m.kind == (hit.miss and "miss" or "damage") then
            FFT.IconFor(p, m)
            m.used = true
            return ("your Combat Log line, %+.3fs, only you on this mob"):format(d)
        end
    end
    if hit.school ~= 1 and not hit.miss then return nil end
    -- a damage line of yours not used yet (an attack of Windfury's comes after its line), and your
    -- killing blows
    local line, kills
    for _, m in ipairs(clogMsgs) do
        local d = p.now - m.t
        if not hit.miss and not line and not m.used and m.kind == "damage" and not m.periodic and not m.shield
            and d > SAME_FRAME and d <= 0.6 then line = m end
        if m.kind == "kill" then kills = kills or {}; kills[#kills + 1] = m.t end
    end
    -- your oldest swing at it whose hit hasn't come. Not while its Windfury's hits come (it lands
    -- 0.89 s or more after the proc). One that killed (your kill line in its frame) lands within
    -- 0.8 s: the later numbers on those mobs were others' (2026-11-22 log, 100240.446; 2026-11-14,
    -- 16537.837), while one killed by what came after the swing still shows the swing's
    local function Killed(sw)
        for _, t in ipairs(kills or {}) do if math.abs(t - sw.t) <= SAME_FRAME then return true end end
    end
    for _, sw in ipairs(swings) do
        local d = p.now - sw.t
        if sw.plate == p.plate and not sw.used and not sw.cands and not sw.ranged and d >= 0.15 and d <= 2
            and not SWING_QUICK.ByCast(sw) and SWING_QUICK.Missed(sw) == (hit.miss == true)
            and not (line and d < SWING_AFTER_PROC.expected - SWING_AFTER_PROC.before and SwingProc(sw, p.now))
            and not (d > 0.8 and Killed(sw)) then
            sw.used, sw.owed = true, true
            FFT.Recolor(hit, true)
            FFT.SwingIcon(hit, sw)
            return ("your swing, %.2fs after it, only you on this mob"):format(d)
        end
    end
    if line then
        for _, c in ipairs(ownCasts) do -- a spell of yours on its way: the line may be its own
            local d = line.t - c.t
            if not c.landed and c.sent ~= false and d >= -SAME_FRAME and d <= FLIGHT_WINDOW and SpellSchool(c.name) ~= 1
                and not (FFT.NoDamage(c.name)) then return nil end
        end
        line.used = true
        return ("your Combat Log line %.2fs before, only you on this mob"):format(p.now - line.t)
    end
end

-- (1.33.1) Is a hit that took a line of yours your pet's ability (Claw, Firebolt)? The addon's filter
-- lets its lines through as yours. Its cast tells it (UNIT_SPELLCAST_SUCCEEDED for "pet"): in the hit's
-- moment (a Claw's hit comes 0-0.02 s after its cast, some 0.1 s), or up to a second before one of its
-- learned school (a bolt), while nothing of yours could have made the hit too: then it stays yours, so
-- "Include pet damage" off doesn't hide your own. A tick never counts: nothing tells the pet's from yours.
-- A hunter's two 2026-12-08 logs with the game's files: 141 of the 147 Claws and Bites that took a line,
-- and one Multi-Shot of theirs, its second mob struck as the pet cast.
-- air: what ClogFind found on its way with the line. Asked before the marks, as FFT.IconFor.
FFT.PET_MOMENT = 0.03
function FFT.PetHit(p, m, air)
    if m.shield or m.periodic or IsMelee(m) then return false end
    if air and air.unit ~= "pet" then return false end
    local now, school = p.now, (not p.hit.miss) and p.hit.school or nil
    local function Fits(known) return school == nil or known == nil or known == school end
    local close, bolt = nil, air
    for _, c in ipairs(minionCasts) do
        local dt, known = now - c.t, MinionSchool(c.id)
        -- one hit a cast, or one each on several mobs in one frame
        if c.unit == "pet" and Fits(known) and not (c.petAt and (c.petPlate == p.plate or now - c.petAt > SAME_FRAME)) then
            if dt >= -SAME_FRAME and dt <= FFT.PET_MOMENT then
                close, c.petAt, c.petPlate = c, now, p.plate
            elseif dt > 0 and dt <= MINION_WINDOW and school and known then
                bolt = bolt or c
            end
        end
    end
    if not close and not bolt then return false end
    if (FFT.ClassProc(p, m) or 0) > 0 then return false end
    for _, u in ipairs(FFT.untargeted) do
        local ms = FFT.MomentSchool(u.name)
        if math.abs(now - u.t) <= FFT.MOMENT_SPELL and ms ~= false and Fits(ms) then return false end
    end
    for _, c in ipairs(ownCasts) do
        local dt = now - c.t
        if Fits(SpellSchool(c.name)) and (school == nil or not FFT.NoDirectHit(c.name)) and ((dt >= -SAME_FRAME and dt <= FFT.PET_MOMENT)
            -- landed already, but on another mob: your Multi-Shot strikes several
            or (not close and dt > 0 and dt <= FLIGHT_WINDOW and (not c.landed or (c.plate ~= p.plate and dt <= 1.5)))) then
            return false
        end
    end
    if close then return true end
    local ch = FFT.channel
    if ch and Fits(SpellSchool(ch.name)) and (not ch.stop or now <= ch.stop + FFT.CHANNEL_AFTER) then return false end
    for _, sw in ipairs(swings) do
        if sw.ranged and school == 1 and now - sw.t <= FLIGHT_WINDOW then return false end
    end
    bolt.petAt, bolt.petPlate = now, p.plate
    return true
end

local function ClogDecide(p)
    if p.emptyOf and SWING_QUICK.ByCast(p.emptyOf) then
        return Log("  drop %s (the empty report before your %s's hit)%s", S(p.hit.text), p.emptyOf.castIn.name, FFT.Which(p.hit))
    end
    local lonely = p.alone and LinesInMoment(p.now, p.hit, p.plate) == 1
    local m, air = ClogFind(p.now, p.hit, p.plate)
    -- Your hit with your direct damage line in its frame is the event right after it (see
    -- SWING_QUICK.NotAfterLine): any other hit there takes an older line, or none
    if m and not air and not p.hit.miss and not p.hit.afterLine and m.kind == "damage"
        and not m.periodic and not m.shield and math.abs(m.t - p.now) <= SAME_FRAME then
        if logging then Log("  not the event right after your damage line: not that line") end
        m, air = ClogFind(p.now, p.hit, p.plate, false, true)
        lonely = false
    end
    -- (1.31.23) a line in the hit's own frame (one from before needs your spell of that school on
    -- its way already): not for a school you aren't known to deal, unless it is a damage shield's
    if m and not air and not m.shield and not p.hit.miss and p.hit.school and p.hit.school ~= 1
        and not FFT.SchoolPossible(p, p.hit.school, m) then
        if logging then Log("  school %d isn't one you are known to deal, and nothing of yours is unexplained now: no line for it", p.hit.school) end
        FFT.PlacedVote(p, m)
        m, air = ClogFind(p.now, p.hit, p.plate, true)
        lonely = false
    elseif m and not air and not p.hit.miss and p.hit.school == 1 and not FFT.PhysicalPossible(p, m) then
        if logging then Log("  nothing physical of yours is landing now: no line for it") end
        m, air = ClogFind(p.now, p.hit, p.plate, true)
        lonely = false
    end
    -- (1.31.42) Windfury's hit with its line is the event right after the line
    if m and not air and SWING_QUICK.NotAfterLine(p, m) then m = nil end
    if m then
        m.used = true
        FFT.IconFor(p, m) -- (1.31.62) before the marks below: what it used must still count
        local pet = FFT.PetHit(p, m, air)
        local school = (not p.hit.miss) and p.hit.school or nil
        local totem = false
        -- one hit and one line alone in their moment: that color stood for this school
        if lonely and not air and school and m.key then
            lineSchools[m.key] = lineSchools[m.key] or {}
            lineSchools[m.key][school] = (lineSchools[m.key][school] or 0) + 1
        end
        if air then
            m.byAir = true -- (1.29.1) a totem's line used by its hit no longer counts as owed (ProcLinesAt)
            if air.kind == "cast" then air.airUsed = true -- a cast line (MinionCastLine)
            elseif air.id then air.clogUsed = true else air.landed = true end
        else
            -- your totem's attack school is learned here too, from hits in their line's moment
            -- with no cast of yours in that moment (an instant spell's hit would be its own)
            local ownNow = false
            for _, c in ipairs(ownCasts) do
                if math.abs(p.now - c.t) <= SAME_MOMENT then ownNow = true end
            end
            if not ownNow and school then VoteMinion(p.plate, p.hit, p.now) end
            totem = not pet and SWING_QUICK.TotemHit(p, m) -- before MarkLanded: a cast still on its way counts
            if not totem then FFT.SchoolFromLine(p, m, lonely) end -- (1.31.16) before MarkLanded too
            local minionsOwn = false -- (1.31.31) your pet's or totem's attack of this school in the hit's frame
            for _, c in ipairs(minionCasts) do
                if school and math.abs(p.now - c.t) <= SAME_FRAME and MinionSchool(c.id) == school then minionsOwn = true end
            end
            -- (1.31.68) a hit that took a damage shield's line is no cast's: the author's 2026-12-11
            -- 20:38 druid log, Thorns' number with its line in the frame of Wrath's (the mob's swing
            -- on him and Wrath landing within 0.001 s in the game's file) marked Wrath landed, and
            -- Wrath's number 0.065 s later was dropped: 6 times in two fights
            if not m.shield then MarkLanded(school, p.now, minionsOwn, p.hit.miss, p.plate) end
            LearnFromLine(p.plate, p.hit, p.now, m) -- (1.21.0) facts for the fallback
        end
        if totem then -- Windfury's: the physical color (1.31.19)
            FFT.Recolor(p.hit, false)
            p.hit.icon = nil
            FFT.TotemIcon(p)
        end
        local why = ("your Combat Log line, %+.3fs%s"):format(m.t - p.now,
            air and (", while your " .. (air.name or "spell") .. " was on its way") or "")
        if pet and not db.showPet then
            return Log("  drop %s (your pet's ability, but pets are off: %s)%s", S(p.hit.text), why, FFT.Which(p.hit))
        end
        ShowClogHit(p, why, pet and "pet" or nil)
        if totem then
            Log("  Windfury's hit with its line, just after your swing or cast (the totem's own, or an attack that killed)")
            if FFT.OnWindfury then FFT:OnWindfury() end
        end
        return
    end
    -- (1.31.16) outside a group: your spell on its way to this mob whose school isn't learned yet
    local um, uc = FFT.UnlearnedFlight(p)
    if um then
        FFT.IconFor(p, um)
        um.used, uc.landed = true, true
        FFT.VoteSchool(uc, p.hit.school, "its line before its hit, outside a group")
        return ShowClogHit(p, ("your Combat Log line, %+.3fs, while your %s was on its way (its school not learned yet)")
            :format(um.t - p.now, uc.name))
    end
    -- (1.31.31) outside a group: your physical spell on its way to this mob, its line just before
    local pm, pc = FFT.PhysicalFlight(p)
    if pm then
        FFT.IconFor(p, pm)
        pm.used, pc.landed = true, true
        return ShowClogHit(p, ("your Combat Log line, %+.3fs, while your %s was on its way"):format(pm.t - p.now,
            pc.name or "shot"))
    end
    -- (1.17.0) a line from long before: a shot's from its frame, or a melee line
    -- of your pet's or an extra attack of yours
    local fm, sw = SwingFrameLine(p.plate, p.hit, p.now)
    if fm then
        fm.used = true
        FFT.SwingIcon(p.hit, sw)
        return ShowClogHit(p, ("your Combat Log line from your shot %.2fs before"):format(p.now - sw.t))
    end
    local om, who = OrphanSwingLine(p.plate, p.st and p.st.unit, p.hit, p.now)
    if om then
        om.used = true
        if who ~= "pet" then FFT.SetIcon(p.hit, FFT.AUTO_ATTACK) end -- your extra attack: a swing
        local why = ("%s, its melee line %.2fs before"):format(who == "pet" and "your pet's swing" or
            "your extra attack", p.now - om.t)
        if who == "pet" and not db.showPet then return Log("  drop %s (%s, but pets are off)", S(p.hit.text), why) end
        return ShowClogHit(p, why, who)
    end
    -- No second look: only lines from before or with the hit count (LINE_AFTER_HIT), this look is
    -- already CLOG_WINDOW after the hit, and lines are only used up, never freed. Heals keep theirs
    -- (Heals.lua ByCombatLog): a heal's line may come just after the heal.
    local ksw, kd = SWING_QUICK.AfterKill(p)
    if ksw then
        FFT.SwingIcon(p.hit, ksw)
        FFT.Recolor(p.hit, true)
        return ShowClogHit(p, ("your %s, its number %.2fs after your killing blow"):format(
            ksw.extraOf and "extra swing (Windfury Totem)" or "swing", kd))
    end
    local owed = FFT.Owed(p)
    if owed then return ShowClogHit(p, owed) end
    if not IsInGroup() then FFT.sharedAt[p.plate] = p.now end
    if logging then Log("  drop %s (no Combat Log line of yours with it)%s", S(p.hit.text), FFT.Which(p.hit)) end
end

-- When hits outnumber your lines in a moment, they choose in this order:
--   2 for each: its school fits a line's learned color school, or something of yours of its
--   school just now (RecentSchool); then 1 for a hit on your target. (Without it the first to
--   arrive took the line.) As a field made once (Lua's 200 locals).
FFT.ClogOrder = function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.order < b.order
end
local function ClogResolveFrame()
    local list = clogPending
    clogPending = {}
    -- (1.31.69) a Maul's empty report first: it is no rival for a line, nor company for the real hit
    for i = #list, 1, -1 do
        if list[i].emptyOf and SWING_QUICK.ByCast(list[i].emptyOf) then ClogDecide(table.remove(list, i)) end
    end
    if #list == 0 then return end
    -- (1.31.3) a hit alone in its batch has no one to be ordered against: its score (two more
    -- passes over your lines and casts) only ever sorted it. In a party most batches hold one hit.
    if #list == 1 then
        list[1].alone = true
        return ClogDecide(list[1])
    end
    local target = FFT.TargetPlate()
    for i, p in ipairs(list) do
        p.order = i
        p.alone = false
        local score = 0
        if not p.hit.miss and RecentSchool(p.plate, p.hit.school, p.now) then score = score + 2 end
        local _, knows = LinesInMoment(p.now, p.hit, p.plate)
        if knows then score = score + 2 end
        if target and p.plate == target then score = score + 1 end
        p.score = score
    end
    table.sort(list, FFT.ClogOrder)
    for _, p in ipairs(list) do ClogDecide(p) end
end

-- from (optional, 1.28.8): a hit that waited as a swing's candidate; it keeps the plate's state and
-- place from when it came, not from now (the plate may show another mob by now)
local function ClogMatch(plate, hit, now, from)
    local st, ax, ay
    if from then
        st, ax, ay = from.st, from.ax, from.ay
    else
        st = plates[plate]
        ax, ay = PlateAnchor(plate)
    end
    clogPending[#clogPending + 1] = {plate = plate, hit = hit, now = now, st = st, ax = ax, ay = ay}
    if #clogPending == 1 then C_Timer.After(CLOG_WINDOW, ClogResolveFrame) end
end

-- When a swing's window closes, its hit is the one closest to where yours land; the others
-- in the window (a pet's, a hunter's) go on to the other checks
-- (1.28.0) With a cast before its hit (sw.waitLate), a hit in the late window wins: the cast
-- delayed the swing. Only with none there does a normal-window one count.
-- (1.32.3) A physical tick among a swing's hits: a tick's line of yours in its frame, your DoT on that
-- mob on its beat, and no other of them in that frame. A Rend tick 0.50 s after a swing was taken for
-- the swing's, whose own hit 0.08 s later was dropped (the author's 2026-12-23 log with the game's
-- file, 570893.338).
function SWING_QUICK.IsTick(cand, cands)
    if cand.hit.miss or not clog.byEvent then return false end
    for _, o in ipairs(cands) do
        if o ~= cand and math.abs(o.now - cand.now) <= SAME_FRAME then return false end
    end
    local line = false
    for _, m in ipairs(clogMsgs) do
        if m.kind == "damage" and m.periodic and not m.used and math.abs(m.t - cand.now) <= SAME_FRAME then line = true end
    end
    if not line then return false end
    for _, d in pairs(dots[cand.plate] or {}) do
        local info = DotInfo(d.name)
        if info and info.school == cand.hit.school then
            local age = cand.now - d.t0
            local k = math.floor(age / info.period + 0.5)
            if k >= 1 and k <= info.ticks and math.abs(age - k * info.period) <= DOT_ON_BEAT then return true end
        end
    end
    return false
end

local function ResolveSwing(sw)
    local best, expected = nil, sw.expected
    local anyLate, ticks = false, 0
    for _, cand in ipairs(sw.cands) do
        cand.tick = SWING_QUICK.IsTick(cand, sw.cands)
        if cand.tick then ticks = ticks + 1 elseif cand.late then anyLate = true end
    end
    if anyLate then
        -- (1.31.42) or learned at this very swing time: by its own late moments, not 0.994 s
        expected = sw.lateAt or ((sw.only or sw.learnedHere) and sw.lateCenters and sw.lateCenters[1])
            or (sw.own + SWING_QUICK.CastExtra(sw))
        sw.afterCast = sw.waitLate and sw.waitLate.name or sw.afterCast
    end
    local group = {}
    for _, cand in ipairs(sw.cands) do
        -- (1.29.0) not one whose own spell line has come by now (its line can come just after the
        -- hit): 2026-11-10 18:53 log, swing 30549.242, a Searing Totem's Miss with its miss line at
        -- +0.373 (a learned 0.366 delay) and the swing's Parry at +0.464; as close, both were dropped
        local own = SWING_QUICK.OwnLine and SWING_QUICK.OwnLine(cand.hit, cand.now)
        -- (1.31.69) nor, outside its windows, a hit with any damage line of yours in its frame
        own = own or cand.stretch and SWING_QUICK.DamageLineIn(cand.now)
        if (cand.late == true) == anyLate and not own and not cand.tick then group[#group + 1] = cand end
    end
    -- (1.31.69) a hit outside the swing's windows is its only with no other hit that could be
    local inside, outside = {}, 0
    for _, cand in ipairs(group) do
        if cand.stretch then outside = outside + 1 else inside[#inside + 1] = cand end
    end
    if #inside > 0 or outside > 1 then
        if #inside == 0 then Log("  %d hits after your swing, none at a delay known for it: can't tell which", outside) end
        group = inside
    end
    -- (1.29.0) how far from where this swing's hit may land: the expected moment, or one of the
    -- weapon's learned delays (SWING_QUICK.Anims; with a cast, the long one's late moment)
    local centers = anyLate and sw.lateCenters or sw.centers
    local function Off(d)
        local off = math.abs(d - expected)
        for _, c in ipairs(centers or {}) do off = math.min(off, math.abs(d - c)) end
        return off
    end
    for _, cand in ipairs(group) do
        if not best or Off(cand.d) < Off(best.d) then best = cand end
    end
    sw.used = true
    -- two hits about as close to where your swing's lands can't be told apart: neither is shown
    -- (the simulator: fewer wrong numbers and none of yours fewer). Unless the swing has an extra
    -- one (Windfury Totem, SWING_QUICK.MarkExtra) whose own hit hasn't come: the pair's two numbers
    -- can come in one frame, and then both are yours (the author's 2026-11-11 16:33 log, once in 10
    -- pairs). Only two hits of one frame, and not in a raid, where they are more likely another's.
    local twin
    if best then
        -- (1.31.11) or in the next frame, as close or not: the 2026-11-13 08:08 log, 173613.319, the
        -- first swing's crit at proc + 0.899 and the extra's MISS 0.006 s later, both dropped as "as
        -- close"; at 60 frames a second the next frame is 0.017 s on, no longer "as close"
        for _, cand in ipairs(group) do
            if cand ~= best then
                local x = sw.extra
                -- (1.31.60) below 60 frames a second a hit's moment is off by up to a frame
                -- either way, so two hits that far apart are as close too
                local close = Off(cand.d) - Off(best.d) < SWING_MARGIN + 2 * FrameSlack()
                if x and #group == 2 and not x.used and not x.cands and not IsInRaid()
                    and math.abs(cand.now - best.now) <= 0.02 + FrameSlack() then -- the next frame at any rate
                    twin = cand
                    x.used = true
                    break
                elseif close then
                    Log("  %s: another hit as close to your swing's moment, can't tell which", S(best.hit.text))
                    best = nil
                    break
                end
            end
        end
    end
    -- (1.31.10) the delay its hit showed, for its extra swing's (SWING_QUICK.ExtraFit)
    if best then sw.hitD, sw.hitLate = best.d, anyLate end
    -- (1.28.14) a plain swing with one hit in its window teaches this weapon speed's delay
    if best and #sw.cands == 1 and not anyLate and not sw.waitLate and not sw.procAt and not sw.extraOf then
        SWING_QUICK.Learn(sw, best.d)
        SWING_QUICK.AddAnim(sw.speed, best.d, "your swing")
    end
    -- (1.28.8) A swing is decided up to ~1.1 s after its hit came (the late window). If the hit's
    -- nameplate went to another mob meanwhile, the number shows where the plate was (ShowClogHit),
    -- not over the new mob: before, only "is the plate showing" was checked.
    local cands = sw.cands
    -- (1.32.3) nothing but ticks: its own hit is still to come
    if ticks == #cands then sw.used, sw.cands, sw.scheduled = false, nil, nil end
    for _, cand in ipairs(cands) do
        if cand == best then
            FFT.Recolor(cand.hit, true) -- (1.31.19) a swing's: the auto-attack color
            FFT.SwingIcon(cand.hit, sw)
            ShowClogHit(cand, ("your %s, %.2fs after it%s"):format(
                sw.extraOf and "extra swing (Windfury Totem)" or "swing", cand.d,
                sw.afterCast and (", later as your " .. sw.afterCast .. " came with it") or ""))
        elseif cand == twin then
            FFT.Recolor(cand.hit, true)
            ShowClogHit(cand, ("your extra swing (Windfury Totem), with your swing's hit %.2fs after it"):format(cand.d))
        elseif FFT:ClogActive() then
            ClogMatch(cand.plate, cand.hit, cand.now, cand)
        elseif plates[cand.plate] == cand.st then
            MatchRest(cand.plate, cand.hit, cand.now)
        else
            Log("  drop %s (its nameplate went away before it was decided)%s", S(cand.hit.text), FFT.Which(cand.hit))
        end
    end
end

-- stretch (1.31.69): outside the swing's windows, its delay still being learned (SWING_QUICK.Stretch)
local function AddSwingCandidate(sw, plate, hit, now, d, late, stretch)
    sw.cands = sw.cands or {}
    local ax, ay = PlateAnchor(plate)
    sw.cands[#sw.cands + 1] = {plate = plate, hit = hit, now = now, d = d, late = late,
        stretch = stretch, st = plates[plate], ax = ax, ay = ay}
    if not sw.scheduled then
        sw.scheduled = true
        -- with a cast before its hit, decided when the late window closes (its number shows then)
        local closes = (sw.waitLate or late)
            and ((sw.lateAt or (sw.own + SWING_QUICK.CastExtra(sw))) + SWING_AFTER_CAST.after) or sw.max
        -- (1.29.0) the weapon's learned delays: with a cast, the long one's late moment; in a group
        -- the latest one too, so that a stranger's hit at an earlier one doesn't decide the swing
        -- before its own comes (solo the first hit decides at once, as before)
        if (sw.waitLate or late) and sw.lateCenters and not sw.procAt then
            closes = math.max(closes, sw.lateCenters[1] + SWING_QUICK.ANIM_TOL)
        elseif not (sw.waitLate or late) and sw.centers and IsInGroup() then
            closes = math.max(closes, sw.centers[#sw.centers] + SWING_QUICK.ANIM_TOL)
        end
        if stretch then closes = math.max(closes, SWING_QUICK.STRETCH.to) end -- no other hit by then
        C_Timer.After(math.max(0, sw.t + closes + FrameSlack() + 0.02 - GetTime()), function() ResolveSwing(sw) end)
    end
end

------------------------------------------------------------------------
-- Windfury's extra attacks. A proc brings "damage" lines of yours (the spell hit color) with no hit
-- in their frame, in your swing's frame or up to 0.23 s after it (with a Stormstrike there). Their
-- physical hits on the swing's mob come later, like a swing's, 0.23 and 0.50 s after the lines; a
-- Windfury attack that missed brings its "miss" line with its MISS. The swing's own hit then
-- comes ~0.96 s after the proc (SWING_AFTER_PROC). The author's 2026-11-09 09:59 log, solo.
-- The proc is spotted when its frame is over, not when its first attack lands: unused damage
-- lines in your swing's frame (or up to 0.45 s after it), or in your Stormstrike's frame, beyond
-- the lines your totem still owes (a totem attack brings one cast line and one damage line 0-0.53 s
-- later). Then the swing's normal window is closed at once (in the simulator with 5 others,
-- others' hits in it took 18 delayed swings), and each of the proc's lines stands for one physical
-- hit on that mob in one of the two slots below.
------------------------------------------------------------------------
-- the slots: seen 0.228-0.233 and 0.494-0.505 s after the lines solo, and 41 of 42 taken at 0.23
-- or 0.50 s in a group (the 2026-11-09 14:54 log)
local EXTRA_SLOTS = {{0.20, 0.26}, {0.47, 0.53}}
local PROC_AFTER_SWING = 0.45 -- seen up to 0.230 s after the swing
-- A Stormstrike's proc lines come in its frame or ~0.10 s after it, as a swing's do (+0.102 to
-- +0.134 s in the kept logs), and as for a swing its hits are timed from the lines or from the cast
-- (the author's 2026-11-09 and 2026-11-10 logs).
local PROC_AFTER_CAST = 0.2
-- A swing that starts up to 0.40 s after a proc (a Stormstrike's) waits for it too: its hit comes
-- ~0.96 s after the proc, as a proc swing's own does (the author's 2026-11-09 14:54 and 2026-11-10
-- 13:21 logs; a swing 0.455 s after lines with no hit came at its usual 0.461). Windfury, by the
-- game's file: one or two SPELL_DAMAGE "Windfury Weapon" (physical) at the moment of the swing or
-- Stormstrike that set them off, no cast or extra-attack event of their own; an attack that misses
-- brings SPELL_MISSED "Windfury Weapon" at the moment its number would show.
local PROC_BEFORE_SWING = 0.40
local TOTEM_LINE_AFTER = 0.6

local function OwnCastAt(t)
    for _, ct in ipairs(ownCastTimes) do
        if math.abs(ct - t) <= SAME_FRAME then return true end
    end
    return false
end

-- How many of the damage lines in the frame at t may be your totem's: its casts in the 0.6 s
-- before (by nameplate, or as cast lines with no cast of yours) whose damage line hasn't come in
-- another frame, up to now. Looked at again each time: a totem's line coming after the proc's
-- frame frees that frame's lines.
-- A damage line in the frame of a cast of yours is that cast's, never the totem's: a Stormstrike's
-- line seemed to pay the totem's debt, so the totem's own line was read as a Windfury proc and a
-- groupmate's hit took it (the author's 2026-11-11 dungeon run).
-- has a damage line come since t0 (up to now) in another frame than t's, not in a cast of yours'?
function FFT.LineSince(t0, t, now) -- (1.31.17) made once, not at every look; a field: Lua's 200 locals
    for _, y in ipairs(clogMsgs) do
        if y.kind == "damage" and y.t >= t0 - SAME_FRAME and y.t <= now + SAME_FRAME
            and math.abs(y.t - t) > SAME_FRAME and not OwnCastAt(y.t) then
            return true
        end
    end
    return false
end
local function TotemLinesOwed(t, now)
    local LineSince = FFT.LineSince
    local byPlate, byLine = 0, 0
    for _, c in ipairs(minionCasts) do
        local dt = t - c.t
        if dt >= -SAME_FRAME and dt <= TOTEM_LINE_AFTER and not LineSince(c.t, t, now) then byPlate = byPlate + 1 end
    end
    for _, x in ipairs(clogMsgs) do
        local dt = t - x.t
        if x.kind == "cast" and not x.proc and dt >= -SAME_FRAME and dt <= TOTEM_LINE_AFTER and not OwnCastAt(x.t)
            and not LineSince(x.t, t, now) then -- (1.31.0) not a game proc's line (FFT.NoteProcCast)
            byLine = byLine + 1
        end
    end
    return math.max(byPlate, byLine) -- one attack can show both ways
end

-- Windfury on a swing that kills: the mob is dead, so the proc's attacks bring no number over a
-- nameplate (through your target they may: FFT.Adopt; then no second alert) and nothing told the
-- proc (the author's 2026-11-14 08:47 log and 3 of 55 enchant procs in a dungeon run). So: your
-- kill line in the frame of your main-hand swing, no cast of yours in that frame, and a damage line
-- there (not a tick's) that no hit has taken once the frame is decided, beyond what your totem
-- owes. Shamans only, as the other Windfury rules; once per frame of lines.
function SWING_QUICK.KillProc(t)
    C_Timer.After(CLOG_WINDOW + 0.03, function()
        if not clog.byEvent then return end
        -- (1.31.22) a cast you sent, not one the game triggers: the author's 2026-11-14 11:20 log,
        -- 14656.580, a killing swing with Windfury Weapon's line and the triggered cast that comes
        -- with some swings ("came with no UNIT_SPELLCAST_SENT") in its frame: no alert
        for _, c in ipairs(anyCasts) do
            if c.sent ~= false and math.abs(c.t - t) <= SAME_FRAME then return end
        end
        if SWING_QUICK.windfuryAt and math.abs(SWING_QUICK.windfuryAt - t) <= SAME_FRAME then return end
        local swung = false
        for _, sw in ipairs(swings) do
            if math.abs(sw.t - t) <= SAME_FRAME and sw.hand == 0 and not sw.ranged and not sw.form then swung = true end
        end
        if not swung then return end
        local lines = 0
        for _, m in ipairs(clogMsgs) do
            if m.kind == "damage" and not m.periodic and not m.used and math.abs(m.t - t) <= SAME_FRAME then lines = lines + 1 end
        end
        if lines == 0 or lines <= TotemLinesOwed(t, GetTime()) then return end
        local ok, _, class = pcall(UnitClass, "player")
        if not (ok and Plain(class) == "SHAMAN") then return end
        SWING_QUICK.windfuryAt = t
        Log("  Windfury on your killing swing: %d damage line(s) in its frame and no hit to come", lines)
        if FFT.OnWindfury then FFT:OnWindfury() end
    end)
end

-- The proc lines of one frame: its damage lines no hit took (or that a Windfury hit took),
-- beyond what your totem may own. Returns how many, once that frame is over (else nil).
local function ProcLinesAt(t, now)
    if now - t <= CLOG_WINDOW then return nil end
    -- (1.28.0) a hit from the line's moment still waiting to be decided may take it yet: in the
    -- dungeon log a Flametongue line looked unused in the very frame its hit's decision was due,
    -- and its swing was taken for a proc (replayed: 3 normal swings dropped)
    for _, p in ipairs(clogPending) do
        if p.now >= t - SAME_FRAME and p.now - t <= CLOG_WINDOW then return nil end
    end
    local k, paid, direct = 0, 0, false
    for _, x in ipairs(clogMsgs) do
        -- (1.33.0) a frame with nothing but ticks' (or a damage shield's) lines holds no proc: a Flame
        -- Shock tick on a player with no nameplate, 0.013 s after a swing at another, had its unused line
        -- taken for Windfury's, whose second attack and the swing's own hit were then dropped (the
        -- author's 2026-12-26 battleground log, 92104.835). With a direct line in the frame every line
        -- counts: a tick's hit may take that one and leave its own for Windfury's. So does a tick's line
        -- when a Windfury hit was taken in its frame: that was the tick's, physical too (an item's bleed).
        if x.extraAt and math.abs(x.extraAt - t) <= SAME_FRAME then direct = true end
        if x.kind == "damage" and math.abs(x.t - t) <= SAME_FRAME then
            if not x.periodic and not x.shield then direct = true end
            if not x.used or x.extra then k = k + 1 elseif x.byAir then paid = paid + 1 end
        end
    end
    if not direct then return 0 end
    -- (1.29.1) a totem line in this frame that its own hit already took has paid what the totem
    -- owed: the 2026-11-10 19:58 log, 34190.284, Stormstrike with two Windfury lines and Searing
    -- Totem's line in one frame, the totem's hit took its line 0.069 s later, and Windfury's second
    -- attack (0.501 s) was dropped as the totem's line still seemed owed
    return math.max(0, k - math.max(0, TotemLinesOwed(t, now) - paid))
end

-- Windfury Weapon is a shaman's enchant: on a character the game names as another class no line is
-- a Windfury proc's (a hunter's Auto Shot had taken a line his pet's attack left in the shot's
-- frame and was shown with "Windfury!", the 2026-11-20 16:48 log). Asked once the class reads;
-- where the game gives none, as before.
function SWING_QUICK.NoWindfury()
    local no = SWING_QUICK.noWindfury
    if no == nil then
        local ok, _, class = pcall(UnitClass, "player")
        class = ok and Plain(class)
        if type(class) ~= "string" then return false end
        no = class ~= "SHAMAN"
        SWING_QUICK.noWindfury = no
    end
    return no
end

-- Is this swing a Windfury proc's? The proc's moment, or nil. Once its frames are over.
SwingProc = function(sw, now)
    if sw.procAt then return sw.procAt end
    if sw.procAt == false or not clog.byEvent or sw.ranged then return nil end
    if SWING_QUICK.NoWindfury() then sw.procAt = false; return nil end
    for _, m in ipairs(clogMsgs) do
        local after = m.t - sw.t
        -- from before the swing only a line a Windfury hit has taken: an unused line there may be
        -- anything's (a hit not seen), and would cost the swing its normal window
        if m.kind == "damage" and after <= PROC_AFTER_SWING and ((not m.used or m.extra) and after >= -SAME_FRAME
            or m.extra and after >= -PROC_BEFORE_SWING) then
            local n = ProcLinesAt(m.t, now)
            if n and n > 0 then
                sw.procAt = m.t
                return m.t
            end
        end
    end
    -- none once every frame that could hold one has been decided: not a proc swing
    if now - sw.t > PROC_AFTER_SWING + 2 * CLOG_WINDOW then sw.procAt = false end
    return nil
end

-- A swing's line comes with PLAYER_SWING and its color says hit or miss (SWING_DAMAGE /
-- SWING_MISSED), 0.46 s before the number. So a swing that hit is never a miss on its mob, nor the
-- other way round (strangers' hits had taken both, the author's 2026-11-10 15:25 dungeon log).
-- Known only with event colors, for one melee swing in its frame whose melee lines agree.
SWING_QUICK.Missed = function(sw)
    if sw.lineKind == nil then
        if not clog.byEvent or sw.ranged then return nil end
        if GetTime() - sw.t <= SAME_FRAME then return nil end -- its frame isn't over
        local n, hits, misses = 0, 0, 0
        for _, x in ipairs(swings) do
            if math.abs(x.t - sw.t) <= SAME_FRAME then n = n + 1 end
        end
        for _, m in ipairs(clogMsgs) do
            if math.abs(m.t - sw.t) <= SAME_FRAME then
                if m.kind == "swing" then hits = hits + 1 elseif m.kind == "swingMiss" then misses = misses + 1 end
            end
        end
        if n ~= 1 or (hits > 0) == (misses > 0) then sw.lineKind = "unknown"
        else sw.lineKind = misses > 0 and "swingMiss" or "swing" end
    end
    if sw.lineKind == "unknown" then return nil end
    return sw.lineKind == "swingMiss"
end

-- anims (optional, 1.29.0): the weapon's learned swing delays; a Windfury attack may also come at
-- half of one, and the second at 0.755 s with a long one (SWING_QUICK.SLOT_LONG)
local function InSlot(gap, anims)
    local slack = FrameSlack()
    for _, s in ipairs(EXTRA_SLOTS) do
        if gap >= s[1] - slack and gap <= s[2] + slack then return true end
    end
    for _, a in ipairs(anims or {}) do
        if math.abs(gap - a / 2) <= 0.03 + slack then return true end
        if a >= 0.6 and math.abs(gap - SWING_QUICK.SLOT_LONG) <= 0.03 + slack then return true end
    end
    return false
end

-- The two attacks of one proc land a slot apart, or in one frame: of 151 two-attack procs whose
-- numbers are surely the author's (the 2026-11-14 logs, the game's file beside them) 146 one in
-- each slot, 2 both in one frame, once 0.013 s apart. A groupmate's hit just after the first attack
-- had taken the second line 7 times. So a second hit within 0.10 s of the first, not in its frame,
-- is no attack of that proc: a slot is 0.06 s wide, and a slower weapon's two came 0.137 s apart.
SWING_QUICK.SLOT_APART = 0.10

-- A line of the proc at t, if one is left (its lines, less those a Windfury hit took), for a hit
-- now. swingAt: the swing's moment when the lines came after its frame, else nil
function SWING_QUICK.LineIn(now, t, swingAt, anims)
    local n = ProcLinesAt(t, now)
    if not n then return nil end
    local taken = 0
    for _, m in ipairs(clogMsgs) do
        if m.extra and math.abs(m.t - t) <= SAME_FRAME then
            taken = taken + 1
            -- (1.31.27) one attack a slot: a proc's second number comes in the first one's frame or
            -- a slot later, never just after it (SWING_QUICK.SLOT_APART)
            local gap = m.extraAt and now - m.extraAt
            if gap and gap > SAME_FRAME and gap < SWING_QUICK.SLOT_APART then return nil end
        end
    end
    if n - taken <= 0 then return nil end
    for _, m in ipairs(clogMsgs) do
        if m.kind == "damage" and not m.used and math.abs(m.t - t) <= SAME_FRAME then
            if InSlot(now - m.t, anims) then return m, swingAt and "lines" or nil end
            if swingAt and InSlot(now - swingAt, anims) then return m, "swing" end
        end
    end
end

-- An unused line of a proc for this physical hit: from your swing's proc on this mob, or from a
-- proc in your Stormstrike's frame (then no swing waits). Returns the line, and what it was a proc
-- of (the swing, or the cast).
-- A swing's proc whose lines came after the swing's frame: its hits are timed from the lines, or
-- now and then from the swing as if the lines had come with it (the author's 2026-11-09 14:54 and
-- 2026-11-10 12:33 logs); what decides which isn't known. So a hit may fall in a slot measured
-- from either moment; the third value returned says which ("lines" / "swing"), and the swing's own
-- hit follows what its Windfury hits showed (SwingFor).
local function ExtraAttackLine(plate, hit, now)
    -- (1.30.8) a glancing hit is a white swing's, never a Windfury attack's (see KindFits)
    if hit.miss or hit.glancing or hit.school ~= 1 or not clog.byEvent then return nil end -- needs event colors
    if SWING_QUICK.NoWindfury() then return nil end -- (1.31.30) another class has no Windfury Weapon
    -- Slots measured from the swing (or the cast) double the moments a stranger's hit can take a
    -- line, so not in a raid (simulator: with 39 others -10 of yours, +11 of theirs). In a party
    -- they pay: 3 of 63 procs in the author's 2026-11-11 duo logs were timed from the swing, each
    -- losing all its numbers; replayed against the game's files, 8 more of the author's shown.
    local bySwing = not IsInRaid()
    -- And only when the lines came 0.08 s or more after the swing or the cast (0.099-0.134 s in
    -- those logs). In a dungeon they come 0.03 s after it and every attack is timed from the lines
    -- (80 of 80 by the game's file, the author's 2026-11-13 10:28 log); a slot from the swing there
    -- only let strangers' hits in (7 of the 8 it took).
    -- SWING_QUICK.LineIn (above) and the slowest learned delays are made once, not for every
    -- physical hit on a nameplate: a function and a sorted list each time before
    local LineIn = SWING_QUICK.LineIn
    local base, asked
    for _, sw in ipairs(swings) do
        if sw.plate == plate and SwingProc(sw, now) then
            if not asked then base, asked = SWING_QUICK.BaseAnims(), true end
            local m, from = LineIn(now, sw.procAt, bySwing and sw.procAt - sw.t >= SWING_QUICK.LINES_LATE and sw.t or nil, base)
            if m then return m, sw, from end
        end
    end
    for _, c in ipairs(ownCasts) do
        -- (1.31.13) not after a spell learned to hit as another school (a melee attack sets Windfury
        -- off): that bolt's line, left unused 0.149 s after its cast, was read as a late proc line,
        -- and a stranger's physical hit 0.52 s later shown with "Windfury!" (183317.941)
        if c.plate == plate and now - c.t <= 0.6 + PROC_AFTER_CAST and (SpellSchool(c.name) or 1) == 1 then
            if not asked then base, asked = SWING_QUICK.BaseAnims(), true end
            local m = LineIn(now, c.t, nil, base)
            if m then return m, c end
            -- (1.28.11) its lines after the cast's frame (see PROC_AFTER_CAST)
            local tried
            for _, x in ipairs(clogMsgs) do
                local after = x.t - c.t
                if x.kind == "damage" and not x.used and after > SAME_FRAME and after <= PROC_AFTER_CAST
                    and x.t ~= tried then
                    tried = x.t
                    local late, from = LineIn(now, x.t, bySwing and after >= SWING_QUICK.LINES_LATE and c.t or nil, base)
                    if late then return late, c, from end
                end
            end
        end
    end
end

-- a spell's miss line ("miss", the spell miss color) in this miss's own moment: a swing's miss
-- never brings one (its line, "swingMiss", comes with PLAYER_SWING), so a parried Stormstrike in
-- the swing's window isn't the swing's. Likewise a hit with your damage line in its moment and a
-- harmful cast of yours in its frame is that cast's, never the swing's (sim/tests.lua).
local function OwnMissLineNow(hit, now)
    local want = hit.miss and "miss" or "damage"
    if not hit.miss then
        local cast = false
        for _, c in ipairs(ownCasts) do
            if math.abs(c.t - now) <= SAME_FRAME then cast = true end
        end
        if not cast then return false end
    end
    for _, m in ipairs(clogMsgs) do
        if not m.used and m.kind == want and math.abs(m.t - now) <= SAME_FRAME then -- (1.28.14) its frame
            return true
        end
    end
    return false
end

SWING_QUICK.OwnLine = OwnMissLineNow -- for ResolveSwing, defined above it

-- (1.29.0) A physical hit no swing took teaches its swing's delay (SWING_QUICK.AddAnim) when it can
-- only be that swing's: on the swing's mob 0.15-0.80 s after it, the swing's own
-- line saying hit or miss as this one is, no cast of yours from 0.6 s before the swing (a
-- Stormstrike's Windfury) until now, no proc of the swing, and no other hit for it. Not shown: it
-- only teaches (precision over recall), so a new weapon's first few such swings are dropped.
SWING_QUICK.Sight = function(plate, hit, now)
    if not clog.byEvent then return end
    for _, sw in ipairs(swings) do
        local d = now - sw.t
        if sw.plate == plate and sw.speed and not sw.used and d >= 0.15 and d <= 0.80 then
            -- (1.30.6) not a swing with an extra one (SWING_QUICK.MarkExtra): which hit is whose
            -- isn't known, and when the pair kills its one number comes sooner than any swing's
            -- (0.241 s, 2026-11-11 12:46 log 17419.548). With the swings 0.10 s apart that hit was
            -- kept as a delay of the weapon; three such and it would count as learned.
            if sw.extra or sw.extraOf then sw.sight = false; return end
            if sw.sight ~= nil or sw.cands then sw.sight = false; return end -- a second hit: neither teaches
            if SwingProc(sw, now) or CastWithSwing(sw, now, d + SWING_CAST_FRAME, -0.6)
                or SWING_QUICK.Missed(sw) ~= (hit.miss == true) then
                sw.sight = false
                return
            end
            sw.sight = d
            C_Timer.After(0.85 - d, function()
                if sw.sight and (not sw.used or sw.owed) then SWING_QUICK.AddAnim(sw.speed, sw.sight, "a swing's only hit") end
            end)
            return
        end
    end
end

-- (1.31.69) While a swing time's delays are still being learned, a hit outside the swing's windows is
-- shown too, outside a group, when only the swing can have made it: 0.25-0.80 s after it, the
-- swing's own line saying hit or miss as this one is, no cast, proc, extra swing or second swing of
-- yours around and no pet out, and by 0.80 s no other hit that could be the swing's (ResolveSwing).
-- It only taught before (Sight), so each new weapon cost its first swings. Up to 10 swings seen at
-- that swing time: then its delays are known. Replayed as a new player, nothing learned, over the
-- author's 13 solo logs with the game's file: more of his swings shown, no stranger's hit more.
SWING_QUICK.STRETCH = {from = 0.25, to = 0.80, seen = 10}
function SWING_QUICK.Stretch(sw, now, d, hit)
    local W = SWING_QUICK.STRETCH
    if not hit or not sw.speed or sw.hand ~= 0 or sw.extra or sw.extraOf or d < W.from or d > W.to then return false end
    if not clog.byEvent or IsInGroup() or SWING_QUICK.Seen(sw.speed) >= W.seen then return false end
    if FFT.OnlyYours(sw.plate, now) then return false end -- (1.31.70) shown at once (FFT.Owed)
    for _, x in ipairs(swings) do
        if x ~= sw and x.plate == sw.plate and not x.used and now - x.t <= W.to then return false end
    end
    if SWING_QUICK.Missed(sw) ~= (hit.miss == true) or SwingProc(sw, now)
        or CastWithSwing(sw, now, d + SWING_CAST_FRAME, -0.6) then return false end
    local ok, pet = pcall(UnitExists, "pet")
    return not (ok and Plain(pet) == true)
end
function SWING_QUICK.DamageLineIn(t)
    for _, m in ipairs(clogMsgs) do
        if math.abs(m.t - t) <= SAME_FRAME and m.kind == "damage" and not m.shield then return true end
    end
    return false
end

-- Combat Log mode: a physical hit (or miss) may be your swing's; everything else needs one of
-- your Combat Log messages with it
local function ClogHit(plate, hit, now)
    -- A hit in the frame of your harmful cast, with a damage line of yours in that frame, is the
    -- cast's own before it is a Windfury attack: one such hit for each cast (a Stormstrike's hit
    -- taken as a proc's attack left the real one without a line, the author's 2026-11-11 logs).
    if hit.school == 1 and not hit.miss and OwnMissLineNow(hit, now) then
        local casts, waiting = 0, 0
        for _, c in ipairs(ownCasts) do
            if math.abs(c.t - now) <= SAME_FRAME and c.plate == plate then casts = casts + 1 end
        end
        for _, p in ipairs(clogPending) do
            if p.plate == plate and p.hit.school == 1 and not p.hit.miss and math.abs(p.now - now) <= SAME_FRAME then
                waiting = waiting + 1
            end
        end
        if waiting < casts then return ClogMatch(plate, hit, now) end
    end
    local xm, of, from = ExtraAttackLine(plate, hit, now)
    if xm then
        xm.used, xm.extra, xm.extraAt = true, true, now
        -- which moment this proc's hits are timed from, for the swing's own hit (SwingFor)
        if from == "swing" then of.hitsFromSwing = (of.hitsFromSwing or 0) + 1
        elseif from == "lines" then of.hitsFromLines = (of.hitsFromLines or 0) + 1 end
        -- "Windfury!" once per proc, at its first attack taken as yours: the moment the proc is
        -- certain. A proc whose attacks all miss gets none (precision over recall). Keyed by the
        -- proc's lines' moment, not by the swing or cast: one proc's two attacks can be taken for
        -- two of them.
        if not (SWING_QUICK.windfuryAt and math.abs(xm.t - SWING_QUICK.windfuryAt) <= SAME_FRAME) then
            SWING_QUICK.windfuryAt = xm.t
            if FFT.OnWindfury then FFT:OnWindfury() end
        end
        FFT.Recolor(hit, false) -- (1.31.19) Windfury's attacks: the physical color
        FFT.SetIcon(hit, FFT.WF_WEAPON) -- (1.31.63) a slot after its proc's line: the enchant's (FFT.WF_WEAPON)
        return ShowHit(plate, hit, ("your extra attack (Windfury), its line %.2fs before%s"):format(now - xm.t,
            from == "swing" and (", %.2fs after your %s"):format(now - of.t, of.name or "swing") or ""))
    end
    if hit.school == 1 and not OwnMissLineNow(hit, now) then
        local sw, d, late, stretch = SwingFor(now, plate, true, hit.miss == true, hit)
        if sw then return AddSwingCandidate(sw, plate, hit, now, d, late, stretch) end
        SWING_QUICK.Sight(plate, hit, now)
    end
    ClogMatch(plate, hit, now)
end

local function MatchByOwnActions(plate, hit, now, isTarget)
    -- A miss's school says nothing about which spell missed: the game reports a spell's miss
    -- as school 1 (seen in game: a Flame Shock that missed came as MISS school 1, and no
    -- ticks followed). So misses skip the school check and teach no school.
    local school = (not hit.miss) and hit.school or nil
    -- every hit of a cast's moment on its mob counts toward learning its school, claimed or not
    if school then
        for _, other in ipairs(ownCasts) do
            if math.abs(now - other.t) <= SAME_MOMENT then NoteMoment(other, plate, school) end
        end
    end
    local c = SameMomentCast(now, school, plate)
    if c then
        c.landed = true
        c.claimed = c.claimed or {}
        c.claimed[plate] = true
        FFT.SetIcon(hit, c.spell, c.name)
        return ShowHit(plate, hit, "your " .. c.name)
    end
    if hit.school == 1 then
        local sw, d, late = SwingFor(now, plate)
        if sw then return AddSwingCandidate(sw, plate, hit, now, d, late) end
    end
    MatchRest(plate, hit, now)
end

local function CheckOwnActions(plate, hit, now, isTarget)
    C_Timer.After(0, function()
        if plate:IsShown() then MatchByOwnActions(plate, hit, now, isTarget) end
    end)
end
FFT.CheckOwnActions = CheckOwnActions

------------------------------------------------------------------------
-- Turning UNIT_COMBAT into text
------------------------------------------------------------------------
local function BuildHit(action, flag, amount, school)
    action, flag = Plain(action), Plain(flag)
    if not action then return nil end

    if action == "WOUND" then
        -- (1.33.0) ABSORB: all of it absorbed, the amount a hidden 0 (a partly absorbed hit has no flag:
        -- the author's 2026-12-26 battleground log with the game's file). Its line is a miss line.
        if Plain(amount) == 0 or flag == "ABSORB" then
            return {text = flag and _G[flag] or MISS, color = Color("colorMiss"), miss = true, school = Plain(school)}
        end
        local swing = Plain(school) == 1 and GetTime() - lastCast > SAME_MOMENT
        return {
            amount = amount,
            school = Plain(school),
            text = FormatAmount(amount),
            color = (swing and db.schoolColors) and Color("colorAuto") or SchoolColor(school),
            crit = (flag == "CRITICAL" or flag == "CRUSHING"),
            glancing = (flag == "GLANCING"),
            blocked = (flag == "BLOCK_REDUCED"),
        }
    elseif MISS_ACTIONS[action] then
        return {text = _G[action] or action, color = Color("colorMiss"), miss = true, school = Plain(school),
            attack = action == "PARRY" or action == "DODGE" or action == "MISS" or action == "BLOCK"} -- (1.32.3) FFT.IconFor
    end
    return nil -- heals, power gains etc. aren't shown
end

function FFT:OnUnitCombat(unit, action, flag, amount, school)
    if not db.enabled then return end
    if Plain(action) == "HEAL" then return self:OnHeal(unit, flag, amount) end
    if unit == "player" then
        -- (1.22.0) ENERGIZE: power you gain; Blizzard's CombatFeedback.lua draws it (amount, CRITICAL)
        if Plain(action) == "ENERGIZE" then return self:OnPowerGain(flag, amount) end
        FFT.attackedAt = GetTime() -- (1.33.1) a shield spike strikes back then (Classes.lua)
        return self:OnIncoming(action, flag, amount, school)
    end
    if unit == "pet" then return self:OnIncoming(action, flag, amount, school, true) end -- (1.31.66)
    if IsSecret(unit) then return end
    local plate
    if unit == "target" then
        -- (1.30.0) only while your target has no nameplate: with one, the plate's report comes too
        if PlateOf("target") then return end
        plate = FFT.TargetPseudo()
        if plate then FFT.Adopt(plate) end -- (1.31.22) what you did at it while it had a nameplate
    elseif unit:find("^nameplate") then
        plate = PlateOf(unit)
    end
    if not plate then return end
    if Plain(UnitCanAttack("player", unit)) == false then return end

    local hit = BuildHit(action, flag, amount, school)
    if hit then hit.unit, hit.at = unit, GetTime() end -- for the log (Which)
    -- (1.31.42) was the event before this one, in this frame, a damage line of yours? Every hit on
    -- an enemy's nameplate ends that, a stranger's too (SWING_QUICK.NotAfterLine)
    local lineJust = FFT.lineJust
    FFT.lineJust = nil
    if hit and lineJust then hit.afterLine = math.abs(GetTime() - lineJust) <= SAME_FRAME end
    -- (1.28.8) `if logging` here and at the other lines every stranger's hit reaches: Log returns at
    -- once when not recording, but its arguments (four S() calls) were worked out first, per hit
    if logging then Log("%s %s %s %s school %s", unit, S(action), S(flag), S(amount), S(school)) end
    if not hit then return end

    local isTarget = (plate == FFT.TargetPlate())
    if db.scope == "all" then return ShowHit(plate, hit, "all enemies") end
    hit.other = not isTarget -- (1.33.1) for "Current target only" (FFT.NotDrawn)

    local now = GetTime()
    -- The game's Combat Log, when it can tell your actions, decides (see "Combat Log mode")
    if self:ClogActive() then return ClogHit(plate, hit, now) end
    self:FallbackNotice()
    -- A miss raises no threat: it's yours if it was your swing or your spell
    if hit.miss then return CheckOwnActions(plate, hit, now, isTarget) end

    if FFT.threatStale then FFT.FreshThreat() end
    local st = PlateState(plate, unit)
    if MatchByThreat(plate, st, hit, now, isTarget) then return end

    -- Threat hidden: only your own swings and spells
    CheckOwnActions(plate, hit, now, isTarget)
end

function FFT:OnThreatUpdate(unit)
    if FFT.threatStale then FFT.FreshThreat() end
    -- Your threat read through "target" is a plain number where the nameplate's is hidden (the
    -- author's 2026-12-06 logs): 0.70 x your damage, updated about every 1.2 s, and not at all
    -- after a kill. No rule reads it: too late to decide a number, and in a tick with your own
    -- swing or cast it rises whoever else hit.
    if IsSecret(unit) or not unit:find("^nameplate") then return end
    local plate = PlateOf(unit)
    local st = plate and plates[plate]
    if not st or st.unit ~= unit then return end
    local rose, who = ThreatRose(st)
    if rose then
        Log("%s threat rose (%s) to %s / pet %s", unit, who, S(st.last), S(st.lastPet))
        OnRise(plate, st, GetTime(), who)
    elseif st.unreadable and #st.pending > 0 then
        HandOver(plate, st)
    end
end

function FFT.ShowInterrupted(plate)
    local at, o = FFT.DamagePlace(plate, {scale = db.interruptScale}) -- (1.30.0) or at the damage spot
    FFT:Show(at, INTERRUPTED or "Interrupted", Color("colorInterrupt"), false, o)
end

-- (1.33.0) The Unstoppable Force's proc, a 1 s stun: a cast of yours (UNIT_SPELLCAST_SUCCEEDED for
-- "player"), so never another player's. The author's three battlegrounds of 2026-12-26 with the game's
-- file: 12 such casts for the author's 12 stuns, each on the plate of the one stunned, and none for the 46
-- other players' stuns there. By the spell's ID, not its name: other stuns are named "Stun" too
-- (20170, 429147). So the weapon itself needn't be looked at.
FFT.STUN_PROC = 23454
function FFT.OnStunProc(plate)
    local on = db.showStunProc and plate ~= nil
    Log("stun proc (text %s)", on and "shown" or "off")
    if not on then return end
    local at, o = FFT.DamagePlace(plate, {scale = db.interruptScale})
    FFT:Show(at, "BONK!", Color("colorAlert"), false, o)
end

-- A mob's cast was interrupted. The game hides who did it (interruptedBy is secret for
-- mobs), so it's yours if you finished a cast just now and the mob is your target or
-- one you just hit.
function FFT:OnInterrupted(unit)
    if not (db.enabled and db.showInterrupts) then return end
    if IsSecret(unit) or not unit:find("^nameplate") then return end
    local plate = PlateOf(unit)
    if not plate then return end
    -- your own totem's plate gets "interrupted" too (seen in game, 1.13.2 probe log): only mobs
    if Plain(UnitCanAttack("player", unit)) == false then return end
    local now = GetTime()
    local st = plates[plate]
    -- 1.16.0: with the Combat Log in use, it's yours when an interrupt line of yours came with it.
    -- Seen in the logs (2026-11-06, e.g. 339035.520, 339055.014): your Earth Shock's interrupt
    -- line (1.00 0.45 0.10) came in the same moment as the mob's UNIT_SPELLCAST_INTERRUPTED, logged
    -- just after it, so this waits CLOG_WINDOW before deciding.
    if self:ClogActive() and self:ClogKindsKnown() then return FFT.DecideStop(unit, plate, "cast", 0) end
    local mine = now - lastCast <= INTERRUPT_WINDOW
        and (plate == FFT.TargetPlate() or (st and st.lastMine and now - st.lastMine <= 1))
    Log("%s interrupted, your last cast %.2fs ago: %s", unit, now - lastCast, mine and "yours" or "not yours")
    if mine then FFT.ShowInterrupted(plate) end
end

-- (1.33.0) An interrupted channel (Mind Flay) sends UNIT_SPELLCAST_CHANNEL_STOP, never _INTERRUPTED; so
-- does one that ran out, then with no interruptedBy (Blizzard's CastingBarFrame.lua: complete =
-- interruptedBy == nil). In the author's 2026-12-26 battleground log 3 of 3 interrupted Mind Flays
-- brought an interrupt line and no text. Who did it may be hidden, so only that line says it's yours:
-- without the Combat Log nothing is shown. Decided just after OnInterrupted, whose cast takes the line
-- first; with several ending in that moment, only the one on the mob your cast was at ((1.33.1) casts
-- too: a groupmate's interrupt up to 0.06 s before yours took your line).
FFT.stops = {} -- casts and channels cut short in the last second: {t, plate, what}
function FFT.DecideStop(unit, plate, what, wait)
    local now, st, stops = GetTime(), plates[plate], FFT.stops
    while stops[1] and now - stops[1].t > 1 do table.remove(stops, 1) end
    stops[#stops + 1] = {t = now, plate = plate, what = what}
    C_Timer.After(CLOG_WINDOW + wait, function()
        local function CastAt(where)
            for _, c in ipairs(ownCasts) do
                if c.plate == where and math.abs(c.t - now) <= CLOG_WINDOW then return true end
            end
            return false
        end
        local others, atIt = false, CastAt(plate)
        for _, x in ipairs(stops) do
            if x.plate ~= plate and math.abs(x.t - now) <= CLOG_WINDOW and (x.what == what or CastAt(x.plate)) then others = true end
        end
        if others and not atIt then return Log("%s's %s stopped, another's too: can't tell which", unit, what) end
        local d = FFT:ClogTakeInterruptLine(now)
        if not d then return Log("%s's %s stopped: not yours (no interrupt line of yours)", unit, what) end
        Log("%s's %s interrupted: yours (Combat Log line, %+.3fs)", unit, what, d)
        if plates[plate] == st and plate:IsShown() then FFT.ShowInterrupted(plate) end
    end)
end
function FFT:OnChannelStop(unit, interruptedBy)
    if not (db.enabled and db.showInterrupts) then return end
    if IsSecret(unit) or type(unit) ~= "string" or not unit:find("^nameplate") then return end
    if not IsSecret(interruptedBy) and interruptedBy == nil then return end -- it ran out
    if not (self:ClogActive() and self:ClogKindsKnown()) then return end
    local plate = PlateOf(unit)
    if not plate or Plain(UnitCanAttack("player", unit)) == false then return end
    FFT.DecideStop(unit, plate, "channel", 0.02)
end

------------------------------------------------------------------------
-- Test, status, debug
------------------------------------------------------------------------
-- (1.30.0) a few numbers at the damage spot (Spots.lua), whichever placement is chosen
function FFT:TestDamageSpot()
    local samples = {{"1234", 1, false}, {"2468", 4, true}, {"512", 8, false}}
    for i, s in ipairs(samples) do
        C_Timer.After((i - 1) * 0.25, function()
            local x, y = FFT:SpotAnchor("damage")
            FFT:Show(nil, s[1], SchoolColor(s[2]), s[3], {anchorX = x, anchorY = y, key = "damage"})
        end)
    end
end

function FFT:Test()
    local plate = FFT.TargetPlate()
    local samples = {
        {"1234", 1, false}, {"2468", 4, true}, {"512", 16, false}, {"310", "auto", false},
        {"777", 32, false}, {"15.2K", 64, true}, {"321", 8, false}, {"999", 2, false},
    }
    for i, s in ipairs(samples) do
        C_Timer.After((i - 1) * 0.25, function()
            local color
            if s[2] == "auto" then
                color = db.schoolColors and Color("colorAuto") or WHITE
            else
                color = SchoolColor(s[2])
            end
            -- the auto attack sample is a glancing one, so its size shows
            -- (1.30.0) at the damage spot when that's chosen, or your target has no nameplate
            local at, opts = FFT.DamagePlace(plate, s[2] == "auto" and HitOpts({glancing = true}) or nil)
            FFT:Show(at, s[1], color, s[3], opts)
        end)
    end
    if db.showMisses then
        C_Timer.After(#samples * 0.25, function()
            local at, opts = FFT.DamagePlace(plate)
            FFT:Show(at, DODGE, Color("colorMiss"), false, opts)
        end)
    end
    if db.showStunProc and plate then C_Timer.After((#samples + 1) * 0.25, function() FFT.OnStunProc(plate) end) end
    if db.showHeals and FFT.TestHeals then FFT:TestHeals() end
    if db.showIncoming and FFT.TestIncoming then FFT:TestIncoming() end
    if db.showAlerts and FFT.TestAlerts then FFT:TestAlerts() end
    if db.showPower and FFT.TestPower then FFT:TestPower() end
    if db.showLoot and FFT.TestLoot then FFT:TestLoot() end
    if (db.showGameProcs or db.showStormstrikeReset) and FFT.TestProcs then FFT:TestProcs() end -- (1.31.0)
    if FFT.TestNotices then FFT:TestNotices() end -- (1.31.0)
end

local RESTRICTIONS = {"Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map"}

function FFT:Status()
    Print(("version %s, enabled: %s, show numbers on: %s, in group: %s"):format(
        FFT.Meta("Version") or "?", tostring(db.enabled), db.scope, tostring(IsInGroup())))
    Print("Combat Log: " .. self:ClogStatus())
    -- your totems' hits can only be matched when their nameplates exist (see OnMinionCast)
    local totemPlates = C_CVar.GetCVar("nameplateShowFriendlyPlayerTotems")
    if self:ClogActive() then
        Print("totem nameplates: " .. tostring(totemPlates) .. " (not needed while the Combat Log is in use)")
    else
        Print("totem nameplates: " .. (totemPlates == "1" and "on (your totems' hits can be matched)" or
            "off, so your totems' hits are left out. To match them: /console nameplateShowFriendlyPlayerTotems 1"))
    end
    if UnitExists("target") then
        local threat = MyThreat("target")
        Print("your threat on target: " .. (threat and tostring(threat) or "hidden (using the fallback)"))
    end
    if C_RestrictedActions and Enum.AddOnRestrictionType then
        local on = {}
        for _, name in ipairs(RESTRICTIONS) do
            local v = Enum.AddOnRestrictionType[name]
            if v and Plain(C_RestrictedActions.IsAddOnRestrictionActive(v)) then on[#on + 1] = name end
        end
        Print("addon restrictions active: " .. (#on > 0 and table.concat(on, ", ") or "none"))
    end
    -- (1.31.43) what the game says it hides right now, and which power types it never hides
    Print("fonts for other alphabets: " .. FFT.FontsStatus()) -- (1.31.46)
    Print("the game says " .. FFT.Probe.Hidden())
    Print("power types hidden: " .. FFT.Probe.PowerTypes())
    if db.showPower then
        Print("resource gains: " .. (FFT.PowerFeedText and FFT:PowerFeedText() or "?"))
    end
    if FFT.FeedWanted() then Print("combat text feed: " .. self:CombatTextState()) end
end

-- (1.31.68) What was learned before a recording starts, in it: the DoT and heal tick periods, and
-- where you are (heal ticks' window). A recording begun with /fft debug mid-session lacked the
-- lines logged when they were learned (the author's 2026-12-11 19:50 druid log: Moonfire and
-- Rejuvenation named from its first ticks, no "learned" or "instance:" line in it).
function FFT:LogLearnedState()
    local parts = {}
    for name, d in pairs(db and FFT.learned.dotPeriods or {}) do
        if type(d) == "table" and d.period then
            parts[#parts + 1] = ("%s %.1f s x%s%s"):format(name, d.period, tostring(d.ticks), d.exact and "" or " (not exact)")
        end
    end
    table.sort(parts)
    Log("  DoT periods learned: %s", #parts > 0 and table.concat(parts, ", ") or "none")
    if FFT.LogHealState then FFT.LogHealState() end
end

function FFT:ToggleDebug()
    logging = not logging
    if logging then
        wipe(log)
        StartSavedLog("recording started")
        FFT.Probe.Fixed() -- (1.31.43)
        self:LogLearnedState()
        Log("combat text: %s", self:CombatTextState())
        self:LogCombatTextCVars()
        Print("recording. Fight a bit, then /fft copy, or /reload to save it to the SavedVariables file.")
    else
        if ForeverFloatingTextLog then ForeverFloatingTextLog.recording = false end
        Print("recording stopped. /reload saves it to the SavedVariables file; /fft clearlog empties it.")
    end
    self:Listen() -- (1.31.44) the log-only listeners, only while recording
end

function FFT:ClearLog()
    ForeverFloatingTextLog = {lines = {}, recording = logging, learned = logging and FFT.learned or nil}
    Print("saved log emptied.")
end

-- After a /reload, carry on recording if it was on
function FFT:ResumeLog()
    if ForeverFloatingTextLog and ForeverFloatingTextLog.recording then
        logging = true
        StartSavedLog("recording resumed after reload")
        FFT.Probe.Fixed() -- (1.31.43)
        self:LogLearnedState()
        Print("still recording (/fft debug stops it).")
    end
end

-- (1.31.17) A recording that was stopped stays in the saved variables until /fft clearlog: the game
-- loads it at every login and writes it at every logout (60,000 lines are several MB), the
-- addon's largest use of memory by far. Said once at login while one is kept and none is running.
function FFT:SavedLogReminder()
    C_Timer.After(7, function()
        local lines = ForeverFloatingTextLog and ForeverFloatingTextLog.lines
        if logging or type(lines) ~= "table" or #lines == 0 then return end
        Print(("a debug recording of %d lines is still saved, and loaded at every login. "
            .. "/fft clearlog empties it."):format(#lines))
    end)
end

function FFT:CopyLog()
    if not ns.ShowCopyWindow then return end
    ns.ShowCopyWindow(#log > 0 and table.concat(log, "\n") or "Nothing recorded. Type /fft debug first.")
end

------------------------------------------------------------------------
-- Combat Log state, for the log and /fft clog (the matching itself is "Combat Log mode")
------------------------------------------------------------------------
local function Try(f, ...) -- first return of f as text; "error" if it can't be called
    local ok, v = pcall(f, ...)
    if not ok then return "error" end
    return S(v)
end

local function ClogState()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and Try(C_AddOns.IsAddOnLoaded, "Blizzard_CombatLog") or "?"
    local enabled = C_CombatLog and Try(C_CombatLog.AreFilteredEventsEnabled) or "?"
    local restricted = C_CombatLog and Try(C_CombatLog.IsCombatLogRestricted) or "?"
    local frame = _G.ChatFrame2
    local shown = frame and Try(frame.IsShown, frame) or "no frame"
    return ("Blizzard_CombatLog loaded %s, messages on %s, restricted %s, Combat Log window shown %s, "
        .. "replayed old lines skipped %d"):format(loaded, enabled, restricted, shown, clog.replayed or 0)
end

function FFT:ClogStateText() return ClogState() end

-- /fft clog: check the Combat Log again, turn its messages on, and say how it stands
function FFT:ClogEnable()
    self:ClogStart()
    Print("Combat Log: " .. self:ClogStatus())
    Print("  " .. ClogState())
    Log("/fft clog: %s; %s", self:ClogStatus(), ClogState())
end

------------------------------------------------------------------------
-- Listeners only while wanted (1.31.44)
------------------------------------------------------------------------
-- A frame hears these events only while what they're for is on. Before, every listener stayed
-- registered all session and its handler returned at its first line: a call per loot, chat and
-- crowd control message, and per change of your buffs for the log-only probe. Each entry of
-- `events` is an event's name, or {name, unit} for one unit's. wanted(db) is asked again by
-- FFT:Listen() at load and whenever a setting or the recording changes (the options' checkboxes,
-- /fft on, /fft off, /fft debug). They are registered here at once, as the frames did when their
-- files loaded, so the order frames hear a shared event in is as before until something is
-- turned on again.
FFT.listeners = {}
function FFT.ListenWhile(frame, events, wanted)
    local l = {frame = frame, events = events, wanted = wanted}
    FFT.listeners[#FFT.listeners + 1] = l
    FFT.ListenTo(l, true)
end
function FFT.ListenTo(l, on)
    l.on = on
    for _, e in ipairs(l.events) do
        local name, unit = e, nil
        if type(e) == "table" then name, unit = e[1], e[2] end
        if not on then l.frame:UnregisterEvent(name)
        elseif unit then l.frame:RegisterUnitEvent(name, unit)
        else l.frame:RegisterEvent(name) end
    end
end
function FFT:Listen()
    if not db then return end
    for _, l in ipairs(self.listeners) do
        local on = l.wanted(db) and true or false
        if on ~= l.on then FFT.ListenTo(l, on) end
    end
    if FFT.EndRowsOff then FFT.EndRowsOff() end -- (1.33.1) procs kept on screen by what is now off
    local was = FFT.wasEnabled
    FFT.wasEnabled = db.enabled and true or false
    if was ~= nil and was ~= FFT.wasEnabled then FFT:ClogStart() end -- (1.33.1) the Combat Log is used only while on
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("UNIT_COMBAT")
events:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("COMBAT_LOG_MESSAGE")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
events:RegisterEvent("PLAYER_SWING")
events:RegisterEvent("PLAYER_TARGET_CHANGED") -- (1.30.0) FFT.TargetPseudo
-- (1.24.0) resource gains on you, periodic ones too (Mana Spring Totem): see ENERGY_CVARS
events:RegisterEvent("COMBAT_TEXT_UPDATE")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
-- (1.31.66) your channel (Volley, Mind Flay): its hits' icon (FFT.OnChannel)
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")

-- Your minions' casts come for their own units (nameplateN, pet), so this listens to all units
local minionEvents = CreateFrame("Frame")
minionEvents:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
minionEvents:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP") -- (1.33.0) a mob's channel, perhaps interrupted
minionEvents:SetScript("OnEvent", function(_, event, unit, _, spellID, interruptedBy)
    if not (db and db.enabled) or IsSecret(unit) or unit == "player" then return end
    if event == "UNIT_SPELLCAST_CHANNEL_STOP" then return FFT:OnChannelStop(unit, interruptedBy) end
    FFT:OnMinionCast(unit, spellID)
end)

events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_COMBAT" then
        if db then FFT:OnUnitCombat(...) end
    elseif event == "COMBAT_TEXT_UPDATE" then
        if db and db.enabled and FFT.OnCombatText then FFT:OnCombatText(...) end
    elseif event == "UNIT_THREAT_LIST_UPDATE" then
        -- (1.31.44) not read while "Enable" is off; the readings kept are old then (FFT.FreshThreat)
        if db and db.enabled then FFT:OnThreatUpdate(...) elseif db then FFT.threatStale = true end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local unit = ...
        if db and not IsSecret(unit) then
            local plate = PlateOf(unit)
            if plate then plates[plate] = nil; PlateState(plate, unit); FFT.NewMob(plate, unit) end
            if plate and FFT.targetKey and FFT.IsTarget(unit) then FFT.Rekey(FFT.targetKey, plate) end -- (1.30.0)
            if plate then FFT.PlateCame(plate, unit) end -- (1.32.3)
            FFT:OnMinionPlateAdded(unit)
        end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local unit = ...
        if not IsSecret(unit) then FFT:OnMinionPlateRemoved(unit) end
        local plate = not IsSecret(unit) and PlateOf(unit)
        if plate and db and logging then -- (1.31.22) to learn why the handover below didn't happen (FFT.Adopt)
            local mine = false
            for _, sw in ipairs(swings) do if sw.plate == plate then mine = true end end
            if mine or FFT.IsTarget(unit) then
                Log("%s's nameplate goes: your target %s, a target key %s", unit, tostring(FFT.IsTarget(unit)),
                    tostring(FFT.TargetPseudo() ~= nil))
            end
        end
        if plate and db and FFT.IsTarget(unit) then FFT.Rekey(plate, FFT.TargetPseudo()) end -- (1.30.0)
        if plate then
            DetachPlate(plate)
            plates[plate] = nil
            FFT.goneGuid[plate] = FFT.plateGuid[plate]
            -- (1.31.70) its next mob starts anew; your swings keep it for their own (FFT.Adopt)
            for _, sw in ipairs(swings) do if sw.plate == plate then sw.sharedAt = FFT.sharedAt[plate] end end
            FFT.sharedAt[plate] = nil
            FFT:ForgetPlateDots(plate)
        end
    elseif event == "ADDON_LOADED" then
        if ... == ADDON then
            ForeverFloatingTextDB = ForeverFloatingTextDB or {}
            FFT.LoadLearned() -- (1.32.3)
            db = ForeverFloatingTextDB
            if db.scope == "fighting" then db.scope = "mine" end -- from 1.0
            db.groupMode = nil
            db.grayAutoAttacks = nil -- 1.6: auto attacks now simply have their own color
            -- 1.23.1: alerts got their own text; keep how they looked (nameplate text x alertScale)
            if db.alertScale ~= nil and db.alertSize == nil then
                local base = type(db.size) == "number" and db.size or FFT.DEFAULTS.size
                local scale = type(db.alertScale) == "number" and db.alertScale or 1.4
                db.alertSize = math.max(8, math.min(40, math.floor(base * scale + 0.5)))
                if type(db.font) == "string" then db.alertFont = db.font end
                if type(db.outline) == "string" then db.alertOutline = db.outline end
            end
            db.alertScale = nil
            -- (1.30.0) five spots became three: heals without a nameplate show with your damage, and
            -- the damage spot (new) starts where the heal spot was; resource gains show with alerts
            if db.damageX == nil and type(db.healFallbackX) == "number" and type(db.healFallbackY) == "number" then
                db.damageX, db.damageY = db.healFallbackX, db.healFallbackY
            end
            for _, k in ipairs({"healFallbackX", "healFallbackY", "healFont", "healOutline", "healSize",
                "powerX", "powerY", "powerFont", "powerOutline", "powerSize"}) do db[k] = nil end
            for k, v in pairs(FFT.DEFAULTS) do
                if db[k] == nil then db[k] = v end
            end
            -- (1.30.4) the alerts spot still at the old default moves to the new one, once; a place
            -- the player chose (anything else, or 120 picked again later) stays
            if not db.alertsSpot2 then
                if db.alertsX == 0 and db.alertsY == 120 then db.alertsY = FFT.DEFAULTS.alertsY end
                db.alertsSpot2 = true
            end
            -- (1.31.0) the draft saved the buffs' green as the procs color: the new default, once
            if not db.procColors2 then
                if db.colorProc == "ff1aff1a" then db.colorProc = FFT.DEFAULTS.colorProc end
                db.procColors2 = true
            end
            -- (1.31.0) the new layout (the author's go, 2026-11-12): "Killing Blow!" off
            -- (the kill line doesn't say a mob from a player), once; turned on again, it stays
            if not db.layout2 then
                db.showKills = false
                db.layout2 = true
            end
            if not db.ccOff2 then -- (1.31.0) a draft saved crowd control on: off, once
                db.showCrowdControl = false
                db.ccOff2 = true
            end
            if not db.cooldownMin5 then -- (1.31.3) the old default 10 becomes the new one, once
                if db.cooldownMin == 10 then db.cooldownMin = FFT.DEFAULTS.cooldownMin end
                db.cooldownMin5 = true
            end
            for _, k in ipairs(FFT.LOCKED) do db[k] = FFT.DEFAULTS[k] end -- (1.23.0) not in the menu
            FFT.db = db
            if ns.CreateOptions then ns.CreateOptions(FFT) end
            FFT:ResumeLog()
            FFT:Listen() -- (1.31.44) only what the settings and the recording want is heard
        elseif ... == "Blizzard_CombatText" and db then
            -- (1.24.0) it loads when SELF_CVAR goes on; hide its text as the settings say
            FFT:ApplyBlizzardCombatTextFrame()
        end
    elseif event == "PLAYER_LOGIN" then
        if FFT.ApplyBlizzardText == FFT.NotLoaded or FFT.WriteOwnClogFilter == FFT.NotLoaded then
            C_Timer.After(6, function()
                Print("this version has new files, and the game loads new files only when it starts: "
                    .. "close the game and start it again (a /reload isn't enough). Until then the game's own "
                    .. "numbers aren't hidden and the Combat Log filter isn't kept up.")
            end)
        end
        FFT:ApplyBlizzardText()
        FFT:CleanLearned()
        FFT:TotemPlatesReminder()
        FFT:SavedLogReminder()
        FFT:SetupReminder()
        -- Blizzard_CombatLog (and its saved filters) may load a little after login
        FFT:ClogHook()
        FFT:ClogStart()
        C_Timer.After(5, function() FFT:ClogStart() end)
        if InCombatLockdown and InCombatLockdown() then FFT:ClogFight(true) end -- a /reload in a fight
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if db and db.enabled then FFT.OnChannel(event == "UNIT_SPELLCAST_CHANNEL_START", select(3, ...)) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- (1.31.44) with "Enable" off your casts, swings and the mobs' threat are no longer
        -- followed: before, all their work was done and only the number at its end not shown
        if db and db.enabled then
            lastCast = GetTime()
            FFT:NoteCastFinished()
            local _, castGUID, spellID = ...
            FFT.Probe.Spell(spellID) -- (1.31.43) log only
            FFT:OnOwnCast(spellID, castGUID)
            FFT:OnPlayerCast(castGUID, spellID)
        end
    elseif event == "PLAYER_SWING" then
        if db and db.enabled then
            local swingDuration, swingType = ...
            FFT:OnSwing(swingType, swingDuration)
        end
    elseif event == "UNIT_SPELLCAST_SENT" then
        if db and db.enabled then
            local _, target, castGUID = ...
            FFT:NoteCastSent(castGUID)
            FFT:OnCastSent(target, castGUID)
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        if db then FFT:OnInterrupted(...) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if FFT.blizzardPending then FFT:ApplyBlizzardText() end
        FFT:ClogFight(false)
        if db and FFT.OnCombatState then FFT:OnCombatState(false) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- (1.31.18) what was cast at the last target under its key goes with it: it stayed for good,
        -- a little more with every target that had no nameplate
        if FFT.targetKey then FFT:ForgetPlateDots(FFT.targetKey) end
        FFT.targetEpoch = FFT.targetEpoch + 1 -- (1.31.22) another target from here on (FFT.Adopt)
        FFT.targetKey = nil -- (1.30.0) a new key for the new target (FFT.TargetPseudo)
    elseif event == "PLAYER_REGEN_DISABLED" then
        if db and FFT.OnCombatState then FFT:OnCombatState(true) end
        if db and db.enabled then FFT.EnemyPlatesNotice() end
        -- a fight starts: make sure the Combat Log's messages are on (hiding its window turns them off)
        if db and db.enabled then
            FFT:ClogStart()
            FFT:ClogFight(true)
            -- why not, when not (the 20:05 log only said "not in use", with no line of yours at all)
            Log("fight starts; Combat Log: %s%s", FFT:ClogStatus(),
                FFT:ClogActive() and "" or ("; " .. FFT:ClogStateText()))
            -- (1.31.16) what the game gives for the main-hand weapon in a fight (SWING_QUICK.Weapon)
            if logging then Log("main-hand item: %s", tostring(SWING_QUICK.MainHand())) end
            FFT.Probe.Fight() -- (1.31.43) what the game says it hides here
            FFT.probe.lines = math.min(FFT.probe.lines, 3) -- (1.31.14) two more lines' text, each fight
        end
    elseif event == "COMBAT_LOG_MESSAGE" then
        if db and db.enabled then
            local text, r, g, b, order = ...
            FFT.Probe.Line(text)
            FFT:OnClogMessage(r, g, b, order)
        end
    elseif event == "PLAYER_LOGOUT" then
        -- also on /reload; the game saves Blizzard_CombatLog_Filters after this
        if db then
            pcall(FFT.WriteOwnClogFilter, FFT)
            pcall(FFT.RestoreBlizzardTextForLogout, FFT) -- (1.27.1) set again at the next login
        end
    end
end)

SLASH_FOREVERFLOATINGTEXT1 = "/fft"
SlashCmdList.FOREVERFLOATINGTEXT = function(msg)
    local rest = (msg or ""):match("^%s*%S+%s+(.-)%s*$") -- (1.31.0) a buff's name for /fft hide, as typed
    msg = (msg or ""):lower():match("^%s*(%S*)")
    if msg == "test" then
        FFT:Test()
    elseif msg == "status" then
        FFT:Status()
    elseif msg == "debug" then
        FFT:ToggleDebug()
    elseif msg == "reset" then
        FFT:ResetBlizzardCVars()
    elseif msg == "cvars" then
        FFT:ListCVars()
    elseif msg == "move" then
        FFT:ToggleAllMovers()
    elseif msg == "lock" then -- (1.31.0) every position box away at once
        FFT:LockAllMovers()
    elseif msg == "hide" or msg == "unhide" then -- (1.31.0) the buffs hide list (Alerts.lua)
        FFT:HideBuff(rest, msg == "hide")
    elseif msg == "clearlog" then
        FFT:ClearLog()
    elseif msg == "heals" then
        FFT:HealStatus()
    elseif msg == "spells" then -- (1.31.71)
        FFT:SpellStatus()
    elseif msg == "forget" then
        FFT:ForgetLearned()
    elseif msg == "copy" then
        FFT:CopyLog()
    elseif msg == "clog" then
        FFT:ClogEnable()
    elseif msg == "names" then -- (1.31.46)
        FFT:TestNames()
    elseif msg == "on" or msg == "off" then
        db.enabled = (msg == "on")
        FFT:ApplyBlizzardText()
        FFT:Listen()
        Print(db.enabled and "on" or "off")
    elseif msg == "help" then
        Print("/fft (options), /fft test, /fft status, /fft clog, /fft debug, /fft copy, /fft cvars, /fft reset, /fft heals, /fft spells, /fft forget, /fft names, /fft move, /fft lock, /fft hide <buff>, /fft unhide <buff>, /fft clearlog, /fft on, /fft off")
    elseif ns.OpenOptions then
        ns.OpenOptions()
    end
end
