-- Forever Floating Text: how each class fights (1.31.71): the hits it deals without casting anything.
-- Spells.lua says what a spell is; a poison, a seal or a bleed from a critical strike has no cast of
-- yours to know it by, so its hit, with your Combat Log line right before it, was dropped as nothing
-- of yours or shown without an icon.
-- From the game's own combat log files beside the author's recordings (2026-11-06 to 2026-12-12), the
-- players of all nine classes in them: each row says how often its hits came that way. Only what
-- those files prove is here; a class or a proc not listed goes as before.
local _, ns = ...
local FFT = ns.FFT

local STRIKE = 0.15      -- a proc's hit this soon after your swing or cast at its mob
local AT_ANOTHER = 1     -- Blade Flurry's: after your swing or cast at another one
local BEAT = 0.1         -- a bleed's or burn's direct lines, this far off their beat

-- ids: of any rank, the first with a name in the game is the icon. school: as in Spells.lua
-- strike: comes 0-0.15 s after a swing or cast of yours at that mob
-- another: comes up to that many seconds after one at another mob, never at the one you struck
-- with: in the frame of your cast of that spell at another mob (its second target), or within seconds of it
-- sure: named even when a plain one could be it
-- beat: comes that long after another such hit on that mob (its first has no icon)
-- plain: shown, but never named: too many things it could be
-- crit: up to that many seconds after a critical strike of yours at that mob (1.33.1)
-- shield: a shield's spike: with a shield on and something having hit or missed you in the last
-- SPIKE_LATELY s (1.33.1). UNIT_COMBAT tells an attack on you up to 0.8 s late, so not in its own frame.
-- Every row has a condition: one without fit any hit of its school, and for a paladin or warrior
-- FFT.PhysicalPossible never kept a stranger's physical hit out.
-- buff, lasts: only that many seconds after your cast of that spell
-- tick: a tick's line; group: only in a group
local TOTEM = {10608, school = 1, strike = true, group = true} -- Windfury Totem of your group's shaman: 97% of 3647
local CLASSES = {
    ROGUE = {
        {8685, 8689, 11335, 11336, 11337, school = 8, strike = true}, -- Instant Poison: 99% of 1880
        {11354, school = 8, tick = true},                             -- Deadly Poison
        {1230700, school = 1, another = AT_ANOTHER, buff = 1230700, lasts = 15.5}, -- Blade Flurry: 1515, 0 at the mob struck
        TOTEM,
    },
    WARRIOR = {
        {845, school = 1, with = 845},             -- Cleave's other mob
        {412613, school = 1, beat = 3},            -- Deep Wound: a direct line every 3 s after a critical strike
        {12723, school = 1, another = STRIKE, buff = 12723, lasts = 20.5}, -- Sweeping Strikes: all 350 within 20 s
        {school = 1, plain = true, crit = 3.1},    -- Deep Wound's first
        {school = 1, plain = true, shield = true}, -- a shield spike (as you are hit)
        {20240, school = 1, buff = 20240, lasts = 15.5}, -- Retaliation: all 65 within 15 s
        TOTEM,
    },
    HUNTER = {
        {2643, school = 1, with = 2643, within = 1.5}, -- Multi-Shot's other mobs: all 616 0.3-1.4 s after the cast
    },
    PALADIN = {
        {20424, school = 2, strike = true, buff = 20424, lasts = 31}, -- Seal of Command
        {25713, school = 2, strike = true, buff = 25713, lasts = 31}, -- Seal of Righteousness: 98% of 730
        {20415, school = 2, strike = true, buff = 20415, lasts = 31}, -- Seal of Fury: 553
        {10608, school = 1, strike = true, group = true, sure = true}, -- Windfury Totem: 95% of what comes so
        {9784, 9782, 16624, school = 1, shield = true},               -- a shield spike
    },
    MAGE = {
        {412545, school = 4, crit = 4.2}, -- Ignite: a direct line every 2 s after a critical strike
        {412545, school = 4, beat = 2},
    },
    -- (1.32.3) the author's 2026-12-23 log with the game's file: 3 casts, 9 hits, the 6 on other mobs without an icon
    DRUID = {
        {769, school = 1, with = 769}, -- Swipe's other mobs, in its cast's frame
    },
    -- (1.32.1) Windfury Weapon's attacks have their own rule (Core.lua FFT.WF_WEAPON)
    SHAMAN = {
        {10444, 16368, school = 4, strike = true}, -- Flametongue Weapon's attack: 82 of 83 within 0.15 s of the swing
    },
}
-- The undead's own: 967 hits of 85 players of every class they can be, 79% of them so
-- It comes 15 s apart or more: sooner after another shadow proc, an item of yours does them, and no icon
local RACES = {Scourge = {{1260198, school = 32, strike = true, every = 14}}} -- Touch of the Grave

