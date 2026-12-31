-- Forever Floating Text procs (1.31.0): procs at their own spot ("procs", Spots.lua), kept still
-- on screen while they last instead of scrolling away: "Stormstrike!" after its cooldown is reset
-- (Alerts.lua), and the game's own proc notices such as "Maelstrom Ready!". One row per proc, the
-- newest at the top; a proc shown again only refreshes its row.
--
-- The game's proc notices: COMBAT_TEXT_UPDATE "SPELL_CAST", its value the spell's name. Blizzard's
-- CombatText.lua draws it as "<name>" in 0.1 1 0.1, always (CombatTextConstants.lua: show = 1, no
-- CVar); the addon hides that frame, so these notices were never seen while it was on. The name is
-- secret, so every notice the game sends shows and none can be told apart.
-- The author's 2026-11-12 09:01 recording, solo, with the game's file: Maelstrom Weapon (talent,
-- spell 408505) stacks to 5, and at the 5th the game applies "Maelstrom Ready!" (408501) and logs a
-- SPELL_CAST_SUCCESS of it, in the 5th stack's moment. The feed's SPELL_CAST came in that frame 9 of
-- 9 times, and only then. A Lightning Bolt removed it 9 of 9 times, in the bolt's frame, 0.43-15.5 s
-- after (once into the next fight); no UNIT_SPELLCAST_SUCCEEDED of yours comes for 408501.
-- The notice ends at the first harmful or helpful cast of yours whose frame also brings an aura of
-- yours removed (UNIT_AURA "player"; in combat the removal itself is hidden, but that it happened
-- isn't): a cast that used the proc up. Not Stormstrike: it once took Flurry's last charge in its own
-- frame (same recording). At most PROC_MAX: the proc can't be read, so a notice never stays for good;
-- (1.31.6) except Maelstrom's, which follows its buff (MAELSTROM_READY below).

local ADDON, ns = ...
local FFT = ns.FFT
local Plain, Log, S, IsSecret = ns.Plain, ns.Log, ns.S, ns.IsSecret

-- seconds a game notice nothing used up stays: a cap, not the buff's real duration, which can't
-- be read in combat and isn't in the logs yet (the longest seen: 15.5 s, used up)
local PROC_MAX = 30
-- (1.31.6) Maelstrom (the game's files: "Maelstrom Ready!" 408501, "Maelstrom Weapon" 408505). The
-- author, 2026-11-12: Ready! stays while swings refresh the stacks ("melee refreshes stacks"), but the
-- text went at 30 s from when it showed, with Ready! still up. So for a player seen with Maelstrom
-- the notice follows the buff: in combat (buffs unreadable) it stays until used; while readable it
-- stays while Ready! is on you and goes when it isn't.
-- (1.31.8) Ready! itself isn't among your buffs for addons: after fights with it up (2026-11-12
-- 19:08 log, 126729.463 and 126804.371) GetAuraDataByIndex listed Windfury Totem, Well-Rested,
-- Improved Stormstrike, Flurry and Maelstrom Weapon (408505) only, and GetPlayerAuraBySpellID(408501)
-- found nothing (also 18:19 log, 123765.513, Ready! on in the game's file; 1.31.6 ended the text
-- on that after every fight, 1.31.7 not before the 30 s). So Ready! is read as Maelstrom Weapon
-- at 5 stacks: in the game's files (09:01, 09:35, 15:06, 18:19: 16 procs) Ready! came with every 5th
-- stack, and each use removed Ready!, then the stacks to 4, then Maelstrom Weapon (0-0.10 s);
-- Maelstrom Weapon was never removed while Ready! stayed. The stack count when readable, else only
-- that Maelstrom Weapon is on you.
local MAELSTROM_READY, MAELSTROM_WEAPON = 408501, 408505
local HELD_MAX = 300         -- seconds a Maelstrom notice stays at most, unread, in a fight that never ends
local SETTLE = 0.5           -- seconds after a notice before Ready! missing counts (its stacks come in its frame)
-- the aura (or false) while the game lets your buffs be read, nil while it doesn't (in combat)
local function ReadAura(spellID)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then -- asked first: a read while hidden fails (Alerts.lua LearnAuras)
        local asked, hidden = pcall(C_Secrets.ShouldAurasBeSecret)
        if not asked or Plain(hidden) == true or IsSecret(hidden) then return nil end
    end
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
    if not ok or IsSecret(a) then return nil end
    return type(a) == "table" and a or false
end
local function HasAura(spellID)
    local a = ReadAura(spellID)
    if a == nil then return nil end
    return a ~= false
end
-- Ready! on you: true / false while readable, nil while not
local function HasReady()
    local a = ReadAura(MAELSTROM_WEAPON)
    if a == nil then return nil end
    if a == false then return false end
    local n = Plain(a.applications)
    if type(n) == "number" then return n >= 5 end
    return true -- on you, its stacks unknown
end
-- Maelstrom Weapon's stack count as read: true at 5, false under 5 or not on you, nil when the
-- buff or its count can't be read
local function AtFive()
    local a = ReadAura(MAELSTROM_WEAPON)
    if a == nil then return nil end
    if a == false then return false end
    local n = Plain(a.applications)
    if type(n) ~= "number" then return nil end
    return n >= 5
end
-- A spell's mana cost now, or nil when the game gives none (a cost that needs a form you aren't in
-- isn't one). C_Spell.GetSpellPowerCost has no secrecy flag (SpellDocumentation.lua): read in fights too.
local function ManaCost(id)
    if not (C_Spell and C_Spell.GetSpellPowerCost) then return nil end
    local ok, cost = pcall(function()
        local costs = C_Spell.GetSpellPowerCost(id)
        if IsSecret(costs) or type(costs) ~= "table" then return nil end
        local mana = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
        for _, c in pairs(costs) do
            if not IsSecret(c) and type(c) == "table" and Plain(c.type) == mana then
                local needs = Plain(c.requiredAuraID)
                if not (type(needs) == "number" and needs ~= 0 and Plain(c.hasRequiredAura) == false) then
                    return Plain(c.cost)
                end
            end
        end
    end)
    if ok and type(cost) == "number" then return cost end
end
-- (1.31.33) The spell the game's proc makes free, once learned ({id, name}, saved; FFT.ProcLearnSpell)
local function ProcSpell()
    local p = FFT.db and FFT.learned.procSpell
    if type(p) == "table" and type(p.id) == "number" and type(p.name) == "string" then return p end
end
-- a Maelstrom player: once seen with either buff while readable (saved)
local function MaelstromSeen()
    local db = FFT.db
    if not db then return false end
    if not FFT.learned.maelstromSeen and (HasAura(MAELSTROM_READY) or HasAura(MAELSTROM_WEAPON)) then
        FFT.learned.maelstromSeen = true
        Log("Maelstrom Weapon seen on you: its proc notice now follows the buff")
    end
    return FFT.learned.maelstromSeen == true
end
-- (1.31.7, log only) your buffs by name, spell ID and stacks, and what the lookups by ID say, while readable
local function LogBuffs(why)
    if not (ns.IsLogging and ns.IsLogging()) then return end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) or HasAura(MAELSTROM_WEAPON) == nil then
        Log("buffs at %s: can't be read now", why)
        return
    end
    local parts = {}
    pcall(function()
        for i = 1, 40 do
            local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if a == nil or IsSecret(a) or type(a) ~= "table" then break end
            parts[#parts + 1] = ("%s (spell %s, stacks %s)"):format(S(a.name), S(a.spellId), S(a.applications))
        end
    end)
    Log("buffs at %s: %s; by ID: 408501 %s, 408505 %s; Ready! %s", why, table.concat(parts, ", "),
        tostring(HasAura(MAELSTROM_READY)), tostring(HasAura(MAELSTROM_WEAPON)), tostring(HasReady()))
end
-- the game notice's time is up: more seconds to stay and why, or nil to end it
local function GameStays(r)
    LogBuffs("proc game's time up")
    if not MaelstromSeen() then return nil end
    local up = HasReady()
    if up == true then return PROC_MAX, "Maelstrom Weapon at 5 stacks still on you" end
    if up == false then return nil end
    if GetTime() - r.shownAt >= HELD_MAX then return nil end
    -- (1.31.37) unreadable, but the proc's spell at a cost again says the stacks are gone (CostLookSoon)
    local p = ProcSpell()
    local cost = p and ManaCost(p.id)
    if cost and cost > 0 then return nil, ("your buffs can't be read, and %s costs mana again"):format(p.name) end
    return PROC_MAX, "your buffs can't be read now"
end
local SAME_FRAME = 0.002     -- events of one frame share one GetTime()
local FADE = 0.3             -- seconds a row takes to fade when its proc ends
local ROW_GAP = 1.15         -- rows this many text sizes apart

local frame                  -- holds the rows, at the procs spot; always shown (an empty one draws nothing)
local fader                  -- runs only while a row fades: rows that just stay need nothing each frame
local rows = {}              -- shown rows, newest first: {key, text, ends, fading, timer}
local pool = {}              -- spare font strings

-- (1.31.0 draft, the author's first try in game, 2026-11-12 09:35) the fading ran on the rows'
-- own frame and hid it as soon as nothing faded: "Maelstrom Ready!" was drawn for one frame
-- (its notice came at 92311.523 and 92326.322, and the Lightning Bolts ended it 1.54 / 4.52 s
-- later). So the fading has a frame of its own, and hiding it never hides a row.
local function Frame()
    if frame then return frame end
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(1, 1)
    frame:SetFrameStrata("HIGH") -- as the other spots' texts (Core.lua holder)
    frame:SetFrameLevel(20)
    fader = CreateFrame("Frame", nil, UIParent)
    fader:SetScript("OnUpdate", function(_, elapsed)
        local any = false
        for i = #rows, 1, -1 do
            local r = rows[i]
            if r.fading then
                r.fading = r.fading - elapsed
                if r.fading <= 0 then
                    r.text:Hide()
                    pool[#pool + 1] = r.text
                    table.remove(rows, i)
                    FFT:LayoutProcs()
                else
                    r.text:SetAlpha(r.fading / FADE)
                    any = true
                end
            end
        end
        if not any then fader:Hide() end
    end)
    fader:Hide()
    FFT.procFrames = {rows = frame, fader = fader} -- for the test suite
    return frame
end

function FFT:LayoutProcs()
    local db = self.db
    if not frame then return end
    local x, y = self:SpotAnchor("procs")
    local size = db.procSize or FFT.DEFAULTS.procSize
    for i, r in ipairs(rows) do
        r.text:ClearAllPoints()
        r.text:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, y - (i - 1) * size * ROW_GAP)
    end
end

local function Find(key)
    for i, r in ipairs(rows) do if r.key == key then return r, i end end
end

-- The row's end in `seconds`; the game's notice may stay on (GameStays)
local function Arm(r, key, seconds)
    r.ends = GetTime() + seconds
    if r.timer then r.timer:Cancel() end
    local ends = r.ends
    r.timer = C_Timer.NewTimer(seconds, function()
        if r.ends ~= ends then return end
        local more, why
        if key == "game" then more, why = GameStays(r) end
        if not more then return FFT:ProcEnd(key, why or "its time is up") end
        Log("proc %s stays (%s, %.0f s after it showed)", key, why, GetTime() - r.shownAt)
        Arm(r, key, more)
    end)
end

-- Shows a proc until FFT:ProcEnd(key) or `seconds`. text, or fmt + args (hidden values too).
function FFT:ProcShow(key, color, text, fmt, args, seconds)
    local db = self.db
    if not (db and db.enabled) then return end
    local r, i = Find(key)
    if r then
        table.remove(rows, i)
    else
        local t = table.remove(pool) or Frame():CreateFontString(nil, "OVERLAY")
        r = {key = key, text = t}
    end
    if #rows == 0 and FFT.ProcSeeForm then FFT.ProcSeeForm() end -- (1.31.17) your form from here on (see `watch`)
    table.insert(rows, 1, r)
    local t = r.text
    local font, size = db.procFont or FFT.DEFAULTS.procFont, db.procSize or FFT.DEFAULTS.procSize
    -- (1.31.46) by the text's letters when they're another alphabet's (FFT.SetFont, Core.lua)
    local sample = text
    if fmt then sample = args end
    FFT.SetFont(t, font, size, db.procOutline or "", sample)
    t:SetTextColor(color[1], color[2], color[3])
    if fmt then t:SetFormattedText(fmt, unpack(args)) else t:SetText(text) end
    t:SetAlpha(1)
    t:Show()
    r.fading = nil
    r.shownAt = GetTime()
    Arm(r, key, seconds or PROC_MAX)
    Frame():Show()
    self:LayoutProcs()
    local x, y = self:SpotAnchor("procs")
    Log("proc %s shown at %.0f, %.0f (stays %.0f s at most)", key, x, y, seconds or PROC_MAX)
end

function FFT:ProcEnd(key, why)
    local r = Find(key)
    if not r or r.fading then return end
    Log("proc %s ends (%s, %.2f s after it showed)", key, why or "?", GetTime() - r.shownAt)
    if r.timer then r.timer:Cancel(); r.timer = nil end
    r.fading = FADE
    Frame()
    fader:Show()
end

-- for the test suite: the keys shown now, newest first
function FFT:ProcsUp()
    local out = {}
    for _, r in ipairs(rows) do if not r.fading then out[#out + 1] = r.key end end
    return out
end

local GameGone -- the look at Ready! while your buffs can be read (below)

-- The game's notice (Incoming.lua OnCombatText, kind SPELL_CAST)
function FFT:OnProcNotice()
    local db = self.db
    local t = GetTime()
    if self.NoteProcCast then self.NoteProcCast(t) end -- Core.lua: its cast line isn't a totem's
    if not (C_CombatText and C_CombatText.GetCurrentEventInfo) then return end
    local ok, name = pcall(C_CombatText.GetCurrentEventInfo)
    if not ok then return end
    if not IsSecret(name) and type(name) ~= "string" then return end -- nothing to name
    Log("proc notice <%s>", S(name))
    if not (db.enabled and db.showGameProcs) then return end
    self:ProcShow("game", FFT.Color("colorProc"), nil, "%s", {name}, PROC_MAX)
    -- (1.31.35) a look once the notice has settled: one that fell within SETTLE of it was skipped,
    -- and with no buff of yours changing after it none would follow before the 30 s
    C_Timer.After(SETTLE + 0.05, function() GameGone() end)
    -- (1.31.33) which spell it frees: looked for once the frame's costs are in, and a moment later
    C_Timer.After(0, FFT.ProcLearnSpell)
    C_Timer.After(0.25, FFT.ProcLearnSpell)
end

-- What may use the game's notice up: a cast of yours and an aura of yours removed, one frame.
-- (1.31.2) Not when that aura was a form the cast took you out of: casting from Ghost Wolf ends it
-- in the cast's moment. The game's files of the author's recordings: Flame Shock 6 times, Earth Shock
-- 4, Stormstrike and totems more, each with Ghost Wolf removed in the cast's moment; a Shock pull from
-- Ghost Wolf had ended "Maelstrom Ready!" with all 5 stacks still up. The form is read
-- (GetShapeshiftFormID, Ghost Wolf 16) before the cast's frame and on the next frame. Hidden in
-- combat is how many auras went, so a spell you were seen casting with a cast bar (one the proc
-- can make instant, as Lightning Bolt) still ends it out of a form.
local lastUse, lastRemoval = {t = -100}, -100
local form = {now = 0, t = -100, before = 0} -- before: the form as last seen before the frame of t
local function SeeForm()
    local ok, f = pcall(GetShapeshiftFormID or function() return 0 end)
    f = ok and Plain(f)
    if type(f) ~= "number" then f = 0 end
    local t = GetTime()
    if t - form.t > SAME_FRAME then form.before = form.now end
    form.now, form.t = f, t
end
FFT.ProcSeeForm = SeeForm -- for FFT:ProcShow, defined above it
local function CastBars()
    local db = FFT.db
    if not db then return {} end
    FFT.learned.castBarSpells = FFT.learned.castBarSpells or {} -- spell name -> true: seen with a cast bar
    return FFT.learned.castBarSpells
end
local function Used()
    if math.abs(lastUse.t - lastRemoval) > SAME_FRAME then return end
    local use = lastUse
    if use.looked then return end -- one look per cast (a frame may bring several removals)
    use.looked = true
    local why = ("your %s and an aura of yours removed with it"):format(use.name)
    SeeForm()
    local wasIn = form.before
    local function ByForm()
        if wasIn == 0 or CastBars()[use.name] then return FFT:ProcEnd("game", why) end
        C_Timer.After(0, function()
            SeeForm()
            if form.now ~= 0 then return FFT:ProcEnd("game", why) end
            Log("proc game stays: your %s took you out of form %d, the aura removed with it", use.name, wasIn)
        end)
    end
    -- (1.31.32) While Maelstrom Weapon's stacks can be read they say it themselves: a use takes
    -- them under 5 in the cast's moment (the game's files: Ready! removed and the stacks to 4 at
    -- the cast, 16 of 16), so 5 stacks still there a frame after the cast = another aura went with
    -- it. Looked at a frame later, as the count may be updated after the cast's event; unreadable
    -- by then (the cast began a fight), as before.
    -- (1.31.33) In a fight the stacks can't be read, the proc's own spell can: it costs no mana
    -- while the proc is up. The author's 2026-11-22 10:04 log with the game's file, 104106.157: an
    -- Earth Shock used up Clearcasting 4.3 s after "Maelstrom Ready!" showed (the feed's buff end
    -- in the cast's frame) and the text ended; the game kept Ready! 11.2 s more, until a Lightning
    -- Bolt, cast for no mana, took it. So after a cast of another spell than the proc's: its spell
    -- still free a frame later = the proc is still there, its spell at a cost again = gone. A cast
    -- of the proc's own spell is decided as before (it is what uses the proc: every use in the
    -- author's game files), and so is one while its spell isn't learned or its cost not given.
    local five = Find("game") and MaelstromSeen() and AtFive() == true
    local p = Find("game") and ProcSpell()
    if p and use.name == p.name then p = nil end
    if five or p then
        C_Timer.After(0, function()
            if five then
                local now = AtFive()
                if now == true then
                    return Log("proc game stays: Maelstrom Weapon still at 5 stacks after your %s, the aura removed with it was another", use.name)
                end
                if now == false then return FFT:ProcEnd("game", why) end
            end
            local cost = p and ManaCost(p.id)
            if cost == 0 then
                return Log("proc game stays: %s still costs no mana after your %s, the aura removed with it was another", p.name, use.name)
            end
            if cost then return FFT:ProcEnd("game", ("%s; %s costs mana again"):format(why, p.name)) end
            ByForm()
        end)
        return
    end
    ByForm()
end

-- (1.31.37) Stacks that run out while your buffs can't be read, with no cast using them. The
-- author's 2026-11-23 17:55 log with the game's file (a dungeon, "the maelstrom text even i didnt
-- have all buffs up"): the notice at 213856.002 as a fight ended, 5 stacks read after it; a boss
-- was pulled and the encounter restriction hid the buffs (213885.433, the author not yet in
-- combat); Maelstrom Weapon ran out 0.58 s later (213886.012: two feed aura ends and a hidden
-- UNIT_AURA removal, no cast; the file 18:34:00.971, 30.01 s after its last refresh), and the text
-- stayed 12.5 s with 0-4 stacks, until the next 5th stack's notice. Of that run's 94 procs the
-- one not ended in the moment the file removes it.
-- What says it while hidden: the proc's spell costs mana again. That log: "Lightning Bolt 0, was
-- 215" from the notice on, no watched spell free 7 ms after the stacks went (213886.019). The
-- cost goes with the stacks, not with the game's Ready! buff: in the game's files of four earlier
-- recordings the bolt after a hard-cast Healing Wave had dropped Ready! was still cast for no
-- mana, 4 of 4. So, for a Maelstrom player whose buffs can't be read: an aura of yours gone
-- (UNIT_AURA's hidden removal, the feed's buff end) in a frame with no cast for `Used` to decide,
-- and the proc's spell, asked by its ID a frame later, at a cost = the text ends; free = stays
-- (Clearcasting up keeps it: the safe side). Also asked at the 30 s (GameStays).
local costLook = {pending = false}
local function CostLookSoon()
    if costLook.pending or not Find("game") then return end
    costLook.pending = true
    local t = GetTime()
    C_Timer.After(0, function()
        costLook.pending = false
        local r = Find("game")
        if not r or r.fading or GetTime() - r.shownAt < SETTLE then return end
        if math.abs(lastUse.t - t) <= SAME_FRAME then return end -- a cast of yours in that frame: decided there
        if not MaelstromSeen() or HasReady() ~= nil then return end -- readable: the stacks say it (GameGone)
        local p = ProcSpell()
        local cost = p and ManaCost(p.id)
        if cost == 0 then
            return Log("proc game stays: %s still costs no mana after an aura of yours went with no cast", p.name)
        end
        if cost then
            FFT:ProcEnd("game", ("an aura of yours went with no cast using it, and %s costs mana again"):format(p.name))
        end
    end)
end

-- (1.31.6) The feed's SPELL_AURA_END (Alerts.lua OnAuraNotice) counts as a removal too. The author's
-- 09:01 / 09:35 recordings: a Lightning Bolt using the proc came with the feed's "aura ended" in its
-- frame 11 of 11; once (90392.630) UNIT_AURA's removal came only 0.10 s later, a frame of its own
-- (the game's file: "Maelstrom Ready!" removed and the stacks down to 4 at the cast, Maelstrom
-- Weapon removed 0.10 s after), so the text stayed while the stacks built up again, until PROC_MAX.
-- (1.31.32) The feed names a debuff's end apart (SPELL_AURA_END_HARMFUL): a debuff leaving you is no
-- proc used up. The author's 2026-11-22 08:58 log with the game's file, 100259.999: a Cure Disease
-- cast on oneself took a mob's disease off, out of combat: the feed's "harmful aura ended", the
-- cast and UNIT_AURA's one removal in one frame, and the text ended with Maelstrom Weapon at 5
-- stacks, which the game kept 9.3 s more. The 23 uses of that log each had the feed's buff end in
-- the cast's frame, before UNIT_AURA; so a frame's removals that the feed's debuff ends account
-- for, with no buff's end among them, don't count (in combat, where their number is hidden: any).
local feedEnd = {buff = -100, debuff = -100, debuffs = 0} -- when the feed last named each; debuffs: how many in that frame
function FFT.NoteProcAuraRemoved(harmful)
    if #rows == 0 then return end
    local t = GetTime()
    if harmful then
        if t - feedEnd.debuff > SAME_FRAME then feedEnd.debuffs = 0 end
        feedEnd.debuff, feedEnd.debuffs = t, feedEnd.debuffs + 1
        return
    end
    feedEnd.buff, lastRemoval = t, t
    Used()
    CostLookSoon() -- (1.31.37) with no cast in the frame: the proc's spell's cost says whether the stacks went
end

-- (1.31.8) While your buffs can be read: the notice goes once Ready! is no longer on you (run out
-- after the fight, or used unseen; the author, 2026-11-12: the text stayed out of combat after the
-- buff dropped). Checked on UNIT_AURA and, until 1.31.38, 0.5 s after combat.
-- (1.31.35) Also when an addon restriction ends, and once a notice has settled (FFT:OnProcNotice).
-- The author, 2026-11-23, no log: the text up out of combat with no buff left on him. Out of
-- combat isn't "buffs readable": they are hidden under the combat, encounter, challenge mode and
-- PvP match restrictions (SecretPredicatesDocumentation.lua, SecretWhenAurasRestricted), and with
-- no buff left no UNIT_AURA follows, so the one look 0.5 s after combat was the last before the
-- 30 s. The game says when a restriction ends: ADDON_RESTRICTION_STATE_CHANGED(type, state),
-- "fired before a restriction becomes active, or after it is deactivated"
-- (RestrictedActionsDocumentation.lua). Every one is logged.
-- (1.31.38) The look 0.5 s after combat is gone. The author's two dungeon logs of 2026-11-23
-- (17:55 and 19:40, with the game's files): the Combat restriction's end came in
-- PLAYER_REGEN_ENABLED's moment at all 96 fight ends, the Encounter one's with each of the file's
-- 19 boss fights, and buffs were readable a frame after the last of the two ended (hidden after
-- combat's end with the encounter still on, 213178.610), so the later look found nothing new.
function GameGone()
    local r = Find("game")
    if not r or r.fading or GetTime() - r.shownAt < SETTLE then return end
    if MaelstromSeen() and HasReady() == false then
        FFT:ProcEnd("game", "Maelstrom Weapon at 5 stacks no longer on you")
    end
end

-- a restriction's or a state's name for the log, from the game's own lists
local function EnumName(list, value)
    for name, v in pairs(Enum and Enum[list] or {}) do
        if v == value then return name end
    end
    return tostring(value)
end

local watch = CreateFrame("Frame")
watch:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
watch:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
watch:RegisterUnitEvent("UNIT_AURA", "player")
watch:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(watch.RegisterEvent, watch, "ADDON_RESTRICTION_STATE_CHANGED") -- (1.31.35) no error in a game without it
watch:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then
        local kind, state = Plain(a1), Plain(a2)
        local inactive = Enum and Enum.AddOnRestrictionState and Enum.AddOnRestrictionState.Inactive or 0
        local name = EnumName("AddOnRestrictionType", kind)
        Log("addon restriction %s: %s", name, EnumName("AddOnRestrictionState", state))
        if state ~= inactive then return end
        -- with no text up: only until Maelstrom Weapon was once seen on you (its stacks stay after a fight)
        if not Find("game") and FFT.db and FFT.learned.maelstromSeen then return end
        -- a frame later: the game's answers about restrictions aren't final while it sends this
        C_Timer.After(0, function()
            MaelstromSeen()
            if not Find("game") then return end
            LogBuffs(name .. " restriction over, proc game up")
            GameGone()
        end)
        return
    end
    if event == "UNIT_SPELLCAST_START" then
        local name = Plain(a3) and Plain(C_Spell.GetSpellName(Plain(a3)))
        if type(name) == "string" then CastBars()[name] = true end
        -- (1.31.24) this cast has a cast bar (its castGUID, UNIT_SPELLCAST_START's second value)
        form.barGuid, form.barName, form.barAt = Plain(a2), name, GetTime()
        Log("cast bar starts: %s, its cast GUID %s", tostring(name), form.barGuid ~= nil and "readable" or "hidden")
        return
    end
    -- (1.31.36) Whether this cast had the cast bar remembered is settled at its end, a row up or
    -- not, and the memory goes with it. Before, it was cleared only with a row up (the return
    -- below came first): a hard cast that ended with no row left its memory, and by the name
    -- rule an instant cast of that spell within 10 s "had a cast bar". Found reading the code,
    -- 2026-11-23, in no log: the name rule is only for a hidden GUID, not yet seen, so each
    -- match is logged with the rule that made it.
    local barAge, barRule
    if event == "UNIT_SPELLCAST_SUCCEEDED" and form.barAt ~= nil then
        local guid, id = Plain(a2), Plain(a3)
        local name = id and Plain(C_Spell.GetSpellName(id))
        if guid ~= nil and form.barGuid == guid then
            barRule = "its cast GUID"
        elseif guid == nil and form.barGuid == nil and form.barName == name and GetTime() - form.barAt <= 10 then
            barRule = "its name, the cast GUID hidden"
        end
        if barRule then
            barAge, form.barAt = GetTime() - form.barAt, nil
            Log("your %s had a cast bar (%.2f s, told by %s)", tostring(name), barAge, barRule)
        end
    end
    if event == "PLAYER_REGEN_ENABLED" then
        -- (1.31.38) no look at your buffs from here: the Combat restriction's end is that moment (above)
        if #rows == 0 then return end
        FFT:ProcEnd("stormstrike", "you left combat") -- it stays ready, but it's no proc any more
        return
    end
    -- (1.31.17) Nothing up: nothing to end, and your form needn't be followed (FFT:ProcShow reads it
    -- as a row comes up). Before, every buff update of yours, ticks and refreshes too, read the form
    -- and started a timer, with no proc on screen.
    if #rows == 0 then return end
    if event == "UNIT_AURA" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        SeeForm()
        -- a form may be set after its aura: looked at again next frame, once per frame
        if event == "UNIT_AURA" and not form.again then
            form.again = true
            C_Timer.After(0, function() form.again = false; SeeForm() end)
        end
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local id = Plain(a3)
        if not id then return end
        local name = Plain(C_Spell.GetSpellName(id))
        if name == FFT.StormstrikeName() then FFT:ProcEnd("stormstrike", "you cast it") return end
        if not (Plain(C_Spell.IsSpellHarmful(id)) or Plain(C_Spell.IsSpellHelpful(id))) then return end
        -- (1.31.24) A cast that had its cast bar wasn't made instant by the proc: it didn't use it.
        -- The author's 2026-11-14 11:55 log with the game's file, 16400.804 and 16887.625: Healing
        -- Wave after a 3.0 s cast bar; the game removed "Maelstrom Ready!" at its end (one aura
        -- ended in its frame) but Maelstrom Weapon stayed at 5 stacks, and the next Lightning Bolt,
        -- 25 s later, was still instant and took them (16425.601). The text had ended at the heal:
        -- 5 stacks, the bolt ready, nothing on screen. Told by the cast's own GUID, the same at its
        -- start and its end; when the game hides it, by the spell's name within 10 s of its start
        -- (settled above, 1.31.36).
        if barRule then
            if Find("game") then
                Log("proc game stays: your %s had a cast bar (%.2f s), so it didn't use the proc", tostring(name), barAge)
            end
            return
        end
        lastUse = {t = GetTime(), name = type(name) == "string" and name or "cast"}
        Used()
        return
    end
    -- UNIT_AURA: removed is a table of ids, or hidden as a whole in combat (then something was)
    GameGone()
    local info = a2
    if IsSecret(info) or type(info) ~= "table" then return end
    local removed = info.removedAuraInstanceIDs
    if IsSecret(removed) or (type(removed) == "table" and #removed > 0) then
        -- (1.31.32) not the debuffs the feed just named as ended (FFT.NoteProcAuraRemoved)
        local t = GetTime()
        if t - feedEnd.debuff <= SAME_FRAME and t - feedEnd.buff > SAME_FRAME
            and (IsSecret(removed) or #removed <= feedEnd.debuffs) then
            if Find("game") and t - lastUse.t <= SAME_FRAME then
                Log("proc game stays: the aura removed with your %s was a debuff (the game's combat text named its end)", lastUse.name)
            end
            return
        end
        lastRemoval = t
        Used()
        CostLookSoon() -- (1.31.37)
    end
end)

------------------------------------------------------------------------
-- (1.31.0) Reactive abilities and the game's highlights, (the feed's
-- SPELL_ACTIVE as "<%s>", unless a button glow came within 0.5 s; the glow by its spell's name;
-- Overpower, Revenge, Riposte, Counterattack, Execute, Hammer of Wrath when the game says they can
-- be cast). None of these is in the author's logs yet (a shaman has no reactive
-- ability, and the game lit up no button in any of them): each is the game's own word.
------------------------------------------------------------------------
local lastSpellRowAt = -100 -- a usable ability or a highlight shown: the feed's notice for it says nothing more

local function SpellRow(name, color, seconds)
    lastSpellRowAt = GetTime()
    FFT:ProcShow("spell:" .. name, color, FFT.SpellIconText(name) .. name .. "!", nil, nil, seconds)
end

-- The feed's SPELL_ACTIVE (Blizzard's "Reactives", CombatText.lua: "<name>", gold, drawn as a crit).
-- Its name is secret; the game sends no end, so it stays REACTIVE_SECONDS (the window an ability
-- opened by a dodge or parry has, as their tooltips give it). Said a moment later, so a usable
-- ability's or a highlight's row for the same moment comes first and this one is left out.
local REACTIVE_SECONDS = 5
function FFT:OnReactiveNotice()
    local db = self.db
    if not (C_CombatText and C_CombatText.GetCurrentEventInfo) then return end
    local ok, name = pcall(C_CombatText.GetCurrentEventInfo)
    if not ok then return end
    if not IsSecret(name) and type(name) ~= "string" then return end
    Log("reactive notice <%s>", S(name))
    if not (db.enabled and db.showReactives) then return end
    local t = GetTime()
    C_Timer.After(0.3, function()
        if math.abs(lastSpellRowAt - t) <= 0.5 then return Log("  reactive notice: its ability's row is up") end
        FFT:ProcShow("reactive", FFT.Color("colorReactive"), nil, "%s", {name}, REACTIVE_SECONDS)
    end)
end

-- The game lights up a button (SPELL_ACTIVATION_OVERLAY_GLOW_SHOW) or shows a proc's overlay
-- (SPELL_ACTIVATION_OVERLAY_SHOW), its spell ID plain (SpellActivationOverlayDocumentation.lua):
-- "<name>!" kept until the game's _HIDE for it. Before 1.31.0 a scrolling alert.
local fromOverlay = {} -- row key -> true: rows an overlay put up (an _HIDE with no spell ends all)
function FFT:HighlightShow(spellID, glow)
    local db = self.db
    if not (db and db.enabled and db.showAlerts) then return false end
    local name = Plain(spellID) and Plain(C_Spell.GetSpellName(spellID))
    if type(name) ~= "string" then return false end
    -- a highlight of an ability is gold as the reactive ones, a proc's overlay (a buff) blue
    SpellRow(name, FFT.Color(glow and "colorReactive" or "colorProc"), PROC_MAX)
    if not glow then fromOverlay["spell:" .. name] = true end
    return true
end
function FFT:HighlightHide(spellID, glow)
    local id = Plain(spellID)
    if id == nil and not glow then
        for key in pairs(fromOverlay) do self:ProcEnd(key, "the game's overlays went off") end
        fromOverlay = {}
        return
    end
    local name = id and Plain(C_Spell.GetSpellName(id))
    if type(name) ~= "string" then return end
    fromOverlay["spell:" .. name] = nil
    self:ProcEnd("spell:" .. name, glow and "the game's button glow went off" or "the game's overlay went off")
end

-- Abilities usable only just after something happens, kept while the game says they can be cast
-- (C_Spell.IsSpellUsable: no secrecy flag, SpellDocumentation.lua). By name
-- (the rank you know), shown only when it turns usable after the game was seen to say no with power
-- to spare (else its answer doesn't depend on the moment), kept while power runs short. An ability
-- this game doesn't have or you don't know never turns usable. {first rank's ID, class}
local REACTIVE_SPELLS = {
    {7384, "WARRIOR"},   -- Overpower: your target dodged
    {6572, "WARRIOR"},   -- Revenge: you blocked, dodged or parried
    {5308, "WARRIOR"},   -- Execute: your target is low on health
    {34428, "WARRIOR"},  -- Victory Rush: you killed an enemy (if the game has it)
    {14251, "ROGUE"},    -- Riposte: you parried
    {19306, "HUNTER"},   -- Counterattack: you parried
    {1495, "HUNTER"},    -- Mongoose Bite: your target dodged
    {24275, "PALADIN"},  -- Hammer of Wrath: your target is low on health
}
local usableNow, usableLearned = {}, {}
local lookPending = false
local function LookUsable()
    lookPending = false
    local db = FFT.db
    if not (db and db.enabled and db.showReactives and C_Spell and C_Spell.IsSpellUsable and UnitClass) then return end
    local _, class = UnitClass("player")
    for _, e in ipairs(REACTIVE_SPELLS) do
        if Plain(class) == e[2] then
            local name = Plain(C_Spell.GetSpellName(e[1]))
            if type(name) == "string" then
                local ok, yes, noPower = pcall(C_Spell.IsSpellUsable, name)
                yes, noPower = ok and Plain(yes), ok and Plain(noPower)
                if yes == true then
                    if not usableNow[name] and usableLearned[name] then
                        Log("%s usable (the game says so)", name)
                        SpellRow(name, FFT.Color("colorReactive"), 600)
                    end
                    usableNow[name] = true
                elseif yes == false and not noPower then
                    usableLearned[name] = true
                    if usableNow[name] then FFT:ProcEnd("spell:" .. name, "the game says it can't be cast now") end
                    usableNow[name] = nil
                end
            end
        end
    end
end

-- (1.33.1) What is turned off ends its rows at once (FFT:Listen): a usable ability's stayed up to ten
-- minutes after /fft off, as nothing looked at it any more.
local ROW_SETTINGS = {stormstrike = "showStormstrikeReset", game = "showGameProcs", reactive = "showReactives"}
function FFT.EndRowsOff()
    local db = FFT.db
    if not db then return end
    for _, key in ipairs(FFT:ProcsUp()) do
        local setting = ROW_SETTINGS[key] or (type(key) == "string" and key:find("^cc:") and "showCrowdControl")
        if not db.enabled then FFT:ProcEnd(key, "the addon was turned off")
        elseif setting and not db[setting] then FFT:ProcEnd(key, "its option was turned off") end
    end
    if not (db.enabled and db.showReactives) then
        for name in pairs(usableNow) do FFT:ProcEnd("spell:" .. name, "its option was turned off") end
        wipe(usableNow)
    end
end

local usable = CreateFrame("Frame")
usable:RegisterEvent("SPELL_UPDATE_USABLE")
usable:RegisterEvent("PLAYER_TARGET_CHANGED")
usable:RegisterUnitEvent("UNIT_HEALTH", "target")
usable:SetScript("OnEvent", function()
    -- (1.31.3) a class with none of these abilities stops listening: UNIT_HEALTH "target" comes
    -- with every hit anyone lands on your target. UnitClass is asked here, not at load.
    -- the second value, the class token ("SHAMAN"): `UnitClass and UnitClass(...)` would keep only the first
    local class = Plain(UnitClass and select(2, UnitClass("player")))
    if type(class) == "string" then
        local any = false
        for _, e in ipairs(REACTIVE_SPELLS) do if e[2] == class then any = true end end
        if not any then
            usable:UnregisterEvent("SPELL_UPDATE_USABLE")
            usable:UnregisterEvent("PLAYER_TARGET_CHANGED")
            usable:UnregisterEvent("UNIT_HEALTH")
            return
        end
    end
    -- the game sends these in bursts: look once, at the end of the frame
    if lookPending then return end
    lookPending = true
    C_Timer.After(0, LookUsable)
end)

------------------------------------------------------------------------
-- (1.31.28) Clearcasting (a talent's proc: your next damage or healing spell costs no mana). The
-- game lights nothing up for it and sends no proc notice. The author's 2026-11-17 19:38 log with
-- the game's file: "Clearcasting" 16246 applied with an Earth Shock (289039.963), used by a Flame
-- Shock 11.9 s later (289051.857); the addon got a hidden buff gain (the feed's SPELL_AURA_START,
-- UNIT_AURA) and a hidden removal, no SPELL_CAST, no overlay, no button glow. A buff's name can't
-- be read in a fight, so it is looked for in the two ways the game's API docs leave open:
--  - its buff by spell ID, while the game says this one isn't hidden (C_Secrets.ShouldSpellAuraBeSecret;
--    SecretPredicatesDocumentation.lua, SecretWhenUnitAuraRestricted: "Individual spells may be
--    flagged as never or always secret"), which out of combat it isn't;
--  - spells you cast for mana now costing none (C_Spell.GetSpellPowerCost: no secrecy flag,
--    SpellDocumentation.lua).
-- Neither is in a log yet with the proc up: while recording, each change in what the two say is logged.
-- "Clearcasting!" once as either starts saying so (the buff first).
-- (1.31.29) An alert that scrolls by at the alerts spot, as "Windfury!" does, not a row kept at
-- the procs spot while it lasts: the author, 2026-11-18, a shaman spends it on the next spell
-- whichever that is, so there is nothing to wait for (1.31.28 kept it up to 30 s).
-- (1.31.30) The cost reading needs two spells of different names at no cost. One alone can be
-- another proc's: the author's 2026-11-20 16:07 log with the game's file, "Clearcasting!" twice
-- (159725.558, 159742.661), each in the frame of the game's "Maelstrom Ready!" notice with
-- "Lightning Bolt 0, was 215" and no Clearcasting in the file. In the game's files of 12 earlier
-- recordings every Lightning Bolt cast with Maelstrom Ready! up cost no mana (271 of 271) and no
-- other spell did (Earth Shock 31, Stormstrike 60, Healing Wave 5, Lesser Healing Wave 4, all at
-- full cost). So the game does report a proc's free cast in a fight, and Clearcasting, which any
-- damage or healing spell uses up, should read as several spells free at once (not yet in a log).
------------------------------------------------------------------------
local CLEARCASTING = 16246 -- the shaman's in the game's file; a druid's there is 16870
local CLEARCAST_BY_CLASS = {SHAMAN = 16246, DRUID = 16870, MAGE = 12536}
local COST_SPELLS = 6      -- the spells last cast whose mana cost is watched
-- (1.32.3) A druid's is told by two spells asked by ID, cast lately or not: in a form the six watched
-- are Claws and Rips, which cost no mana (the author's 2026-12-23 log with the game's file: 2 of 6
-- told; Rejuvenation or Moonfire read 0 in a form in the frame of the 4 that had one still watched).
-- Faerie Fire is no proof: free in a form without it. In the game's files a druid's Clearcasting freed
-- Rejuvenation, Regrowth, Healing Touch, Swiftmend, Moonfire... 89 of 91 times (never Wrath), and
-- never a spell that neither harms nor heals (Remove Curse, Abolish Poison: 21 of 21 paid). All 57
-- free casts without it had a buff that frees everything ("Preparation" before a battleground, a raid
-- boss's "Power Overwhelming"), so one of those two at no cost: not Clearcasting.
local CLEAR_PROOF = {
    DRUID = {frees = {774, 8921}, never = {2782, 2893}}, -- Rejuvenation, Moonfire; Remove Curse, Abolish Poison
}
-- (1.33.0) Those buffs told a shaman's falsely: in the author's 2026-12-26 battleground logs with the
-- game's file 4 of 10 "Clearcasting!" had none, one as "Preparation" came (91380.237), three as "The Quick
-- and the Dead" did, back up at a graveyard. So a spell Clearcasting never frees, at no cost now, says
-- everything is free. In the 50 game files Ghost Wolf was paid 17 of 17 times with Clearcasting on, free 15 of
-- 15 under those buffs, paid 252 of 252 otherwise; Stormstrike paid 106 of 106 with it.
-- A mage's were paid with it too, Blink 9 of 9 and Counterspell 7 of 7 (not in a file under those buffs).
local CLEAR_NEVER = {
    SHAMAN = {1238640, 17364}, -- Ghost Wolf, Stormstrike
    MAGE = {1953, 2139},       -- Blink, Counterspell
}
-- spells: {id, name, max = the highest mana cost read}, newest first; never: {id, max}, by CLEAR_NEVER
local clear = {spells = {}, never = {}}

-- Your class's Clearcasting: its spell ID and name; false for a class without one, nil while the
-- class isn't known. An ID counts only when the game gives it the name it gives 16246.
local function ClearSpell()
    if clear.id ~= nil then return clear.id, clear.name end
    local class = Plain(UnitClass and select(2, UnitClass("player")))
    if type(class) ~= "string" then return nil end
    local id = CLEARCAST_BY_CLASS[class] or false
    local name = id and Plain(C_Spell.GetSpellName(id))
    if type(name) ~= "string" or name ~= Plain(C_Spell.GetSpellName(CLEARCASTING)) then id, name = false, nil end
    clear.id, clear.name = id, name
    for i, s in ipairs(id and CLEAR_NEVER[class] or {}) do clear.never[i] = {id = s} end
    local proof = id and CLEAR_PROOF[class]
    if proof then
        clear.proof = {never = proof.never}
        for i, s in ipairs(proof.frees) do clear.proof[i] = {id = s, name = Plain(C_Spell.GetSpellName(s))} end
    end
    return id, name
end

-- (1.32.3) By CLEAR_PROOF: true (and the spell) when one that cost mana costs none now; false when
-- they cost mana, or when everything is free (the third value: the spell that says so); nil when
-- nothing says
local function ProofFree()
    local free, costly
    for _, s in ipairs(clear.proof) do
        local cost = ManaCost(s.id)
        if cost and cost > 0 then
            costly = true
            if not s.max or cost > s.max then s.max = cost end
        elseif cost == 0 and s.max and not free then
            free = s
        end
    end
    if free then
        for _, id in ipairs(clear.proof.never) do
            if ManaCost(id) == 0 then return false, free, id end
        end
        return true, free
    end
    if costly then return false end
    return nil
end

-- (1.33.0) By CLEAR_NEVER: the spell that says everything is free now, or nil. Only one read at a
-- cost before: one that never had any says nothing.
local function AllFree()
    local all
    for _, s in ipairs(clear.never) do
        local cost = ManaCost(s.id)
        if cost and cost > 0 then
            s.max = cost
        elseif cost == 0 and s.max then
            all = all or s.id
        end
    end
    return all
end

-- Whether the game hides this buff from addons now: true / false, nil when it doesn't say
local function ClearHidden(id)
    local secrets = C_Secrets
    local ask = secrets and (secrets.ShouldSpellAuraBeSecret or secrets.ShouldAurasBeSecret)
    if not ask then return nil end
    local ok, hidden = pcall(ask, id)
    hidden = ok and Plain(hidden)
    if type(hidden) ~= "boolean" then return nil end
    return hidden
end
-- The buff on you: true / false while the game lets it be read, nil while it doesn't
local function ClearAura(id)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    if C_Secrets and ClearHidden(id) ~= false then return nil end
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if not ok or IsSecret(a) then return nil end
    return type(a) == "table"
end

-- true (and the two spells) when two spells of different names that cost mana cost none now;
-- false (and the spell, if one) when one alone does or those watched all cost mana; nil when
-- nothing says. Two ranks of one spell are one spell: a proc that frees it frees both.
local function FreeCast()
    local free, second, costly
    for _, s in ipairs(clear.spells) do
        local cost = ManaCost(s.id)
        if cost and cost > 0 then
            costly = true
            s.freeSince = nil
            if not s.max or cost > s.max then s.max = cost end
        elseif cost == 0 and s.max then
            s.freeSince = s.freeSince or GetTime() -- (1.31.33) when it was first read as free
            if not free then free = s
            elseif not second and s.name ~= free.name then second = s end
        end
    end
    if second then return true, free, second end
    if free or costly then return false, free end
    return nil
end

-- (1.31.33) The spell the game's proc frees, learned from a notice: one watched spell alone at no
-- cost (two of different names are Clearcasting's doing), free only since the notice's frame (one
-- free before it was freed by something else). The author's 2026-11-22 08:58 log: "Lightning Bolt
-- 0, was 215" 0.009-0.018 s after each of 24 notices, the cost back in the frame of the bolt that
-- used the proc. Saved (FFT.learned.procSpell): after a /reload the watched spells start empty, and the
-- spell's cost can be asked by its ID alone. A new rank is learned as the old one was.
function FFT.ProcLearnSpell()
    local db = FFT.db
    local r = Find("game")
    if not (db and r) or r.fading then return end
    local free, spell, second = FreeCast()
    if free ~= false or not spell or second then return end
    if not spell.freeSince or spell.freeSince < r.shownAt - SAME_FRAME then return end
    local p = FFT.learned.procSpell
    if type(p) == "table" and p.id == spell.id then return end
    FFT.learned.procSpell = {id = spell.id, name = spell.name}
    Log("proc game frees %s (spell %s: 0 mana, was %s): from now on, after a cast of another spell, its cost says whether the proc is still up",
        spell.name, tostring(spell.id), tostring(spell.max))
end

-- (1.32.3, probe) What the spells you last cast cost now, in any power ("Claw 3:45": power type 3 is
-- energy), for the recording only: no rule reads it. In the game's file all 6 of the author's procs
-- (2026-12-23 log) made a Claw, Rip or Lacerate free; whether an addon is told so isn't known. If it is,
-- "what you cast is free now" could take the place of CLEAR_PROOF. By name, so a cast alone changes nothing.
local function CostsNow()
    local out = {}
    for _, s in ipairs(clear.spells) do
        local ok, costs = pcall(C_Spell.GetSpellPowerCost, s.id)
        local list = {}
        if not ok then list[1] = "error"
        elseif IsSecret(costs) then list[1] = "<secret>"
        elseif type(costs) == "table" then
            for _, c in ipairs(costs) do
                list[#list + 1] = (IsSecret(c) or type(c) ~= "table") and "<secret>" or ("%s:%s"):format(S(c.type), S(c.cost))
            end
        end
        out[#out + 1] = ("%s %s"):format(s.name, #list > 0 and table.concat(list, "+") or "none given")
    end
    table.sort(out)
    return table.concat(out, ", ")
end

-- (1.33.1) nothing is read while its alert is off
local function ClearWanted()
    local db = FFT.db
    return db and db.enabled and (db.showAlerts or (ns.IsLogging and ns.IsLogging())) and true or false
end
local function ClearLook()
    local db = FFT.db
    if not ClearWanted() then return end
    local id, name = ClearSpell()
    if not id then return end
    local byAura = ClearAura(id)
    local free, spell, second, all
    if clear.proof then free, spell, all = ProofFree() else free, spell, second = FreeCast() end
    -- (1.31.34) One watched spell alone at no cost: the spell the game's proc frees, once learned,
    -- is asked by its ID as the second spell, watched or not. The author's 2026-11-22 18:29 log
    -- with the game's file, 135034.591: Clearcasting came with a Fire Nova, "Earth Shock 0, was
    -- 248; one spell alone: not told", the Lightning Bolt cast 35 s before no longer among the
    -- six spells watched (food and drink cast since), and no alert. In that file no spell but
    -- Lightning Bolt was ever cast for no mana without Clearcasting on (19 such casts with it).
    local byId
    if free == false and spell and not clear.proof then
        local p = ProcSpell()
        if p and p.name ~= spell.name and ManaCost(p.id) == 0 then free, byId = true, p end
    end
    if not clear.proof then
        all = AllFree() -- asked at each look: it learns the costs too
        if all and free then free = false else all = nil end
    end
    if ns.IsLogging and ns.IsLogging() then
        local what = ""
        if spell then
            what = (" (%s 0, was %s; %s)"):format(spell.name, tostring(spell.max),
                all and ("everything is free, spell %d too: not told"):format(all)
                or second and ("%s 0, was %s"):format(second.name, tostring(second.max))
                or byId and ("%s 0, asked by its ID"):format(byId.name)
                or clear.proof and "asked by its ID"
                or "one spell alone: not told")
        end
        local line = ("%s: its buff (%s) hidden by the game %s, on you %s; %s cost no mana %s%s"):format(
            name, tostring(id), tostring(ClearHidden(id)), tostring(byAura),
            clear.proof and "the spells it frees" or "two watched spells", tostring(free), what)
        if line ~= clear.logged then
            clear.logged = line
            Log("%s", line)
        end
        local costs = clear.proof and C_Spell.GetSpellPowerCost and CostsNow() or ""
        if costs ~= "" and costs ~= clear.costs then
            clear.costs = costs
            Log("probe: your last spells cost now: %s", costs)
        end
    end
    local up = byAura
    if up == nil then up = free end
    if up == nil then return end
    if not up then
        clear.state = nil
    elseif not clear.state then
        if not (db and db.enabled and db.showAlerts and FFT.ShowAlert) then return end
        clear.state = "up" -- said once: not again until it reads as gone
        Log("%s alert shown", name)
        FFT:ShowAlert(name .. "!")
    end
end
-- one look at the end of the frame, and one a moment later (a cost may change after its buff)
local function ClearSoon()
    if not clear.pending then
        clear.pending = true
        C_Timer.After(0, function() clear.pending = false; ClearLook() end)
    end
    if not clear.again then
        clear.again = true
        C_Timer.After(0.25, function() clear.again = false; ClearLook() end)
    end
end

local clearWatch = CreateFrame("Frame")
clearWatch:RegisterUnitEvent("UNIT_AURA", "player")
clearWatch:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
-- (1.31.44) your buffs are readable again a frame after the game says a restriction is over (as
-- Alerts.lua reads them, and GameGone above): looked at then, not half a second after combat. A
-- game without the event keeps the old look.
if not pcall(clearWatch.RegisterEvent, clearWatch, "ADDON_RESTRICTION_STATE_CHANGED") then
    clearWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
end
clearWatch:SetScript("OnEvent", function(_, event, _, a2, a3)
    local id = ClearSpell()
    if id == false then -- a class without it: nothing to listen for
        clearWatch:UnregisterEvent("UNIT_AURA")
        clearWatch:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        clearWatch:UnregisterEvent("PLAYER_REGEN_ENABLED")
        pcall(clearWatch.UnregisterEvent, clearWatch, "ADDON_RESTRICTION_STATE_CHANGED")
        return
    end
    if not id or not ClearWanted() then return end
    if event == "PLAYER_REGEN_ENABLED" then
        C_Timer.After(0.5, ClearLook)
        return
    end
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then -- (type, state)
        local inactive = Enum and Enum.AddOnRestrictionState and Enum.AddOnRestrictionState.Inactive or 0
        if Plain(a2) ~= inactive or clear.over then return end
        clear.over = true -- two ending in one frame: one look
        C_Timer.After(0, function() clear.over = false; ClearLook() end)
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spell = Plain(a3)
        if type(spell) ~= "number" then return end
        if not (Plain(C_Spell.IsSpellHarmful(spell)) or Plain(C_Spell.IsSpellHelpful(spell))) then return end
        local known
        for i, s in ipairs(clear.spells) do
            if s.id == spell then known = table.remove(clear.spells, i) break end
        end
        local name = Plain(C_Spell.GetSpellName(spell))
        table.insert(clear.spells, 1, known or {id = spell, name = type(name) == "string" and name or tostring(spell)})
        clear.spells[COST_SPELLS + 1] = nil
        for _, s in ipairs(clear.proof or {}) do -- (1.32.3) the rank you cast
            if s.name == name then s.id = spell end
        end
    end
    ClearSoon()
end)

function FFT:TestProcs()
    C_Timer.After(0.2, function() FFT:ProcShow("game", FFT.Color("colorProc"), "Maelstrom Ready!", nil, nil, 4) end)
    C_Timer.After(0.8, function() FFT:ProcShow("stormstrike", FFT.Color("colorStormstrike"), FFT.StormstrikeName() .. "!", nil, nil, 3) end)
    C_Timer.After(1.4, function() FFT:ProcShow("test", FFT.Color("colorReactive"), "Overpower!", nil, nil, 2) end)
    C_Timer.After(2.0, function() FFT:ProcShow("test2", FFT.Color("colorCrowdControl"), LOSS_OF_CONTROL_DISPLAY_STUN or "Stunned", nil, nil, 2) end)
end

------------------------------------------------------------------------
-- (1.32.0) "Insight!": a weapon enchant's proc (buff 1299796, 10 s), still at the procs spot
-- for INSIGHT_SHOWN seconds (the author, 2026-12-12: not for its whole 10 s, but a text that scrolled by was
-- hard to notice while healing). Out of combat the buff is read. In a fight it is hidden like any other, and the game sends
-- no notice; mana regen, which it raises, is hidden too (GetManaRegen), and whose
-- buff it is and how long it lasts are refused (GetUnitAuraInstanceIDs, his 18:27 recording). So it
-- is told by what else it could be. The author's 2026-12-12 16:43 dungeon recording (a healing
-- shaman, with the game's file): each of his 26 procs came in the frame of a cast of his (434
-- casts: heals, totems, a shock), with the feed's SPELL_AURA_START, its name hidden. The other buffs
-- gained in a cast's frame there: the cast's own (Water Shield, Nature's Swiftness...: not a heal,
-- a shock or a totem), and Ancestral Fortitude 4 times, each with a critical heal on himself in that
-- moment and no proc with one. Totems' buffs bring no SPELL_AURA_START. So 26 of 26, nothing false.
-- Nine other players' 36 procs in the game's files: with attacks counted, druids and priests had
-- others in a cast's frame (Nature's Grace, Eclipse, Spirit Tap), so for other classes only heals
-- count. Clearcasting comes in a cast's frame too: told by a spell free since then.
------------------------------------------------------------------------
local INSIGHT, INSIGHT_ENCHANT, INSIGHT_LASTS, INSIGHT_SHOWN = 1299796, 8216, 10, 4
-- A rank of each healing spell, as in the game's files; the name is asked, so every rank counts
local HEAL_SPELLS = {1064, 8005, 8008, 408521, -- Chain Heal, Healing Wave, Lesser Healing Wave, Riptide
    2050, 2055, 2061, 2060, 596, 6074, -- Lesser Heal, Heal, Flash Heal, Greater Heal, Prayer of Healing, Renew
    5185, 8936, 774, 18562, -- Healing Touch, Regrowth, Rejuvenation, Swiftmend (not Wild Growth: a buff on your group)
    1026, 19942} -- Holy Light, Flash of Light
-- A shaman's totems, and what places or recalls them: their buffs bring no SPELL_AURA_START. By name, not
-- every cast the game calls neither harmful nor helpful: an item's use may be one, and give a buff
local TOTEM_SPELLS = {10442, 10614, 10463, 10438, 10408, 8166, 1325256, 10497, 2484, 8143, 8170, 8177, 8184, 10479,
    10526, 10627, 10428, 15112, 10587, 6495, 437009, 36936, 66842}
local insight = {casts = {}, critAt = -100, shownAt = -100, names = {}}
-- The enchant on a weapon you hold. The item link's second number; kept from the last time it was readable
local function InsightWorn()
    if type(GetInventoryItemLink) ~= "function" then return false end
    local worn = false
    for slot = 16, 17 do
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        if not ok or IsSecret(link) then return insight.worn == true end
        if type(link) == "string" and tonumber(link:match("item:%d+:(%d+)")) == INSIGHT_ENCHANT then worn = true end
    end
    if worn ~= insight.worn then
        insight.worn = worn
        Log("Insight's enchant on your weapon: %s", tostring(worn))
        FFT:Listen() -- your casts and heals on you are heard only with it on
    end
    return worn
end
local function Among(name, ids)
    local names = insight.names[ids]
    if not names then
        names = {}
        for _, id in ipairs(ids) do
            local n = Plain(C_Spell.GetSpellName(id))
            if type(n) == "string" then names[n] = true end
        end
        if next(names) then insight.names[ids] = names end
    end
    return names[name] == true
end
-- Whether a buff gained in this cast's frame can't be the cast's own
local function GivesNoBuff(c)
    if not c.name then return false end
    if Among(c.name, HEAL_SPELLS) then return not (FFT.HotOnYou and FFT.HotOnYou(c.name, c.t)) end
    if Plain(UnitClass and select(2, UnitClass("player"))) ~= "SHAMAN" then return false end
    return Plain(C_Spell.IsSpellHarmful(c.id)) == true or Among(c.name, TOTEM_SPELLS)
end
-- why not, or nil when the buff gained at t is Insight
local function NotInsight(t)
    local up = ClearAura(INSIGHT)
    if up ~= nil then return not up and "your buffs say so" or nil end
    if t - insight.shownAt < INSIGHT_LASTS - 0.5 then return "Insight is on already" end
    local any = false
    for _, c in ipairs(insight.casts) do
        if math.abs(c.t - t) <= SAME_FRAME then
            if not GivesNoBuff(c) then return ("%s may give a buff"):format(tostring(c.name)) end
            any = true
        end
    end
    if not any then return "no cast of yours in its frame" end
    if insight.critAt >= t - 0.002 then return "a critical heal on you" end
    local _, free = FreeCast()
    if free and free.freeSince and free.freeSince >= t - SAME_FRAME then return "a spell is free since then" end
end
-- The feed's SPELL_AURA_START (Alerts.lua OnAuraNotice): decided 0.1 s later, as the frame's cast may
-- come after it and a heal's number on you comes a frame later
function FFT.InsightGain()
    local db = FFT.db
    if not (db and db.enabled and db.showInsight) or not InsightWorn() then return end
    local t = GetTime()
    C_Timer.After(0.1, function()
        local no = NotInsight(t)
        if no then return Log("a buff gained %.2f s ago isn't Insight: %s", GetTime() - t, no) end
        if not (db.enabled and db.showInsight) or t - insight.shownAt < 1 then return end
        insight.shownAt = t
        local name = Plain(C_Spell.GetSpellName(INSIGHT))
        Log("Insight alert shown")
        FFT:ProcShow("insight", FFT.Color("colorProc"), FFT.SpellIconText(INSIGHT) .. (type(name) == "string" and name or "Insight") .. "!",
            nil, nil, INSIGHT_SHOWN)
    end)
end
local insightWeapon = CreateFrame("Frame")
FFT.ListenWhile(insightWeapon, {"PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED"},
    function(db) return db.enabled and db.showInsight end)
insightWeapon:SetScript("OnEvent", InsightWorn)
local insightWatch = CreateFrame("Frame")
FFT.ListenWhile(insightWatch, {{"UNIT_SPELLCAST_SUCCEEDED", "player"}, {"UNIT_COMBAT", "player"}},
    function(db) return db.enabled and db.showInsight and insight.worn end)
insightWatch:SetScript("OnEvent", function(_, event, _, a2, a3)
    local now = GetTime()
    if event == "UNIT_COMBAT" then -- (action, flag: never hidden)
        if Plain(a2) == "HEAL" and Plain(a3) == "CRITICAL" then insight.critAt = now end
        return
    end
    local id = Plain(a3)
    while insight.casts[1] and now - insight.casts[1].t > 1 do table.remove(insight.casts, 1) end
    if type(id) ~= "number" then return end
    local name = Plain(C_Spell.GetSpellName(id))
    insight.casts[#insight.casts + 1] = {t = now, id = id, name = type(name) == "string" and name or nil}
end)
