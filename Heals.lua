-- Forever Floating Text heals: your heals, HoT ticks and Chain Heal jumps.
--
-- What the game gives (all confirmed in Forever's API docs):
--   UNIT_COMBAT(unit, "HEAL", flag, amount)  - a heal landed; no source, no spell.
--     Action and flag names as Blizzard's own CombatFeedback.lua uses them.
--   UNIT_SPELLCAST_SENT("player", target, castGUID, spellID) - who you cast on (by name).
--   UNIT_SPELLCAST_SUCCEEDED("player", castGUID, spellID)    - your cast finished.
--   C_Spell.IsSpellHelpful / C_Spell.GetSpellName.
--
-- Deciding which heals are yours, per moment (one frame of heal events):
--   1. Direct heal: within the match window after your helpful cast, landing on the unit
--      you cast on (or on anyone, for spells with no target). One cast, one moment;
--      every heal of that moment counts (Holy Nova, Prayer of Healing hit many at once).
--   2. Chain Heal jumps: in Classic it heals 3 targets in total, each jump 50% as effective
--      as the previous one (warcraft.wiki.gg, Chain Heal). So after its first heal, up to
--      2 later heals count, each on a different person and never bigger than the one before.
--      Chain Heal is recognised by name: the name of spell 1064 (Chain Heal rank 1,
--      wowclassicdb.com) as this client reports it, so every rank and language matches.
--   3. HoT ticks: on the beat of a spell Spells.lua lists (HEALS). Another's is learned while
--      you're solo: after you cast a helpful spell, heals on its target that arrive on a
--      steady beat, the same after several casts, are its ticks. Once learned (period and
--      tick count, saved per spell name), ticks on that beat count as yours, also in groups.

local ADDON, ns = ...
local FFT = ns.FFT
local IsSecret, Plain, Print, PlateOf, Log, S = ns.IsSecret, ns.Plain, ns.Print, ns.PlateOf, ns.Log, ns.S

local CHAIN_HEAL_ID = 1064
local CHAIN_JUMPS = 2        -- 3 targets in total
local CHAIN_WINDOW = 1.5     -- seconds after the first heal in which jumps may land
local BEAT_TOLERANCE = 0.25  -- seconds a tick may be off its beat
local AREA_TOLERANCE = 0.15  -- tighter for heals around you, which can land on anyone
local AMOUNT_TOLERANCE = 0.2 -- ticks of one cast heal about the same (+-20%)
local LEARN_TOLERANCE = 0.2  -- stricter, while learning
local OBSERVE_FOR = 120      -- seconds a solo cast on no one is watched for ticks (totems last long)
local OBSERVE_TARGETED = 30  -- seconds for a spell cast on someone (Rejuvenation 12s, Regrowth 21s)
local MIN_PERIOD = 0.5

local casts = {}        -- your recent helpful casts, newest last
local sentTargets = {}  -- castGUID -> target name from UNIT_SPELLCAST_SENT
local sentAt = {}       -- castGUID -> when, to forget casts that never finished
local sentCount = 0
local periodic = {}     -- running HoTs: key -> {name, guid, t0, period, ticks, area, used}
local observing = {}    -- spell name -> {t0, guid, times} while learning solo
local queue, queuedAt = {}, nil
local seenThisFrame = {} -- (1.26.2) token .. ":" .. amount -> how many such heals came this frame

local function db() return FFT.db end

------------------------------------------------------------------------
-- Names and units
------------------------------------------------------------------------
local chainHealName
local function ChainHealName()
    if chainHealName == nil then
        chainHealName = Plain(C_Spell.GetSpellName(CHAIN_HEAL_ID)) or false
    end
    return chainHealName or nil
end

local GROUP_TOKENS = {"player", "pet", "target", "focus", "mouseover"}
for i = 1, 4 do GROUP_TOKENS[#GROUP_TOKENS + 1] = "party" .. i end
for i = 1, 40 do GROUP_TOKENS[#GROUP_TOKENS + 1] = "raid" .. i end

-- The SENT event names the target; find that unit's GUID. nil if it can't be told.
-- Forever names have surnames: seen in game, the SENT target is "Name Surname" while UnitName
-- gives "Name". So a unit whose name is the SENT name's first word also matches, but only when
-- exactly one unit does.
local function GuidForName(target)
    target = Plain(target)
    if type(target) ~= "string" or target == "" then return nil end
    local first = target:match("^(%S+)%s")
    local byFirst, firstCount, seen = nil, 0, {}
    for _, token in ipairs(GROUP_TOKENS) do
        if Plain(UnitExists(token)) then
            local name, realm = UnitName(token)
            name, realm = Plain(name), Plain(realm)
            local guid = Plain(UnitGUID(token))
            if name and (name == target or (realm and realm ~= "" and name .. "-" .. realm == target)) then
                return guid
            end
            if name and first and name == first and guid and not seen[guid] then
                seen[guid] = true
                byFirst, firstCount = guid, firstCount + 1
            end
            if name and token == "player" then Log("  name check: you are \"%s\" (cast on \"%s\")", name, target) end
        end
    end
    if firstCount == 1 then return byFirst end
    return nil
end

local function PlayerGuid() return Plain(UnitGUID("player")) end

------------------------------------------------------------------------
-- Learning HoT periods (solo only)
------------------------------------------------------------------------
-- Shared with your DoTs (Core.lua): the period that puts the most ticks on whole beats
local function FindPeriod(times) return ns.FindPeriod(times, MIN_PERIOD, LEARN_TOLERANCE) end

local function Learned(name)
    local list = FFT.learned.learnedHots
    return list and list[name]
end

-- (1.33.1) How a spell of yours ticks: {period, ticks, area}, or nil. From Spells.lua first (its period
-- in healTickers, FFT.SeedSpell), then as learned; never for one that only heals at once (NO_TICK).
-- Before, only what was learned solo without the Combat Log counted, so Renew's ticks weren't shown.
local function HotInfo(name)
    if FFT.NoTick and FFT.NoTick(name) then return nil end
    local period = FFT.learned.healTickers and FFT.learned.healTickers[name]
    local ticks = FFT.HealTicks and FFT.HealTicks(name)
    if period and ticks then return {period = period, ticks = ticks, area = FFT.HealSpreads(name)} end
    return Learned(name) or period and {period = period, ticks = 5} or nil
end

local function RanOut(p, at) return at - p.t0 > p.period * (p.ticks + 0.5) end

local function StartPeriodic(name, guid, t0, info, area)
    -- (1.28.8) ones that ran out go here too: TickFor removed them, but it only runs without the
    -- Combat Log, so with it they stayed for the session and kept counting in HealScore
    for k, p in pairs(periodic) do
        if RanOut(p, t0) then periodic[k] = nil end
    end
    local key = name .. "@" .. (guid or "*")
    periodic[key] = {name = name, guid = guid, t0 = t0, period = info.period,
        ticks = info.ticks, area = area, used = {}, amount = nil}
end

-- (1.33.1) A rhythm is learned from three casts that show it, three of four of the last ten that had a
-- heal after them. Before, one was enough: a Healing Wave with two Healing Stream Totem ticks after it
-- saved "Healing Wave: a tick every 2 s".
local hotSeen = {} -- spell name -> its last casts watched: {period = found or nil}
local HOT_CASTS = 3
local function Agreed(name, period)
    local n = 0
    for _, v in ipairs(hotSeen[name]) do
        if v.period and math.abs(v.period - period) <= LEARN_TOLERANCE then n = n + 1 end
    end
    return n >= HOT_CASTS and n >= 0.75 * #hotSeen[name]
end

local function Observe(name, guid, at)
    local o = observing[name]
    if not o or at - o.t0 > (o.area and OBSERVE_FOR or OBSERVE_TARGETED) then return false end
    if o.guid ~= guid then return false end
    if not o.seen then
        hotSeen[name] = hotSeen[name] or {}
        o.seen = {}
        table.insert(hotSeen[name], o.seen)
        if #hotSeen[name] > 10 then table.remove(hotSeen[name], 1) end
    end
    o.times[#o.times + 1] = at - o.t0
    local found = FindPeriod(o.times)
    o.seen.period = found and found.period
    if not found or not Agreed(name, found.period) then return false end

    local list = FFT.learned.learnedHots or {}
    FFT.learned.learnedHots = list
    local old = list[name]
    if old and math.abs(old.period - found.period) <= LEARN_TOLERANCE then
        if found.ticks > old.ticks then old.ticks = found.ticks end
        old.period = (old.period + found.period) / 2
    else
        list[name] = {period = found.period, ticks = found.ticks, area = o.area}
        Print(("learned %s: a tick every %.1fs. /fft heals lists what's learned."):format(name, found.period))
    end
    Log("  learned %s period %.2f ticks %d (from %d ticks)", name, list[name].period, list[name].ticks, #o.times)
    -- the rest of this cast's ticks count from now on; it's still being watched, so its
    -- tick count isn't known yet
    local open = {period = list[name].period, ticks = math.floor(OBSERVE_FOR / list[name].period)}
    StartPeriodic(name, (not o.area) and guid or nil, o.t0, open, o.area)
    -- and this heal itself, if it's on the beat
    local age = at - o.t0
    local k = math.floor(age / found.period + 0.5)
    if k >= 1 and math.abs(age - k * found.period) <= LEARN_TOLERANCE then
        local p = periodic[name .. "@" .. (((not o.area) and guid) or "*")]
        p.used[k .. ":" .. guid] = true
        return true
    end
end

------------------------------------------------------------------------
-- Your casts
------------------------------------------------------------------------
-- target: the name, "" for a spell cast on no one; false here when the game hides it
function FFT:OnCastSent(target, castGUID)
    if IsSecret(castGUID) or castGUID == nil then return end
    -- casts that never finished: forgotten by age (a minute). (1.28.8) Before, all were wiped every
    -- 50 casts, a long cast's own among them between its SENT and its end (as Core's sentGUIDs once)
    local now = GetTime()
    sentCount = sentCount + 1
    if sentCount > 50 then
        sentCount = 0
        for guid, t in pairs(sentAt) do
            if now - t > 60 then sentAt[guid], sentTargets[guid] = nil, nil end
        end
    end
    sentAt[castGUID] = now
    if IsSecret(target) then
        sentTargets[castGUID] = false
    else
        sentTargets[castGUID] = target or false
    end
end

------------------------------------------------------------------------
-- (1.31.63) Spell icons on your heals (Core.lua FFT.SetIcon, FFT.DamageIcon), from 1.31.65 by
-- their own setting, healIcons (the Healing page), as asked 2026-12-09.
-- A heal line of yours (the filter's "heal" color) comes in its cast's own frame, Chain Heal's
-- jumps too: the one helpful cast of yours in that frame is its spell.
-- A tick's line ("hot") is a spell of yours cast on that unit when it lands on that spell's beat:
-- a whole number of its periods after the cast (HotBeat). The period is learned (FFT.learned.healTickers,
-- spell name -> seconds) from casts that were the only one on that unit in the last ICON_HOT_WINDOW s
-- that neither healed at once nor cured; a spell that does heal at once (Regrowth) has its period from
-- Spells.lua alone (1.31.70: its ticks never had an icon). Without the beat, ticks from something else took a
-- spell's icon: the author's 2026-11-27 healer log, Healing Stream Totem's ticks (from the totem,
-- every 2 s on the whole group) on someone his Cure Disease had found nothing to cure on took Cure
-- Disease's. There every tick of his own is "Riptide", 3.000 s apart from its cast.
-- (1.31.67) Learned by votes. Each cast votes once: for the shortest whole or half second P (1 s or
-- more) with tick lines on that unit P, 2P and 3P after it, none of those steps missed
-- (CastPeriod); a cast that shows none votes "none" when the next of its spell or ICON_HOT_WINDOW
-- ends it. A period with 3 votes and 75% of the spell's last HOT_VOTES learns (or replaces) it.
-- Why: a period from one or two casts was fooled. Any tick with another at twice its time (the old
-- rule) learned Riptide at 5.97 s outdoors (ticks off their beat by up to 0.115 s, the game's files:
-- its ticks at 6 and 12 s fitted where 3 and 6 didn't) and the old value was nudged by every tick
-- (Rejuvenation 3.014); the first two lines learned Riptide at 1.5 s in the healer replay, as the
-- totem ticks every unit every 2 s: a totem tick 1.5 s after the cast and Riptide's own at 3.0.
-- A totem in step with a cast (about 1 in 8) votes 2; a cure on a totem's unit votes "none" nearly
-- always; neither reaches 75%. A doubled period needs ticks at 6, 12 and 18 s: none.
------------------------------------------------------------------------
local ICON_HOT_WINDOW = 30 -- seconds after its cast a spell may still tick (Riptide 15 s, Regrowth 21 s)
local HOT_LEARN = 0.12     -- seconds a tick may be off its beat while learning (the open world's spread)
-- How far a tick may be off its beat. Inside an instance 0.035 (1.32.1; 0.02 before: the healer log's
-- Riptide within 0.01 of 3.000 s; a totem's tick 0.033 s after one took its icon at 0.05: there 5 of
-- 514 Riptide ticks had a totem tick on their unit 0.12 s before them, none 0.02 s before). The
-- author's 2026-12-15 raid: the game's file keeps Riptide within 0.02 s of its beat, but the frames of
-- its cast and of its tick's line add up to a frame each: 7 of 396 lines were 0.02-0.034 s off and had
-- no icon. A beat is a spell's only up to its last tick (Spells.lua HEAL_TICKS), and a tick in a
-- crowded moment still uses its beat up. In the open world 0.12 (the 2026-12-11 druid log:
-- Rejuvenation's ticks -0.079..+0.042 off, 3 of 16 got its icon at 0.02). Not known yet
-- (IsInInstance unread): the instance's.
local HOT_BEAT_INSTANCE, HOT_BEAT_WORLD = 0.035, 0.12
-- (1.32.1) A heal line a frame after its cast's (8-23 ms): 12 of 263 casts' first lines in the author's
-- 2026-12-15 raid, 9 of 186 in the 2026-12-12 dungeon; none later than 0.023 s.
local LINE_LATE = 0.035
-- (1.32.1) Your healing totem (Spells.lua HEAL_TOTEMS) from its cast until a cast that ends it:
-- {t, name, spell}. Its ticks heal your own party, every 2 s, at a moment that moves (no beat); the
-- longest-lived in the files ticked for 276 s.
local healTotem
local HEAL_TOTEM_LASTS = 300
local inInstance           -- the last readable IsInInstance(), nil until one is read
-- logged when it changes, and (always) when a recording starts
local function HotBeat(always)
    local v = IsInInstance and Plain((IsInInstance()))
    if type(v) == "boolean" and (v ~= inInstance or always) then
        inInstance = v
        Log("  instance: %s (heal ticks may be %.2f s off their beat)", tostring(v), v and HOT_BEAT_INSTANCE or HOT_BEAT_WORLD)
    elseif always then
        Log("  instance not readable now (heal ticks may be %.2f s off their beat)", inInstance == false and HOT_BEAT_WORLD or HOT_BEAT_INSTANCE)
    end
    if inInstance == false then return HOT_BEAT_WORLD end
    return HOT_BEAT_INSTANCE
end
-- (1.32.1) the beat (1 = one period after the cast) a spell's tick at off lands on within tol, only up
-- to its last tick when Spells.lua knows how many it has
local function SpellBeat(name, off, period, tol)
    local k = math.floor(off / period + 0.5)
    if k < 1 or math.abs(off - k * period) > tol then return nil end
    local most = FFT.HealTicks and FFT.HealTicks(name)
    if most and k > most then return nil end
    return k
end
-- (1.31.68) A recording begun with /fft debug mid-session missed the line logged at the first
-- read (the author's 2026-12-11 19:50 druid log: no "instance:" line, yet its ticks were named
-- within 0.12 s), and the heal periods learned before it.
function FFT.LogHealState()
    HotBeat(true)
    local parts = {}
    for name, p in pairs(FFT.learned and FFT.learned.healTickers or {}) do parts[#parts + 1] = ("%s %.1f s"):format(name, p) end
    table.sort(parts)
    Log("  heal tick periods learned: %s", #parts > 0 and table.concat(parts, ", ") or "none")
end
local iconCasts = {}       -- your helpful casts of the last ICON_HOT_WINDOW s, newest last
local dispelLines = {}     -- times of your dispel lines (Notices.lua): the cast in their frame cured
local HOT_VOTES = 10       -- each spell's last casts' votes kept (this session)
local healVotes = {}       -- spell name -> its last casts' periods, false for "none"
local function InFrame(a, b) return math.abs(a - b) <= 0.002 end -- one frame shares one GetTime()

-- a cast's vote; learns (or replaces) the spell's period once one has 3 votes and 75% of them
local function Vote(c, p)
    c.voted = true
    local list = healVotes[c.name] or {}
    healVotes[c.name] = list
    list[#list + 1] = p
    while #list > HOT_VOTES do table.remove(list, 1) end
    local count = {}
    for _, v in ipairs(list) do if v then count[v] = (count[v] or 0) + 1 end end
    local tickers = FFT.learned.healTickers or {}
    FFT.learned.healTickers = tickers
    for period, n in pairs(count) do
        if n >= 3 and n >= 0.75 * #list and tickers[c.name] ~= period then
            Log("  %s ticks every %.1fs: learned for its icon (%d of its last %d casts)%s", c.name, period, n,
                #list, tickers[c.name] and (", was " .. tickers[c.name]) or "")
            tickers[c.name] = period
        end
    end
end

-- a cast that tick lines were noted for and showed no period votes "none" when it's over
local function CastOver(c)
    if c.offs and not c.voted then Vote(c, false) end
end

function FFT.NoteIconCast(c, now)
    for _, old in ipairs(iconCasts) do
        if old.name == c.name and old.guid == c.guid then CastOver(old) end
    end
    iconCasts[#iconCasts + 1] = c
    while iconCasts[1] and now - iconCasts[1].t > ICON_HOT_WINDOW do CastOver(table.remove(iconCasts, 1)) end
end

function FFT.NoteDispelLine(t)
    dispelLines[#dispelLines + 1] = t
    while dispelLines[1] and t - dispelLines[1] > ICON_HOT_WINDOW do table.remove(dispelLines, 1) end
end

local function Cured(c)
    for _, t in ipairs(dispelLines) do if InFrame(t, c.t) then return true end end
    return false
end

-- the beat (1 = one period after the cast) a tick lands on, or nil
local function Beat(off, period, tol)
    local k = math.floor(off / period + 0.5)
    if k >= 1 and math.abs(off - k * period) <= tol then return k end
end

-- the shortest whole or half second P from 1 to 5 s with a tick line within HOT_LEARN of P, 2P and
-- 3P after the cast (offs), or nil
local function CastPeriod(offs)
    for p = 1, 5, 0.5 do
        local steps = 0
        for k = 1, 3 do
            for _, o in ipairs(offs) do
                if math.abs(o - k * p) <= HOT_LEARN then steps = steps + 1; break end
            end
            if steps < k then break end
        end
        if steps == 3 then return p end
    end
end

-- (1.32.1) Can this cast of yours have made a heal at once on h? Not a spell that never heals so
-- (Spells.lua NO_HEAL: Water Shield, Nature's Swiftness, totems, cures), and on its own target unless
-- it is Chain Heal (its jumps go anywhere) or its target is unknown. Before, any helpful cast in the
-- line's frame counted, so a Chain Heal ending with an instant Riptide (15 times in the author's
-- 2026-12-15 raid), a Water Shield (10) or Nature's Swiftness (2) left its heals with no icon.
local function CanHealHere(c, h)
    if FFT.NoHeal and FFT.NoHeal(c.name) then return false end
    return c.chain or not c.guid or c.guid == h.guid
end

-- (1.33.1) A heal of yours that always brings a line as it is cast (Spells.lua NO_TICK, Chain Heal): four
-- of them in a row with none, and the Combat Log's lines have stopped (Core.lua FFT:ClogActive). Before,
-- only swings and attacks counted, so a healer's heals were left out for as long as no line came.
local function BringsLine(c)
    return not c.triggered and (c.chain or FFT.NoTick ~= nil and FFT.NoTick(c.name)) or false
end

-- (1.32.1) Could one of your spells on this unit (or on an unknown one, or Wild Growth on anyone:
-- Spells.lua HEAL_SPREADS) tick on it now? Its newest cast with a tick period known and the tick near
-- its beat (HOT_LEARN, the open world's spread, and the heal line's window: at is the heal's, not its
-- line's), up to its last tick; or any such cast whose period
-- isn't known, that didn't heal at once and isn't one that never heals (Spells.lua NO_HEAL: there a
-- Water Shield on you or a Nature's Swiftness kept your totem's ticks from their icon for 30 s).
-- (1.32.2) Near its beat inside an instance is HotBeat()'s 0.035 s, not the open world's 0.12: the
-- game's files keep Riptide within 0.02 s there. Of the casts whose period isn't known, not one cast
-- on no one (a Drink, Food, a mana biscuit: they work on you alone) unless the tick is on you, and not
-- one the game cast itself (no UNIT_SPELLCAST_SENT: the author's 2026-12-15 raid, "(DNT) Bounce"
-- every few seconds, none of it in the game's file). And never a heal that only ever heals at once
-- (Spells.lua NO_TICK), its own line told or not: a Lesser Healing Wave in a crowd counted as "period
-- not known" for 30 s. Replayed, the author's three healer recordings against the game's files:
-- totem ticks with their icon 2,349 -> 2,861 of about 2,930, none wrong; in the raid 11 fewer heals
-- not his shown (42 -> 31) and 7 more of his.
-- (1.32.2) And a cast in the tick's own frame or just before it, of any spell that ticks: Riptide
-- ticks at its cast from 2026-12-16 (Spells.lua TICK_AT_CAST), and its cast was left out (only casts
-- before the line counted), so 27 of those ticks were shown with the totem's icon in the author's
-- dungeon that day.
-- (1.33.1) A cast with a hidden target (c.hidden, OnPlayerCast) was on no one or on a pet: it works on
-- you or a pet, never on another player. Before, it could tick on anyone (the game never sends "" for
-- no one, only a hidden target), so each Demonic Rune, trinket or Drink kept your totem's ticks on the
-- whole party from their icon for 30 s: most of the 62 of 321 with none in the author's 2026-12-27 raid.
local function CanReach(c, guid)
    if c.guid ~= nil then return c.guid == guid end
    if not c.hidden then return true end
    return guid == PlayerGuid() or not (guid and guid:find("^Player%-"))
end
-- (1.33.1) A second value: whether it is on a beat known for one of them (HealScore)
local function CouldTick(guid, at)
    local tickers = FFT.learned.healTickers or {}
    local seen, unknown = {}, false
    for i = #iconCasts, 1, -1 do
        local c = iconCasts[i]
        if (CanReach(c, guid) or (FFT.HealSpreads and FFT.HealSpreads(c.name))) and c.t <= at
            and at - c.t <= ICON_HOT_WINDOW and not seen[c.name] and not Cured(c)
            and not (FFT.HealTotem and FFT.HealTotem(c.name)) and not (FFT.NoTick and FFT.NoTick(c.name)) then
            seen[c.name] = true
            local p = tickers[c.name]
            if p then
                local tol = HotBeat() + (FFT.CLOG_WINDOW or 0.06)
                if at - c.t <= tol or SpellBeat(c.name, at - c.t, p, tol) then return true, true end
            elseif not c.direct and not c.chain and not (FFT.NoHeal and FFT.NoHeal(c.name))
                and not c.triggered and (not c.area or guid == PlayerGuid()) then
                unknown = true
            end
        end
    end
    return unknown, false
end

local function HealIcon(h, lineAt, kind)
    -- two heals on one unit in one moment: either may have taken either line (none such among the
    -- healer log's; its wrong ones came a frame or two apart: HOT_BEAT, one tick per beat)
    -- (1.31.67) a tick line in such a moment still shows a tick then: learning counts it
    if h.crowded and kind ~= "hot" then return end
    if kind ~= "hot" then
        local found, n = nil, 0
        for _, c in ipairs(iconCasts) do
            if InFrame(c.t, lineAt) and CanHealHere(c, h) then found, n = c, n + 1 end
        end
        -- (1.32.1) none in the line's own frame: the line a frame late (LINE_LATE), from a cast that
        -- hasn't had all its lines yet (Chain Heal three, the others one)
        if n == 0 then
            for _, c in ipairs(iconCasts) do
                local dt = lineAt - c.t
                if dt > 0.002 and dt <= LINE_LATE and (c.lines or 0) < (c.chain and 3 or 1) and CanHealHere(c, h) then
                    found, n = c, n + 1
                end
            end
        end
        if n == 1 then
            found.direct = true
            found.lines = (found.lines or 0) + 1
            FFT.SetIcon(h, found.spell, found.name)
        end
        return
    end
    if not h.guid then return end
    local tickers = FFT.learned.healTickers or {}
    FFT.learned.healTickers = tickers
    -- the newest cast of each spell on this unit; (1.32.2) not one that only heals at once (NO_TICK):
    -- one whose line wasn't told in a crowd voted for a period as if it ticked; (1.32.2) a cast in the
    -- line's own frame too (TICK_AT_CAST, below)
    local newest, names = {}, 0
    for i = #iconCasts, 1, -1 do
        local c = iconCasts[i]
        if c.guid == h.guid and c.t <= lineAt and lineAt - c.t <= ICON_HOT_WINDOW
            and (not c.direct or tickers[c.name]) and not Cured(c) and not newest[c.name]
            and not (FFT.HealTotem and FFT.HealTotem(c.name)) and not (FFT.NoTick and FFT.NoTick(c.name)) then
            newest[c.name] = c
            names = names + 1
        end
    end
    -- learning: the only such spell on this unit notes the line for its cast's vote (also once
    -- learned, so a wrong period is replaced)
    local only = names == 1 and newest[next(newest)]
    if only and only.direct then only = nil end
    local off = only and lineAt - only.t
    if only and not only.voted and off <= 15 + HOT_LEARN then
        only.offs = only.offs or {}
        only.offs[#only.offs + 1] = off
        local p = CastPeriod(only.offs)
        if p then Vote(only, p) end
    end
    local fit, beat, dev, dev2
    local tol = HotBeat()
    for name, c in pairs(newest) do
        -- (1.32.2) beat 0: the tick in its cast's own frame, of a spell that has one (Spells.lua
        -- TICK_AT_CAST: Riptide from 2026-12-16, 49 of 49 casts that day, the line in the cast's frame)
        local k
        if tickers[name] and InFrame(c.t, lineAt) then
            k = FFT.TickAtCast and FFT.TickAtCast(name) and 0 or nil
        else
            k = tickers[name] and SpellBeat(name, lineAt - c.t, tickers[name], tol)
        end
        if k then
            local d = math.abs(lineAt - c.t - k * tickers[name])
            if not dev or d < dev then fit, beat, dev, dev2 = c, k, d, dev elseif not dev2 or d < dev2 then dev2 = d end
        end
    end
    -- (1.32.1) in a crowded moment the spell's tick still came: its beat is used up, so a totem's tick
    -- a frame or two later isn't taken for it
    -- (1.33.1) so is one with another heal on its unit where both your spell and your totem may have ticked
    local totemHere = healTotem and lineAt - healTotem.t <= HEAL_TOTEM_LASTS and h.party
    if h.crowded or (h.twice and fit and totemHere) then
        if fit and not (dev2 and dev2 - dev < 0.06) then fit.beats = fit.beats or {}; fit.beats[beat] = true end
        return
    end
    if not fit then
        -- (1.32.1) your healing totem's tick: on someone of your own party, while it is out, with
        -- nothing else of yours that could tick there (CouldTick). Its 2 s ticks don't keep a beat
        -- (Spells.lua HEAL_TOTEMS), so it is told by what it can't be. Before, none of its ticks had an
        -- icon: 695 of the 775 heals shown with none in the author's 2026-12-15 raid.
        if totemHere and not CouldTick(h.guid, lineAt) then FFT.SetIcon(h, healTotem.spell, healTotem.name) end
        return
    end
    -- two spells' beats: the clearly nearer one's (1.31.70: Regrowth and Rejuvenation cast 0.13 s
    -- apart, the author's 2026-12-12 log, 1710777.263), else either's
    if dev2 and dev2 - dev < 0.06 then return end
    -- one tick per beat: a second on it (a totem's, a frame or two from the spell's own) isn't its
    fit.beats = fit.beats or {}
    if fit.beats[beat] then return end
    fit.beats[beat] = true
    -- (1.31.67) the period is a whole or half second, so no tick nudges it any more (it was nudged
    -- by each one: the healer log learned Riptide at 3.01 s, 0.05 s off by its fifth tick)
    FFT.SetIcon(h, fit.spell, fit.name)
end

-- (1.32.0) Whether your cast at t put a heal over time's buff on you, or may have (target unknown):
-- for Insight (Procs.lua), whose buff is told by no other one being possible
function FFT.HotOnYou(name, t)
    local tickers = FFT.learned.healTickers
    if not (Learned(name) or tickers and tickers[name]) then return false end
    for _, c in ipairs(casts) do
        if c.name == name and InFrame(c.t, t) then return c.guid == nil or c.guid == PlayerGuid() end
    end
    return true
end

function FFT:OnPlayerCast(castGUID, spellID)
    spellID = Plain(spellID)
    if not spellID then return end
    -- (1.32.1) your healing totem, out or away; before the helpful check: the game calls totems'
    -- casts neither helpful nor harmful (the author's 2026-12-15 raid log)
    local totem = FFT.HealTotem and FFT.HealTotem(Plain(C_Spell.GetSpellName(spellID)))
    if totem == "heals" then healTotem = {t = GetTime(), name = Plain(C_Spell.GetSpellName(spellID)), spell = spellID}
    elseif totem == "ends" then healTotem = nil end
    if not Plain(C_Spell.IsSpellHelpful(spellID)) then return end
    local name = Plain(C_Spell.GetSpellName(spellID))
    if not name then return end
    FFT.SeedSpell(name) -- (1.31.70) its ticks' period, from Spells.lua
    local now = GetTime()

    local targetName = (not IsSecret(castGUID) and castGUID) and sentTargets[castGUID]
    if castGUID and not IsSecret(castGUID) then sentTargets[castGUID], sentAt[castGUID] = nil, nil end
    local guid = GuidForName(targetName)
    -- "" = cast on no one (totems, Prayer of Healing...): it heals around you.
    -- nil/false = target unknown: direct heals still count on anyone, ticks can't be followed.
    -- (1.33.1) false = SENT came with the target hidden (Blizzard's API docs: never nil, ConditionalSecret).
    -- In every recording that is a cast on no one (Drink, runes, trinkets, Water Shield: no target in the
    -- game's file) or on a pet; each heal cast at a player, over 1,700 of them, had its name.
    local area = (targetName == "")

    -- (1.32.2) triggered: no UNIT_SPELLCAST_SENT came for it (a cast the game made, not one you sent)
    local c = {t = now, name = name, guid = guid, area = area, hidden = targetName == false,
        triggered = targetName == nil, chain = (name == ChainHealName()), spell = spellID}
    casts[#casts + 1] = c
    while casts[1] and now - casts[1].t > 5 do table.remove(casts, 1) end
    FFT.NoteIconCast(c, now)
    if BringsLine(c) then FFT:NoteOwnAction() end
    Log("cast %s on %s (%s)%s", name, S(targetName), guid or "unknown unit", c.chain and " chain" or "")

    local info = HotInfo(name)
    if info and db().showHotTicks then
        if info.area or area then
            StartPeriodic(name, nil, now, info, true)
        elseif guid then
            StartPeriodic(name, guid, now, info, false)
        end
    end
    if not IsInGroup() and (Learned(name) or not info) and not (FFT.NoTick and FFT.NoTick(name)) then
        -- solo: watch for this spell's ticks (on you when it had no target or an unknown one)
        observing[name] = {t0 = now, guid = (not area and guid) or PlayerGuid(), area = area, times = {}}
        C_Timer.After(db().matchWindow + 0.1, function()
            if not c.usedAt and not IsInGroup() then FFT:NoteHealKind(name, "none") end
        end)
    end
end

-- Solo, count whether a spell's cast heals at once. A learned HoT whose casts never
-- heal at once (Renew, Rejuvenation) then can't claim someone else's heal right after it.
function FFT:NoteHealKind(name, kind)
    local kinds = FFT.learned.healKinds or {}
    FFT.learned.healKinds = kinds
    local k = kinds[name] or {direct = 0, none = 0}
    kinds[name] = k
    k[kind] = k[kind] + 1
end

local function HealsAtOnce(name)
    if FFT.NoHeal and FFT.NoHeal(name) then return false end -- (1.33.1) Renew, Thorns: Spells.lua
    local k = FFT.learned.healKinds and FFT.learned.healKinds[name]
    if not (Learned(name) and k) then return true end
    return k.direct > 0 or k.none < 3
end

------------------------------------------------------------------------
-- Which heals of a moment are yours
------------------------------------------------------------------------
local function DirectCast(list, at)
    for i = #casts, 1, -1 do
        local c = casts[i]
        local dt = at - c.t
        if dt >= 0 and dt <= db().matchWindow and not c.usedAt and HealsAtOnce(c.name) then
            for _, h in ipairs(list) do
                if CanReach(c, h.guid) then return c end
            end
        end
    end
end

local function ChainJump(h, at)
    for i = #casts, 1, -1 do
        local c = casts[i]
        if c.chain and c.usedAt and c.jumpsLeft and c.jumpsLeft > 0
            and at >= c.usedAt and at - c.usedAt <= CHAIN_WINDOW
            and h.guid and not c.chainUnits[h.guid] then
            local amount = Plain(h.amount)
            if amount == nil or c.chainLast == nil or amount <= c.chainLast then
                c.jumpsLeft = c.jumpsLeft - 1
                c.chainUnits[h.guid] = true
                c.chainLast = amount or c.chainLast
                return c
            end
        end
    end
end

local function TickFor(h, at)
    if not db().showHotTicks then return end
    for key, p in pairs(periodic) do
        local age = at - p.t0
        if RanOut(p, at) then
            periodic[key] = nil
        elseif p.area or (h.guid and h.guid == p.guid) then
            local k = math.floor(age / p.period + 0.5)
            local usedKey = k .. ":" .. (h.guid or h.unit)
            local tolerance = p.area and AREA_TOLERANCE or BEAT_TOLERANCE
            local amount = Plain(h.amount)
            -- ticks of one cast heal about the same; a much bigger or smaller heal isn't one
            local sameSize = not (amount and p.amount and p.amount > 0)
                or math.abs(amount - p.amount) <= AMOUNT_TOLERANCE * p.amount
            if k >= 1 and k <= p.ticks and math.abs(age - k * p.period) <= tolerance
                and not p.used[usedKey] and sameSize then
                p.used[usedKey] = true
                if amount and not p.amount then p.amount = amount end
                return p, k
            end
        end
    end
end

------------------------------------------------------------------------
-- Display
------------------------------------------------------------------------
-- (1.30.0) Heals without a nameplate show with your damage, at the "damage" spot (Spots.lua), in the
-- damage numbers' font: your heals and your damage in one place. Before,
-- a spot of their own ("heal", 1.21.1, with its own font); the author compacted five spots to three.
local function SpotOptions(fmt, args)
    local x, y = FFT:SpotAnchor("damage")
    return {fmt = fmt, args = args, anchorX = x, anchorY = y, key = "damage"}
end

local function ShowHeal(h)
    local crit = (h.flag == "CRITICAL")
    if crit then FFT:CritSound() end
    local amount = ns.FormatAmount(h.amount)
    local icon = FFT.DamageIcon(h, "healIcons") or "" -- (1.31.63) its spell's, when known (HealIcon)
    -- over the friendly nameplate, unless your numbers go to the scrolling area (Damage options)
    if h.plate and h.plate:IsShown() and FFT.db.damageWhere ~= "spot" then
        FFT:Show(h.plate, nil, FFT.Color("colorHeal"), crit, {fmt = icon .. "+%s", args = {amount}, tick = h.tick})
        return
    end
    local opts = SpotOptions()
    opts.tick = h.tick -- (1.33.0) a tick's crit doesn't stick (Core.lua, sticky crits)
    if h.nameUnit and h.nameUnit ~= "player" then
        opts.fmt, opts.args = icon .. "+%s %s", {amount, (UnitName(h.nameUnit))}
    else
        opts.fmt, opts.args = icon .. "+%s", {amount}
    end
    FFT:Show(nil, nil, FFT.Color("colorHeal"), crit, opts)
end

-- (1.32.1) The kinds of line this heal can't be: a heal-at-once line ("heal") once its unit has had as
-- many as your casts that could reach it (at least one); a tick line ("hot") on someone outside your own
-- party that none of your spells could be ticking on (your healing totem reaches only your party). In
-- the author's 2026-12-15 raid 24 heals were shown on someone yours wasn't on: a stranger's heal landing
-- with your Chain Heal's on one unit took a second of its lines (its jump on someone else was left
-- out), and tick lines of your totem went to raid members outside your party.
-- (1.33.1) With no such cast (a leech on two mobs, a proc, a judgement) a unit has as many as there are
-- lines none of your casts then can explain, when they are enough for every heal left in the moment.
-- Before, one: your second heal in a frame was shown as someone else's on you, or not at all.
local function Refuse(h, at)
    if not h.guid then return nil end
    local refuse
    if h.moment then
        local can, casting = 0, 0
        for _, c in ipairs(iconCasts) do
            if at - c.t >= -0.1 and at - c.t <= CHAIN_WINDOW then
                if CanHealHere(c, h) then can = can + 1 end
                if not (FFT.NoHeal and FFT.NoHeal(c.name)) then casting = casting + 1 end
            end
        end
        local most = math.max(1, can)
        if casting == 0 and FFT:ClogHealLines(at) >= h.moment.left then most = math.huge end
        if (h.moment[h.guid] or 0) >= most then refuse = {heal = true} end
    end
    if not h.party and not CouldTick(h.guid, at) then
        refuse = refuse or {}
        refuse.hot = true
    end
    return refuse
end

-- (1.32.1) Could this heal be a cast's heal at once and a tick of yours both, in a moment with lines of
-- both kinds? Then which line it took went by time alone, and its icon can't be told (as for two heals
-- on one unit: h.crowded). The author's 2026-12-15 raid: Chain Heal's three lines and the totem's two
-- 0.01 s later, five heals in the next frame; three of them could be either and got the wrong icon.
local function EitherKind(h, at)
    -- (1.33.1) two heals on this unit: either may have taken any line of the whole window
    local within = h.twice and FFT.CLOG_WINDOW or LINE_LATE
    if not h.guid or not FFT.ClogHealMixed or not FFT:ClogHealMixed(at, within) then return false end
    local direct = false
    for _, c in ipairs(iconCasts) do
        local dt = at - c.t
        if dt >= -0.002 and dt <= (FFT.CLOG_WINDOW or 0.06) and CanHealHere(c, h) then direct = true end
    end
    if not direct then return false end
    if h.party and healTotem and at - healTotem.t <= HEAL_TOTEM_LASTS then return true end
    return CouldTick(h.guid, at)
end

-- Combat Log mode (1.15.6): a heal is yours when a heal line of yours came with it, as for damage
-- (Core.lua, "Combat Log mode"). The Forever Floating Text filter sends one for each of your heals and
-- heal-over-time ticks (Healing Wave, First Aid, totems...), in their own colors. A heal with no line
-- yet gets one more look after the window.
local function ByCombatLog(h, at, final)
    -- (1.31.40) A heal on a unit you can attack is never yours: it takes no line. A mob's heal on
    -- itself in the frame of your Chain Heal took one of its three lines, showed over the mob as
    -- yours, and the jump on a groupmate was left out (the author's 2026-11-27 dungeon log,
    -- 517485.942, the game's file 14:53:57.030).
    if h.enemy then
        if ns.IsLogging() then Log("%s heal %s %s: not yours (a unit you can attack)", h.unit, S(h.amount), S(h.flag)) end
        return
    end
    local d, kind = FFT:ClogTakeHealLine(at, Refuse(h, at))
    if d and h.moment then h.moment.left = h.moment.left - 1 end
    if d then
        if kind == "heal" and h.moment then
            local key = h.guid or h.unit
            h.moment[key] = (h.moment[key] or 0) + 1
        end
        -- (1.33.1) h.crowded: which of your spells it was can't be told. Before, any two heals on one unit
        -- in a frame counted (h.twice), a stranger's with yours too, though your lines there were all of
        -- one spell. Replayed, 42 more icons in the author's 2026-12-15 and 2026-12-27 raids, none wrong.
        h.crowded = EitherKind(h, at)
        HealIcon(h, at + d, kind)
        h.tick = kind == "hot"
        if kind == "hot" and not db().showHotTicks then
            return Log("%s heal %s %s: yours, a tick (ticks are off)", h.unit, S(h.amount), S(h.flag))
        end
        if ns.IsLogging() then
            local overPlate = h.plate and h.plate:IsShown() and FFT.db.damageWhere ~= "spot"
            Log("%s heal %s %s: yours (Combat Log line, %+.3fs), %s%s", h.unit, S(h.amount), S(h.flag), d,
                overPlate and "over its nameplate" or ("at the damage spot, " .. (h.nameUnit or "no name")), FFT.IconNote(h))
        end
        return ShowHeal(h)
    end
    if not final then
        C_Timer.After(FFT.CLOG_WINDOW or 0.06, function() ByCombatLog(h, at, true) end)
        return
    end
    -- (1.28.8) every stranger's heal ends here: its S() calls only while recording
    if ns.IsLogging() then Log("%s heal %s %s: not yours (no Combat Log line of yours)", h.unit, S(h.amount), S(h.flag)) end
    if h.guid and h.guid == PlayerGuid() and FFT.ShowReceivedHeal then
        FFT:ShowReceivedHeal(h.amount, h.flag, at) -- (1.26.0) at: for the healer's name
    end
end

-- 3: you cast a spell that can heal at once at this unit in the last 3 s (a cast's heal lands as it
-- finishes); 2: a spell of yours has a tick on it now, by its beat; 1: one may tick on it; 0: none of
-- these, or the unit is unknown. (1.33.1) A moment with only tick lines of yours goes by the ticks alone
-- (hot). Before, any helpful cast there counted most (Thorns), so someone else's heal on that player took
-- the line of your Rejuvenation's tick on another; and which spells of yours tick wasn't known here.
local function HealScore(h, at, hot)
    if not h.guid then return 0 end
    for i = #casts, 1, -1 do
        local c = casts[i]
        if not hot and c.guid == h.guid and at - c.t >= -0.1 and at - c.t <= 3
            and not (FFT.NoHeal and FFT.NoHeal(c.name)) then return 3 end
    end
    local may, beat = CouldTick(h.guid, at)
    return beat and 2 or may and 1 or 0
end

local function Resolve()
    local at = queuedAt
    queuedAt = nil
    local list = queue
    queue = {}
    seenThisFrame = {}
    if not at then return end

    if FFT:ClogActive() then
        -- (1.17.0) when heals outnumber your heal lines in a moment, the first heal to arrive took
        -- the line, someone else's too. Now a heal on the one you just cast at goes first, then one
        -- on someone your heal-over-time is on, as damage hits choose by school and target.
        -- (1.31.40) Then someone of your group before a unit known only by its nameplate.
        local lines, ticks = FFT:ClogHealLines(at)
        for i, h in ipairs(list) do h.order, h.score = i, HealScore(h, at, lines == 0 and ticks > 0) end
        -- (1.31.63) two heals on one unit in this moment: which line is whose can't be told (HealIcon)
        local onUnit = {}
        for _, h in ipairs(list) do onUnit[h.guid or h.unit] = (onUnit[h.guid or h.unit] or 0) + 1 end
        local moment = {left = #list} -- (1.32.1) unit -> heal-at-once lines taken in this moment (Refuse); left: heals with no line yet
        for _, h in ipairs(list) do h.twice, h.moment = onUnit[h.guid or h.unit] > 1, moment end
        table.sort(list, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            if (a.group or false) ~= (b.group or false) then return a.group or false end
            return a.order < b.order
        end)
        for _, h in ipairs(list) do ByCombatLog(h, at, false) end
        return
    end

    -- (1.33.1) as for hits (Core.lua): said once, when a heal of your own comes this way
    if casts[1] and at - casts[#casts].t <= 5 then FFT:FallbackNotice() end
    local c = DirectCast(list, at)
    if c then
        c.usedAt = at
        if not IsInGroup() then FFT:NoteHealKind(c.name, "direct") end
        if c.chain then
            c.jumpsLeft, c.chainUnits = CHAIN_JUMPS, {}
            for _, h in ipairs(list) do
                if h.guid then c.chainUnits[h.guid] = true end
                if h.guid == c.guid then c.chainLast = Plain(h.amount) end
            end
        end
        -- (1.33.1) a spell cast at someone heals only them: a heal on another in that moment goes on below
        local rest = {}
        for _, h in ipairs(list) do
            if c.chain or CanReach(c, h.guid) then
                Log("%s heal %s %s: yours (%s)", h.unit, S(h.amount), S(h.flag), c.name)
                ShowHeal(h)
            else
                rest[#rest + 1] = h
            end
        end
        list = rest
    end

    local solo = not IsInGroup()
    for _, h in ipairs(list) do
        local jump = ChainJump(h, at)
        local tick, k
        if not jump then tick, k = TickFor(h, at) end
        if jump then
            Log("%s heal %s: yours (%s jump, %.2fs after the first)", h.unit, S(h.amount), jump.name, at - jump.usedAt)
            ShowHeal(h)
        elseif tick then
            Log("%s heal %s: yours (%s tick %d)", h.unit, S(h.amount), tick.name, k)
            h.tick = true
            ShowHeal(h)
            -- solo, a cast seen ticking longer than before teaches its tick count
            local info = solo and Learned(tick.name)
            if info and k > info.ticks then info.ticks = k end
        else
            local learnedNow
            if solo and h.guid then
                for name in pairs(observing) do
                    if Observe(name, h.guid, at) then learnedNow = name end
                end
            end
            if learnedNow then
                Log("%s heal %s: yours (%s tick, just learned)", h.unit, S(h.amount), learnedNow)
                h.tick = true
                ShowHeal(h)
            else
                Log("%s heal %s %s: not yours", h.unit, S(h.amount), S(h.flag))
                -- someone else healed you: that goes with what happens to you
                if h.guid and h.guid == PlayerGuid() and FFT.ShowReceivedHeal then
                    FFT:ShowReceivedHeal(h.amount, h.flag, at)
                end
            end
        end
    end
end

-- A unit's own token. Other tokens (target, focus, mouseover, and compound ones like
-- "targettarget") are only more names for the same unit.
local OWN_TOKENS = {"^player$", "^pet$", "^party%d+$", "^partypet%d+$", "^raid%d+$", "^raidpet%d+$", "^nameplate%d+$"}
local function OwnToken(unit)
    for _, pattern in ipairs(OWN_TOKENS) do
        if unit:find(pattern) then return true end
    end
    return false
end

-- One heal fires UNIT_COMBAT once per token the unit has (party1, target, nameplate5...),
-- so they're gathered for the frame and merged by unit (its GUID).
-- 1.15.6: a heal came twice in a dungeon (log 2026-11-06 19:50, 343874.890: "party3" and
-- "targettarget"): there the GUID of a compound token is hidden (UnitGUID is
-- SecretWhenUnitIdentityRestricted), so the two couldn't be merged. Now compound tokens are left
-- out, and target/focus/mouseover count only when their GUID can be read to merge them.
function FFT:OnHeal(unit, flag, amount)
    if IsSecret(unit) then return end
    if not db().showHeals then
        -- your heals are off: every heal on you is just a heal you received
        if unit == "player" and FFT.ShowReceivedHeal then FFT:ShowReceivedHeal(amount, Plain(flag)) end
        return
    end
    local own = OwnToken(unit)
    if not own and unit ~= "target" and unit ~= "focus" and unit ~= "mouseover" then return end
    local guid = Plain(UnitGUID(unit))
    if not own and not guid then return end
    -- (1.26.2) Two heals on one unit in one frame are two heals. Merged by unit and amount only,
    -- they became one whenever the amounts were hidden ("?"): heals on you are secret even solo
    -- (2026-11-09 08:04 log), so a priest's heal landing with your Healing Stream tick was lost.
    -- Each token gets each heal once, in order, so the n-th heal of an amount on one token is
    -- merged only with the n-th of that amount on the unit's other tokens.
    local amountKey = tostring(Plain(amount) or "?")
    local seenKey = unit .. ":" .. amountKey
    local n = (seenThisFrame[seenKey] or 0) + 1
    seenThisFrame[seenKey] = n
    local key = (guid or unit) .. ":" .. amountKey .. ":" .. n
    local h = queue[key]
    if not h then
        h = {unit = unit, guid = guid, amount = amount, flag = Plain(flag)}
        queue[key] = h
        queue[#queue + 1] = h
    end
    if unit:find("^nameplate") then
        h.plate = h.plate or PlateOf(unit)
        -- (1.31.40) a mob healing itself; UnitCanAttack as for the hits on a nameplate (Core.lua)
        if h.enemy == nil then h.enemy = (Plain(UnitCanAttack("player", unit)) == true) end
    else
        if own then h.group = true end -- player, pet, party1, raid3: someone of your group
        -- (1.32.1) of your own party (in a raid, your subgroup): your totems reach only them
        if unit == "player" or unit == "pet" or unit:find("^party") then h.party = true end
        if not h.nameUnit then h.nameUnit = unit end -- party1 / raid3 / target: used for the name
    end
    if not queuedAt then
        queuedAt = GetTime()
        C_Timer.After(0, Resolve)
    end
end

------------------------------------------------------------------------
-- Commands and preview
------------------------------------------------------------------------
function FFT:HealStatus()
    local chain = ChainHealName()
    Print("Chain Heal: " .. (chain and ("recognised as \"" .. chain .. "\"") or
        ("spell " .. CHAIN_HEAL_ID .. " not found in this client, jumps won't show")))
    -- (1.33.1) the rhythms in use: before, only those learned solo without the Combat Log (learnedHots)
    local names, seen = {}, {}
    for _, list in ipairs({FFT.learned.healTickers or {}, FFT.learned.learnedHots or {}}) do
        for name in pairs(list) do
            if not seen[name] and HotInfo(name) then seen[name] = true; names[#names + 1] = name end
        end
    end
    table.sort(names)
    if #names == 0 then
        Print("no heal-over-time spells known yet. Cast one: common ones are known at once, others are learned from their ticks.")
    end
    for _, name in ipairs(names) do
        local info = HotInfo(name)
        Print(("%s: tick every %.1fs, up to %d ticks%s"):format(name, info.period, info.ticks,
            info.area and ", heals around you" or ""))
    end
    local dotList = FFT.learned.dotPeriods
    if not dotList or not next(dotList) then
        Print("no damage-over-time spells learned yet. They're learned from your ticks where your threat can be read (out in the world).")
    else
        for name, info in pairs(dotList) do
            Print(("%s (damage): tick every %.2fs, up to %d ticks, school %d"):format(name, info.period, info.ticks, info.school))
        end
    end
    for name, school in pairs(FFT.learned.placedSchools or {}) do
        Print(("%s (placed, like a trap): hits as school %d"):format(name, school))
    end
    local minionList = FFT.learned.minionSchools
    if minionList and next(minionList) then
        for id, school in pairs(minionList) do
            local name = type(id) == "number" and ns.Plain(C_Spell.GetSpellName(id)) or tostring(id)
            Print(("%s, spell %s (your totem/pet): hits as school %d"):format(tostring(name), tostring(id), school))
        end
    end
end

function FFT.ForgetHots() -- what is running or watched now (FFT:ForgetLearned clears what was saved)
    wipe(periodic)
    wipe(observing)
    wipe(hotSeen)
    wipe(healVotes)
end

function FFT:TestHeals()
    C_Timer.After(0.5, function()
        FFT:Show(nil, nil, FFT.Color("colorHeal"), false, SpotOptions("+%s %s", {1500, "Friend"}))
    end)
    C_Timer.After(1.0, function()
        FFT:Show(nil, nil, FFT.Color("colorHeal"), true, SpotOptions("+%s", {3200}))
    end)
end