local function Own(unitFunc)
    if not unitFunc then return nil end
    local ok, _, token = pcall(unitFunc, "player")
    return ok and ns.Plain(token) or nil
end
local function NameOf(id)
    local ok, name = pcall(C_Spell.GetSpellName, id)
    name = ok and ns.Plain(name)
    return type(name) == "string" and name or nil
end
local function CastWithin(id, now, seconds)
    local name = NameOf(id)
    if not name then return false end
    for _, u in ipairs(FFT.untargeted) do
        if u.name == name and now - u.t <= seconds then return true end
    end
    return false
end

-- Hits of yours that came so, by mob: {t, school} (for beat), and the last of each school (for every)
local seen, last = setmetatable({}, {__mode = "k"}), {}
local function Beat(r, p)
    for _, h in ipairs(seen[p.plate] or {}) do
        if h.school == r.school and math.abs(p.now - h.t - r.beat) <= BEAT then return true end
    end
    return false
end
function FFT.NoteProc(p)
    if p.hit.school then last[p.hit.school] = p.now end
    local list = seen[p.plate] or {}
    seen[p.plate] = list
    list[#list + 1] = {t = p.now, school = p.hit.school}
    while p.now - list[1].t > 10 do table.remove(list, 1) end
end

-- (1.33.1) A shield on (Enum.InventoryType.IndexShieldType 14; ItemDocumentation.lua), and attacked lately
local SPIKE_LATELY = 5
local function ShieldHit(now)
    if not FFT.attackedAt or now - FFT.attackedAt > SPIKE_LATELY then return false end
    if not (GetInventoryItemID and C_Item and C_Item.GetItemInventoryTypeByID) then return false end
    local ok, id = pcall(GetInventoryItemID, "player", 17)
    id = ok and ns.Plain(id)
    if type(id) ~= "number" then return false end
    local okType, kind = pcall(C_Item.GetItemInventoryTypeByID, id)
    return okType and ns.Plain(kind) == 14
end

local function Fits(r, p, tick)
    if r.school ~= p.hit.school or (r.tick or false) ~= tick then return false end
    if r.group and not IsInGroup() then return false end
    if r.buff and not CastWithin(r.buff, p.now, r.lasts) then return false end
    if r.crit and not (FFT.critAt[p.plate] and p.now - FFT.critAt[p.plate] <= r.crit) then return false end
    if r.shield and not ShieldHit(p.now) then return false end
    if r.strike then
        local here = FFT.StruckAgo(p)
        return here ~= nil and here <= STRIKE
    elseif r.another then
        local here, any = FFT.StruckAgo(p)
        return any ~= nil and any <= r.another and (here == nil or here > STRIKE)
    elseif r.with then
        return FFT.CastAtAnother(NameOf(r.with), p, r.within or 0)
    elseif r.beat then
        return Beat(r, p)
    end
    return true
end

-- Can this hit, with line m of yours, be one your class (or race) deals without a cast? Returns
-- how many of them it can be, and the only one's spell. A direct hit only right after its line
-- (hit.afterLine): the file has 717 of 719 physical ones so.
function FFT.ClassProc(p, m)
    local hit = p.hit
    if not m or hit.miss or not hit.school or m.shield or m.kind ~= "damage" then return 0 end
    local tick = m.periodic and true or false
    if not tick and not hit.afterLine then return 0 end
    local n, only, sure = 0, nil, nil
    for _, list in ipairs({CLASSES[Own(UnitClass) or ""] or {}, RACES[Own(UnitRace) or ""] or {}}) do
        for _, r in ipairs(list) do
            if Fits(r, p, tick) then
                n = n + 1
                local id
                for _, x in ipairs(r) do
                    if NameOf(x) then id = x; break end
                end
                only = id
                if r.every and last[r.school] and p.now - last[r.school] < r.every then only = nil end
                -- its timing tells it from the others
                if (r.sure or r.with or r.another or r.beat) and not sure then sure = id end
            end
        end
    end
    return n, sure or (n == 1 and only or nil)
end
