-- Forever Floating Text's test suite: exact checks, each a short scripted moment of play run
-- through the addon's real code in the fake game (wowstub.lua). Run from the addon's folder:
--   lua5.3 sim/tests.lua     (or lua5.1, the game's)
-- Exits with 1 if any test fails. Every test also fails on any Lua error during it: the fake
-- game's hidden values throw when compared or used in math, as the game's do.
-- The timings in these tests are the ones measured in the author's logs (dates in the names).

local load = loadstring or load -- 5.1's load takes no text
local READ = READ_FILE or function(path)
    local f = assert(io.open(path, "rb"), "can't open " .. path .. " (run from the addon's folder)")
    local text = f:read("*a")
    f:close()
    return text
end
local PRINT = print -- the fake game's print keeps the addon's chat messages instead
local ADDON = "ForeverFloatingText"
local FILES = {"Core.lua", "Spells.lua", "Classes.lua", "Filter.lua", "GameSettings.lua", "Spots.lua", "Heals.lua", "Incoming.lua", "Alerts.lua", "Procs.lua", "Loot.lua", "Notices.lua"}

------------------------------------------------------------------------
-- A fresh game for each test
------------------------------------------------------------------------
local G -- the current test's game

local function NewGame(opt)
    opt = opt or {}
    math.randomseed(1) -- every test with the same numbers, whichever run before it
    assert(load(READ("sim/wowstub.lua"), "@wowstub.lua"))()
    function hooksecurefunc(t, name, fn)
        local orig = t[name]
        t[name] = function(...) local r = orig(...); fn(...); return r end
    end
    MANA, AURA_END = "Mana", "<%s> fades"
    SIM.FontAnswer = nil -- a test sets what the game answers to a font file
    GetFramerate = nil -- a test at another frame rate sets it (and SIM.FRAME) after NewGame
    UnitClass = nil -- not in the stub: no class; a test sets it after NewGame (Shaman())
    GetInventoryItemID = nil -- not in the stub: no weapon known; a test sets it after NewGame
    function UnitPowerType() return 0, "MANA" end
    local feed = {n = 0}
    C_CombatText = {
        GetCurrentEventInfo = function() return unpack(feed, 1, feed.n) end,
        GetActiveUnit = function() return "player" end, SetActiveUnit = function() end,
    }
    local form
    function GetShapeshiftFormID() return form end
    -- Stormstrike's cooldown as the game reports it (isActive / isOnGCD are never secret)
    local cooldown = {isActive = false, isOnGCD = false, startTime = 0, duration = 0}
    C_Spell.GetSpellCooldown = function() return cooldown end
    for k, v in pairs(opt.cvars or {}) do SIM.cvars[k] = v end
    if opt.filters then
        for i, f in ipairs(opt.filters) do Blizzard_CombatLog_Filters.filters[i] = f end
        Blizzard_CombatLog_Filters.currentFilter = opt.currentFilter or 1
    end
    ForeverFloatingTextDB = opt.db or {}
    ForeverFloatingTextLog = opt.log
    local ns = {}
    for _, name in ipairs(FILES) do
        -- opt.without: files left out, as after an update with the game running (new files load only at its start)
        if not (opt.without and opt.without[name]) then assert(load(READ(name), "@" .. name))(ADDON, ns) end
    end
    local FFT = ns.FFT
    -- (1.32.3) what is learned is the character's own: a test's opt.db may have both, opt.shared puts all in the settings
    ForeverFloatingTextCharDB = opt.learned
    if not opt.shared then
        ForeverFloatingTextCharDB = ForeverFloatingTextCharDB or {}
        for _, key in ipairs(FFT.LEARNED) do
            if ForeverFloatingTextDB[key] ~= nil then ForeverFloatingTextCharDB[key], ForeverFloatingTextDB[key] = ForeverFloatingTextDB[key], nil end
        end
    end
    local g = {ns = ns, FFT = FFT, shown = {}, castN = 0, procs = {}}
    local realShow = FFT.Show
    FFT.Show = function(self, plate, text, color, crit, o)
        local args = {}
        for i, a in ipairs(o and o.args or {}) do args[i] = SIM.Reveal(a) end
        g.shown[#g.shown + 1] = {t = SIM.now, plate = plate, text = text, fmt = o and o.fmt, args = args,
            key = o and o.key, color = color, crit = crit, scale = o and o.scale}
        return realShow(self, plate, text, color, crit, o)
    end
    -- (1.31.0) the procs spot (Procs.lua): what was shown there, with hidden names revealed
    local realProc = FFT.ProcShow
    FFT.ProcShow = function(self, key, color, text, fmt, args, seconds)
        local a = {}
        for i, x in ipairs(args or {}) do a[i] = SIM.Reveal(x) end
        g.procs[#g.procs + 1] = {t = SIM.now, key = key, text = text, fmt = fmt, args = a, color = color}
        return realProc(self, key, color, text, fmt, args, seconds)
    end
    SIM.units.player = {guid = "Player-1-0001", name = "You"}
    SIM.AddUnit("nameplate1", {guid = "Creature-0-1-1-1-1-MOB", name = "Mob", enemy = true})
    SIM.AddUnit("nameplate2", {guid = "Creature-0-1-1-1-2-MOB", name = "Mob 2", enemy = true})
    SIM.target = "nameplate1"
    SIM.spells[17364] = {name = "Stormstrike", harmful = true}
    SIM.spells[8042] = {name = "Earth Shock", harmful = true}
    SIM.spells[36936] = {name = "Totemic Recall"}
    SIM.spells[133] = {name = "Fireball", harmful = true}
    SIM.Fire("ADDON_LOADED", ADDON)
    if opt.ownFilter ~= false then FFT:WriteOwnClogFilter() end -- as the addon did at the last logout
    SIM.inCombat = opt.inCombat or false -- a /reload in a fight
    SIM.Fire("PLAYER_LOGIN")
    SlashCmdList.FOREVERFLOATINGTEXT("debug")
    SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    SIM.inCombat = true
    SIM.Fire("PLAYER_REGEN_DISABLED")
    SIM.inCombat = false -- the CVar changes in these tests happen out of combat
    g.feed = feed
    g.SetForm = function(f) form = f end
    g.SetCooldown = function(active, gcd) cooldown = active == nil and nil or {isActive = active, isOnGCD = gcd or false} end
    G = g
    return g
end

-- What happens in the game (times in seconds from the start of the test)
local function At(t, fn) SIM.At(t, fn) end
local function Run(t) SIM.RunUntil(t) end
local function Swing(speed, missed)
    SIM.Fire("PLAYER_SWING", speed or 3.30, 0)
    SIM.ClogLine(missed and "SWING_MISSED" or "SWING_DAMAGE", missed)
end
local function Cast(id, notSent)
    G.castN = G.castN + 1
    local guid = "Cast-3-0-0-" .. id .. "-" .. G.castN
    if not notSent then SIM.Fire("UNIT_SPELLCAST_SENT", "player", "Mob", guid, id) end
    SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
    SIM.ClogLine("SPELL_CAST_SUCCESS")
end
local function Hit(unit, school, flag, amount)
    SIM.Fire("UNIT_COMBAT", unit or "nameplate1", "WOUND", flag or "", SIM.Secret(amount or 100), school or 1)
end
local function Miss(unit, what) SIM.Fire("UNIT_COMBAT", unit or "nameplate1", what or "PARRY", "", SIM.Secret(0), 1) end
local function Line(event, missType) SIM.ClogLine(event, missType) end
local function Feed(kind, ...)
    local v = {...}
    G.feed.n = select("#", ...)
    for i = 1, 8 do G.feed[i] = v[i] end
    SIM.Fire("COMBAT_TEXT_UPDATE", kind)
end
local function HealOn(unit, amount) SIM.Fire("UNIT_COMBAT", unit, "HEAL", "", SIM.Secret(amount), 8) end

-- What the addon did
local function Decisions(what)
    local out = {}
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        if l:find("^%d+%.%d+   " .. what) then out[#out + 1] = l end
    end
    return out
end
local function Shown(key)
    local out = {}
    for _, s in ipairs(G.shown) do if key == nil or s.key == key then out[#out + 1] = s end end
    return out
end
local function Count(list, pattern)
    local n = 0
    for _, l in ipairs(list) do if l:find(pattern, 1, true) then n = n + 1 end end
    return n
end

------------------------------------------------------------------------
-- Checks
------------------------------------------------------------------------
local function Eq(got, want, what)
    if got ~= want then error(("%s: got %s, want %s"):format(what, tostring(got), tostring(want)), 2) end
end
local function Ok(cond, what) if not cond then error(what, 2) end end

local tests = {}
local function Test(name, fn) tests[#tests + 1] = {name = name, fn = fn} end

-- (1.31.70) tests of learning: as for spells Spells.lua doesn't list
local UNLISTED = {["Spells.lua"] = true}

------------------------------------------------------------------------
-- The files and loading
------------------------------------------------------------------------
Test("the .toc lists the files the game loads, in order", function()
    local toc = READ(ADDON .. ".toc")
    local files = {}
    for line in toc:gmatch("[^\r\n]+") do
        if not line:find("^#") and line:find("%S") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
    end
    Eq(table.concat(files, " "), "Core.lua Spells.lua Classes.lua Filter.lua GameSettings.lua Spots.lua Heals.lua Incoming.lua Alerts.lua Procs.lua Loot.lua Notices.lua Options.lua", "files")
    Eq(toc:match("## Interface: (%d+)"), "16001", "made for WoW: Forever")
    Ok(toc:find("## SavedVariables: ForeverFloatingTextDB, ForeverFloatingTextLog", 1, true), "saved variables")
    Ok(toc:find("## SavedVariablesPerCharacter: ForeverFloatingTextCharDB", 1, true), "and each character's own")
    Ok(toc:match("## Version: (%d+%.%d+%.%d+)"), "a version")
    for _, f in ipairs(files) do Ok(load(READ(f), "@" .. f), f .. " compiles") end
end)

Test("it loads with no error, and /fft is its command", function()
    NewGame()
    Eq(SLASH_FOREVERFLOATINGTEXT1, "/fft", "slash command")
    Ok(type(SlashCmdList.FOREVERFLOATINGTEXT) == "function", "slash handler")
    Ok(G.FFT:ClogActive(), "the Combat Log is in use")
end)

------------------------------------------------------------------------
-- Blizzard's settings and the Combat Log filter
------------------------------------------------------------------------
local OWN = {
    floatingCombatTextCombatDamage_v2 = "1", floatingCombatTextCombatHealing_v2 = "1",
    floatingCombatTextCombatLogPeriodicSpells_v2 = "1", floatingCombatTextPetMeleeDamage_v2 = "1",
    floatingCombatTextPetSpellDamage_v2 = "1", floatingCombatTextSpellMechanics_v2 = "1",
    enableFloatingCombatText = "0", floatingCombatTextEnergyGains_v2 = "0",
    floatingCombatTextPeriodicEnergyGains_v2 = "0", floatingCombatTextCombatState_v2 = "0",
}

Test("Blizzard's numbers are hidden while playing, the feed is on", function()
    NewGame({cvars = OWN})
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "damage numbers over mobs")
    Eq(SIM.cvars.floatingCombatTextCombatHealing_v2, "0", "heal numbers")
    Eq(SIM.cvars.enableFloatingCombatText, "1", "the feed's CVar")
    Eq(SIM.cvars.floatingCombatTextPeriodicEnergyGains_v2, "1", "periodic energy gains (the feed)")
end)

Test("every logout puts the player's own settings back, and the next login hides them again", function()
    NewGame({cvars = OWN})
    SIM.Fire("PLAYER_LOGOUT")
    for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k .. " after logout") end
    local cvars, db = {}, ForeverFloatingTextDB
    for k, v in pairs(SIM.cvars) do cvars[k] = v end
    NewGame({cvars = cvars, db = db})
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "hidden again at the next login")
    SIM.inCombat = true -- a /reload in a fight
    SIM.Fire("PLAYER_LOGOUT")
    for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k .. " after a /reload in combat") end
end)

-- (1.33.1) UNIT_COMBAT's amounts are always hidden: the game shortens them itself
Test("\"Abbreviate large numbers\" shortens hidden amounts from 10,000, and leaves the others whole", function()
    local function Drawn(short, amount)
        NewGame()
        ForeverFloatingTextDB.shortNumbers = short
        ForeverFloatingTextDB.damageIcons = false
        At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8, "", amount) end)
        Run(3)
        for _, s in ipairs(Shown()) do if s.text ~= "+Combat" then return tostring(SIM.Reveal(s.text)) end end
    end
    Eq(Drawn(true, 12345), "12.3K", "12,345")
    Eq(Drawn(true, 10000), "10K", "10,000")
    Eq(Drawn(true, 9999), "9999", "under 10,000")
    Eq(Drawn(true, 1500000), "1.5M", "millions")
    Eq(Drawn(false, 12345), "12345", "option off")
end)
Test("large numbers: whole when the game takes no abbreviation rows", function()
    NewGame()
    CreateAbbreviateConfig = function() error("not allowed") end
    Eq(SIM.Reveal(G.ns.FormatAmount(SIM.Secret(12345))), 12345, "hidden")
    Eq(G.ns.FormatAmount(12345), 12345, "readable")
end)

-- (1.33.1) The next login's game: the settings as they are now, some changed meanwhile
local function NextLogin(changed)
    local cvars, db = {}, ForeverFloatingTextDB
    for k, v in pairs(SIM.cvars) do cvars[k] = v end
    for k, v in pairs(changed or {}) do cvars[k] = v end
    NewGame({cvars = cvars, db = db})
end

Test("a Blizzard setting the player changed while the addon was off stays theirs", function()
    NewGame({cvars = OWN})
    SIM.Fire("PLAYER_LOGOUT")
    NextLogin({floatingCombatTextCombatDamage_v2 = "0", enableFloatingCombatText = "1"})
    SIM.Fire("PLAYER_LOGOUT")
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "damage numbers, turned off")
    Eq(SIM.cvars.enableFloatingCombatText, "1", "text over you, turned on")
    Eq(SIM.cvars.floatingCombatTextEnergyGains_v2, "0", "energy gains, not touched")
end)

Test("a Blizzard setting the player changes while playing stays theirs", function()
    NewGame({cvars = OWN})
    SIM.cvars.enableFloatingCombatText = "0" -- as it was before the addon turned it on
    SIM.cvars.floatingCombatTextCombatState_v2 = "1"
    SIM.Fire("PLAYER_LOGOUT")
    Eq(SIM.cvars.floatingCombatTextCombatState_v2, "1", "after logout")
    NextLogin()
    Eq(SIM.cvars.floatingCombatTextCombatState_v2, "0", "hidden again at the next login")
    SIM.cvars.floatingCombatTextCombatState_v2 = "1"
    SlashCmdList.FOREVERFLOATINGTEXT("off")
    Eq(SIM.cvars.floatingCombatTextCombatState_v2, "1", "with the addon turned off")
    Eq(SIM.cvars.enableFloatingCombatText, "0", "text over you")
end)

Test("after a crash the addon's own values aren't taken for the player's", function()
    NewGame({cvars = OWN})
    NextLogin() -- no logout: the game kept the addon's values
    SIM.Fire("PLAYER_LOGOUT")
    for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k) end
end)

Test("a /reload in a fight, and another before it ends: the player's settings are kept", function()
    NewGame({cvars = OWN})
    SIM.inCombat = true
    SIM.Fire("PLAYER_LOGOUT")
    local cvars, db = {}, ForeverFloatingTextDB
    for k, v in pairs(SIM.cvars) do cvars[k] = v end
    NewGame({cvars = cvars, db = db, inCombat = true})
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "hidden in the fight too")
    SIM.Fire("PLAYER_LOGOUT")
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "1", "the player's again")
    NextLogin()
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "hidden after it")
    SIM.Fire("PLAYER_LOGOUT")
    for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k) end
end)

Test("/fft reset puts back every setting the addon changes, and off leaves the defaults", function()
    local changed = {}
    for k, v in pairs(OWN) do changed[k] = v == "1" and "0" or "1" end
    NewGame({cvars = changed})
    C_CVar.GetCVarDefault = function(name) return OWN[name] or "1" end
    SlashCmdList.FOREVERFLOATINGTEXT("reset")
    Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "hidden again while the addon is on")
    SlashCmdList.FOREVERFLOATINGTEXT("off")
    for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k) end
end)

Test("turning the addon off gives Blizzard's settings back at once", function()
    NewGame({cvars = OWN})
    ForeverFloatingTextDB.enabled = false
    G.FFT:ApplyBlizzardText()
    for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k) end
end)

Test("the old OwnCombatText filter is taken over at login and renamed at logout", function()
    NewGame({ownFilter = false, currentFilter = 2, filters = {
        {name = "My actions", settings = {}, colors = {}, filters = {{}}},
        {name = "OwnCombatText", quickButtonName = "OwnCombatText", settings = {}, colors = {}, filters = {{}}},
    }})
    Ok(G.FFT:OwnFilterInUse(), "in use at the first login")
    SIM.Fire("PLAYER_LOGOUT")
    local f = Blizzard_CombatLog_Filters
    Eq(#f.filters, 2, "no second filter")
    Eq(f.filters[2].name, "Forever Floating Text", "renamed")
    Eq(f.currentFilter, 2, "still selected")
end)

------------------------------------------------------------------------
-- Power gains and buffs (the combat text feed)
------------------------------------------------------------------------
-- (1.30.3) resource gains show at the incoming spot: the "+%s" ones there
local function PowerShown()
    local out = {}
    for _, s in ipairs(Shown("incoming")) do if s.fmt and s.fmt:find("^%+%%s") then out[#out + 1] = s end end
    return out
end
Test("Mana Spring ticks show, hidden or not; a gain of 0 doesn't", function()
    NewGame()
    ForeverFloatingTextDB.showPeriodicPower = true -- (1.31.0) off by default
    At(1, function() Feed("PERIODIC_ENERGIZE", 10, "MANA") end)
    At(2, function() Feed("PERIODIC_ENERGIZE", SIM.Secret(10), SIM.Secret("MANA")) end)
    At(3, function() Feed("PERIODIC_ENERGIZE", 0, "MANA") end)
    Run(4)
    local p = PowerShown()
    Eq(#p, 2, "gains shown")
    Eq(p[1].fmt, "+%s Mana", "named by the game's string")
    Eq(p[1].args[1], 10, "the amount")
    Eq(p[2].args[1], "10", "a hidden amount, drawn whole (the game's own text of it, 1.33.1)")
end)

-- (1.32.3) the author's 2026-12-23 log: each Claw's combo point showed as "+1 Energy"
Test("a combo point isn't shown as energy; a real energy gain, and rage in Bear Form, are", function()
    NewGame()
    ENERGY, RAGE, COMBO_POINTS = "Energy", "Rage", "Combo Points"
    local bar = "ENERGY"
    function UnitPowerType() return 3, bar end
    SIM.spells[1082] = {name = "Claw", harmful = true}
    SIM.spells[9850] = {name = "Claw", harmful = true}
    SIM.spells[22829] = {name = "Ferocious Bite", harmful = true}
    local function Hidden(n, token) Feed("ENERGIZE", SIM.Secret(n), SIM.Secret(token)) end
    At(1, function() Hidden(1, "COMBO_POINTS"); Cast(1082) end) -- the gain comes before its cast, as in game
    At(2, function() Hidden(1, "COMBO_POINTS"); Cast(1082); Hidden(1, "COMBO_POINTS") end) -- and Blood Frenzy's
    At(3, function() Feed("ENERGIZE", 1, "COMBO_POINTS") end) -- readable
    Run(4)
    Eq(#PowerShown(), 0, "no combo point")
    At(5, function() Hidden(60, "ENERGY") end) -- with no cast
    At(6, function() Hidden(25, "ENERGY"); Cast(22829) end) -- with a finisher
    At(7, function() bar = "RAGE"; Hidden(5, "RAGE"); Cast(1082) end)
    Run(9)
    local p = PowerShown()
    Eq(#p, 3, "the real gains")
    Eq(p[1].fmt .. p[1].args[1], "+%s Energy60", "energy")
    Eq(p[3].fmt .. p[3].args[1], "+%s Rage5", "rage")
    ENERGY, RAGE, COMBO_POINTS = nil, nil, nil
end)

Test("a gain that comes by UNIT_COMBAT and the feed shows once", function()
    NewGame()
    At(1, function()
        SIM.Fire("UNIT_COMBAT", "player", "ENERGIZE", "", 50, 0)
        Feed("ENERGIZE", 50, "MANA")
    end)
    Run(2)
    Eq(#PowerShown(), 1, "shown once")
end)

Test("buffs gained and faded show at the buffs spot; fades only when chosen", function()
    NewGame()
    ForeverFloatingTextDB.showAuraFades = true
    At(1, function() Feed("SPELL_AURA_START", SIM.Secret("Lightning Shield")) end)
    At(2, function() Feed("SPELL_AURA_END_HARMFUL", "Frost Nova") end)
    At(3, function() Feed("SPELL_AURA_END", nil) end) -- nothing to name: skipped
    Run(4)
    local a = {}
    for _, s in ipairs(Shown("buffs")) do if s.fmt then a[#a + 1] = s end end
    Eq(#a, 2, "auras shown")
    Eq(a[1].fmt, "<%s>", "gained")
    Eq(a[2].fmt, "<%s> fades", "faded, the game's AURA_END")
    for _, s in ipairs(Shown("alerts")) do Ok(not s.fmt, "none at the alerts spot") end
    ForeverFloatingTextDB.showAuraFades = false -- the default (1.31.0)
    At(5, function() Feed("SPELL_AURA_END", SIM.Secret("Lightning Shield")) end)
    Run(6)
    local n = 0
    for _, s in ipairs(Shown("buffs")) do if s.fmt then n = n + 1 end end
    Eq(n, 2, "fades off: not shown")
end)

Test("the UNIT_AURA probe logs added and removed auras, hidden values too, and shows nothing", function()
    NewGame()
    At(1, function()
        SIM.Fire("UNIT_AURA", "player", {addedAuras = {{name = SIM.Secret("Strength of Earth"),
            spellId = SIM.Secret(8076), auraInstanceID = SIM.Secret(41), sourceUnit = SIM.Secret("player"),
            isFromPlayerOrPlayerPet = SIM.Secret(true), isHelpful = SIM.Secret(true), duration = SIM.Secret(0)}}})
    end)
    At(2, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {41}}) end)
    At(3, function() SIM.Fire("UNIT_AURA", "player", {updatedAuraInstanceIDs = {41}}) end) -- not logged
    At(4, function() SIM.Fire("UNIT_AURA", "player", SIM.Secret({})) end)
    Run(5)
    local logged = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        if l:find("UNIT_AURA player", 1, true) then logged = logged + 1 end
        Ok(not l:find("probe failed", 1, true), "probe failed: " .. l)
    end
    Eq(logged, 3, "added, removed, secret info")
    local a = 0
    for _, s in ipairs(Shown("buffs")) do if s.fmt then a = a + 1 end end
    Eq(a, 0, "nothing shown: hidden 'yours' with no cast of yours, a hidden id")
end)

-- Blizzard's CombatText frame, as CombatText.lua: it marks itself lowHealth / lowMana as it crosses
-- 20%, worked out from values hidden from addons, and does nothing while not visible
local function BlizzardCombatText(level)
    local f = SIM.NewFrame("Frame", "CombatText")
    f:RegisterEvent("UNIT_HEALTH")
    f:RegisterEvent("UNIT_POWER_UPDATE")
    f:SetScript("OnEvent", function(self, event, unit)
        if not self:IsVisible() or unit ~= "player" then return end
        if event == "UNIT_HEALTH" then self.lowHealth = level.health <= 0.2 and 1 or nil end
        if event == "UNIT_POWER_UPDATE" then self.lowMana = level.mana <= 0.2 and 1 or nil end
    end)
    return f
end
local function LowTexts()
    local n = {}
    -- (1.31.12) a brief alert, as Blizzard's; never at the procs spot (1.31.0-1.31.11 kept it there)
    for _, s in ipairs(G.procs) do Ok(s.text ~= "Mana Low" and s.text ~= "Health Low", "not kept at the procs spot") end
    for _, s in ipairs(Shown("alerts")) do
        if s.text == "Mana Low" or s.text == "Health Low" then n[#n + 1] = s.text end
    end
    return n
end

Test("low mana / health: Blizzard's frame runs unseen, its warning shows at the alerts spot", function()
    NewGame()
    local level = {health = 1, mana = 1}
    local f = BlizzardCombatText(level)
    G.FFT:ApplyBlizzardCombatTextFrame()
    Ok(f:IsShown() and f:GetAlpha() == 0, "kept shown, unseen")
    At(1, function() level.mana = 0.5; SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    At(2, function() level.mana = 0.19; SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    At(2.5, function() SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end) -- still low: once
    At(3, function() level.mana = 0.25; SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    At(4, function() level.mana = 0.15; SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end) -- within 5 s: not again
    At(10, function() level.mana = 0.5; SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    At(11, function() level.mana = 0.1; SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end) -- again
    At(12, function() level.health = 0.1; SIM.Fire("UNIT_HEALTH", "player") end)
    Run(13)
    local t = LowTexts()
    Eq(#t, 3, "Mana Low twice, Health Low once")
    Eq(t[3], "Health Low", "the game's words")
    -- (1.31.64) Mana Low in your mana gains' blue, Health Low in Blizzard's red
    local colors = {}
    for _, s in ipairs(Shown("alerts")) do
        if s.text == "Mana Low" or s.text == "Health Low" then colors[s.text] = s.color end
    end
    local blue = G.FFT.Color("colorPower")
    Eq(table.concat(colors["Mana Low"], " "), table.concat(blue, " "), "Mana Low: the resource gains' color")
    Eq(colors["Health Low"][1], 1, "Health Low: red")
end)

-- (1.31.6) The author, 2026-11-12: "now that i died, i see mana low health low texts"
Test("low mana / health: not shown while dead, shown again once alive if still low", function()
    CombatText = nil -- the last test's frame: the addon would hook it at login instead of this one
    NewGame()
    local level, dead = {health = 1, mana = 1}, false
    UnitIsDeadOrGhost = function(unit) return unit == "player" and dead end
    local f = BlizzardCombatText(level)
    G.FFT:ApplyBlizzardCombatTextFrame()
    At(1, function() level.health = 0.15; SIM.Fire("UNIT_HEALTH", "player") end)
    Run(1.5)
    Eq(#LowTexts(), 1, "Health Low before dying")
    At(2, function() level.health, level.mana, dead = 0, 0, true; SIM.Fire("PLAYER_DEAD") end)
    At(2.1, function() SIM.Fire("UNIT_HEALTH", "player"); SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    At(3, function() SIM.Fire("PLAYER_ALIVE") end) -- released: a ghost, still dead
    At(3.1, function() SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    Run(4)
    Eq(table.concat(G.FFT:ProcsUp(), " "), "", "nothing up while dead")
    Eq(#LowTexts(), 1, "no Mana Low for dying")
    -- resurrected at the spirit healer, mana still low
    At(20, function() dead, level.health, level.mana = false, 0.5, 0.1; SIM.Fire("PLAYER_UNGHOST") end)
    At(20.1, function() SIM.Fire("UNIT_HEALTH", "player"); SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    Run(21)
    local t = LowTexts()
    Eq(#t, 2, "Mana Low once alive")
    Eq(t[2], "Mana Low", "and no Health Low at half health")
    UnitIsDeadOrGhost = nil
end)

Test("low mana / health off: Blizzard's frame hidden as before, nothing shown", function()
    NewGame()
    ForeverFloatingTextDB.showLowWarnings = false
    local level = {health = 1, mana = 0.1}
    local f = BlizzardCombatText(level)
    G.FFT:ApplyBlizzardCombatTextFrame()
    Ok(not f:IsShown(), "hidden")
    At(1, function() SIM.Fire("UNIT_POWER_UPDATE", "player", "MANA") end)
    Run(2)
    Eq(#LowTexts(), 0, "nothing")
    ForeverFloatingTextDB.showLowWarnings = true
    G.FFT:ApplyBlizzardCombatTextFrame()
    Ok(f:IsShown() and f:GetAlpha() == 0, "turned on again: shown, unseen")
end)

-- 2026-11-10, in game: a `show` written by the addon made Blizzard's combat text fail (tainted)
Test("Blizzard's combat text kinds are only ever cleared, never set by the addon", function()
    NewGame({db = {showAuras = false}})
    BlizzardCombatText({health = 1, mana = 1})
    CombatTextTypeInfo = {
        SPELL_AURA_START = {cvar = "floatingCombatTextAuras_v2", show = "Blizzard's"},
        ENERGIZE = {cvar = "floatingCombatTextEnergyGains_v2", show = "Blizzard's"},
    }
    G.FFT:ApplyBlizzardCombatTextFrame()
    Eq(CombatTextTypeInfo.SPELL_AURA_START.show, "Blizzard's", "buffs off: Blizzard's own value left alone")
    Eq(CombatTextTypeInfo.ENERGIZE.show, nil, "power gains on: cleared")
    ForeverFloatingTextDB.showPower = false
    G.FFT:ApplyBlizzardCombatTextFrame()
    Eq(CombatTextTypeInfo.ENERGIZE.show, nil, "turned off: not set by the addon")
    CombatTextTypeInfo = nil
end)

-- 2026-11-10 12:33 log, 7406.506: the read after combat came 0.03 s into the next fight and failed
Test("your buffs aren't read while the game hides auras", function()
    NewGame()
    C_Secrets = {ShouldAurasBeSecret = function() return true end}
    C_UnitAuras = {GetAuraDataByIndex = function() error("Auras cannot be accessed when secret") end}
    At(1, function() SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(2)
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        Ok(not l:find("read failed", 1, true), "the read was tried: " .. l)
    end
    C_Secrets, C_UnitAuras = nil, nil
end)

local function AllAuras()
    ForeverFloatingTextDB.showAuraFades, ForeverFloatingTextDB.showTotemBuffs = true, true
end

-- totem buffs (2026-11-10 08:10 log, out of combat): UNIT_AURA only, the feed brings nothing
local function TotemAura(name, id, extra)
    local a = {name = name, spellId = 8162, auraInstanceID = id, sourceUnit = "nameplate2",
        isFromPlayerOrPlayerPet = true, isHelpful = true, duration = 0}
    for k, v in pairs(extra or {}) do a[k] = v end
    return a
end
local function AuraTexts()
    local out = {}
    for _, s in ipairs(Shown("buffs")) do -- (1.31.0) their own spot
        if s.fmt then out[#out + 1] = s.fmt:gsub("%%s", tostring(s.args and s.args[1])) end
    end
    return out
end

Test("a totem's buff shows when placed and fades when recalled", function()
    NewGame()
    AllAuras() -- (1.31.0) fades and totem buffs are off by default
    At(1, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 515)}}) end)
    At(2, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Healing Stream", 517, {sourceUnit = "player"})}}) end)
    At(4, function() Cast(36936); SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {515, 517}}) end)
    At(5, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {513}}) end) -- from before: no name
    Run(6)
    local t = AuraTexts()
    Eq(#t, 4, "two gained, two faded")
    Eq(t[1], "<Strength of Earth>", "gained")
    Eq(t[3], "<Strength of Earth> fades", "faded, the game's AURA_END")
end)

-- 2026-11-10 10:31 log, 159.203: Grounding Totem's buff "from nil, mine false" before its totem's plate
Test("a buff with no source in your cast's frame is yours (Grounding Totem); elsewhere not", function()
    NewGame()
    AllAuras() -- (1.31.0) fades and totem buffs are off by default
    local function NoSource(name, id)
        local a = TotemAura(name, id, {isFromPlayerOrPlayerPet = false})
        a.sourceUnit = nil
        return a
    end
    At(1, function() Cast(8177); SIM.Fire("UNIT_AURA", "player", {addedAuras = {NoSource("Grounding Totem", 63)}}) end)
    At(3, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {NoSource("Someone's", 64)}}) end)
    At(5, function() Cast(36936); SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {63, 64}}) end)
    Run(6)
    local t = AuraTexts()
    Eq(#t, 2, "Grounding gained and faded only")
    Eq(t[1], "<Grounding Totem>", "gained")
    Eq(t[2], "<Grounding Totem> fades", "faded")
end)

-- 2026-11-10 10:36 log: in combat the whole added / removed list is hidden
local function TotemSpells()
    SIM.spells[8160] = {name = "Strength of Earth Totem"}
    SIM.spells[5394] = {name = "Healing Stream Totem"}
    SIM.spells[6363] = {name = "Searing Totem"}
    SIM.spells[66842] = {name = "Call of the Elements"}
    SIM.spells[36936] = {name = "Totemic Recall"}
end
local function HiddenAdd() SIM.Fire("UNIT_AURA", "player", {addedAuras = SIM.Secret({})}) end
local function HiddenRemove() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = SIM.Secret({})}) end

Test("in combat (all hidden), a totem's buff and its recall show what was learned out of combat", function()
    NewGame()
    AllAuras() -- (1.31.0) fades and totem buffs are off by default
    TotemSpells()
    -- (1.31.16) what a cast removes counts once seen twice
    At(1, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 70)}}) end)
    At(2, function() Cast(36936); SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {70}}) end)
    At(3, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 71)}}) end)
    At(4, function() Cast(36936); SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {71}}) end)
    At(5, function() Cast(8160); HiddenAdd() end)
    At(7, function() Cast(36936); HiddenRemove() end)
    At(8, function() Cast(36936); HiddenRemove() end) -- nothing up any more
    Run(9)
    local t = AuraTexts()
    Eq(#t, 6, "gained and faded, three times")
    Eq(t[5], "<Strength of Earth>", "in combat, gained")
    Eq(t[6], "<Strength of Earth> fades", "in combat, faded")
    Ok(ForeverFloatingTextCharDB.auraCasts["Strength of Earth Totem"].gives == "Strength of Earth", "kept in the saved variables")
    Eq(ForeverFloatingTextCharDB.auraCasts["Totemic Recall"].removes["Strength of Earth"], 2, "the recall seen removing it twice")
end)

-- (1.31.16) The author's saved list, 2026-11-14: Skinning "removing" Flurry and Improved Stormstrike,
-- Ghost Wolf a paladin's aura: buffs that ran out within 0.15 s of the cast, each learned from that
-- one moment and then told as faded in a fight. Only a buff one of your casts adds, seen twice.
Test("a buff that only ran out as you cast isn't learned as removed by the cast", function()
    NewGame({db = {auraCasts = {
        Skinning = {removes = {Flurry = true, ["Strength of Earth"] = true}},
        ["Strength of Earth Totem"] = {gives = "Strength of Earth", removes = {}, totem = true},
    }}})
    AllAuras()
    TotemSpells()
    SIM.spells[8613] = {name = "Skinning"}
    SIM.spells[2645] = {name = "Ghost Wolf"}
    local function Mine(name, id) return TotemAura(name, id, {duration = 15, sourceUnit = "player"}) end
    -- out of combat: Flurry runs out as you cast Ghost Wolf; your totem's buff goes once with it too
    At(1, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {Mine("Flurry", 90)}}) end)
    At(2, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 91)}}) end)
    At(3, function() Cast(2645); SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {90, 91}}) end)
    Run(4)
    local saved = ForeverFloatingTextCharDB.auraCasts
    Ok(not (saved["Ghost Wolf"] and saved["Ghost Wolf"].removes.Flurry), "Flurry isn't a buff a cast of yours adds: not learned")
    Eq(saved["Ghost Wolf"].removes["Strength of Earth"], 1, "the totem's buff: seen once, not yet counted")
    -- in a fight: buffs back up, a hidden removal as you cast Ghost Wolf, then Skinning
    At(5, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 92)}}) end)
    At(5.5, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {Mine("Flurry", 93)}}) end)
    Run(6)
    local before = #AuraTexts()
    At(7, function() Cast(2645); HiddenRemove() end)
    At(8, function() Cast(8613); HiddenRemove() end)
    Run(9)
    Eq(#AuraTexts(), before, "no fade told for one sighting, nor for entries saved before")
    Eq(saved.Skinning.removes.Flurry, nil, "the saved entry for a buff no cast adds is dropped")
    Eq(saved.Skinning.removes["Strength of Earth"], 1, "one for a buff a cast adds counts as seen once")
end)

-- (1.31.4) each rank has a spell ID of its own (the author's game files: Searing Totem 3606,
-- Searing Totem III 6351): what one rank learned holds for the next
Test("a totem's buff learned by one rank shows in combat for a new rank; old ID entries move to the name", function()
    NewGame({db = {auraCasts = {
        [8160] = {gives = "Strength of Earth", removes = {}, totem = true}, -- saved by ID before 1.31.4
        [8161] = {removes = {Drink = true}},                                -- its rank 2, also by ID
        [99999] = {gives = "Something", removes = {}},                      -- no name to be read: stays
    }}})
    AllAuras()
    TotemSpells()
    SIM.spells[8161] = {name = "Strength of Earth Totem"} -- the next rank
    At(1, function() Cast(8161); HiddenAdd() end)
    Run(2)
    local t = AuraTexts()
    Eq(t[1], "<Strength of Earth>", "the new rank's buff, in combat, never learned for its ID")
    local saved = ForeverFloatingTextCharDB.auraCasts
    Eq(saved["Strength of Earth Totem"].gives, "Strength of Earth", "moved to the name")
    Ok(saved["Strength of Earth Totem"].removes.Drink and saved["Strength of Earth Totem"].totem, "ranks merged")
    Ok(not saved[8160] and not saved[8161], "the ID entries gone")
    Ok(saved[99999] ~= nil, "one with no readable name kept")
end)

Test("Call of the Elements: each buff learned for its own totem, then shown in combat", function()
    NewGame()
    AllAuras() -- (1.31.0) fades and totem buffs are off by default
    TotemSpells()
    local function CotE() Cast(66842); Cast(6363, true); Cast(8160, true); Cast(5394, true) end
    At(1, function()
        CotE()
        SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 80), TotemAura("Healing Stream", 81)}})
    end)
    At(3, function() CotE() end)
    At(3.1, function() HiddenAdd() end) -- 0.10 s after, as in the 08:10 log
    Run(4)
    local t = AuraTexts()
    Eq(#t, 4, "two out of combat, two in combat")
    Eq(ForeverFloatingTextCharDB.auraCasts["Healing Stream Totem"].gives, "Healing Stream", "learned by name")
    Ok(not ForeverFloatingTextCharDB.auraCasts["Searing Totem"], "Searing Totem gives nothing")
end)

Test("in combat: nothing learned, or a hidden change with no cast of yours (out of range): nothing", function()
    NewGame()
    TotemSpells()
    At(1, function() Cast(8160); HiddenAdd() end) -- never seen out of combat
    At(3, function() HiddenRemove() end)
    Run(4)
    Eq(#AuraTexts(), 0, "nothing")
end)

-- 10:31 log, 117.923: a buff from before the /reload faded with no name
Test("your buffs at load are read, so they can fade by name", function()
    NewGame()
    AllAuras() -- (1.31.0) fades and totem buffs are off by default
    local now = {TotemAura("Strength of Earth", 11), TotemAura("Blessing of Wisdom", 12, {isFromPlayerOrPlayerPet = false})}
    C_UnitAuras = {GetAuraDataByIndex = function(unit, i) return unit == "player" and now[i] or nil end}
    At(1, function() SIM.Fire("PLAYER_ENTERING_WORLD") end)
    At(2, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {11, 12}}) end)
    Run(3)
    local t = AuraTexts()
    Eq(#t, 1, "yours only")
    Eq(t[1], "<Strength of Earth> fades", "faded by name")
end)

Test("a buff the feed shows too (Ghost Wolf) shows once, gained and faded", function()
    NewGame()
    AllAuras() -- (1.31.0) fades and totem buffs are off by default
    At(1, function()
        Feed("SPELL_AURA_START", SIM.Secret("Ghost Wolf"))
        SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Ghost Wolf", 600, {sourceUnit = "player"})}})
    end)
    At(3, function()
        SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {600}})
        Feed("SPELL_AURA_END", SIM.Secret("Ghost Wolf")) -- after it in the frame
    end)
    Run(4)
    Eq(#AuraTexts(), 2, "the feed's two only")
end)

Test("someone else's buff, or a debuff, from UNIT_AURA: nothing", function()
    NewGame()
    At(1, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 700, {isFromPlayerOrPlayerPet = false})}}) end)
    At(2, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Frost Nova", 701, {isHelpful = false})}}) end)
    At(3, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {700, 701}}) end)
    Run(4)
    Eq(#AuraTexts(), 0, "nothing")
end)

Test("hidden values (in combat): yours only in your cast's frame, and no fade without an id", function()
    NewGame()
    local hidden = {isFromPlayerOrPlayerPet = SIM.Secret(true), auraInstanceID = SIM.Secret(800)}
    At(1, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura(SIM.Secret("Strength of Earth"), nil, hidden)}}) end)
    At(1.1, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura(SIM.Secret("Healing Stream"), nil, hidden)}}) end)
    At(3, function() SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura(SIM.Secret("Someone's"), nil, hidden)}}) end)
    At(4, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {SIM.Secret(800)}}) end)
    Run(5)
    Eq(#AuraTexts(), 2, "the two in the cast's frame (up to 0.15 s)")
end)

------------------------------------------------------------------------
-- Heals on you
------------------------------------------------------------------------
Test("a direct heal from someone else shows who healed you", function()
    NewGame()
    At(1, function() Feed("HEAL", SIM.Secret("Priest"), SIM.Secret(420)); HealOn("player", 420) end)
    Run(2)
    local s = Shown("incoming")
    Eq(#s, 1, "one heal")
    Eq(s[1].fmt, "+%s [%s]", "with the name")
    Eq(s[1].args[2], "Priest", "the healer")
end)

Test("a heal-over-time tick from someone else has no name", function()
    NewGame()
    At(1, function() Feed("PERIODIC_HEAL", SIM.Secret("Priest"), SIM.Secret(30)); HealOn("player", 30) end)
    Run(2)
    Eq(Shown("incoming")[1].fmt, "+%s", "no name")
end)

Test("two heals close together get no names: which is whose can't be told", function()
    NewGame()
    At(1, function() Line("SPELL_PERIODIC_HEAL"); Feed("PERIODIC_HEAL", SIM.Secret("You"), SIM.Secret(14)); HealOn("player", 14) end)
    At(1.05, function() Feed("HEAL", SIM.Secret("Priest"), SIM.Secret(420)); HealOn("player", 420) end)
    Run(2)
    Eq(Shown("incoming")[1].fmt, "+%s", "no name")
end)

Test("two heals on you in one frame both show; one heal seen as player and target shows once", function()
    NewGame()
    At(1, function() Line("SPELL_PERIODIC_HEAL"); HealOn("player", 14); HealOn("player", 420) end)
    At(3, function() SIM.target = "player"; HealOn("player", 300); HealOn("target", 300) end)
    Run(4)
    Eq(#Shown("damage"), 1, "your own tick, with your heals (the damage spot)")
    Eq(#Shown("incoming"), 2, "the other heal, and the one seen twice once")
end)

-- (1.31.40) The author's 2026-11-27 dungeon log, 517485.942: a mob healed itself in the frame of a
-- Chain Heal and took one of its three lines; the jump on a groupmate was left out.
Test("a mob's heal on itself never takes your heal line: the groupmate's heal does", function()
    NewGame()
    SIM.inGroup = true
    SIM.AddUnit("party1", {guid = "Player-1-000A", name = "Friend"})
    At(1, function() Line("SPELL_HEAL"); HealOn("nameplate1", 314); HealOn("party1", 336) end)
    Run(2)
    local s = Shown("damage")[1]
    Eq(#Shown("damage"), 1, "one heal shown, at the damage spot: your groupmate has no nameplate")
    for _, x in ipairs(Shown()) do Ok(not x.plate, "nothing over the mob") end
    Eq(s.args[1], "336", "the groupmate's heal")
    Eq(s.args[2], "Friend", "with the name")
    local log = table.concat(ForeverFloatingTextLog.lines, "\n")
    Ok(log:find("nameplate1 heal .-: not yours %(a unit you can attack%)"), "the mob's heal: not yours, said why")
end)

Test("with more heals than lines, someone of your group goes before a unit with only a nameplate", function()
    NewGame()
    SIM.inGroup = true
    SIM.AddUnit("party1", {guid = "Player-1-000A", name = "Friend"})
    SIM.AddUnit("nameplate3", {guid = "Creature-0-1-1-1-3-PET", name = "Someone's pet", enemy = false})
    SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    At(1, function() Line("SPELL_HEAL"); HealOn("nameplate3", 50); HealOn("party1", 336) end)
    Run(2)
    for _, x in ipairs(Shown()) do Ok(not x.plate, "nothing over the nameplate") end
    Eq(#Shown("damage"), 1, "one line, one heal shown")
    Eq(Shown("damage")[1].args[2], "Friend", "the groupmate's")
end)

-- (1.31.66) damage your pet takes: UNIT_COMBAT for "pet" (Blizzard's PetFrame.lua draws it too)
Test("your pet's damage taken and avoided attacks show at the incoming position, \"Pet -123\"", function()
    NewGame()
    local function OnPet(action, flag, amount) SIM.Fire("UNIT_COMBAT", "pet", action, flag, SIM.Secret(amount), 1) end
    At(1, function() OnPet("WOUND", "", 120) end)
    At(2, function() OnPet("DODGE", "", 0) end)
    At(3, function() OnPet("WOUND", "CRITICAL", 300) end)
    At(4, function() ForeverFloatingTextDB.showPetIncoming = false; OnPet("WOUND", "", 90) end)
    Run(5)
    local fmts, crit = {}, {}
    for _, s in ipairs(Shown("incoming")) do fmts[#fmts + 1] = tostring(s.fmt); crit[#crit + 1] = tostring(s.crit) end
    Eq(table.concat(fmts, " | "), "Pet -%s | Pet %s | Pet -%s", "shown, the last one off")
    Eq(table.concat(crit, " "), "false false true", "its crit as a crit")
    Eq(Shown("incoming")[1].color, G.FFT.Color("colorPet"), "in the pet color")
    Eq(Count(ForeverFloatingTextLog.lines, " pet WOUND "), 2, "logged while shown, for replays")
end)

-- (1.31.63) icons on your heals (Heals.lua, HealIcon); the author's 2026-11-27 healer log
local function CastOn(id, target)
    G.castN = G.castN + 1
    local guid = "Cast-3-0-0-" .. id .. "-" .. G.castN
    SIM.Fire("UNIT_SPELLCAST_SENT", "player", target, guid, id)
    SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
end
local function HealFmts()
    local out = {}
    for _, s in ipairs(Shown("damage")) do out[#out + 1] = tostring(s.fmt) end
    return table.concat(out, " | ")
end
local function TwoFriends()
    SIM.inGroup = true
    SIM.AddUnit("party1", {guid = "Player-1-000A", name = "Friend"})
    SIM.AddUnit("party2", {guid = "Player-1-000B", name = "Other"})
end

Test("heal icons: a heal's in its cast's frame on its target, Chain Heal's jumps on anyone; none on another", function()
    NewGame()
    TwoFriends()
    SIM.spells[331] = {name = "Healing Wave", helpful = true, icon = 2001}
    SIM.spells[1064] = {name = "Chain Heal", helpful = true, icon = 2002}
    At(1, function() CastOn(331, "Friend"); Line("SPELL_HEAL"); HealOn("party1", 500) end)
    At(3, function() CastOn(1064, "Friend"); Line("SPELL_HEAL"); Line("SPELL_HEAL"); HealOn("party1", 400); HealOn("party2", 200) end)
    At(5, function() CastOn(331, "Friend"); Line("SPELL_HEAL"); HealOn("party2", 300) end) -- its line, on another
    At(7, function() Line("SPELL_HEAL"); HealOn("party1", 100) end)                       -- no cast of yours
    Run(8)
    Eq(HealFmts(), "|T2001:0|t +%s %s | |T2002:0|t +%s %s | |T2002:0|t +%s %s | +%s %s | +%s %s", "icons")
end)

-- (1.31.65) heal icons have their own setting (healIcons, Healing page), apart from damage's
Test("heal icons: off by their own setting, while your damage keeps its icons", function()
    NewGame()
    TwoFriends()
    SIM.spells[331] = {name = "Healing Wave", helpful = true, icon = 2001}
    SIM.spells[8042].icon = 1002
    ForeverFloatingTextCharDB.spellSchools = {["Earth Shock"] = 8}
    ForeverFloatingTextDB.healIcons = false
    At(1, function() CastOn(331, "Friend"); Line("SPELL_HEAL"); HealOn("party1", 500) end)
    At(3, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    Run(4)
    Eq(HealFmts(), "+%s %s", "the heal without its icon")
    Eq(Count(Decisions("show"), "; icon Earth Shock)"), 1, "the damage with its icon")
    local fmts = {}
    for _, s in ipairs(G.shown) do if s.key ~= "alerts" then fmts[#fmts + 1] = tostring(s.fmt) end end
    Eq(fmts[#fmts], "|T1002:0|t %s", "drawn with it")
end)

Test("heal icons: a tick on its spell's beat, learned from three casts' votes; off the beat or a second on it, none", function()
    NewGame()
    TwoFriends()
    SIM.spells[61295] = {name = "Riptide", helpful = true, icon = 2003}
    local function Tick(unit) Line("SPELL_PERIODIC_HEAL"); HealOn(unit or "party1", 80) end
    for _, at in ipairs({1, 12, 23}) do                            -- three casts, each a vote for 3 s
        At(at, function() CastOn(61295, "Friend") end)
        for _, o in ipairs({3, 6, 9}) do At(at + o, function() Tick() end) end
    end
    At(40, function() CastOn(61295, "Friend") end)
    At(43, function() Tick() end)
    At(44, function() Tick() end)                                  -- a totem's, off the beat
    At(45, function() Tick("party2") end)                          -- on someone it wasn't cast on
    At(46, function() Tick() end)
    At(46.05, function() Tick() end)                               -- a second tick on that beat
    Run(48)
    local I, N = "|T2003:0|t +%s %s", "+%s %s"
    Eq(HealFmts(), table.concat({N, N, N, N, N, N, N, N, I, I, N, N, I, N}, " | "), "icons from the third vote's tick")
    Eq(ForeverFloatingTextCharDB.healTickers.Riptide, 3, "the period learned")
end)

-- the healer log: Healing Stream Totem's ticks (every 2 s, from the totem) on someone his Cure Disease had
-- found nothing on took Cure Disease's icon before ticks had to keep a learned beat
Test("heal icons: a totem's ticks on someone you cast a cure on: off the cure's beat, never learned", function()
    NewGame()
    TwoFriends()
    SIM.spells[2870] = {name = "Cure Disease", helpful = true, icon = 2004}
    At(1, function() CastOn(2870, "Friend") end)
    At(11, function() CastOn(2870, "Friend") end)
    for t = 1.7, 20, 2 do At(t, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end) end
    Run(21)
    Eq(Count({HealFmts()}, "|T"), 0, "no icon")
    Eq((ForeverFloatingTextCharDB.healTickers or {})["Cure Disease"], nil, "nothing learned")
end)

Test("heal icons: a cure that cured (its line in its frame) is never a tick's spell", function()
    NewGame()
    TwoFriends()
    SIM.spells[2870] = {name = "Cure Disease", helpful = true, icon = 2004}
    ForeverFloatingTextCharDB.healTickers = {["Cure Disease"] = 2} -- as if learned
    At(1, function() Line("SPELL_DISPEL", "DEBUFF"); CastOn(2870, "Friend") end)
    At(3, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end)
    At(5, function() CastOn(2870, "Friend") end)
    At(7, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end)
    Run(8)
    Eq(HealFmts(), "+%s %s | |T2004:0|t +%s %s", "none after the cure that cured; one after the one that didn't")
end)

-- (1.31.67) outdoors ticks land up to ~0.1 s off their beat (the author's 2026-12-11 druid log and
-- its game file: Rejuvenation's ticks 2.954, 6.011, 10.010... after their casts)
local function RejuvCasts(at, offs)
    At(at, function() CastOn(774, "Friend") end)
    for _, o in ipairs(offs) do At(at + o, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end) end
end
local REJUV = {{2.954, 6.011, 9.010, 12.010}, {3.001, 5.963, 8.966, 11.985}, {3.015, 6.007, 8.97, 12.043}}

Test("heal icons: outdoors a tick up to 0.12 s off its beat has its spell's; the period learned whole", function()
    NewGame({without = UNLISTED})
    TwoFriends()
    SIM.instance = false
    SIM.spells[774] = {name = "Rejuvenation", helpful = true, icon = 2005}
    RejuvCasts(1, REJUV[1]); RejuvCasts(20, REJUV[2]); RejuvCasts(40, REJUV[3])
    RejuvCasts(60, REJUV[1]); RejuvCasts(80, REJUV[2])
    Run(95)
    local I, N = "|T2005:0|t +%s %s", "+%s %s"
    Eq(HealFmts(), table.concat({N, N, N, N, N, N, N, N, N, N, I, I, I, I, I, I, I, I, I, I}, " | "),
        "icons from the third vote (the third cast's third tick)")
    Eq(ForeverFloatingTextCharDB.healTickers.Rejuvenation, 3, "the period: a whole number of seconds")
    Eq(Count(ForeverFloatingTextLog.lines, "  instance: false"), 1, "where it is, logged once")
end)

-- (1.32.1) 0.035 s, a frame either side (0.02 before): the author's 2026-12-15 raid, Riptide's lines
-- up to 0.034 s off its beat while the game's file had its ticks within 0.02 s
Test("heal icons: inside an instance a tick keeps within 0.035 s of its beat", function()
    NewGame({without = UNLISTED})
    TwoFriends()
    SIM.instance = true
    SIM.spells[774] = {name = "Rejuvenation", helpful = true, icon = 2005}
    RejuvCasts(1, REJUV[1]); RejuvCasts(20, REJUV[2]); RejuvCasts(40, REJUV[3])
    RejuvCasts(60, REJUV[1]); RejuvCasts(80, REJUV[2])
    Run(95)
    local I, N = "|T2005:0|t +%s %s", "+%s %s"
    -- learned as outdoors (votes fit within 0.12), at the third cast's third tick (8.967, -0.033); then
    -- on the 1/60 s clock 12.033, 6.000, 9.000, 12.000, 3.000, 11.983 have it; 2.950, 5.950, 8.950 not
    Eq(HealFmts(), table.concat({N, N, N, N, N, N, N, N, N, N, I, I, N, I, I, I, I, N, N, I}, " | "), "icons")
end)

-- (1.31.67) the old rule took any tick with one at twice its time: with the first tick's line
-- missing, ticks at 6 and 12 s taught a 6 s period (the author's saved Riptide 5.966)
Test("heal icons: a cast votes only for a period with ticks on its first three steps: never doubled", function()
    NewGame()
    TwoFriends()
    SIM.instance = false
    SIM.spells[61295] = {name = "Riptide", helpful = true, icon = 2003}
    for _, at in ipairs({1, 20}) do
        At(at, function() CastOn(61295, "Friend") end)
        for _, o in ipairs({6, 9, 12}) do At(at + o, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end) end
    end
    Run(35)
    Eq((ForeverFloatingTextCharDB.healTickers or {}).Riptide, nil, "nothing learned")
    Eq(Count({HealFmts()}, "|T"), 0, "no icon")
end)

-- (1.31.67) the healer replay: Healing Stream Totem ticks every unit every 2 s; a totem tick 1.5 s
-- after a Riptide cast and Riptide's own at 3.0 taught "every 1.5 s" by the first two ticks, and
-- 11 totem ticks took Riptide's icon. Votes: the casts with a totem tick in step vote 2, the rest 3.
Test("heal icons: a totem ticking the unit between a spell's ticks: the spell's own period wins", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.spells[61295] = {name = "Riptide", helpful = true, icon = 2003}
    local ticks = {}
    for t = 0.5, 120, 2 do ticks[#ticks + 1] = t end           -- the totem's
    -- casts 1.5 / 0.0 (in step: votes 2) / 1.0 / 1.5 / 0.5 s after a totem tick
    for _, at in ipairs({2, 24.5, 47.5, 72, 95}) do
        At(at, function() CastOn(61295, "Friend") end)
        for k = 1, 5 do ticks[#ticks + 1] = at + 3 * k end       -- Riptide's
    end
    table.sort(ticks)
    for _, t in ipairs(ticks) do At(t, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end) end
    Run(115)
    Eq(ForeverFloatingTextCharDB.healTickers.Riptide, 3, "Riptide's period")
    Eq(Count(ForeverFloatingTextLog.lines, "Riptide ticks every 1.5s"), 0, "never 1.5 s")
end)

Test("heal icons: a wrong period kept from before is replaced once casts vote against it", function()
    NewGame()
    TwoFriends()
    SIM.instance = false
    SIM.spells[61295] = {name = "Riptide", helpful = true, icon = 2003}
    ForeverFloatingTextCharDB.healTickers = {Riptide = 1.5}
    for _, at in ipairs({1, 20, 40}) do
        At(at, function() CastOn(61295, "Friend") end)
        for _, o in ipairs({3, 6, 9, 12}) do At(at + o, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end) end
    end
    Run(55)
    Eq(ForeverFloatingTextCharDB.healTickers.Riptide, 3, "replaced")
    Eq(Count(ForeverFloatingTextLog.lines, ", was 1.5"), 1, "logged")
end)

-- (1.32.1) the author's 2026-12-15 raid (Heals.lua CanHealHere, LINE_LATE, SpellBeat, the healing totem, Refuse)
local function ThreeFriends()
    TwoFriends()
    SIM.AddUnit("party3", {guid = "Player-1-000C", name = "Third"})
end
local function ShownOn()
    local out = {}
    for _, s in ipairs(Shown("damage")) do out[#out + 1] = tostring(s.args[2]) end
    return table.concat(out, " ")
end

Test("heal icons: a cast in the line's frame that can't be its heal (Water Shield, Riptide on another) leaves it to the one that can", function()
    NewGame()
    ThreeFriends()
    SIM.spells[331] = {name = "Healing Wave", helpful = true, icon = 2001}
    SIM.spells[1064] = {name = "Chain Heal", helpful = true, icon = 2002}
    SIM.spells[408521] = {name = "Riptide", helpful = true, icon = 2003}
    SIM.spells[408510] = {name = "Water Shield", helpful = true, icon = 2007}
    At(1, function()                                                  -- Chain Heal on Friend jumping to Third, Riptide on Other
        CastOn(1064, "Friend"); CastOn(408521, "Other")
        Line("SPELL_HEAL"); Line("SPELL_HEAL"); Line("SPELL_HEAL")
        HealOn("party1", 400); HealOn("party3", 200); HealOn("party2", 300)
    end)
    At(3, function() CastOn(331, "Friend"); CastOn(408510, SIM.units.player.name); Line("SPELL_HEAL"); HealOn("party1", 500) end)
    Run(4)
    -- Other's: Chain Heal's jump or Riptide's heal, which can't be told
    Eq(HealFmts(), "|T2002:0|t +%s %s | +%s %s | |T2002:0|t +%s %s | |T2001:0|t +%s %s", "icons")
end)

Test("heal icons: a heal line a frame after its cast has the cast's icon, on its target only", function()
    NewGame()
    TwoFriends()
    SIM.spells[331] = {name = "Healing Wave", helpful = true, icon = 2001}
    At(1, function() CastOn(331, "Friend") end)
    At(1.017, function() Line("SPELL_HEAL"); HealOn("party1", 500) end)
    At(3, function() CastOn(331, "Friend") end)
    At(3.017, function() Line("SPELL_HEAL"); HealOn("party2", 500) end)
    At(5, function() CastOn(331, "Friend") end)
    At(5.05, function() Line("SPELL_HEAL"); HealOn("party1", 500) end) -- three frames after
    Run(6)
    Eq(HealFmts(), "|T2001:0|t +%s %s | +%s %s | +%s %s", "icons")
end)

Test("heal icons: a tick on a beat after the spell's last (Riptide's 6th and 7th) isn't the spell's", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.spells[408521] = {name = "Riptide", helpful = true, icon = 2003}
    At(1, function() CastOn(408521, "Friend") end)
    for k = 1, 7 do At(1 + 3 * k, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 80) end) end
    Run(23)
    local I, N = "|T2003:0|t +%s %s", "+%s %s"
    Eq(HealFmts(), table.concat({I, I, I, I, I, N, N}, " | "), "five ticks")
end)

Test("heal icons: Healing Stream Totem's ticks on your party while it is out, where nothing else of yours ticks", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}   -- in game neither helpful nor harmful
    SIM.spells[36936] = {name = "Totemic Recall", icon = 2011}
    SIM.spells[408521] = {name = "Riptide", helpful = true, icon = 2003}
    SIM.spells[16188] = {name = "Nature's Swiftness", helpful = true, icon = 2012}
    local function Tick(unit) Line("SPELL_PERIODIC_HEAL"); HealOn(unit, 80) end
    At(1, function() CastOn(10463, nil); CastOn(16188, nil) end)         -- a spell that never heals doesn't hide it
    At(2.5, function() Tick("party1") end)                                -- the totem's
    At(4, function() CastOn(408521, "Friend"); Line("SPELL_HEAL"); HealOn("party1", 300) end)
    At(4.5, function() Tick("party2") end)                                -- the totem's
    At(6.5, function() Tick("party1") end)                                -- the totem's, off Riptide's beat
    At(7, function() Tick("party1") end)                                  -- Riptide's
    At(10, function() Tick("party1") end)                                 -- Riptide's
    At(10.05, function() Tick("party1") end)                              -- the totem's or Riptide's: can't be told
    -- (1.32.2) inside an instance 0.15 s after Riptide's beat is the totem's (Riptide keeps within 0.02 s)
    At(10.15, function() Tick("party1") end)
    At(12, function() CastOn(36936, nil) end)
    At(12.5, function() Tick("party2") end)                               -- the totem is away
    Run(14)
    local H, R, N = "|T2010:0|t +%s %s", "|T2003:0|t +%s %s", "+%s %s"
    Eq(HealFmts(), table.concat({H, R, H, H, R, R, N, H, N}, " | "), "icons")
end)

-- (1.32.2) the author's 2026-12-16 dungeon: Riptide ticked in its cast's own frame (49 of 49 casts), and
-- 27 of those ticks were shown with the totem's icon
Test("heal icons: a tick in its cast's own frame is Riptide's (it ticks at its cast); one in another HoT's cast frame has no icon", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}
    SIM.spells[408521] = {name = "Riptide", helpful = true, icon = 2003}
    SIM.spells[774] = {name = "Rejuvenation", helpful = true, icon = 2004}
    local function Tick(unit) Line("SPELL_PERIODIC_HEAL"); HealOn(unit, 80) end
    At(1, function() CastOn(10463, nil) end)
    At(2, function() CastOn(408521, "Friend"); Tick("party1") end)      -- Riptide's, at its cast
    At(5, function() Tick("party1") end)                                -- Riptide's
    At(6, function() CastOn(774, "Other"); Tick("party2") end)          -- the totem's, or Rejuvenation's if it ever did
    At(7.5, function() Tick("party2") end)                              -- the totem's
    Run(9)
    local H, R, N = "|T2010:0|t +%s %s", "|T2003:0|t +%s %s", "+%s %s"
    Eq(HealFmts(), table.concat({R, R, N, H}, " | "), "icons")
end)

-- (1.32.2) the author's 2026-12-12 dungeon (a Drink before the pull) and 2026-12-15 raid ("(DNT) Bounce",
-- cast by the game with no UNIT_SPELLCAST_SENT): each kept the totem's ticks from their icon for 30 s
Test("heal icons: a Drink cast on no one, or a spell the game cast itself, doesn't keep the totem's ticks from its icon", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}
    SIM.spells[430] = {name = "Drink", helpful = true, icon = 2013}
    SIM.spells[1295324] = {name = "(DNT) Bounce", helpful = true, icon = 2014}
    local function Tick(unit) Line("SPELL_PERIODIC_HEAL"); HealOn(unit, 80) end
    At(1, function() CastOn(10463, nil) end)
    At(1.5, function() CastOn(430, SIM.Secret("")) end)                           -- on no one: hidden, as in game (1.33.1)
    At(2, function() SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-1295324-99", 1295324) end)
    At(2.7, function() Tick("party1") end)                                         -- the totem's
    At(4.7, function() Tick("party2") end)                                         -- the totem's
    At(6.7, function() Tick("player") end)                                         -- on you: the Drink could be it
    Run(8)
    Eq(HealFmts(), table.concat({"|T2010:0|t +%s %s", "|T2010:0|t +%s %s", "+%s"}, " | "), "icons")
end)

-- (1.32.2) the author's 2026-12-06 AV recording: with no Combat Log lines, the fallback took a
-- stranger's fire, holy or nature hit just after his swing for his weapon's proc
Test("with no Combat Log lines, a fire hit just after your swing is your proc in a party, not in a raid", function()
    local function Play(raid)
        NewGame()
        SIM.inGroup = true
        SIM.inRaid = raid
        ForeverFloatingTextCharDB.swingProcs = {[4] = {0.10, 0.10, 0.10, 0.11, 0.11}}  -- learned before
        At(0.5, function() SIM.clogOn = false end)
        At(1, function() SIM.Fire("PLAYER_SWING", 3.30, 0) end)
        At(1.10, function() Hit("nameplate1", 4) end)
        Run(3)
        return #Decisions("show .-your swing's proc")
    end
    Eq(Play(false), 1, "in a party: your proc")
    Eq(Play(true), 0, "in a raid: not")
end)

-- (1.32.2) the author's 2026-12-15 raid: a Lesser Healing Wave whose heal line came in a crowd (two
-- heals, one line: not told) counted as a spell that might tick for 30 s. (1.33.1) such a crowd is told
-- now, so here the line comes with no number (the heal's own never came as UNIT_COMBAT)
Test("heal icons: a heal that only heals at once (Lesser Healing Wave), its line not told, doesn't keep the totem's ticks from its icon", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}
    SIM.spells[8008] = {name = "Lesser Healing Wave", helpful = true, icon = 2015}
    SIM.spells[2000] = {name = "Some Heal", helpful = true, icon = 2016}   -- a heal the addon knows nothing of
    local function Tick(unit) Line("SPELL_PERIODIC_HEAL"); HealOn(unit, 80) end
    At(1, function() CastOn(10463, nil) end)
    At(2, function() CastOn(8008, "Friend"); Line("SPELL_HEAL") end)
    At(3, function() CastOn(2000, "Other"); Line("SPELL_HEAL") end)
    At(4.7, function() Tick("party1") end)                                -- the totem's
    At(6.7, function() Tick("party2") end)                                -- Some Heal could tick: none
    Run(8)
    local out = {}
    for _, s in ipairs(Shown("damage")) do if s.fmt:find("2010") then out[#out + 1] = s.args[2] end end
    Eq(table.concat(out, " "), "Friend", "the totem's icon on the tick after Lesser Healing Wave only")
end)

-- the author's 2026-12-15 raid, 104375.102: Chain Heal's three lines, the totem's two 0.01 s later, five heals
Test("heal icons: Chain Heal's and the totem's lines in one moment: a heal that could be either has no icon", function()
    NewGame()
    ThreeFriends()
    SIM.inRaid = true
    SIM.instance = true
    SIM.AddUnit("raid7", {guid = "Player-1-000R", name = "Stranger"})
    SIM.spells[1064] = {name = "Chain Heal", helpful = true, icon = 2002}
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}
    At(1, function() CastOn(10463, nil) end)
    At(5, function() CastOn(1064, "Stranger"); Line("SPELL_HEAL"); Line("SPELL_HEAL"); Line("SPELL_HEAL") end)
    At(5.01, function()
        Line("SPELL_PERIODIC_HEAL"); Line("SPELL_PERIODIC_HEAL")
        HealOn("raid7", 400); HealOn("party1", 200); HealOn("party2", 80); HealOn("party3", 200); HealOn("player", 80)
    end)
    Run(6)
    Eq(Count({HealFmts()}, "|T2002:0|t"), 1, "Chain Heal's on the stranger, whom the totem can't reach")
    Eq(Count({HealFmts()}, "|T2010:0|t"), 0, "no totem's")
end)

Test("in a moment of more heals than lines, a unit takes no more heal lines than your casts that could reach it", function()
    NewGame()
    ThreeFriends()
    SIM.spells[1064] = {name = "Chain Heal", helpful = true, icon = 2002}
    At(1, function()                                                  -- a stranger's heal on Friend with your Chain Heal's
        CastOn(1064, "Friend")
        Line("SPELL_HEAL"); Line("SPELL_HEAL"); Line("SPELL_HEAL")
        HealOn("party1", 400); HealOn("party1", 150); HealOn("party2", 200); HealOn("party3", 100)
    end)
    Run(2)
    Eq(ShownOn(), "Friend Other Third", "the jumps shown, not the stranger's")
    -- (1.33.1) the line taken is Chain Heal's whichever of Friend's two heals took it
    Eq(HealFmts(), "|T2002:0|t +%s %s | |T2002:0|t +%s %s | |T2002:0|t +%s %s", "icons")
end)

-- (1.33.1) the author's 2026-12-27 raid (45109.350 Demonic Rune, 45839.731 Serenity, 45839.845 Second Wind):
-- cast on no one, their target hidden, each kept the totem's ticks on the whole party from their icon
Test("heal icons: a cast with a hidden target can tick on you or a pet, not on another player", function()
    NewGame()
    TwoFriends()
    SIM.instance = true
    SIM.AddUnit("partypet1", {guid = "Pet-0-1-1-1-1-00P1", name = "Wolf"})
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}
    SIM.spells[99001] = {name = "Some Trinket", helpful = true, icon = 2015}
    local function Tick(unit) Line("SPELL_PERIODIC_HEAL"); HealOn(unit, 80) end
    At(1, function() CastOn(10463, nil) end)
    At(1.5, function() CastOn(99001, SIM.Secret("")) end)
    At(2.7, function() Tick("party1") end)
    At(4.7, function() Tick("party2") end)
    At(6.7, function() Tick("player") end)
    At(8.7, function() Tick("partypet1") end)
    Run(10)
    Eq(HealFmts(), table.concat({"|T2010:0|t +%s %s", "|T2010:0|t +%s %s", "+%s", "+%s %s"}, " | "), "icons")
end)

-- (1.33.1) the same raid: a stranger's heal on the same one in the same frame took the icon away
Test("heal icons: a stranger's heal on the same one doesn't take the icon away when your lines are all one spell's", function()
    NewGame()
    TwoFriends()
    SIM.inRaid = true
    SIM.instance = true
    SIM.AddUnit("raid7", {guid = "Player-1-000R", name = "Stranger"})
    SIM.spells[10463] = {name = "Healing Stream Totem", icon = 2010}
    SIM.spells[408521] = {name = "Riptide", helpful = true, icon = 2003}
    SIM.spells[331] = {name = "Healing Wave", helpful = true, icon = 2001}
    ForeverFloatingTextCharDB.healTickers = {Riptide = 3}
    local function Two(unit, kind) Line(kind); HealOn(unit, 80); HealOn(unit, 95) end
    At(1, function() CastOn(10463, nil) end)
    At(2, function() CastOn(331, "Friend"); Two("party1", "SPELL_HEAL") end)           -- Healing Wave
    At(3.5, function() Two("party2", "SPELL_PERIODIC_HEAL") end)                       -- the totem's
    At(5, function() CastOn(408521, "Stranger"); CastOn(408521, "Other") end)
    At(8, function() Two("raid7", "SPELL_PERIODIC_HEAL") end)                          -- Riptide's: the totem can't reach
    At(11, function() Two("party2", "SPELL_PERIODIC_HEAL") end)                        -- Riptide's or the totem's
    Run(12)
    Eq(HealFmts(), table.concat({"|T2001:0|t +%s %s", "|T2010:0|t +%s %s", "|T2003:0|t +%s %s", "+%s %s"}, " | "), "icons")
end)

Test("in a raid a tick line goes to someone outside your party only when a spell of yours could tick there", function()
    NewGame()
    TwoFriends()
    SIM.inRaid = true
    SIM.instance = true
    SIM.AddUnit("raid7", {guid = "Player-1-000R", name = "Stranger"})
    SIM.spells[408521] = {name = "Riptide", helpful = true, icon = 2003}
    local function Ticks() Line("SPELL_PERIODIC_HEAL"); HealOn("raid7", 80); HealOn("party1", 80) end
    At(1, Ticks)                                                     -- your totem's on Friend, a stranger's on raid7
    At(3, function() CastOn(408521, "Stranger"); Line("SPELL_HEAL"); HealOn("raid7", 300) end)
    At(6, Ticks)                                                     -- your Riptide's on raid7
    Run(7)
    Eq(ShownOn(), "Friend Stranger Stranger", "who")
end)

------------------------------------------------------------------------
-- Your swings (timings: the author's logs, 2026-11-08 and 2026-11-09)
------------------------------------------------------------------------
-- (1.31.62) icons before your numbers (FFT.IconFor, FFT.SwingIcon)
local function ShownFmts()
    local out = {}
    for _, s in ipairs(G.shown) do if s.key ~= "alerts" then out[#out + 1] = tostring(s.fmt) end end
    return table.concat(out, " | ")
end

Test("icons: Auto Attack on a swing, a Shock's in its frame; none when two could be it, or when off", function()
    NewGame()
    SIM.spells[6603] = {name = "Auto Attack", icon = 1001}
    SIM.spells[8042].icon = 1002
    SIM.spells[133].icon = 1003
    ForeverFloatingTextCharDB.spellSchools = {["Earth Shock"] = 8}
    At(1, function() Swing() end)
    At(1.461, function() Hit() end)
    At(3, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    At(5, function() Cast(133) end) -- a Fireball on its way, its school not learned: could be it
    At(5.5, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    At(8, function() ForeverFloatingTextDB.damageIcons = false; Swing() end)
    At(8.461, function() Hit() end)
    Run(10)
    Eq(#Decisions("show"), 4, "all four shown")
    Eq(ShownFmts(), "|T1001:0|t %s | |T1002:0|t %s | nil | nil", "icons")
    Eq(Count(Decisions("show"), "; icon Auto Attack)"), 2, "the log names the icon, also with it off")
end)

Test("icons: your DoT's tick on its learned beat has its spell's", function()
    NewGame()
    SIM.spells[8050] = {name = "Flame Shock", harmful = true, icon = 1004}
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4}
    ForeverFloatingTextCharDB.dotPeriods = {["Flame Shock"] = {period = 3, ticks = 4, school = 4, exact = true}}
    At(1, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end)
    At(5.2, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end) -- off its beat: not told
    -- (1.31.64) on its beat but a direct damage line's: not a tick (a Magma Totem pulse took it)
    At(7, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    Run(8)
    Eq(#Decisions("show"), 4, "all four shown")
    Eq(ShownFmts(), "|T1004:0|t %s | |T1004:0|t %s | nil | nil", "icons")
end)

-- (1.32.3) the author's 2026-12-17 open-world log: a plate went and came back as the same mob
-- (12 of 36 within 10 s), and its Flame Shock's later ticks had no icon. Each case plays: Flame Shock
-- on nameplate1 (not the target), its plate goes at 2.5 and comes back at 3.5 as `back` (a new plate
-- frame, as the game's pool may give), a tick on its beat at 4. Returns the tick's icon format.
local function TickAfterPlateBack(back, guidHidden)
    NewGame()
    SIM.spells[8050] = {name = "Flame Shock", harmful = true, icon = 1004}
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4}
    ForeverFloatingTextCharDB.dotPeriods = {["Flame Shock"] = {period = 3, ticks = 4, school = 4, exact = true}}
    local mob = SIM.units.nameplate1
    if guidHidden then -- its plate as it came with the GUID hidden
        mob.guid = SIM.Secret(mob.guid)
        SIM.AddUnit("nameplate1", mob)
        SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    end
    At(1, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    At(1.5, function() SIM.target = "nameplate2"; SIM.Fire("PLAYER_TARGET_CHANGED") end)
    At(2.5, function() SIM.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1") end)
    At(3.5, function()
        SIM.AddUnit("nameplate1", back == "same" and mob or {guid = "Creature-0-1-1-1-3-MOB", name = "Mob 3", enemy = true})
        SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    end)
    At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end)
    Run(5)
    Eq(#Decisions("show"), 2, "both shown")
    return ShownFmts()
end
Test("icons: a plate that comes back as the same mob keeps its DoT's icon on the ticks", function()
    Eq(TickAfterPlateBack("same"), "|T1004:0|t %s | |T1004:0|t %s", "icons")
    Eq(Count(ForeverFloatingTextLog.lines, "its DoTs (Flame Shock) kept for its mob"), 1, "kept when it went")
    Eq(Count(ForeverFloatingTextLog.lines, "nameplate1 came back as the same mob, 1.00 s after its plate went"), 1, "logged")
end)
Test("icons: a plate that comes back as another mob doesn't take the gone mob's DoT", function()
    Eq(TickAfterPlateBack("other"), "|T1004:0|t %s | nil", "icons")
    Eq(Count(ForeverFloatingTextLog.lines, "came back as the same mob"), 0, "not the same mob")
end)
Test("icons: a plate whose mob can't be told (GUID hidden, as in dungeons) forgets its DoT as before", function()
    Eq(TickAfterPlateBack("same", true), "|T1004:0|t %s | nil", "icons")
    Eq(Count(ForeverFloatingTextLog.lines, "its DoTs (Flame Shock) forgotten: its mob unknown"), 1, "logged")
end)
-- your target's plate goes (its DoTs under the target key), you take another target, it comes back
Test("icons: your target's plate goes, you change target, it comes back as the same mob: its DoT goes on", function()
    NewGame()
    SIM.spells[8050] = {name = "Flame Shock", harmful = true, icon = 1004}
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4}
    ForeverFloatingTextCharDB.dotPeriods = {["Flame Shock"] = {period = 3, ticks = 4, school = 4, exact = true}}
    local mob = SIM.units.nameplate1
    At(1, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    At(2.5, function() SIM.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1") end)
    At(2.8, function() SIM.target = "nameplate2"; SIM.Fire("PLAYER_TARGET_CHANGED") end)
    At(3.5, function() SIM.AddUnit("nameplate1", mob); SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1") end)
    At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end)
    Run(5)
    Eq(ShownFmts(), "|T1004:0|t %s | |T1004:0|t %s", "icons")
end)

-- (1.31.67) outdoors a DoT's ticks land up to ~0.1 s off their beat: Moonfire's in the author's
-- 2026-12-11 druid log (its game file: +0.092, +0.098, +0.105, +0.010, -0.085...). At 0.03 its
-- period was never learned, so its ticks never had its icon.
Test("DoT period: learned from ticks ~0.1 s off their beat; its later ticks have its icon", function()
    NewGame({without = UNLISTED})
    SIM.spells[8921] = {name = "Moonfire", harmful = true, icon = 1008}
    ForeverFloatingTextCharDB.spellSchools = {Moonfire = 64}
    local casts = {{1, {3.092, 6.099, 9.106}}, {12, {3.011, 5.914, 9.018}}, {23, {3.044, 5.92, 9.09}}}
    for _, c in ipairs(casts) do
        At(c[1], function() Cast(8921); Line("SPELL_DAMAGE"); Hit("nameplate1", 64) end)
        for _, o in ipairs(c[2]) do At(c[1] + o, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 64) end) end
    end
    Run(35)
    Eq(#Decisions("show"), 12, "all shown")
    local p = (ForeverFloatingTextCharDB.dotPeriods or {}).Moonfire or {}
    Eq(p.period, 3, "every 3 s"); Eq(p.ticks, 3, "3 ticks")
    local fmts = {}
    for f in (ShownFmts() .. " | "):gmatch("(.-) | ") do fmts[#fmts + 1] = f end
    Eq(table.concat({fmts[10], fmts[11], fmts[12]}, " | "), "|T1008:0|t %s | |T1008:0|t %s | |T1008:0|t %s", "the third cast's ticks")
end)

-- the 90% rule keeps another's ticks out: Stormstrike's saved ages (the weapon proc's physical ticks
-- on its mob) fit no period at 0.12 either
Test("DoT period: ticks at no steady beat from the cast teach nothing", function()
    NewGame()
    SIM.spells[990042] = {name = "Strange Shock", harmful = true} -- not listed: a listed one learns no ticks (1.32.3)
    ForeverFloatingTextCharDB.spellSchools = {["Strange Shock"] = 8}
    local casts = {{1, {1.27, 3.27, 5.27}}, {10, {0.71, 2.71, 4.71}}, {20, {1.83, 3.83, 5.83}}, {30, {0.52, 2.52, 4.52}}}
    for _, c in ipairs(casts) do
        At(c[1], function() Cast(990042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
        for _, o in ipairs(c[2]) do At(c[1] + o, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 8) end) end
    end
    Run(40)
    Eq((ForeverFloatingTextCharDB.dotPeriods or {})["Strange Shock"], nil, "nothing learned")
    Ok(#((ForeverFloatingTextCharDB.dotAges or {})["Strange Shock"] or {}) >= 8, "though its ages were kept")
end)

-- (1.31.67) a weapon proc's DoT begun by your attack's hit, in its cast's frame, ticks on that
-- attack's beat ("Bigger Rock to the Face" on Stormstrike, the 2026-11-14 08:47 log)
Test("DoT period: two spells begun in one frame: their ticks teach neither", function()
    NewGame()
    SIM.spells[999001] = {name = "Bigger Rock to the Face", harmful = true, icon = 1009}
    ForeverFloatingTextCharDB.spellSchools = {Stormstrike = 1}
    for _, at in ipairs({1, 10, 19, 28, 37}) do
        At(at, function() Cast(17364); Cast(999001, true); Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end)
        for _, o in ipairs({2.04, 3.95, 6.08}) do At(at + o, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end) end
    end
    Run(45)
    Eq((ForeverFloatingTextCharDB.dotPeriods or {}).Stormstrike, nil, "Stormstrike isn't a DoT")
    Eq(#Decisions("show"), 20, "all shown")
end)

-- (1.31.64) what you cast at no mob (FFT.IconFor): a totem's pulse, a spell whose hits come in its
-- cast's moment
Test("icons: a totem's pulses on its beat, learned from two casts; before, or off the beat, none", function()
    NewGame()
    SIM.spells[10586] = {name = "Magma Totem", icon = 1007} -- neither harmful nor helpful
    SIM.spells[8512] = {name = "Windfury Totem", icon = 1006}
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4} -- fire is yours to deal
    local function Pulse(unit) Line("SPELL_DAMAGE"); Hit(unit, 4) end
    -- each Magma Totem 2 s after a Windfury Totem: its pulses are on Windfury Totem's 2nd step on too
    -- (Maraudon); each pulse a little late or early, as in the open world (2026-12-09 14:11 log)
    At(1, function() Cast(8512) end)
    At(3, function() Cast(10586) end)
    for _, t in ipairs({5.1, 7.05, 9.1}) do At(t, function() Pulse("nameplate1") end) end
    At(20, function() Cast(8512) end)
    At(22, function() Cast(10586) end)
    for _, t in ipairs({24.05, 25.95}) do At(t, function() Pulse("nameplate1") end) end
    At(28.1, function() Pulse("nameplate1"); Pulse("nameplate2") end) -- the second cast agrees: learned
    At(30, function() Pulse("nameplate1") end)
    At(31, function() Pulse("nameplate1") end) -- off its beat
    Run(33)
    Eq(#Decisions("show"), 9, "all shown")
    Eq(ShownFmts(), "nil | nil | nil | nil | nil | |T1007:0|t %s | |T1007:0|t %s | |T1007:0|t %s | nil", "icons")
    Eq(ForeverFloatingTextCharDB.placedBeats["Magma Totem"].school, 4, "its school")
    Eq(ForeverFloatingTextCharDB.placedBeats["Magma Totem"].period, 2, "its beat, in half seconds")
    Eq(ForeverFloatingTextCharDB.placedBeats["Windfury Totem"], nil, "none for Windfury Totem: no pulse on its first step")
end)

Test("icons: a spell whose hits come in its cast's moment (Fire Nova) has its icon from its 5th cast", function()
    NewGame()
    SIM.spells[8498] = {name = "Fire Nova", helpful = true, icon = 1008} -- the game calls it helpful
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4}
    for k = 1, 6 do
        At(k * 10, function()
            Cast(8498)
            Line("SPELL_DAMAGE"); Hit("nameplate1", 4)
            Line("SPELL_DAMAGE"); Hit("nameplate2", 4)
        end)
    end
    Run(62)
    Eq(#Decisions("show"), 12, "all shown")
    Eq(ShownFmts(), ("nil | "):rep(8) .. "|T1008:0|t %s | |T1008:0|t %s | |T1008:0|t %s | |T1008:0|t %s", "icons")
end)

-- (1.31.66) your channel (FFT.OnChannel): Volley's waves 1.0, 1.9, 2.9 s after its cast
Test("icons: your channel's hits while it runs have its icon; after it stops, none; its school learned by votes", function()
    NewGame()
    SIM.spells[14295] = {name = "Volley", harmful = true, icon = 1010}
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 64} -- arcane is yours to deal
    local function Wave(unit) Line("SPELL_DAMAGE"); Hit(unit, 64) end
    local function Channel(t)
        At(t, function() Cast(14295); SIM.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-ch", 14295) end)
        At(t + 2.9, function() Wave("nameplate2") end) -- out of its cast's flight window: only the channel
        At(t + 3.9, function() SIM.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-ch", 14295) end)
    end
    Channel(1); Channel(11); Channel(21) -- three votes: learned
    Channel(31)
    At(37, function() Wave("nameplate2") end) -- after it stopped
    Run(38)
    Eq(ForeverFloatingTextCharDB.spellSchools["Volley"], 64, "its school, from its channels")
    Eq(#Decisions("show"), 5, "all shown")
    Eq(ShownFmts(), "nil | nil | nil | |T1010:0|t %s | nil", "its icon once its school is known, while it runs")
end)

-- "Bigger Rock to the Face": a weapon's proc, physical, that only ticks. Unlearned, it stood for
-- any hit on its mob 2.5 s after it as a spell on its way.
Test("icons: a proc that only ticks learns its school from its ticks, and then takes no other spell's icon", function()
    NewGame({without = UNLISTED})
    SIM.spells[1306816] = {name = "Bigger Rock to the Face", harmful = true, icon = 1009}
    SIM.spells[8050] = {name = "Flame Shock", harmful = true, icon = 1004}
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4}
    local function Tick() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end
    for _, t in ipairs({1, 7, 13}) do
        At(t, function() Cast(1306816, true) end)
        At(t + 2, Tick)
    end
    At(14, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) -- 2 votes: could be it
    At(20, function() Cast(1306816, true) end)
    At(21, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    Run(23)
    Eq(ForeverFloatingTextCharDB.spellSchools["Bigger Rock to the Face"], 1, "learned: physical")
    Eq(#Decisions("show"), 5, "all shown")
    local f = {}
    for _, s in ipairs(G.shown) do if s.key ~= "alerts" then f[#f + 1] = tostring(s.fmt) end end -- ticks at 3, 9; fire at 14; tick at 15; fire at 21
    Eq(f[3] .. " | " .. f[5], "nil | |T1004:0|t %s", "Flame Shock's icon only once the proc's school is learned")
end)

-- (1.31.65) ticks drawn smaller than direct hits (db.tickScale)
Test("a tick of yours (its line a periodic event's) is drawn at the tick size; a direct hit at full size", function()
    NewGame()
    ForeverFloatingTextCharDB.spellSchools = {["Flame Shock"] = 4}
    At(1, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end)
    At(7, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4, "CRITICAL") end)
    At(9, function() ForeverFloatingTextDB.tickScale = 1; Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end)
    Run(10)
    local s = {}
    for _, x in ipairs(G.shown) do if x.key ~= "alerts" then s[#s + 1] = tostring(x.scale) end end
    Eq(table.concat(s, " "), "nil 0.8 0.7 nil", "full, tick, crit tick (0.7 of 2x: 1.4x), tick size 1 = off")
    Eq(Count(Decisions("show"), "; tick)"), 3, "the log marks ticks")
end)

Test("a swing's hit 0.461 s after it is yours; the log names the mob swung at", function()
    NewGame()
    At(1, function() Swing() end)
    At(1.461, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your swing, 0.4"), 1, "shown as your swing")
    local named = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        if l:find("your swing (0, weapon 3.30s, at nameplate1)", 1, true) then named = named + 1 end
    end
    Eq(named, 1, "swing line with its target, for replays")
end)

------------------------------------------------------------------------
-- Stormstrike reset (2026-11-09 logs: cooldown 6.0 s, resets reported 3.5-4.6 s after the cast)
------------------------------------------------------------------------
-- (1.31.0) at the procs spot, kept there (Procs.lua); before, a scrolling alert
local function StormstrikeAlerts()
    local n = 0
    for _, s in ipairs(G.procs) do if s.text == "Stormstrike!" then n = n + 1 end end
    for _, s in ipairs(Shown("alerts")) do Ok(s.text ~= "Stormstrike!", "not among the scrolling alerts") end
    return n
end

Test("Stormstrike reported ready 3.5 s after the cast shows \"Stormstrike!\", once", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(4.488, function() Miss("nameplate1", "PARRY"); G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(4.6, function() SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(5.0, function() Miss("player", "DODGE") end)
    Run(6)
    Eq(StormstrikeAlerts(), 1, "shown once")
end)

Test("reset during a global cooldown (\"active, on the GCD\") counts", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(3.9, function() G.SetCooldown(true, true); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(5)
    Eq(StormstrikeAlerts(), 1, "shown")
end)

-- 2026-11-10 07:48 log: 7 of 7 alerts wrong, a Shock's GCD 4.43-4.72 s after the cast outlasting the rest
Test("a Shock's GCD 4.5 s after the cast that just outlasts its cooldown: nothing", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(5.5, function() G.SetCooldown(true, true); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- GCD to 7.0
    At(7.0, function() G.SetCooldown(false) end) -- the GCD and its 6.0 s end together
    Run(8)
    Eq(StormstrikeAlerts(), 0, "nothing")
end)

Test("a reset during a late GCD shows once the GCD is over", function()
    NewGame()
    local ended
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(5.3, function() G.SetCooldown(true, true); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- 4.3 s: unsure
    At(6.2, function() G.SetCooldown(false); ended = SIM.now end) -- GCD over 5.2 s after the cast: reset
    Run(7)
    Eq(StormstrikeAlerts(), 1, "shown")
    local at
    for _, s in ipairs(G.procs) do if s.text == "Stormstrike!" then at = s.t end end
    Ok(at and ended and at >= ended and at <= ended + 0.15,
        ("shown when the GCD ended, not before (%s, ended %s)"):format(tostring(at), tostring(ended)))
end)

-- The author's 2026-11-12 15:38 log: a dodge 0.33 s after Stormstrike, inside its own GCD; the game
-- sent no update as that GCD ended, the reset was found 3.69 s after the cast, out of combat, and
-- "Stormstrike!" stayed 10 s
Test("a reset inside Stormstrike's own GCD shows as the GCD ends; never out of combat", function()
    NewGame()
    local ended
    At(1, function() Cast(17364); G.SetCooldown(true, true) end) -- its own GCD
    At(1.33, function() Miss("nameplate1", "DODGE") end) -- the reset (the game says nothing more)
    At(2.5, function() G.SetCooldown(false); ended = SIM.now end) -- the GCD over, no update
    Run(3)
    Eq(StormstrikeAlerts(), 1, "shown")
    local at
    for _, s in ipairs(G.procs) do if s.text == "Stormstrike!" then at = s.t end end
    Ok(at and at >= ended and at <= ended + 0.15, ("as the GCD ended (%s)"):format(tostring(at)))
    At(10, function() Cast(17364); G.SetCooldown(true, true) end)
    At(11, function() G.SetCooldown(true, false) end)
    At(11.5, function() SIM.Fire("PLAYER_REGEN_ENABLED") end) -- the mob died
    At(13.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- reset found now
    Run(25)
    Eq(StormstrikeAlerts(), 1, "not again out of combat")
    Eq(table.concat(G.FFT:ProcsUp(), " "), "", "nothing up")
end)

Test("its own cooldown ending, its own global cooldown, or still on cooldown: nothing", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(true, true) end) -- its own GCD at the cast
    At(1.1, function() SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(2, function() G.SetCooldown(true, false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(4, function() Miss("player", "DODGE") end) -- still on cooldown
    At(7.004, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- its 6.0 s
    Run(8)
    Eq(StormstrikeAlerts(), 0, "nothing")
end)

-- (1.31.11) 8 s since 2026-11-13 (08:08 log: casts 7.95-8.03 s apart; resets at 7.05 and 7.33 s got
-- no alert with the fixed 6.0)
local function SSRun(at, ownFrom, endAt, gcdFrom)
    At(at, function() Cast(17364); G.SetCooldown(true, true) end) -- its own GCD first
    At(ownFrom, function() G.SetCooldown(true, false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    if gcdFrom then At(gcdFrom, function() G.SetCooldown(true, true); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) end
    At(endAt, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
end

Test("Stormstrike's cooldown learned from two clean readings (8 s); then a reset 7.05 s after shows", function()
    NewGame()
    SSRun(1, 2.5, 9.0)
    SSRun(11, 12.5, 19.02)
    Run(21)
    Ok(ForeverFloatingTextCharDB.ssCooldown and math.abs(ForeverFloatingTextCharDB.ssCooldown - 8.0) < 0.12,
        "learned 8 s: " .. tostring(ForeverFloatingTextCharDB.ssCooldown))
    Eq(StormstrikeAlerts(), 0, "no alert while learning")
    At(22, function() Cast(17364); G.SetCooldown(true, true) end)
    At(23.5, function() G.SetCooldown(true, false) end)
    At(29.0, function() Feed("DODGE") end)
    At(29.05, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- 7.05 s
    Run(31)
    Eq(StormstrikeAlerts(), 1, "the reset shown")
    Ok(math.abs(ForeverFloatingTextCharDB.ssCooldown - 8.0) < 0.12, "a reset doesn't teach it")
end)

Test("Stormstrike's cooldown: a GCD over its end, a dodge, or one reading alone don't teach it", function()
    NewGame()
    SSRun(1, 2.5, 9.6, 8.1) -- a Shock's GCD from 7.1 s: "not active" only at its end
    SSRun(11, 12.5, 19.0)
    At(13, function() Feed("PARRY") end) -- may have reset it
    SSRun(21, 22.5, 26.0) -- 5.0 s, no dodge: one reading
    Run(30)
    Eq(ForeverFloatingTextCharDB.ssCooldown, nil, "nothing learned")
    -- a dodge seen only by UNIT_COMBAT, 0.7 s after the cooldown ended, still counts
    NewGame()
    SSRun(1, 2.5, 9.0)
    At(9.7, function() Miss("player", "DODGE") end)
    SSRun(11, 12.5, 19.0)
    Run(21)
    Eq(ForeverFloatingTextCharDB.ssCooldown, nil, "one clean reading only")
end)

Test("Stormstrike's cooldown made shorter by a patch is learned again", function()
    NewGame({db = {ssCooldown = 8.0}})
    SSRun(1, 2.5, 7.0)
    SSRun(11, 12.5, 17.05)
    Run(19)
    Ok(math.abs(ForeverFloatingTextCharDB.ssCooldown - 6.0) < 0.12, "6 s again: " .. tostring(ForeverFloatingTextCharDB.ssCooldown))
end)

Test("with no cooldown info from the game, no Stormstrike alert", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(nil) end)
    At(3, function() Miss("player", "DODGE"); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(4)
    Eq(StormstrikeAlerts(), 0, "nothing")
end)

------------------------------------------------------------------------
-- (1.31.0) The procs spot: kept still until used (Procs.lua)
------------------------------------------------------------------------
local function ProcsUp() return table.concat(G.FFT:ProcsUp(), " ") end

Test("\"Stormstrike!\" stays at the procs spot until you cast it, leave combat, or 10 s", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(4.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(6)
    Eq(ProcsUp(), "stormstrike", "shown and still up")
    At(6.5, function() Cast(17364); G.SetCooldown(true) end)
    Run(7.5)
    Eq(ProcsUp(), "", "gone with the next Stormstrike")
    At(9, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- reset again
    At(10, function() SIM.inCombat = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(11)
    Eq(StormstrikeAlerts(), 2, "the second reset shown")
    Eq(ProcsUp(), "", "gone when you left combat")
    At(12, function() SIM.inCombat = true; SIM.Fire("PLAYER_REGEN_DISABLED"); Cast(17364); G.SetCooldown(true) end)
    At(15, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(24.9)
    Eq(ProcsUp(), "stormstrike", "unused, still up")
    Run(25.5)
    Eq(ProcsUp(), "", "unused: gone after 10 s")
end)

Test("with Procs.lua not loaded yet (a /reload after installing 1.31.0), the reset is an alert, no error", function()
    NewGame()
    G.FFT.ProcShow = nil
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(4.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(6)
    local n = 0
    for _, s in ipairs(Shown("alerts")) do if s.text == "Stormstrike!" then n = n + 1 end end
    Eq(n, 1, "as an alert")
end)

-- The author's 2026-11-12 09:01 recording with the game's file: "Maelstrom Ready!" at the 5th
-- Maelstrom Weapon stack came as the feed's SPELL_CAST (9 of 9), a Lightning Bolt removed it in its frame
Test("the game's proc notice stays at the procs spot until a spell of yours uses it up", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(2, function() Cast(8042) end) -- Earth Shock: nothing of yours removed with it
    At(3, function() Cast(17364); G.SetCooldown(true); HiddenRemove() end) -- Stormstrike taking Flurry's last charge
    At(4, function() HiddenRemove() end) -- an aura of yours gone, no cast
    Run(5)
    Eq(#G.procs, 1, "shown once")
    Eq(G.procs[1].fmt, "%s", "drawn as the game names it")
    Eq(G.procs[1].args[1], "Maelstrom Ready!", "its name")
    Eq(ProcsUp(), "game", "still up")
    At(6, function() Cast(403); HiddenRemove() end)
    Run(7)
    Eq(ProcsUp(), "", "used up by the Lightning Bolt")
    for _, s in ipairs(G.shown) do Ok(s.args[1] ~= "Maelstrom Ready!", "not also as a scrolling text") end
end)

-- The author's 09:01 recording (90392.630): the Lightning Bolt's frame brought the feed's "aura
-- ended", and UNIT_AURA's removal came 0.10 s later; the text stayed 30 s with the stacks building
-- up again (the author, 2026-11-12: "visible even tho i had just 4 stacks")
Test("a proc used up shows its end in the cast's frame even when the aura removal comes later", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(2, function() Feed("SPELL_AURA_END", SIM.Secret("Flurry")) end) -- a buff gone, no cast
    Run(3)
    Eq(ProcsUp(), "game", "a buff ending alone doesn't end it")
    At(4, function() Cast(403); Feed("SPELL_AURA_END", SIM.Secret("Maelstrom Ready!")) end)
    At(4.1, function() Feed("SPELL_AURA_END", SIM.Secret("Maelstrom Weapon")); HiddenRemove() end)
    Run(5)
    Eq(ProcsUp(), "", "used up by the Lightning Bolt, in its frame")
end)

-- 1.31.0 draft in game (2026-11-12 09:35): the fading hid the rows' own frame on the first frame
-- nothing faded, so "Maelstrom Ready!" showed for one frame. The stub runs no OnUpdate: done here.
Test("a proc's text stays drawn frame after frame, and fades out once used", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    Run(1.5)
    local f = G.FFT.procFrames
    local function Frames(n)
        for _ = 1, n do
            if f.fader:IsShown() then f.fader:GetScript("OnUpdate")(f.fader, 1 / 60) end
        end
    end
    Frames(30)
    Ok(f.rows:IsShown(), "the rows' frame still shown")
    Eq(ProcsUp(), "game", "still up")
    At(2, function() Cast(403); HiddenRemove() end)
    Run(2.5)
    Ok(f.fader:IsShown(), "fading")
    Frames(30)
    Ok(not f.fader:IsShown(), "faded, the fading stopped")
    Ok(f.rows:IsShown(), "the rows' frame stays, empty")
end)

-- The author, 2026-11-12: the procs' green was the buffs' green, and they got lost among buff gains
Test("procs have colors of their own: Stormstrike gold, the game's notices not the buffs' green", function()
    NewGame()
    At(1, function() Cast(17364); G.SetCooldown(true) end)
    At(4.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(5, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    Run(6)
    local C = G.FFT.Color
    local function Same(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end
    Eq(#G.procs, 2, "both shown")
    Ok(Same(G.procs[1].color, C("colorStormstrike")), "Stormstrike in its own color")
    Ok(Same(C("colorStormstrike"), C("colorAlert")), "the alerts' gold, as before 1.31.0")
    Ok(Same(G.procs[2].color, C("colorProc")), "the notice in the procs color")
    Ok(not Same(C("colorProc"), C("colorBuff")), "not the buffs' green")
    Ok(not Same(C("colorProc"), C("colorStormstrike")), "the two apart")
    -- a 1.31.0 draft saved the green: moved on once, at load
    NewGame({db = {colorProc = "ff1aff1a"}})
    Eq(ForeverFloatingTextDB.colorProc, G.FFT.DEFAULTS.colorProc, "the draft's green moved on")
    NewGame({db = {colorProc = "ff1aff1a", procColors2 = true}})
    Eq(ForeverFloatingTextDB.colorProc, "ff1aff1a", "picked again later: kept")
end)

-- (1.31.0) Reactive abilities (not yet in any of the author's logs: a shaman has none). The game's answers are made up here: C_Spell.IsSpellUsable's, a warrior's.
local function Warrior(state)
    UnitClass = function() return "Warrior", "WARRIOR", 1 end
    SIM.spells[7384] = {name = "Overpower", harmful = true}
    SIM.spells[5308] = {name = "Execute", harmful = true}
    C_Spell.IsSpellUsable = function(name) local s = state[name] or {}; return s[1] or false, s[2] or false end
end
local function Usable() SIM.Fire("SPELL_UPDATE_USABLE") end

Test("Overpower stays while the game says it can be cast; not before it was seen not to", function()
    NewGame()
    local state = {}
    Warrior(state)
    At(1, function() state.Overpower = {true}; Usable() end) -- usable at the first look: means nothing yet
    At(2, function() state.Overpower = {false}; Usable() end) -- no, with rage to spare: now it means something
    At(3, function() state.Overpower = {true}; Usable() end) -- your target dodged
    Run(3.5)
    Eq(ProcsUp(), "spell:Overpower", "shown")
    Eq(G.procs[#G.procs].text, "Overpower!", "by the game's name")
    At(4, function() state.Overpower = {false, true}; Usable() end) -- not enough rage: keep it
    Run(4.5)
    Eq(ProcsUp(), "spell:Overpower", "kept while rage runs short")
    At(5, function() state.Overpower = {false}; Usable() end) -- used, or its time is up
    Run(5.5)
    Eq(ProcsUp(), "", "gone when the game says no")
    Eq(#G.procs, 1, "shown once")
    -- another class: nothing looked at
    NewGame()
    Warrior({Overpower = {true}})
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    At(1, function() Usable() end)
    Run(2)
    Eq(#G.procs, 0, "a shaman has no Overpower")
end)

Test("the game's reactive notice: kept 5 s, left out when its ability's row came with it", function()
    NewGame()
    local state = {Overpower = {false}}
    Warrior(state)
    At(1, function() Usable() end)
    At(2, function() Feed("SPELL_ACTIVE", SIM.Secret("Overpower")); state.Overpower = {true}; Usable() end)
    Run(3)
    Eq(ProcsUp(), "spell:Overpower", "the usable ability's row only")
    At(4, function() Feed("SPELL_ACTIVE", SIM.Secret("Revenge")) end) -- nothing else said it
    Run(5)
    Eq(ProcsUp(), "reactive spell:Overpower", "the notice too")
    Eq(G.procs[#G.procs].args[1], "Revenge", "drawn as the game names it")
    Run(9.5)
    Eq(ProcsUp(), "spell:Overpower", "the notice gone after 5 s")
end)

Test("a highlighted spell stays at the procs spot until the game turns it off", function()
    NewGame()
    SIM.spells[12536] = {name = "Clearcasting"}
    SIM.spells[7384] = {name = "Overpower", harmful = true}
    At(1, function() SIM.Fire("SPELL_ACTIVATION_OVERLAY_SHOW", 12536) end)
    At(1.1, function() SIM.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 7384) end)
    Run(2)
    Eq(ProcsUp(), "spell:Overpower spell:Clearcasting", "both, newest on top")
    Ok(G.procs[1].color ~= G.procs[2].color, "a proc's overlay and a lit-up button apart")
    At(3, function() SIM.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 7384) end)
    Run(4)
    Eq(ProcsUp(), "spell:Clearcasting", "the glow gone with its _HIDE")
    At(5, function() SIM.Fire("SPELL_ACTIVATION_OVERLAY_HIDE", nil) end) -- no spell: every overlay
    Run(6)
    Eq(ProcsUp(), "", "the overlay gone")
    for _, s in ipairs(Shown("alerts")) do Ok(s.text ~= "Clearcasting!", "not a scrolling alert") end
end)

------------------------------------------------------------------------
-- (1.31.0) Notices.lua: dispels, emotes, cooldowns, gains (not in the author's logs yet)
------------------------------------------------------------------------
local function AlertTexts()
    local out = {}
    for _, s in ipairs(Shown("alerts")) do
        local text = s.text or (s.fmt and s.fmt:format(unpack(s.args)))
        if text ~= "+Combat" then out[#out + 1] = text end
    end
    return table.concat(out, " | ")
end

Test("experience, honor, reputation and skill with your loot, read by the game's own templates", function()
    NewGame()
    XP, HONOR = "XP", "Honor"
    COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
    COMBATLOG_XPGAIN_EXHAUSTION1 = "%s dies, you gain %d experience. (%s exp %s bonus)"
    COMBATLOG_HONORAWARD = "You have been awarded %d Honor."
    FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
    FACTION_STANDING_DECREASED = "Reputation with %s decreased by %d."
    SKILL_RANK_UP = "Your skill in %s has increased to %d."
    At(1, function() SIM.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Miner dies, you gain 120 experience.") end)
    At(2, function() SIM.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Miner dies, you gain 240 experience. (120 exp Rested bonus)") end)
    At(3, function() SIM.Fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 15 Honor.") end)
    At(4, function() SIM.Fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 25.") end)
    At(5, function() SIM.Fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Booty Bay decreased by 10.") end)
    At(6, function() SIM.Fire("CHAT_MSG_SKILL", "Your skill in Mining has increased to 76.") end)
    At(7, function() SIM.Fire("CHAT_MSG_COMBAT_XP_GAIN", SIM.Secret("You gain 5 experience.")) end) -- hidden: skipped
    Run(8)
    local loot = {}
    for _, s in ipairs(Shown("loot")) do loot[#loot + 1] = s.text end
    Eq(table.concat(loot, " | "), "+120 XP | +240 XP | +15 Honor | +25 Stormwind | -10 Booty Bay | Mining: 76",
        "the gains, with your loot")
    Eq(AlertTexts(), "", "none among the alerts")
    ForeverFloatingTextDB.showExperience = false
    At(9, function() SIM.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Miner dies, you gain 120 experience.") end)
    Run(10)
    Eq(#Shown("loot"), 6, "off: not shown")
end)

-- (1.31.0) the author: one lock for every position box, not a right-click on each
Test("/fft move shows every position box; one right-click, Lock all or /fft lock puts them all away", function()
    NewGame()
    local names = {}
    for _, spot in pairs(G.FFT.SPOTS) do names[#names + 1] = spot.frameName end
    local function Shown()
        local n = 0
        for _, name in ipairs(names) do if _G[name] and _G[name]:IsShown() then n = n + 1 end end
        return n
    end
    SlashCmdList.FOREVERFLOATINGTEXT("move")
    Eq(Shown(), #names, "every box out")
    Ok(ForeverFloatingTextLockBar:IsShown(), "the Lock all bar")
    _G[names[1]]:GetScript("OnMouseUp")(_G[names[1]], "RightButton")
    Eq(Shown(), 0, "one right-click: all locked")
    Ok(not ForeverFloatingTextLockBar:IsShown(), "the bar gone")
    SlashCmdList.FOREVERFLOATINGTEXT("move")
    ForeverFloatingTextLockBar.button:GetScript("OnClick")()
    Eq(Shown(), 0, "Lock all")
    SlashCmdList.FOREVERFLOATINGTEXT("move")
    SlashCmdList.FOREVERFLOATINGTEXT("lock")
    Eq(Shown(), 0, "/fft lock")
    G.FFT:ToggleMover("procs") -- one page's Unlock
    Eq(Shown(), 1, "one box")
    Ok(ForeverFloatingTextLockBar:IsShown(), "the bar with it")
end)

Test("crowd control on you, in the game's words; a kick's school lock; hidden: nothing", function()
    NewGame()
    Eq(ForeverFloatingTextDB.showCrowdControl, false, "off by default: the game's own frame shows it")
    ForeverFloatingTextDB.showCrowdControl = true
    G.FFT:Listen() -- as the options' checkbox does
    local data
    C_LossOfControl = {GetActiveLossOfControlDataByUnit = function(unit, i) return data end}
    C_Spell.GetSchoolString = function(s) return s == 32 and "Shadow" or nil end
    LOSS_OF_CONTROL_DISPLAY_INTERRUPT_SCHOOL = "%s Locked"
    At(1, function()
        data = {locType = "STUN", spellID = 853, displayText = "Stunned", iconTexture = 135963, lockoutSchool = 0}
        SIM.Fire("LOSS_OF_CONTROL_ADDED", "player", 1)
    end)
    At(1.1, function() SIM.Fire("LOSS_OF_CONTROL_ADDED", "player", 1) end) -- the same, again: once
    At(2, function()
        data = {locType = "SCHOOL_INTERRUPT", spellID = 1766, displayText = "Interrupted", iconTexture = 1, lockoutSchool = 32}
        SIM.Fire("LOSS_OF_CONTROL_ADDED", "player", 1)
    end)
    At(3, function() data = SIM.Secret({}); SIM.Fire("LOSS_OF_CONTROL_ADDED", "player", 1) end)
    At(4, function() SIM.Fire("LOSS_OF_CONTROL_ADDED", "party1", 1) end) -- not you
    Run(5)
    -- (1.31.0) at the procs spot, kept while it lasts
    local texts = {}
    for _, p in ipairs(G.procs) do texts[#texts + 1] = p.fmt:format(unpack(p.args)) end
    Eq(table.concat(texts, " | "), "|T135963:0|t Stunned | |T1:0|t Shadow Locked", "shown, each with its icon")
    Eq(ProcsUp(), "cc:1766 cc:853", "both still up")
    Eq(AlertTexts(), "", "not among the alerts")
    C_LossOfControl.GetActiveLossOfControlDataCountByUnit = function() return 0 end
    At(6, function() SIM.Fire("LOSS_OF_CONTROL_UPDATE", "player") end)
    Run(7)
    Eq(ProcsUp(), "", "gone when you're back in control")
end)

Test("the quieter layout: killing blows off once, periodic gains off, your totems' buffs off, repeats merged", function()
    NewGame({db = {showKills = true}}) -- an older DB with them on
    Eq(ForeverFloatingTextDB.showKills, false, "killing blows turned off once")
    NewGame({db = {showKills = true, layout2 = true}})
    Eq(ForeverFloatingTextDB.showKills, true, "turned on again later: stays")
    NewGame({db = {showCrowdControl = true}}) -- a 1.31.0 draft saved it on
    Eq(ForeverFloatingTextDB.showCrowdControl, false, "crowd control text turned off once")
    NewGame({db = {showCrowdControl = true, ccOff2 = true}})
    Eq(ForeverFloatingTextDB.showCrowdControl, true, "turned on again later: stays")
    NewGame()
    At(1, function() Feed("PERIODIC_ENERGIZE", 10, "MANA") end)
    At(2, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 515)}}) end)
    At(3, function() G.FFT:ShowAlert("Purged"); G.FFT:ShowAlert("Purged") end)
    At(3.5, function() G.FFT:ShowAlert("Purged") end)
    At(5, function() G.FFT:ShowAlert("Purged") end) -- more than a second later: a new one
    Run(6)
    local power = 0
    for _, s in ipairs(G.shown) do if s.key == "incoming" then power = power + 1 end end
    Eq(power, 0, "a Mana Spring tick: not shown")
    Eq(#AuraTexts(), 0, "your totem's buff: not shown")
    local purged, merged = 0, nil
    for _, s in ipairs(Shown("alerts")) do if s.text == "Purged" then purged = purged + 1 end end
    Eq(purged, 2, "three in a second: one text; a fourth later: another")
    SIM.inCombat = true; SIM.Fire("PLAYER_REGEN_DISABLED")
    Run(7)
    Eq(Shown("alerts")[#Shown("alerts")].text, "+Combat", "combat state, short")
end)

-- In game (2026-11-13 03:09, 22 times since 2026-11-12): two "Windfury!" 0.23 s apart failed in
-- SpotText, "attempt to compare a secret string value": its text came from the pool and had shown a
-- hidden buff name, so its GetText stays hidden.
Test("a repeat merges into a reused text that once showed a hidden value", function()
    NewGame()
    local first, a, b
    At(0.5, function() SIM.RunOnUpdate(5) end) -- NewGame's "+Combat" away first
    At(1, function() first = G.FFT:ShowAlert(nil, nil, "<%s>", {SIM.Secret("Ghost Wolf")}) end)
    At(1.5, function() SIM.RunOnUpdate(5) end) -- the text's time is up: back to the pool
    At(3, function() a = G.FFT:ShowAlert("Windfury!") end)
    At(3.25, function() b = G.FFT:ShowAlert("Windfury!") end)
    Run(4)
    Ok(first and a == first, "the second text reuses the first one's font string")
    local n = 0
    for _, s in ipairs(Shown("alerts")) do if s.text == "Windfury!" then n = n + 1 end end
    Eq(n, 1, "two in a second: one text")
    Ok(b == a, "the repeat went into it")
    Eq(SIM.Reveal(a:GetText()), "Windfury! x2", "merged")
end)

Test("/fft hide leaves a buff out by its name; /fft unhide brings it back", function()
    NewGame()
    AllAuras()
    SlashCmdList.FOREVERFLOATINGTEXT("hide strength of earth")
    At(1, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 515)}}) end)
    Run(2)
    Eq(#AuraTexts(), 0, "hidden, typed in any case before it was seen")
    NewGame()
    AllAuras()
    At(1, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 515)}}) end)
    Run(1.5)
    SlashCmdList.FOREVERFLOATINGTEXT("hide strength of earth") -- now its name is known
    At(2, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {515}}) end)
    At(3, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 516)}}) end)
    Run(4)
    Eq(#AuraTexts(), 1, "only the first, before it was hidden")
    Ok(ForeverFloatingTextDB.hiddenBuffs["Strength of Earth"], "kept as the game writes it")
    SlashCmdList.FOREVERFLOATINGTEXT("unhide Strength of Earth")
    Ok(not ForeverFloatingTextDB.hiddenBuffs["Strength of Earth"], "taken off")
end)

Test("your dispels and the crowd control you broke, from your own Combat Log lines", function()
    NewGame()
    SIM.spells[370] = {name = "Purge", harmful = true}
    At(1, function() Cast(370); Line("SPELL_DISPEL", "BUFF"); Line("SPELL_DISPEL", "BUFF") end) -- two buffs: once
    At(2, function() Line("SPELL_DISPEL", "DEBUFF") end)
    At(3, function() Line("SPELL_AURA_BROKEN_SPELL", "DEBUFF") end)
    At(4, function() Line("SPELL_DISPEL_FAILED") end)
    Run(5)
    Eq(AlertTexts(), "Purged | Cleansed | Broke crowd control | Dispel failed", "shown")
    local f = Blizzard_CombatLog_Filters.filters[Blizzard_CombatLog_Filters.currentFilter]
    Ok(f.filters[1].eventList.SPELL_DISPEL and not f.filters[1].eventList.SPELL_DISPEL_BUFF, "events by their own names")
    Ok(f.colors.eventColoring.SPELL_DISPEL_DEBUFF, "colored with the aura's type")
    Eq(Count(Decisions("show"), ""), 0, "no line taken for a hit")
end)

Test("a cure's line before its cast in their frame: \"Cleansed\" with the cure's icon, not the last spell's", function()
    NewGame()
    SIM.spells[2870] = {name = "Cure Disease", helpful = true, icon = 2004}
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true, icon = 2005}
    At(1, function() Cast(403) end)
    At(1.5, function() Line("SPELL_DISPEL", "DEBUFF"); CastOn(2870, "You") end) -- the line first (the 08:58 log)
    At(3, function() Line("SPELL_DISPEL", "DEBUFF") end)                       -- no cast in the second before
    Run(4)
    Eq(AlertTexts(), "|T2004:0|t Cleansed | Cleansed", "the cure's, then none")
end)

Test("your target's emotes only", function()
    NewGame()
    At(1, function() SIM.Fire("CHAT_MSG_MONSTER_EMOTE", "%s goes into a frenzy!", "Mob") end)
    At(2, function() SIM.Fire("CHAT_MSG_MONSTER_EMOTE", "%s flees in terror!", "Mob 2") end) -- not your target
    Run(3)
    Eq(AlertTexts(), "Mob goes into a frenzy!", "your target's")
end)

Test("a spell's cooldown ready: told when it lasted long enough, not for a short one or the GCD", function()
    NewGame()
    SIM.spells[8177] = {name = "Grounding Totem"}
    SIM.spells[8042] = {name = "Earth Shock", harmful = true}
    At(1, function() Cast(8177); G.SetCooldown(true, false) end)
    At(16, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- 15 s
    At(20, function() Cast(8042); G.SetCooldown(true, false) end)
    At(24, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end) -- 4 s: shorter than 5
    At(30, function() Cast(8177); G.SetCooldown(true, true) end) -- only the GCD
    At(31, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(32)
    Eq(AlertTexts(), "Grounding Totem ready!", "the long one only")
end)

Test("shortest cooldown: the old default 10 s becomes 5 s once; a chosen value stays", function()
    NewGame({db = {cooldownMin = 10}})
    Eq(ForeverFloatingTextDB.cooldownMin, 5, "the old default moved")
    ForeverFloatingTextDB.cooldownMin = 10 -- picked again in the menu
    NewGame({db = ForeverFloatingTextDB})
    Eq(ForeverFloatingTextDB.cooldownMin, 10, "picked again: stays")
    NewGame({db = {cooldownMin = 8}})
    Eq(ForeverFloatingTextDB.cooldownMin, 8, "a chosen value stays")
    NewGame()
    Eq(ForeverFloatingTextDB.cooldownMin, 5, "a new player's")
end)

-- The author's 2026-11-12 15:06 log: the game sent no SPELL_UPDATE_COOLDOWN when a Shock's cooldown
-- ended, so each "ready" came at the next cast of anything, 12-40 s after a 6 s cooldown
Test("a cooldown's end is found without the game's update: on time, and a short one never told late", function()
    NewGame()
    SIM.spells[8177] = {name = "Grounding Totem"}
    SIM.spells[8050] = {name = "Flame Shock", harmful = true}
    At(1, function() Cast(8050); G.SetCooldown(true, false) end)
    At(5, function() G.SetCooldown(false) end) -- 4 s, and the game says nothing
    At(30, function() Cast(17364); G.SetCooldown(true, true); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(31.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    At(40, function() Cast(8177); G.SetCooldown(true, false) end)
    At(55, function() G.SetCooldown(false) end) -- 15 s, the game says nothing
    At(60, function() Cast(8177); G.SetCooldown(true, false) end)
    At(74, function() G.SetCooldown(true, true) end) -- its own cooldown over, a GCD outlasting it
    At(75, function() G.SetCooldown(false) end)
    Run(80)
    Eq(AlertTexts(), "Grounding Totem ready! | Grounding Totem ready!", "the long ones only, no Flame Shock")
    local a = {}
    for _, s in ipairs(Shown("alerts")) do if s.text ~= "+Combat" then a[#a + 1] = s end end
    Ok(a[1] and a[1].t >= 55 and a[1].t <= 55.15, "the first when it ended")
    Ok(a[2] and a[2].t >= 75 and a[2].t <= 75.15, "the second when it could be cast")
end)

-- The game's files of the author's recordings: a cast from Ghost Wolf (Flame Shock, Earth Shock,
-- totems) removes Ghost Wolf in the cast's moment; a Shock pull had ended "Maelstrom Ready!"
Test("a Shock out of Ghost Wolf leaves the game's proc up; a spell with a cast bar still uses it", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(2, function() G.SetForm(16); SIM.Fire("UNIT_AURA", "player", {}) end)
    At(5, function() HiddenRemove(); G.SetForm(nil); Cast(8042) end) -- removal first, as in the file
    At(8, function() G.SetForm(16); SIM.Fire("UNIT_AURA", "player", {}) end)
    At(10, function() Cast(8042); HiddenRemove(); G.SetForm(nil) end) -- the form read 16 in the frame
    Run(12)
    Eq(ProcsUp(), "game", "still up after both Shocks")
    At(13, function() Cast(8042); HiddenRemove() end) -- no form: as before, taken as used
    Run(14)
    Eq(ProcsUp(), "", "a cast with a removal and no form still ends it")
    At(15, function() SIM.Fire("UNIT_SPELLCAST_START", "player", "Cast-x", 403) end) -- a hard-cast bolt
    At(17, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(18, function() G.SetForm(16); SIM.Fire("UNIT_AURA", "player", {}) end)
    At(20, function() Cast(403); HiddenRemove(); G.SetForm(nil) end) -- the instant bolt out of Ghost Wolf
    Run(21)
    Eq(ProcsUp(), "", "the bolt used it up")
end)

Test("a proc notice nothing uses up goes after 30 s; with the option off, none", function()
    NewGame()
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    Run(30.5)
    Eq(ProcsUp(), "game", "up")
    Run(31.5)
    Eq(ProcsUp(), "", "gone")
    ForeverFloatingTextDB.showGameProcs = false
    At(33, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    Run(34)
    Eq(#G.procs, 1, "off: not shown")
end)

-- (1.31.6) The author, 2026-11-12: "Maelstrom Ready!" stays while swings refresh the stacks, but the
-- text went 30 s after it showed ("if i refresh stacks at 15sec left ready! still goes away"). The
-- game's answers here: buffs hidden in combat (a read then fails), readable out of it.
-- (1.31.8) As in game (2026-11-12 19:08 log): Ready! (408501) is never found by addons; Maelstrom
-- Weapon (408505) is, with its stacks, while buffs are readable
local function Maelstrom(s)
    C_Secrets = {ShouldAurasBeSecret = function() return s.hidden end}
    local function Read(id)
        if s.hidden then error("Auras cannot be accessed when secret while tainted") end
        if id == 408505 and s.stacks then return {spellId = id, name = "Maelstrom Weapon", applications = s.count or s.stacks} end
    end
    C_UnitAuras = {GetPlayerAuraBySpellID = Read,
        GetAuraDataByIndex = function(unit, i) if i == 1 then return Read(408505) end end}
end
Test("a Maelstrom notice stays while Maelstrom Weapon is at 5 stacks or buffs can't be read, and goes with it", function()
    NewGame()
    local s = {hidden = true, stacks = 5}
    Maelstrom(s)
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end) -- the 5th stack, in a fight
    At(5, function() s.hidden = false; SIM.Fire("PLAYER_REGEN_ENABLED") end) -- the mob died, Ready! still on
    Run(6)
    Eq(ForeverFloatingTextCharDB.maelstromSeen, true, "seen with Maelstrom after the fight")
    Eq(ProcsUp(), "game", "after the fight with 5 stacks: up")
    At(25, function() s.hidden = true; SIM.Fire("PLAYER_REGEN_DISABLED") end) -- a swing refreshes the stacks: a fight
    Run(40)
    Eq(ProcsUp(), "game", "past 30 s in a fight, buffs unreadable: stays")
    At(45, function() s.hidden = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(62)
    Eq(ProcsUp(), "game", "out of combat at 5 stacks: stays past its next 30 s")
    -- the buff runs out out of combat (the author, 2026-11-12: the text stayed after the buff dropped)
    At(63, function() s.stacks = nil; SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {7}}) end)
    Run(63.5)
    Eq(ProcsUp(), "", "gone with the buff")
    -- used unseen in a fight, stacks built up again to 4: gone once the fight is over
    s.stacks, s.hidden = 5, true
    At(70, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(75, function() s.stacks = 4 end)
    At(80, function() s.hidden = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(81)
    Eq(ProcsUp(), "", "4 stacks after the fight: Ready! is gone")
    -- the stack count unreadable: Maelstrom Weapon on you is enough
    s.stacks, s.count, s.hidden = 5, SIM.Secret(5), true
    At(90, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(95, function() s.hidden = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(96)
    Eq(ProcsUp(), "game", "stacks hidden, the buff on you: up")
    C_Secrets, C_UnitAuras = nil, nil
end)

-- (1.31.7) The author's 2026-11-12 18:19 log (123765.513): 0.5 s after a fight 1.31.6 ended the text,
-- GetPlayerAuraBySpellID(408501) finding nothing, while the game's file had Ready! on to its end, 7 s
-- later ("its constantly disappearing now")
Test("Ready! not found by its ID after a fight doesn't end the text (18:19 log)", function()
    NewGame({db = {maelstromSeen = true}})
    local s = {hidden = true, stacks = 5}
    Maelstrom(s)
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(4, function() s.hidden = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    At(5, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {3}}) end) -- Flurry fades
    Run(10)
    Eq(ProcsUp(), "game", "still up after the fight")
    C_Secrets, C_UnitAuras = nil, nil
end)

-- (1.31.35) The author, 2026-11-23, no log: the text up out of combat with no buff left. Buffs
-- are hidden under the encounter restriction too, out of combat or dead; the game says when a
-- restriction ends (ADDON_RESTRICTION_STATE_CHANGED: type, state; RestrictedActionsDocumentation.lua)
Test("a Maelstrom notice goes when a restriction ends with the buff gone, and once it has settled", function()
    NewGame({db = {maelstromSeen = true}})
    local s = {hidden = true, stacks = 5}
    Maelstrom(s)
    local ENCOUNTER, COMBAT, INACTIVE, ACTIVE = 1, 0, 0, 2
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    -- out of combat with every buff gone, the encounter going on: still hidden, no UNIT_AURA to come
    At(3, function() s.stacks = nil; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    At(4, function() SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, INACTIVE) end)
    Run(10)
    Eq(ProcsUp(), "game", "buffs still hidden: stays")
    At(11, function() s.hidden = false; SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", ENCOUNTER, INACTIVE) end)
    Run(11.2)
    Eq(ProcsUp(), "", "the encounter over, no Maelstrom Weapon: gone a frame later")
    -- a restriction ending with the 5 stacks on you, and one starting, end nothing
    s.stacks, s.hidden = 5, true
    At(20, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(22, function() s.hidden = false; SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, INACTIVE) end)
    At(24, function() s.stacks = nil; SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, ACTIVE) end)
    Run(25)
    Eq(ProcsUp(), "game", "5 stacks at a restriction's end, and a restriction starting: stays")
    At(26, function() SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, INACTIVE) end)
    Run(26.2)
    Eq(ProcsUp(), "", "gone at the next end")
    -- the buff goes within 0.5 s of the notice, out of combat, and nothing of yours changes after
    s.stacks = 5
    At(30, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(30.2, function() s.stacks = nil; SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {7}}) end)
    Run(30.4)
    Eq(ProcsUp(), "game", "within the notice's settle time: not yet")
    Run(31)
    Eq(ProcsUp(), "", "gone once the notice has settled, not at its 30 s")
    C_Secrets, C_UnitAuras = nil, nil
end)

Test("a notice of a player never seen with Maelstrom still goes after 30 s", function()
    NewGame()
    local s = {hidden = false}
    Maelstrom(s)
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")); SIM.Fire("UNIT_AURA", "player", {}) end)
    At(5, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {3}}) end)
    Run(30.5)
    Eq(ProcsUp(), "game", "another class's notice: not ended by a missing Ready!")
    Run(31.5)
    Eq(ProcsUp(), "", "gone at 30 s, as before")
    Eq(ForeverFloatingTextCharDB.maelstromSeen, nil, "not taken for Maelstrom")
    C_Secrets, C_UnitAuras = nil, nil
end)

-- The game logs the proc as a cast of yours too: a cast line in its frame with no cast of yours,
-- as a totem's attack looks in a dungeon. In a swing's frame with Windfury lines it would hold one back.
Test("the game's proc cast line isn't taken for a totem's: both Windfury attacks keep their lines", function()
    for _, feedFirst in ipairs({false, true}) do
        NewGame()
        At(1, function()
            Swing(3.60)
            if feedFirst then Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end
            Line("SPELL_CAST_SUCCESS")
            if not feedFirst then Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end
            Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE")
        end)
        At(1.228, function() Hit() end)
        At(1.504, function() Hit() end)
        At(1.958, function() Hit() end)
        Run(3)
        Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both attacks, the notice "
            .. (feedFirst and "first" or "after its line"))
    end
end)

Test("weapon speed doesn't move the delay: an attack speed buff's 2.54 s swing still hits at 0.461", function()
    NewGame()
    At(1, function() Swing(2.54) end)
    At(1.461, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your swing"), 1, "shown (1.25.1 dropped these)")
end)

Test("Flurry's 0.415 s hit is yours, even when frames make it 0.400", function()
    NewGame()
    At(1, function() Swing(2.95) end)
    At(1.400, function() Hit() end)
    At(5, function() Swing(2.95) end)
    At(5.415, function() Hit() end)
    Run(7)
    Eq(Count(Decisions("show"), "your swing"), 2, "both shown")
end)

Test("Ghost Wolf's swing hits sooner, 0.292-0.396 s", function()
    NewGame()
    At(1, function() G.SetForm(16); Swing(2.95); G.SetForm(nil) end)
    At(1.292, function() Hit() end)
    At(5, function() G.SetForm(16); Swing(3.30); G.SetForm(nil) end)
    At(5.396, function() Hit() end)
    Run(7)
    Eq(Count(Decisions("show"), "your swing"), 2, "both shown")
end)

Test("Stormstrike in the swing's frame delays its hit to 0.994 s", function()
    NewGame()
    At(1, function() Swing(); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.994, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your Combat Log line"), 1, "Stormstrike's own hit")
    Eq(Count(Decisions("show"), "later as your Stormstrike"), 1, "the swing's delayed hit")
end)

Test("a cast up to 0.44 s after the swing delays it too (Stormstrike, Totemic Recall)", function()
    NewGame()
    At(1, function() Swing() end)
    At(1.439, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.995, function() Hit() end)
    At(5, function() Swing() end)
    At(5.294, function() Cast(36936) end)
    At(5.997, function() Hit() end)
    Run(7)
    Eq(Count(Decisions("show"), "later as your Stormstrike"), 1, "after Stormstrike")
    Eq(Count(Decisions("show"), "later as your Totemic Recall"), 1, "after Totemic Recall")
end)

Test("a cast that doesn't delay the swing (Fire Nova): its normal hit is still yours, shown later", function()
    NewGame()
    At(1, function() Swing() end)
    At(1.364, function() Cast(8042) end) -- a cast whose swing hit came on time (2026-11-07 dungeon log)
    At(1.461, function() Hit() end)
    Run(3)
    -- (60 frames a second: the 0.461 s hit reads 0.45)
    local shows = Decisions("show")
    Eq(Count(shows, "your swing, 0.4"), 1, "shown, once the late window closed")
    Ok(tonumber(shows[1]:match("^(%d+%.%d+)")) > 2, "decided after the late window")
end)

Test("a triggered spell (no UNIT_SPELLCAST_SENT) doesn't delay the swing", function()
    NewGame()
    At(1, function() Swing(); Cast(133, true); Line("SPELL_DAMAGE"); Hit(nil, 4) end)
    At(1.461, function() Hit() end)
    Run(3)
    local shows = Decisions("show")
    Eq(Count(shows, "your swing, 0.4"), 1, "the swing on time")
    Ok(tonumber(shows[#shows]:match("^(%d+%.%d+)")) < 1.7, "decided at once, no late window")
end)

Test("a long cast stays \"sent\" however many casts come in between", function()
    NewGame()
    At(1, function()
        SIM.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-long", 36936) -- its SENT at the start
        for i = 1, 150 do SIM.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-other-" .. i, 8042) end
        SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-long", 36936)
    end)
    Run(2)
    local noSent = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("no UNIT_SPELLCAST_SENT", 1, true) then noSent = noSent + 1 end end
    Eq(noSent, 0, "not taken for triggered")
end)

Test("with a cast before its hit, someone else's hit at 0.46 doesn't take the delayed swing", function()
    NewGame()
    At(1, function() Swing(); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.46, function() Hit() end) -- someone else's
    At(1.994, function() Hit() end) -- yours
    Run(3)
    Eq(Count(Decisions("show"), "later as your Stormstrike"), 1, "the delayed one is the swing")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 1, "the other one dropped")
end)

Test("a Stormstrike parried after the swing is Stormstrike's, not the swing's", function()
    NewGame({db = {showMisses = true}}) -- (off by default: misses are then not matched at all)
    At(1, function() Swing() end)
    At(1.439, function() Cast(17364); Line("SPELL_MISSED", "PARRY"); Miss("nameplate1", "PARRY") end)
    At(1.995, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "later as your Stormstrike"), 1, "the swing's delayed hit")
end)

Test("someone else's hit with nothing of yours is dropped", function()
    NewGame()
    At(1, function() Hit("nameplate2", 1) end)
    At(2, function() Hit("nameplate1", 16) end)
    At(3, function() Swing() end)
    At(4.0, function() Hit() end) -- 1.0 s after a swing with no cast: not the swing's
    Run(5)
    Eq(#Decisions("show"), 0, "nothing shown")
end)

-- (1.28.8) a swing with a cast before its hit is decided ~0.6 s after the hit came
Test("a swing's hit whose nameplate went to another mob meanwhile shows where it was, not on that mob", function()
    NewGame()
    At(1, function() Swing(); Cast(36936) end)
    At(1.461, function() Hit() end)
    At(1.6, function()
        SIM.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
        SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1") -- the same plate, another mob
    end)
    Run(3)
    Eq(Count(Decisions("show"), "your swing"), 1, "still yours")
    Eq(Count(Decisions("show"), "its nameplate went away, shown where it was"), 1, "shown where it was")
    local numbers = 0
    for _, s in ipairs(G.shown) do
        if not s.key or type(s.key) ~= "string" then
            numbers = numbers + 1
            Ok(s.plate == nil, "not anchored to the plate")
        end
    end
    Eq(numbers, 1, "one number")
end)

Test("a long heal's target is kept however many casts are sent in between", function()
    NewGame()
    SIM.spells[331] = {name = "Healing Wave", helpful = true}
    At(1, function()
        SIM.Fire("UNIT_SPELLCAST_SENT", "player", "Friend", "Cast-heal", 331)
        for i = 1, 120 do SIM.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-other-" .. i, 8042) end
        SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-heal", 331)
    end)
    Run(2)
    local named = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        if l:find("cast Healing Wave on Friend", 1, true) then named = named + 1 end
    end
    Eq(named, 1, "the target's name still known")
end)

Test("buffs off: UNIT_AURA shows nothing; turned on, buffs from meanwhile fade by name", function()
    NewGame({db = {showAuras = false, showAuraFades = true, showTotemBuffs = true}})
    local now = {TotemAura("Strength of Earth", 21)}
    C_UnitAuras = {GetAuraDataByIndex = function(unit, i) return unit == "player" and now[i] or nil end}
    At(1, function() Cast(8160); SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura("Strength of Earth", 21)}}) end)
    At(2, function() SIM.Fire("UNIT_AURA", "player", {updatedAuraInstanceIDs = {21}}) end)
    Run(3)
    Eq(#AuraTexts(), 0, "nothing while off")
    ForeverFloatingTextDB.showAuras = true
    At(4, function() SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {21}}) end)
    Run(5)
    local t = AuraTexts()
    Eq(#t, 1, "the fade")
    Eq(t[1], "<Strength of Earth> fades", "by name")
end)

------------------------------------------------------------------------
-- Windfury (2026-11-09 09:59 log)
------------------------------------------------------------------------
Test("Windfury: two lines with the swing, its hits at +0.23 and +0.50, the swing's at +0.96", function()
    NewGame()
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.228, function() Hit() end)
    At(1.504, function() Hit() end)
    At(1.958, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing")
end)

local function WindfuryAlerts()
    local n = 0
    for _, s in ipairs(Shown("alerts")) do if s.text == "Windfury!" then n = n + 1 end end
    return n
end

Test("\"Windfury!\" once per proc, with its first attack; none for a swing without one, none when off", function()
    NewGame()
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.228, function() Hit() end)
    At(1.504, function() Hit() end)
    At(1.958, function() Hit() end)
    At(5, function() Swing() end) -- a plain swing
    At(5.461, function() Hit() end)
    At(9, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE") end) -- from Stormstrike
    At(9.505, function() Hit() end)
    Run(11)
    Eq(WindfuryAlerts(), 2, "the swing's proc and Stormstrike's")
    for _, s in ipairs(Shown("alerts")) do
        -- the hit at 1.228 falls in the frame at 1.217 (frames of 1/60 s)
        if s.text == "Windfury!" then Ok(s.t >= 1.2, "not before its first attack: " .. s.t); break end
    end
    ForeverFloatingTextDB.showWindfury = false
    At(13, function() Swing(); Line("SPELL_DAMAGE") end)
    At(13.228, function() Hit() end)
    Run(15)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 4, "the extra attacks still shown")
    Eq(WindfuryAlerts(), 2, "off: no alert")
end)

Test("\"Windfury!\" once for a Stormstrike's proc whose second attack a swing takes (08:44 log, 2878.334)", function()
    NewGame()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.227, function() Hit() end)
    At(1.378, function() Swing(nil, "PARRY") end)
    At(1.502, function() Hit() end)
    At(1.959, function() Miss("nameplate1", "PARRY") end)
    Run(3)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(WindfuryAlerts(), 1, "one proc, one alert")
end)

-- Windfury Totem's extra swing (2026-11-11 12:46 and 12:53 logs)
local function Shaman(group) -- a shaman, solo unless told (the stub starts in a group)
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    SIM.inGroup = group or false
end
local function ExtraSwing(speed, missed)
    SIM.Fire("COMBAT_TEXT_UPDATE", "EXTRA_ATTACKS")
    Swing(speed, missed)
end

Test("Windfury Totem: the extra swing 0.10 s later takes the hit 1.46 s after the first swing; one alert", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.60) end)
    At(1.104, function() ExtraSwing(3.60) end)
    At(1.462, function() Hit() end)
    At(2.463, function() Hit() end) -- 12:53 log 17851.842: 1.463 after the first swing
    Run(4)
    Eq(Count(Decisions("show"), "(your swing, "), 1, "the first swing's")
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "the extra swing's")
    Eq(WindfuryAlerts(), 1, "one alert")
end)

-- (1.31.39) Hand of Justice: SPELL_EXTRA_ATTACKS 15601 and one extra swing (2026-11-24 17:11 file)
local function HandOfJustice(worn)
    SIM.spells[15601] = {name = "Hand of Justice"}
    SIM.spells[10614] = {name = "Windfury Totem"}
    SIM.spells[10613] = {name = "Windfury Totem"}
    function GetInventoryItemID(_, slot) return worn and slot == 14 and 4242 or 5151 end
    C_Item = C_Item or {}
    C_Item.GetItemNameByID = function(id) return id == 4242 and "Hand of Justice" or "Another Trinket" end
end
local function AlertCount(text)
    local n = 0
    for _, s in ipairs(Shown("alerts")) do if s.text == text then n = n + 1 end end
    return n
end

Test("Hand of Justice: its extra swing says \"Hand of Justice!\" once, not \"Windfury!\"; its hit as the totem's", function()
    NewGame(); Shaman(); HandOfJustice(true)
    At(0.5, function() Cast(10614) end) -- your totem, rank 3: no extra swings of its own
    At(1, function() Swing(3.60) end)
    At(1.030, function() ExtraSwing(3.60) end) -- the notice and the extra swing in one frame
    At(1.462, function() Hit() end)
    At(2.463, function() Hit() end)
    At(5, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end) -- Stormstrike sets it off: a lone swing
    At(5.050, function() ExtraSwing(3.60) end)
    Run(7)
    Eq(AlertCount("Hand of Justice!"), 2, "one alert a proc")
    Eq(WindfuryAlerts(), 0, "not Windfury's")
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "the extra swing's hit")
end)

Test("Hand of Justice: no alert without the trinket, after a lower-rank totem, or when off; any class", function()
    NewGame(); Shaman(); HandOfJustice(false)
    At(1, function() Swing(3.60) end)
    At(1.104, function() ExtraSwing(3.60) end)
    Run(3)
    Eq(AlertCount("Hand of Justice!"), 0, "not worn")
    Eq(WindfuryAlerts(), 1, "the totem's, as before")
    HandOfJustice(true)
    At(4, function() Cast(10613) end) -- rank 2: its extra swings are the totem's
    At(5, function() Swing(3.60) end)
    At(5.104, function() ExtraSwing(3.60) end)
    Run(7)
    Eq(AlertCount("Hand of Justice!"), 0, "a lower-rank totem down")
    Eq(WindfuryAlerts(), 2, "the totem's")
    At(8, function() Cast(10614) end)
    At(9, function() SIM.Fire("COMBAT_TEXT_UPDATE", "EXTRA_ATTACKS") end)
    Run(10)
    Eq(AlertCount("Hand of Justice!"), 1, "rank 3 down again: the trinket's")
    ForeverFloatingTextDB.showHandOfJustice = false
    At(11, function() SIM.Fire("COMBAT_TEXT_UPDATE", "EXTRA_ATTACKS") end)
    Run(12)
    Eq(AlertCount("Hand of Justice!"), 1, "off")
    NewGame(); HandOfJustice(true) -- no class known
    At(1, function() SIM.Fire("COMBAT_TEXT_UPDATE", "EXTRA_ATTACKS") end)
    Run(2)
    Eq(AlertCount("Hand of Justice!"), 1, "the notice alone, any class")
end)

Test("Windfury Totem: both swings in one frame; a Stormstrike just before the late hit delays it 0.534 s", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.60); ExtraSwing(3.60) end)
    At(1.465, function() Hit() end)
    At(2.447, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end) -- Stormstrike's own hit
    At(2.988, function() Hit() end) -- 12:53 log 17989.289
    Run(5)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "the delayed extra swing's")
    Eq(Count(Decisions("drop"), ""), 0, "nothing dropped")
end)

Test("Windfury Totem with Flurry: the late hit 1.30 s after the first swing (12:46 log)", function()
    NewGame(); Shaman()
    -- the weapon's Flurry delay learned first (three plain swings at 0.415; 1.417 is the frame at
    -- 0.4167: in frames of 1/60 s 1.415 falls in the one at 0.400, a delay the game didn't show)
    for i = 0, 2 do
        At(1 + 4 * i, function() Swing(3.21) end)
        At(1.417 + 4 * i, function() Hit() end)
    end
    At(13, function() Swing(3.21) end)
    At(13.117, function() ExtraSwing(3.21) end)
    At(13.414, function() Hit() end)
    At(14.303, function() Hit() end) -- 17417.305
    Run(16)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "the extra swing's")
    Eq(Count(Decisions("drop"), ""), 0, "nothing dropped")
end)

-- (1.31.10) The enchant and the totem on one swing (2026-11-13 03:27 log, solo, the game's file):
-- the extra swing hits where the first swing's would after a cast, plus its own delay, all 0.50 s
-- later with the enchant's proc. The weapon's delays as learned there: 0.464 at 3.60 s, 0.355 at 2.77.
local function Learned0327() return {["3.60"] = {{d = 0.464, n = 30}}, ["2.77"] = {{d = 0.355, n = 30}}} end
local function Proc2() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end -- the enchant's two lines

Test("Windfury Totem and the enchant on one swing: the extra swing's hit 1.95 s after it (03:27 log)", function()
    NewGame({db = {showMisses = true, swingAnims = Learned0327()}}); Shaman()
    At(1, function() Swing(3.60); Proc2(); ExtraSwing(3.60) end) -- 156659.256
    At(1.228, function() Hit() end) -- the enchant's attacks
    At(1.502, function() Hit() end)
    At(1.960, function() Hit() end) -- the first swing's, 0.50 + 0.46 after the proc
    At(2.953, function() Hit() end) -- the extra swing's (1.31.9 dropped it)
    Run(5)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the enchant's attacks")
    Eq(Count(Decisions("show"), "(your swing, "), 1, "the first swing's")
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "the extra swing's")
    Eq(Count(Decisions("drop"), ""), 0, "nothing dropped")
    -- the extra swing parried, 1.954 (156704.613)
    At(10, function() Swing(3.60); Proc2(); ExtraSwing(3.60, "PARRY") end)
    At(10.229, function() Hit() end)
    At(10.503, function() Hit() end)
    At(10.961, function() Hit() end)
    At(11.954, function() Miss("nameplate1", "PARRY") end)
    Run(13)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 2, "the parry too")
    UnitClass = nil
end)

Test("Windfury Totem and the enchant with Flurry: 1.61 s; Flurry from a crit in the pair's frame: 1.35 s", function()
    NewGame({db = {swingAnims = Learned0327()}}); Shaman()
    At(1, function() Swing(2.77); Proc2(); ExtraSwing(2.77) end) -- 156688.722
    At(1.233, function() Hit() end)
    At(1.501, function() Hit() end)
    At(1.854, function() Hit() end) -- 0.50 + 0.355
    At(2.612, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "with Flurry")
    -- 156685.888: first swing 3.60 s, Stormstrike in the frame, the extra swing already 2.77 s
    At(10, function() Swing(3.60); Cast(17364); Line("SPELL_DAMAGE"); Hit(); ExtraSwing(2.77) end)
    At(10.998, function() Hit() end) -- the first swing's, delayed by Stormstrike
    At(11.351, function() Hit() end) -- the extra swing's: 0.464 x 2.15 + 0.355
    Run(13)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 2, "Flurry on the extra swing only")
    Eq(Count(Decisions("drop"), ""), 0, "nothing dropped")
    UnitClass = nil
end)

Test("Windfury Totem and the enchant: a hit where the extra swing would land without the proc isn't it", function()
    NewGame({db = {swingAnims = Learned0327()}}); Shaman(true)
    At(1, function() Swing(3.60); Proc2(); ExtraSwing(3.60) end)
    At(1.228, function() Hit() end)
    At(1.502, function() Hit() end)
    At(1.960, function() Hit() end)
    At(2.461, function() Hit() end) -- someone else's, at the extra swing's moment without a proc
    Run(4)
    Eq(Count(Decisions("show"), "your extra swing"), 0, "not taken")
    UnitClass = nil
end)

-- (1.31.11) The author's 2026-11-13 08:08 log, a 15% haste buff on: 3.13 s swings 0.403, Flurry 2.41 s 0.309
local function Learned0808() return {["3.13"] = {{d = 0.403, n = 30}}, ["2.41"] = {{d = 0.309, n = 30}}} end

Test("Windfury Totem: Flurry from a crit between the two swings, the extra on Flurry's delay", function()
    NewGame({db = {swingAnims = Learned0808()}}); Shaman()
    At(0.5, function() Swing(2.41) end) -- a Flurry swing a moment before: its swing time is known
    At(0.809, function() Hit() end)
    At(4, function() Swing(3.13); ExtraSwing(3.13) end) -- 173699.847
    At(4.411, function() Hit(nil, nil, "CRITICAL") end) -- the first swing's crit: Flurry
    At(5.180, function() Hit() end) -- the extra's: 0.403 x 2.15 + 0.309 = 1.175 (1.31.10 dropped it)
    Run(7)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "on Flurry's delay")
    -- with no crit, a hit there isn't the extra swing's
    NewGame({db = {swingAnims = Learned0808()}}); Shaman(true)
    At(0.5, function() Swing(2.41) end)
    At(0.809, function() Hit() end)
    At(4, function() Swing(3.13); ExtraSwing(3.13) end)
    At(4.411, function() Hit() end)
    At(5.180, function() Hit() end) -- someone else's
    Run(7)
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 0, "no crit: not taken")
    UnitClass = nil
end)

Test("Windfury Totem: the extra's Miss two frames after the first swing's hit, both shown", function()
    NewGame({db = {showMisses = true, swingAnims = Learned0808()}}); Shaman()
    At(1, function() Swing(3.13); Proc2(); ExtraSwing(3.13, "MISS") end) -- 173613.319
    At(1.229, function() Hit() end)
    At(1.503, function() Hit() end)
    At(1.900, function() Hit(nil, nil, "CRITICAL") end)
    At(1.917, function() Miss("nameplate1", "MISS") end) -- the next frame (0.006 s later in game)
    Run(4)
    Eq(Count(Decisions("show"), "with your swing's hit"), 1, "the extra's Miss")
    Eq(Count(Decisions("drop"), ""), 0, "nothing dropped")
    UnitClass = nil
end)

Test("a swing's number just after your killing blow is shown, solo; not in a group", function()
    NewGame({db = {swingAnims = Learned0808()}}); Shaman()
    At(1, function() Swing(2.41); ExtraSwing(2.41) end) -- 173597.406
    At(1.314, function() Hit() end)
    At(1.565, function() Cast(17364); Line("SPELL_DAMAGE"); Line("PARTY_KILL"); Hit() end) -- the kill
    At(1.670, function() Hit() end) -- the extra's, 0.105 s after
    Run(3)
    Eq(Count(Decisions("show"), "after your killing blow"), 1, "shown")
    NewGame({db = {swingAnims = Learned0808()}}); Shaman(true)
    At(1, function() Swing(2.41); ExtraSwing(2.41) end)
    At(1.314, function() Hit() end)
    At(1.565, function() Cast(17364); Line("SPELL_DAMAGE"); Line("PARTY_KILL"); Hit() end)
    At(1.670, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "after your killing blow"), 0, "in a group: not")
    UnitClass = nil
end)

Test("a new swing time takes the delays of the last minute's, scaled (haste, Flurry)", function()
    NewGame({db = {swingAnims = {["3.60"] = {{d = 0.464, n = 30}}}}})
    SIM.inGroup = false
    At(1, function() Swing(3.60) end)
    At(1.464, function() Hit() end)
    At(5, function() Swing(2.41) end) -- haste and Flurry: 0.464 x 2.41 / 3.60 = 0.311
    At(5.310, function() Hit() end) -- outside the plain window (0.39-0.55)
    Run(7)
    Eq(Count(Decisions("show"), "(your swing, "), 2, "both shown")
    -- with nothing seen in the last minute, nothing to scale from (after a hit of someone else's:
    -- else it could only be the swing's, FFT.Owed)
    NewGame({db = {swingAnims = {["3.60"] = {{d = 0.464, n = 30}}}}})
    SIM.inGroup = false
    At(0.5, function() Hit() end)
    At(1, function() Swing(2.41) end)
    At(1.310, function() Hit() end)
    At(1.700, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "(your swing, "), 0, "not shown")
end)

Test("Windfury Totem: not for another class, not an off-hand swing", function()
    NewGame() -- no class: not a shaman
    SIM.inGroup = false
    At(1, function() Swing(3.60) end)
    At(1.104, function() ExtraSwing(3.60) end)
    At(2.463, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "your extra swing"), 0, "another class")
    Eq(WindfuryAlerts(), 0, "another class: no alert")
    NewGame(); Shaman()
    At(1, function() Swing(2.60) end)
    At(1.05, function() SIM.Fire("PLAYER_SWING", 2.60, 1); SIM.ClogLine("SWING_DAMAGE") end) -- off hand
    Run(3)
    Eq(WindfuryAlerts(), 0, "an off-hand swing isn't an extra one")
    UnitClass = nil
end)

-- (1.31.30) Windfury Weapon is a shaman's: a hunter's 2026-11-20 16:48 log, 17841.120, "Windfury!"
-- with his Auto Shot's hit 0.485 s after a line left in the shot's frame. The proc's own rule was
-- the one Windfury rule that didn't ask the class.
Test("another class has no Windfury Weapon: unused lines with its swing or cast are no proc", function()
    NewGame()
    UnitClass = function() return "Hunter", "HUNTER", 3 end
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.228, function() Hit() end) -- where a Windfury attack would land
    At(1.461, function() Hit() end) -- the swing's own, at its usual delay
    At(5, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE") end) -- a physical instant
    At(5.505, function() Hit() end)
    Run(7)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 0, "no hit shown as a Windfury attack")
    Eq(WindfuryAlerts(), 0, "no alert")
    Eq(Count(Decisions("show"), "(your swing, 0.4"), 1, "the swing doesn't wait for a proc: its hit at 0.46 s")
    Eq(Count(Decisions("show"), "later as your Windfury"), 0, "nor is any swing delayed by one")
    UnitClass = nil
end)

-- (1.30.7) the late hit in a group too: 2026-11-11 16:33 log, 31166.195 (+1.463; the warrior's own +1.580)
Test("Windfury Totem in a group: the late hit is the extra swing's, a stranger's 0.50 s after it isn't yours", function()
    NewGame(); Shaman(true)
    At(1, function() Swing(3.60) end)
    At(1.104, function() ExtraSwing(3.60) end)
    At(1.462, function() Hit() end) -- yours, the first swing's
    At(1.600, function() Hit() end) -- someone else's, where a plain swing 0.10 s later would hit (1.30.5 showed it)
    At(2.463, function() Hit() end) -- yours, the extra swing's (1.30.6 looked for none in a group)
    At(2.580, function() Hit() end) -- someone else's, 0.12 s after it
    Run(4)
    Eq(Count(Decisions("show"), "(your swing, "), 1, "the first swing's")
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem)"), 1, "the extra swing's")
    Eq(#Decisions("show"), 2, "nothing else shown")
    Eq(WindfuryAlerts(), 1, "one alert")
    UnitClass = nil
end)

-- 2026-11-11 16:33 log, 31010.490: both swings in one frame, two hits at +0.460, none at +1.46
Test("Windfury Totem: the pair's two numbers in one frame are both yours, and no late one is looked for", function()
    NewGame(); Shaman(true)
    At(1, function() Swing(3.60); ExtraSwing(3.60) end)
    At(1.460, function() Hit(); Hit() end)
    At(2.463, function() Hit() end) -- someone else's: the extra swing's hit has come
    Run(4)
    Eq(Count(Decisions("show"), "(your swing, "), 1, "the first swing's")
    Eq(Count(Decisions("show"), "your extra swing (Windfury Totem), with your swing's hit"), 1, "the extra swing's")
    Eq(#Decisions("show"), 2, "the later one isn't shown")
    -- a plain swing's two hits in one frame still can't be told apart
    At(5, function() Swing(3.60) end)
    At(5.460, function() Hit(); Hit() end)
    Run(8)
    Eq(#Decisions("show"), 2, "no extra swing: neither shown")
    -- nor a pair's in a raid
    NewGame(); Shaman(true); SIM.inRaid = true
    At(1, function() Swing(3.60); ExtraSwing(3.60) end)
    At(1.460, function() Hit(); Hit() end)
    Run(4)
    Eq(#Decisions("show"), 0, "in a raid: neither shown")
    UnitClass = nil
end)

Test("Windfury Totem: the one quick hit of a pair that kills teaches the weapon no swing delay", function()
    NewGame(); Shaman()
    -- the swings 0.10 s apart as at 17850.379 (12:53 log), the pair's only number 0.241 s after as at
    -- 17419.307 (12:46 log; there both swings came in one frame, which never taught anything)
    At(1, function() Swing(3.60) end)
    At(1.104, function() ExtraSwing(3.60) end)
    At(1.241, function() Hit() end)
    Run(4)
    local seen = ForeverFloatingTextCharDB.swingAnims and ForeverFloatingTextCharDB.swingAnims["3.60"]
    Eq(seen and #seen or 0, 0, "nothing kept as a delay of the weapon")
    -- (1.31.70) outside a group, on a mob nobody else hits, the hit itself is yours all the same
    Eq(Count(Decisions("show"), "only you on this mob"), 1, "and the hit is shown")
    UnitClass = nil
end)

Test("Windfury from Stormstrike: its extra line in the cast's frame", function()
    NewGame()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE") end)
    At(1.505, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 1, "the extra attack")
end)

Test("a hit outside Windfury's two slots doesn't take its line", function()
    NewGame()
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.36, function() Hit() end) -- between the slots: someone else's
    At(5, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(5.275, function() Hit() end) -- just past the first slot (one such in the 14:54 group log)
    Run(7)
    Eq(Count(Decisions("show"), "Windfury"), 0, "not taken")
end)

Test("Windfury with Flurry: the swing's hit 0.905 s after the proc is yours (14:54 group log)", function()
    NewGame()
    At(1, function() Swing(2.95); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.23, function() Hit() end)
    At(1.50, function() Hit() end)
    At(1.905, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing")
end)

-- 13 procs in the kept logs (2026-11-09 09:59 560419.562: lines +0.103, hits 0.232, 0.504, 0.959 after them)
Test("Windfury lines 0.10 s after the swing: hits timed from the lines", function()
    NewGame()
    At(1, function() Swing() end)
    At(1.103, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.335, function() Hit() end)
    At(1.607, function() Hit() end)
    At(2.062, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "after your swing"), 0, "timed from the lines")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing")
end)

-- 2026-11-10 12:33 log, solo, 7407.949: lines +0.099, hits 0.229, 0.501, 0.911 s after the swing; all dropped
Test("Windfury lines 0.10 s after the swing, hits timed from the swing: all three are yours", function()
    NewGame()
    SIM.inGroup = false -- solo, as in that log
    At(1, function() Swing(2.95) end)
    At(1.099, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.229, function() Hit() end)
    At(1.501, function() Hit() end)
    At(1.911, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "after your swing"), 2, "timed from the swing")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- in the simulator the swing-timed slots let in more of others' hits than they gave back of yours
Test("in a raid, hits timed from the swing are not taken (they could be anyone's)", function()
    NewGame()
    SIM.inRaid = true
    At(1, function() Swing(2.95) end)
    At(1.099, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.229, function() Hit() end)
    At(1.501, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "Windfury"), 0, "not taken")
end)

-- (1.30.7) 2026-11-11 16:56 log, in a party, 32621.033: lines +0.113 ("Windfury Weapon" by the game's
-- file), hits 0.231, 0.505, 0.910 s after the swing; all dropped by 1.30.6 and no "Windfury!"
Test("in a party, Windfury hits timed from the swing are yours, with the alert", function()
    NewGame() -- the stub starts in a group, not a raid
    At(1, function() Swing(3.21) end)
    At(1.113, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.231, function() Hit() end)
    At(1.505, function() Hit() end)
    At(1.910, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "after your swing"), 2, "timed from the swing")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing")
    Eq(#Decisions("drop"), 0, "none dropped")
    Eq(WindfuryAlerts(), 1, "the alert")
end)

-- (1.30.7) 2026-11-11 15:38 log, 29098.123: Stormstrike 0.49 s after a proc, its own hit in its frame
-- taken as the proc's second attack, the real one 0.018 s later dropped
Test("Stormstrike's own hit in a Windfury slot is the cast's; the Windfury attack just after keeps its line", function()
    NewGame()
    At(1, function() Swing(3.60); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.230, function() Hit() end)
    At(1.485, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.503, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 1, "Stormstrike's")
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both Windfury attacks")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- (1.30.8) 2026-11-11 dungeon run: a groupmate's glancing swing in the proc lines' frame (40135.248)
-- and one in the first Windfury slot (40559.032) each took a line; the second attack was dropped
Test("a glancing hit is a white swing's: it takes no spell line and no Windfury line", function()
    NewGame()
    At(1, function() Swing(3.60); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit(nil, 1, "GLANCING") end)
    At(1.219, function() Hit() end)
    At(1.236, function() Hit(nil, 1, "GLANCING") end)
    At(1.492, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both Windfury attacks")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 2, "the two glancing hits")
end)

-- 2026-11-09 14:12 log, 575583.916: lines +0.110, hits 0.234 and 0.501 s after the cast
Test("Windfury from Stormstrike, its lines 0.11 s after the cast, hits timed from the cast", function()
    NewGame()
    SIM.inGroup = false -- solo, as in that log
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.110, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.234, function() Hit() end)
    At(1.501, function() Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "after your Stormstrike"), 2, "timed from the cast")
end)

-- 2026-11-10 12:55 log at 30 frames a second, 8776.974: lines +0.134, hits 0.200 and 0.500 s after
-- them, both dropped by 1.28.10 (only the cast's own frame was looked at; 0.200 is the slot's edge)
Test("at 30 fps: Windfury from Stormstrike with its lines 4 frames after the cast", function()
    NewGame()
    SIM.FRAME = 1 / 30
    GetFramerate = function() return 30 end
    At(3.0, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(3.134, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(3.334, function() Hit() end)
    At(3.634, function() Hit() end)
    Run(5)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- the same log: swings 0.433 / 0.467 s, a Windfury hit 0.500 s after its line, its swing 0.900 s
Test("at 30 fps: a swing 0.433 s after, Windfury hits at the slots' edges and its swing 0.900 s after are yours", function()
    NewGame()
    SIM.FRAME = 1 / 30
    GetFramerate = function() return 30 end
    At(3.0, function() Swing() end)
    At(3.434, function() Hit() end)
    At(6.0, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(6.2, function() Hit() end)
    At(6.534, function() Hit() end)
    At(6.9, function() Hit() end)
    Run(9)
    Eq(Count(Decisions("show"), "your swing, 0.43"), 1, "the plain swing")
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the Windfury swing")
end)

-- 2026-11-10 13:21 log, 10564.144: Stormstrike's proc, a swing 0.365 s later, its hit 0.960 s after the proc
Test("a swing that starts just after a Stormstrike's Windfury proc hits 0.96 s after the proc", function()
    NewGame()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE") end)
    At(1.228, function() Hit() end)
    At(1.365, function() Swing() end)
    At(1.960, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 1, "the Windfury attack")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing, late")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- the same swing with no proc before it lands as usual (Stormstrike 0.45 s before a swing doesn't delay it)
Test("a swing just after a Stormstrike with no proc hits at its usual 0.46 s", function()
    NewGame()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.365, function() Swing() end)
    At(1.826, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "your swing, 0.4"), 1, "the swing on time")
end)

-- 2026-11-10 13:50 log, 12134.959 (Earth Shock in the swing's frame) and 12137.976: 0.886 / 0.887 s
Test("a Flurry swing delayed by a cast hits 0.887 s after it", function()
    NewGame()
    At(1, function() Swing(2.95); Cast(8042); Line("SPELL_DAMAGE"); Hit(nil, 8) end)
    At(1.886, function() Hit() end)
    Run(3.5)
    Eq(Count(Decisions("show"), "later as your Earth Shock"), 1, "the swing")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- the same log, 12379.054: proc with the swing, Stormstrike 0.808 s later, the swing's hit 1.491 s after the proc
Test("a Windfury swing delayed again by a Stormstrike hits 1.49 s after the proc", function()
    NewGame()
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.231, function() Hit() end)
    At(1.500, function() Hit() end)
    At(1.808, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(2.491, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "your swing, 1.4"), 1, "the swing, after the Stormstrike")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- and with Flurry 1.385 s (12108.084, Stormstrike +0.826)
Test("a Flurry Windfury swing delayed by a Stormstrike hits 1.385 s after the proc", function()
    NewGame()
    At(1, function() Swing(2.95); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.231, function() Hit() end)
    At(1.506, function() Hit() end)
    At(1.826, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(2.385, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "your swing, 1.3"), 1, "the swing, after the Stormstrike")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

Test("a totem's line in the swing's frame isn't taken for Windfury", function()
    NewGame()
    At(0.8, function() Line("SPELL_CAST_SUCCESS") end) -- the totem's cast (no cast of yours)
    At(1, function() Swing(); Line("SPELL_DAMAGE") end) -- its damage line, its hit still to come
    At(1.10, function() Hit(nil, 4) end) -- the totem's Fire hit, late
    At(1.228, function() Hit() end) -- someone else's physical hit in Windfury's slot
    Run(3)
    Eq(Count(Decisions("show"), "Windfury"), 0, "no Windfury")
end)

-- Your direct damage line's hit is the event right after it in its frame (NOTES: Windfury in a crowd)
Test("a stranger's hit after yours in your line's frame doesn't take your line", function()
    NewGame()
    At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate2", 8); Hit("nameplate1", 8) end)
    Run(3)
    Eq(#Decisions("show"), 1, "one number")
    Eq(Count(Decisions("show"), "[nameplate2 "), 1, "the hit right after the line")
end)

Test("a stranger's hit before your line in its frame doesn't take it", function()
    NewGame()
    At(1, function() Hit("nameplate1", 8); Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate2", 8) end)
    Run(3)
    Eq(#Decisions("show"), 1, "one number")
    Eq(Count(Decisions("show"), "[nameplate2 "), 1, "the hit right after the line")
end)

Test("a totem's late hit before your line in its frame still takes its own older line", function()
    NewGame({db = {minionSchools = {[3606] = 4}}}) -- Searing Totem's Attack learned as Fire
    At(1, function() Line("SPELL_CAST_SUCCESS") end) -- the totem's cast (no cast of yours)
    At(1.2, function() Line("SPELL_DAMAGE") end)     -- its damage line, its hit still to come
    At(1.25, function() Hit("nameplate1", 4); Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    Run(3)
    Eq(#Decisions("show"), 2, "both numbers")
    Eq(Count(Decisions("show"), " 4]"), 1, "the totem's")
    Eq(Count(Decisions("show"), " 8]"), 1, "Earth Shock's")
end)

-- (1.28.14) From the 2026-11-10 15:25 dungeon log, read against the game's own combat log file.
-- 17824.661: a proc's two lines, a tank's damage shield 0.010 s and the tank's swing 0.037 s later took
-- them, and both Windfury hits were dropped
Test("a line from an earlier frame isn't a later hit's: Windfury's lines wait for their own hits", function()
    NewGame()
    At(1, function() Swing() end)
    At(1.033, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.05, function() Hit("nameplate2", 8) end) -- someone's Nature hit, a frame after the lines
    At(1.067, function() Hit() end)               -- and someone's physical hit
    At(1.267, function() Hit() end)
    At(1.533, function() Hit() end)
    At(1.993, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two Windfury hits")
    Eq(Count(Decisions("show"), "your swing"), 1, "the swing")
    Eq(#Decisions("show"), 3, "nothing else shown")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 2, "the strangers' hits dropped")
end)

Test("Searing Totem's line a frame before its hit counts while its attack is in the air, not otherwise", function()
    NewGame({db = {minionSchools = {[3606] = 4}}})
    At(0.8, function() Line("SPELL_CAST_SUCCESS") end) -- the totem's cast (no cast of yours)
    At(1, function() Line("SPELL_DAMAGE") end)
    At(1.017, function() Hit(nil, 4) end)
    At(4, function() Line("SPELL_DAMAGE") end) -- a line whose hit never came, no attack in the air
    At(4.017, function() Hit(nil, 4) end)      -- someone's Fire hit a frame later
    Run(5)
    Eq(Count(Decisions("show"), "was on its way"), 1, "the totem's hit")
    Eq(#Decisions("show"), 1, "only that one")
    Eq(#Decisions("drop"), 1, "the other dropped")
end)

-- 17982.947: a swing with a miss line; its Dodge 0.416 s later was dropped and a hit 0.436 s later taken.
-- 17956.964: a swing with a hit line; a stranger's Miss was shown as its hit.
Test("a swing's line says hit or miss: a missed swing takes no hit, a swing that hit takes no miss", function()
    NewGame({db = {showMisses = true}})
    At(1, function() Swing(2.95, "DODGE") end)
    At(1.417, function() Miss("nameplate1", "DODGE") end)
    At(1.433, function() Hit() end) -- someone else's, closer to 0.46
    At(5, function() Swing() end)
    At(5.45, function() Miss("nameplate1", "MISS") end) -- someone else's, as close to 0.46
    At(5.467, function() Hit() end)
    Run(7)
    Eq(Count(Decisions("show"), "Dodge (your swing"), 1, "the missed swing's Dodge")
    Eq(Count(Decisions("show"), "your swing"), 2, "and the other swing's hit")
    Eq(#Decisions("drop"), 2, "the strangers' two dropped")
end)

-- 17982.947 again, and 18025.887 (a hit at 0.416 s lost to one at 0.487): every plain swing at
-- "weapon 2.95s" in that log hit after 0.408-0.417 s
Test("a weapon speed whose swings hit at 0.415 s is learned: the next takes the hit there, not one nearer 0.46", function()
    NewGame()
    for i = 0, 2 do
        At(1 + 3 * i, function() Swing(2.95) end)
        At(1.417 + 3 * i, function() Hit() end)
    end
    At(10, function() Swing(2.95) end)
    At(10.417, function() Hit(nil, 1, "CRITICAL") end) -- yours
    At(10.483, function() Hit() end)                   -- someone else's, nearer 0.46
    At(13, function() Swing(3.30) end)                 -- not learned for this speed: can't tell
    At(13.417, function() Hit() end)
    At(13.5, function() Hit() end)
    Run(15)
    Eq(Count(Decisions("show"), "your swing, 0.42"), 4, "the three, and the fourth at 0.415")
    Eq(#Decisions("show"), 4, "nothing else")
    local learned = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("hit after 0.415 s", 1, true) then learned = learned + 1 end end
    Eq(learned, 1, "logged once")
end)

-- 17824.632: proc 0.029 s after the swing, Stormstrike 0.19 s after the proc, the swing's hit 0.959 s
-- after the proc; a hunter's shot 1.41 s after it was shown as the swing "delayed by Stormstrike"
Test("a Windfury swing isn't delayed by a cast soon after the proc", function()
    NewGame()
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.2, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.233, function() Hit() end)
    At(1.5, function() Hit() end)
    At(1.96, function() Hit() end)
    At(2.433, function() Hit() end) -- someone else's, where a delayed hit would come
    Run(4)
    Eq(Count(Decisions("show"), "later as your Windfury came with it"), 1, "the swing's hit, 0.96 s after the proc")
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(#Decisions("drop"), 1, "the late one dropped")
end)

-- (1.29.0) The 2026-11-10 18:53 log (solo, a new weapon, "weapon 3.10s"): plain swings hit after
-- 0.366, 0.464 or 0.732 s; the outer two were dropped
Test("a weapon's other swing delays are learned solo from swings with one hit, then shown", function()
    NewGame({db = {showMisses = true}})
    SIM.inGroup = false
    for i = 0, 2 do
        At(1 + 6 * i, function() Swing(3.10) end)
        At(1.366 + 6 * i, function() Hit(nil, 1, "GLANCING") end)
        At(4 + 6 * i, function() Swing(3.10, "PARRY") end)
        At(4.732 + 6 * i, function() Miss("nameplate1", "PARRY") end)
    end
    At(20, function() Swing(3.10) end)
    At(20.361, function() Hit() end)
    At(23, function() Swing(3.10) end)
    At(23.729, function() Hit() end)
    At(23.760, function() Hit() end)   -- someone else's: the learned delay tells them apart
    At(26, function() Swing(3.30) end) -- another weapon: nothing learned for it, can't tell
    At(26.600, function() Hit() end)
    At(26.650, function() Hit() end)
    Run(28)
    -- (1.31.69) the six that teach it show too (SWING_QUICK.Stretch); they were dropped before
    Eq(Count(Decisions("show"), "your swing, 0.3"), 4, "three while learning, then a hit at 0.366")
    Eq(Count(Decisions("show"), "your swing, 0.7"), 4, "and at 0.732")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 3, "the stranger's, and the other weapon's two")
    local learned = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("hit after 0.%d+ s too") then learned = learned + 1 end end
    Eq(learned, 2, "two delays logged once each")
    Ok(ForeverFloatingTextCharDB.swingAnims and ForeverFloatingTextCharDB.swingAnims["3.10"], "kept in the saved variables")
end)

Test("in a group a delay outside the swing's window takes 5 swings to learn (3 alone), then its hits show", function()
    NewGame()
    for i = 0, 5 do
        At(1 + 3 * i, function() Swing(3.10) end)
        At(1.732 + 3 * i, function() Hit() end)
    end
    Run(20)
    Eq(Count(Decisions("drop"), "no Combat Log line"), 5, "the first five dropped")
    Eq(Count(Decisions("show"), "your swing, 0.7"), 1, "the sixth shown")
end)

-- (1.31.69) While a swing time's delays are being learned, its hit outside the window shows when it
-- can only be the swing's (SWING_QUICK.Stretch)
Test("a new swing time's hit outside the window: not shown with a second hit, a pet out, or the wrong line", function()
    NewGame({db = {showMisses = true}})
    SIM.inGroup = false
    At(0.1, function() Hit() end)                           -- someone else is on the mob (FFT.Owed)
    At(1, function() Swing(3.10) end)
    At(1.620, function() Hit() end)
    At(1.700, function() Hit() end)                         -- which is the swing's?
    At(5, function() Swing(3.10, "DODGE") end)
    At(5.620, function() Hit() end)                         -- its line says it missed
    At(9, function() Swing(3.10) end)
    At(9.620, function() Line("SPELL_DAMAGE"); Hit() end)   -- a damage line's own hit
    At(13, function() SIM.AddUnit("pet", {guid = "Pet-0-1", name = "Wolf"}); Swing(3.10) end)
    At(13.620, function() Hit() end)                        -- the pet's, maybe
    Run(16)
    Eq(Count(Decisions("show"), "your swing"), 0, "none as a swing's")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 6, "dropped: nothing of yours explains them")
    Eq(Count(ForeverFloatingTextLog.lines, "2 hits after your swing"), 1, "told once")
end)

-- The author's 2026-12-12 12:19 log: Bear Form (form 5), every swing "weapon 2.45s", hits 0.484-0.491
-- or 0.614-0.623 s after it; 29 of the later ones were dropped, as nothing was learned in a form
Test("Bear Form: both of its swing delays show from the first swing, and are learned for the form", function()
    NewGame(); SIM.inGroup = false; G.SetForm(5)
    for i = 0, 2 do
        At(1 + 6 * i, function() Swing(2.45) end)
        At(1.487 + 6 * i, function() Hit() end)
        At(4 + 6 * i, function() Swing(2.45) end)
        At(4.618 + 6 * i, function() Hit() end)
    end
    Run(20)
    Eq(Count(Decisions("show"), "your swing"), 6, "all six")
    Ok(ForeverFloatingTextCharDB.formAnims and ForeverFloatingTextCharDB.formAnims["f5:2.45"], "learned for the form")
    Eq(#ForeverFloatingTextCharDB.formAnims["f5:2.45"], 2, "two delays")
    Eq(ForeverFloatingTextCharDB.swingAnims, nil, "not as a weapon's")
    -- learned, they hold in a group too
    local kept = ForeverFloatingTextCharDB.formAnims
    NewGame({db = {formAnims = kept}}); G.SetForm(5)
    At(1, function() Swing(2.45) end)
    At(1.618, function() Hit() end)
    -- but not out of the form, at the same swing time
    At(5, function() G.SetForm(nil); Swing(2.45) end)
    At(5.618, function() Hit() end)
    Run(7)
    Eq(Count(Decisions("show"), "your swing, 0.62"), 1, "in the form")
    Eq(#Decisions("drop"), 1, "not out of it")
end)

Test("Bear Form in a group, nothing learned yet: a hit outside the window stays dropped", function()
    NewGame(); G.SetForm(5)
    At(1, function() Swing(2.45) end)
    At(1.618, function() Hit() end)
    Run(3)
    Eq(#Decisions("show"), 0, "dropped")
    Ok(ForeverFloatingTextCharDB.formAnims["f5:2.45"][1].n < 1, "not learned by one")
end)

-- The same log: an attack that takes the next swing's place. One frame holds its cast and cast line,
-- an empty report, PLAYER_SWING (no swing line), the damage line and the real hit
local function Maul(flag)
    Cast(6807); Hit(nil, 1, nil, 0.4)
    SIM.Fire("PLAYER_SWING", 2.45, 0)
    Line("SPELL_DAMAGE"); Hit(nil, 1, flag, 30)
end
local function MaulMiss() -- only one report, no damage line
    Cast(6807); Line("SPELL_MISSED", "DODGE"); Miss("nameplate1", "DODGE")
    SIM.Fire("PLAYER_SWING", 2.45, 0)
end
local function Bear(opt)
    NewGame(opt); G.SetForm(5)
    SIM.spells[6807] = {name = "Maul", harmful = true, icon = 2006}
end
-- 1711110.536: a stranger's Whirlwind 0.99 s after a Maul was shown as the Maul's swing
Test("Maul takes the swing's place: one number, its empty report dropped, no later hit taken as the swing's", function()
    Bear({db = {showMisses = true}})
    At(1, function() Maul("CRITICAL") end)
    At(1.47, function() Hit() end) -- someone else's, where a swing's hit would come
    At(5, function() Maul() end)
    At(5.99, function() Hit() end) -- and where one delayed by a cast would
    At(9, MaulMiss) -- known by now: no empty report needed
    At(9.47, function() Hit() end)
    Run(12)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 3, "each Maul once, the dodge too")
    Eq(#Decisions("show"), 3, "nothing else")
    Eq(Count(Decisions("drop"), "the empty report before your Maul's hit"), 2, "its empty reports")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 3, "the strangers'")
    Eq(Count(Decisions("show"), "CRITICAL]"), 1, "the real one shown: the crit")
end)

-- 1710759.565 and 1711030.684 in the replay: once Maul was known as physical, its empty report
-- outscored Thorns' number for Thorns' line
Test("Maul with Thorns in its frame: both numbers show, the empty report takes neither line", function()
    Bear()
    ForeverFloatingTextCharDB.spellSchools = {Maul = 1}
    At(1, function() -- Thorns on the mob that struck you, as in the log
        Maul()
        Line("DAMAGE_SHIELD"); Hit("nameplate2", 8, nil, 3)
    end)
    Run(3)
    Eq(#Decisions("show"), 2, "Thorns and Maul")
    Eq(Count(Decisions("drop"), "the empty report before your Maul's hit"), 1, "the empty report")
    local nature = 0
    for _, l in ipairs(Decisions("show")) do if l:find(" 8]", 1, true) then nature = nature + 1 end end
    Eq(nature, 1, "Thorns' is one of them")
end)

Test("Maul's school is learned from its hits, and then they have its icon", function()
    Bear()
    for i = 0, 3 do At(1 + 4 * i, function() Maul() end) end
    Run(16)
    Eq(ForeverFloatingTextCharDB.spellSchools.Maul, 1, "physical")
    Ok(ShownFmts():find("|T2006", 1, true), "with the icon: " .. ShownFmts())
end)

-- A Stormstrike in a swing's frame is cast beside it: the swing has its own line, and its hit comes
Test("a Stormstrike in the swing's frame doesn't take its place", function()
    NewGame()
    for i = 0, 2 do
        At(1 + 4 * i, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Swing() end)
        At(1.994 + 4 * i, function() Hit() end)
    end
    Run(13)
    Eq(Count(Decisions("show"), "your swing"), 3, "each swing's own hit")
    Eq(Count(Decisions("drop"), "the empty report"), 0, "no empty report")
    Eq(ForeverFloatingTextCharDB.swingSpells, nil, "nothing learned")
end)

-- 1710820.775: Demoralizing Roar (no damage) was learned as nature from Thorns' hits beside it
Test("a damage shield's hit teaches no school to the spell cast beside it", function()
    NewGame()
    SIM.spells[99] = {name = "Demoralizing Roar", harmful = true}
    for i = 0, 3 do At(1 + 3 * i, function() Cast(99); Line("DAMAGE_SHIELD"); Hit("nameplate1", 8) end) end
    Run(15)
    Eq((ForeverFloatingTextCharDB.spellSchools or {})["Demoralizing Roar"], nil, "nothing learned")
    Eq(Count(Decisions("show"), "your Combat Log line"), 4, "the shield's hits show")
end)

Test("a hit with its own spell line isn't the swing's at a learned delay", function()
    NewGame({db = {showMisses = true, swingAnims = {["3.10"] = {{d = 0.366, n = 5}, {d = 0.464, n = 5}}}}})
    At(1, function() Swing(3.10, "PARRY") end)
    At(1.373, function() Miss("nameplate1", "MISS"); Line("SPELL_MISSED", "MISS") end) -- a totem's miss
    At(1.464, function() Miss("nameplate1", "PARRY") end)
    Run(3)
    Eq(Count(Decisions("show"), "Parry (your swing"), 1, "the swing's Parry")
    Eq(Count(Decisions("show"), "Miss (your Combat Log line"), 1, "the totem's Miss by its line")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- 30476.705 (two lines: 0.366, 0.756, the swing 1.477), 30352.727 (one line: 0.361, swing 1.482),
-- 30458.068 (one line: 0.179, swing 0.862), 30634.656 (0.230, 0.504, swing 0.965)
Test("Windfury with learned swing delays: attacks at half of one or 0.755 s, the swing 0.50 or 0.755 s plus one", function()
    NewGame({db = {swingAnims = {["3.10"] = {{d = 0.366, n = 5}, {d = 0.464, n = 5}, {d = 0.731, n = 5}}}}})
    At(1, function() Swing(3.10); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.366, function() Hit() end)
    At(1.756, function() Hit() end)
    At(2.477, function() Hit(nil, 1, "GLANCING") end)
    At(5, function() Swing(3.10); Line("SPELL_DAMAGE") end)
    At(5.361, function() Hit() end)
    At(6.482, function() Hit(nil, 1, "GLANCING") end)
    At(9, function() Swing(3.10); Line("SPELL_DAMAGE") end)
    At(9.179, function() Hit() end)
    At(9.862, function() Hit() end)
    At(13, function() Swing(3.10); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(13.230, function() Hit() end)
    At(13.504, function() Hit() end)
    At(13.965, function() Hit(nil, 1, "GLANCING") end)
    Run(16)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 6, "every Windfury attack")
    Eq(Count(Decisions("show"), "later as your Windfury came with it"), 4, "every swing")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- 30209.011: Stormstrike in the swing's frame, its hit 1.494 s after; 30282.250: Stormstrike +0.570, 1.496 s
Test("with a long learned delay a swing delayed by a cast may hit 1.495 s after it", function()
    NewGame({db = {swingAnims = {["3.10"] = {{d = 0.366, n = 5}, {d = 0.464, n = 5}, {d = 0.731, n = 5}}}}})
    At(1, function() Swing(3.10); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(2.494, function() Hit(nil, 1, "GLANCING") end)
    At(5, function() Swing(3.10) end)
    At(5.570, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(6.496, function() Hit() end)
    Run(8)
    Eq(Count(Decisions("show"), "your swing, 1.4"), 2, "both")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- (1.29.1) The 2026-11-10 19:58 log: Flurry swings ("2.77s", learned 0.320 / 0.414 / 0.651) with a cast
-- 0.48-0.60 s after them hit 1.334 and 1.338 s after (34136.259, 34151.090)
Test("the cast-delayed moment of a long delay scales with Flurry", function()
    NewGame({db = {swingAnims = {["2.77"] = {{d = 0.320, n = 5}, {d = 0.414, n = 5}, {d = 0.651, n = 5}}}}})
    At(1, function() Swing(2.77) end)
    At(1.483, function() Cast(8042); Line("SPELL_DAMAGE"); Hit(nil, 8) end)
    At(2.333, function() Hit(nil, 1, "CRITICAL") end)
    Run(4)
    Eq(Count(Decisions("show"), "your swing, 1.3"), 1, "the swing")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- 34136.853: Stormstrike's two Windfury lines with Flurry up; its attacks at 0.365 (half the plain
-- 0.732) and 0.502, then the Flurry swing delayed by that Stormstrike at 1.334
Test("Windfury's attacks go by the plain delays while Flurry is up", function()
    NewGame({db = {swingAnims = {
        ["3.10"] = {{d = 0.366, n = 5}, {d = 0.464, n = 5}, {d = 0.732, n = 5}},
        ["2.77"] = {{d = 0.320, n = 5}, {d = 0.414, n = 5}, {d = 0.651, n = 5}}}}})
    At(1, function() Swing(3.10) end)
    At(1.467, function() Hit() end)
    At(4, function() Swing(2.77) end)
    At(4.6, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(4.967, function() Hit(nil, 1, "CRITICAL") end)
    At(5.1, function() Hit() end)
    At(5.333, function() Hit(nil, 1, "GLANCING") end)
    Run(7)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both attacks")
    Eq(Count(Decisions("show"), "your swing, 1.3"), 1, "the Flurry swing")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- 34190.284: Stormstrike, two Windfury lines and Searing Totem's line in one frame; the totem's hit
-- took its line a little later, and Windfury's second attack was dropped
Test("a totem's line its own hit took isn't held back from Windfury", function()
    NewGame({db = {minionSchools = {[3606] = 4}}})
    At(0.8, function() Line("SPELL_CAST_SUCCESS") end) -- the totem's cast (no cast of yours)
    At(1, function()
        Cast(17364); Line("SPELL_DAMAGE"); Hit()
        Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE")
    end)
    At(1.017, function() Hit(nil, 4) end) -- the totem's Fire hit, a frame later
    At(1.233, function() Hit() end)
    At(1.500, function() Hit(nil, 1, "BLOCK_REDUCED") end)
    Run(3)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both attacks")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

-- (1.30.8) 2026-11-11 dungeon run, 40439.005: Searing Totem's cast line, Stormstrike (its line and
-- hit) 0.019 s later, the totem's line 0.169 s after the cast, its Fire hit 0.196 s after that and
-- a groupmate's Deep Wound 0.020 s later, shown as a Windfury attack with "Windfury!"
Test("a cast's own line doesn't pay what the totem owes: the totem's later line is no Windfury proc", function()
    NewGame({db = {minionSchools = {[3606] = 4}}})
    At(0.800, function() Line("SPELL_CAST_SUCCESS") end) -- the totem's cast (no cast of yours)
    At(0.819, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(0.988, function() Line("SPELL_DAMAGE") end) -- the totem's line
    At(1.184, function() Hit(nil, 4) end) -- the totem's Fire hit
    At(1.204, function() Hit() end) -- a groupmate's
    Run(3)
    Eq(Count(Decisions("show"), "was on its way"), 1, "the totem's hit")
    Eq(Count(Decisions("show"), "Windfury"), 0, "no Windfury attack")
    Eq(WindfuryAlerts(), 0, "no alert")
end)

-- (1.30.0) Where your damage shows, and your target with no nameplate
local function AtSpot(list) -- shown at the damage spot (no plate, its key)
    local n = 0
    for _, s in ipairs(list) do if s.plate == nil and s.key == "damage" then n = n + 1 end end
    return n
end
local function OnPlate(list) -- drawn over a nameplate
    local n = 0
    for _, s in ipairs(list) do if s.plate ~= nil then n = n + 1 end end
    return n
end
local function NoPlateTarget(token)
    local info = {guid = "Creature-0-1-1-1-9-" .. token, name = token, enemy = true}
    SIM.AddUnit(token, info)
    SIM.target = token
    SIM.Fire("PLAYER_TARGET_CHANGED")
    return info
end

Test("with the scrolling area chosen, your damage shows there, not over the nameplate", function()
    NewGame({db = {damageWhere = "spot"}})
    At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit(nil, 8) end)
    At(2, function() Swing() end)
    At(2.467, function() Hit() end)
    Run(4)
    Eq(#Decisions("show"), 2, "both yours")
    Eq(AtSpot(G.shown), 2, "both at the damage spot")
end)

Test("your target with no nameplate: its own reports show at the damage spot", function()
    NewGame()
    NoPlateTarget("mob")
    At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("target", 8) end)
    At(2, function() Swing() end)
    At(2.467, function() Hit("target") end)
    At(3, function() Hit("target") end) -- someone else's, no line, no swing
    Run(5)
    Eq(#Decisions("show"), 2, "the spell and the swing")
    Eq(AtSpot(G.shown), 2, "at the spot")
    Eq(#Decisions("drop"), 1, "the stranger's dropped")
end)

Test("with a nameplate, the target's own report isn't counted twice", function()
    NewGame()
    At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8); Hit("target", 8) end)
    Run(3)
    Eq(#Decisions("show"), 1, "shown once")
    Eq(#Decisions("drop"), 0, "and not looked at as a second hit")
    Eq(OnPlate(G.shown) + AtSpot(G.shown), 1, "drawn once")
    Eq(OnPlate(G.shown), 1, "over the nameplate")
end)

Test("a swing at one target never takes a hit on the next one", function()
    NewGame()
    NoPlateTarget("mob")
    At(1, function() Swing() end)
    At(1.2, function() NoPlateTarget("mob2") end)
    At(1.467, function() Hit("target") end) -- reported for the new target
    Run(3)
    Eq(#Decisions("show"), 0, "not shown")
    Eq(#Decisions("drop"), 1, "dropped")
end)

Test("a swing made before the target's nameplate came takes its hit on the plate", function()
    NewGame()
    local info = NoPlateTarget("mob")
    At(1, function() Swing() end)
    At(1.2, function() SIM.AddUnit("nameplate3", info); SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate3") end)
    At(1.467, function() Hit("nameplate3") end)
    Run(3)
    Eq(Count(Decisions("show"), "your swing"), 1, "the swing's")
    Eq(OnPlate(G.shown), 1, "over the new nameplate")
end)

Test("five spots became three: the heal spot's place carries over to the damage spot", function()
    NewGame({db = {healFallbackX = 120, healFallbackY = 30, healSize = 18, powerX = 5, powerY = -90}})
    local db = ForeverFloatingTextDB
    Eq(db.damageX, 120, "damage spot x from the heal spot")
    Eq(db.damageY, 30, "and y")
    Eq(db.healSize, nil, "the heal spot's settings gone")
    Eq(db.powerX, nil, "the power spot's too")
    Eq(G.FFT.SPOTS.heal, nil, "no heal spot")
    Eq(G.FFT.SPOTS.power, nil, "no power spot")
end)

-- (1.30.0) Loot, from the game's own loot messages (templates as in its enUS GlobalStrings)
local function LootGame(db)
    LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s", "You receive loot: %sx%d"
    LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %s", "You receive item: %sx%d"
    LOOT_ITEM_CREATED_SELF, LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %s.", "You create: %sx%d."
    YOU_LOOT_MONEY, YOU_LOOT_MONEY_MOD, LOOT_MONEY_SPLIT = "You loot %s", "You loot %s (+%s)", "Your share of the loot is %s."
    GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
    ITEM_QUALITY_COLORS = {[0] = {hex = "|cff9d9d9d"}, [1] = {hex = "|cffffffff"}, [2] = {hex = "|cff1eff00"}}
    GetMoneyString = function(copper) return "money:" .. copper end
    NewGame({db = db})
end
local function Link(color, name) return ("|c%s|Hitem:1::::::::|h[%s]|h|r"):format(color, name) end
local function LootTexts()
    local out = {}
    for _, s in ipairs(Shown("loot")) do out[#out + 1] = s.text end
    return out
end

Test("loot: your items in their color with the count, money as coins; not others', not crafted, not gray", function()
    LootGame()
    At(1, function()
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. Link("ff1eff00", "Sample Ring"))
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. Link("ffffffff", "Linen Cloth") .. "x2")
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. Link("ff9d9d9d", "Broken Fang"))  -- gray
        SIM.Fire("CHAT_MSG_LOOT", "You create: " .. Link("ffffffff", "Linen Bandage") .. ".")
        SIM.Fire("CHAT_MSG_LOOT", "Bob receives loot: " .. Link("ff1eff00", "Their Ring") .. ".")
        SIM.Fire("CHAT_MSG_MONEY", "You loot 1 Gold, 23 Silver, 45 Copper")
        SIM.Fire("CHAT_MSG_MONEY", "Your share of the loot is 12 Copper.")
        SIM.Fire("CHAT_MSG_LOOT", SIM.Secret("You receive loot: " .. Link("ff1eff00", "Hidden Ring")))
    end)
    Run(2)
    local t = LootTexts()
    Eq(table.concat(t, " / "), "+|cff1eff00[Sample Ring]|r / +|cffffffff[Linen Cloth]|r x2 / +money:12345 / +money:12", "shown")
    local hidden = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("hidden, skipped", 1, true) then hidden = hidden + 1 end end
    Eq(hidden, 1, "the hidden message logged and skipped")
end)

Test("loot: a link colored by a quality token (|cnIQ2:) is drawn in the quality's color", function()
    LootGame()
    local quality = {Ring = 2, Cloth = 1, Fang = 0}
    C_Item = {GetItemInfo = function(link)
        local name = link:match("%[(.-)%]")
        return name, link, quality[name]
    end}
    local function IQ(q, name) return ("|cnIQ%d:|Hitem:1::::::::|h[%s]|h|r"):format(q, name) end
    At(1, function()
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. IQ(2, "Ring"))
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. IQ(1, "Cloth") .. "x3")
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. IQ(0, "Fang"))
    end)
    Run(2)
    Eq(table.concat(LootTexts(), " / "), "+|cff1eff00[Ring]|r / +|cffffffff[Cloth]|r x3", "green, white, gray left out")
    C_Item = nil
end)

Test("loot: gray shown when chosen, money off, loot off", function()
    LootGame({lootMinQuality = "0", showMoney = false})
    At(1, function()
        SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. Link("ff9d9d9d", "Broken Fang"))
        SIM.Fire("CHAT_MSG_MONEY", "You loot 5 Copper")
    end)
    At(2, function() ForeverFloatingTextDB.showLoot = false; SIM.Fire("CHAT_MSG_LOOT", "You receive loot: " .. Link("ff1eff00", "Ring")) end)
    Run(3)
    Eq(table.concat(LootTexts(), " / "), "+|cff9d9d9d[Broken Fang]|r", "only the gray item")
end)

Test("the alerts spot at the old default (0, 120) moves up to 240 once; a chosen place stays", function()
    NewGame({db = {alertsX = 0, alertsY = 120}})
    Eq(ForeverFloatingTextDB.alertsY, 240, "old default moved")
    NewGame({db = {alertsX = 0, alertsY = 150}})
    Eq(ForeverFloatingTextDB.alertsY, 150, "chosen place kept")
    NewGame({db = {alertsX = 0, alertsY = 120, alertsSpot2 = true}})
    Eq(ForeverFloatingTextDB.alertsY, 120, "120 picked after the move is kept")
    NewGame()
    Eq(ForeverFloatingTextDB.alertsY, 240, "new install")
end)

Test("enemy nameplates off: said once in chat", function()
    NewGame({cvars = {nameplateShowEnemies = "0"}})
    SIM.Fire("PLAYER_REGEN_ENABLED")
    SIM.Fire("PLAYER_REGEN_DISABLED")
    local n = 0
    for _, l in ipairs(SIM.printed) do if l:find("enemy nameplates are off", 1, true) then n = n + 1 end end
    Eq(n, 1, "one notice")
end)

-- (1.31.3) listeners only a class or talent needs
local function Listening(event)
    local n = 0
    for _, f in ipairs(SIM.handlers[event] or {}) do if f.__events[event] then n = n + 1 end end
    return n
end

Test("a class with no reactive ability stops listening for them, with no error", function()
    NewGame()
    Shaman()
    SIM.Fire("UNIT_HEALTH", "target")
    Run(1)
    Eq(Listening("UNIT_HEALTH"), 0, "nothing listens to your target's health")
    Eq(Listening("SPELL_UPDATE_USABLE"), 0, "nor to usable updates")
end)

-- (1.31.28) Clearcasting: the game lights nothing up for it and sends no proc notice (the author's
-- 2026-11-17 19:38 log: gained with an Earth Shock at 289039.963, used by a Flame Shock 11.9 s later)
local function Costs(t) -- spell ID -> mana cost, as C_Spell.GetSpellPowerCost gives it
    C_Spell.GetSpellPowerCost = function(id)
        if t[id] == nil then return nil end
        return {{type = 0, name = "MANA", cost = t[id], minCost = t[id], requiredAuraID = 0, hasRequiredAura = false}}
    end
end
local function ClearAlerts() -- "Clearcasting!" alerts so far
    local n = 0
    for _, s in ipairs(Shown("alerts")) do if s.text == "Clearcasting!" then n = n + 1 end end
    return n
end
Test("\"Clearcasting!\" scrolls by once per proc, when two spells you cast for mana cost none", function()
    NewGame()
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    SIM.spells[10447] = {name = "Flame Shock", harmful = true}
    local cost = {[8042] = 105, [10447] = 160, [133] = 60}
    Costs(cost)
    At(1, function() Cast(8042) end) -- an Earth Shock: its cost is known from here on
    At(1.2, function() Cast(10447) end) -- a Flame Shock: its cost too
    At(1.5, function() Cast(133) end) -- a spell that keeps its cost all along
    Run(2)
    Eq(ClearAlerts(), 0, "nothing yet")
    At(3, function() cost[8042], cost[10447] = 0, 0; Cast(8042); HiddenAdd() end) -- the proc, with an Earth Shock
    Run(4)
    Eq(ClearAlerts(), 1, "an alert, as Windfury's")
    Eq(ProcsUp(), "", "not a row kept at the procs spot")
    At(5, function() HiddenAdd() end) -- another buff of yours, the proc still on you: not said again
    Run(9)
    Eq(ClearAlerts(), 1, "said once")
    At(15, function() cost[8042], cost[10447] = 105, 160; Cast(10447); HiddenRemove() end) -- used by a Flame Shock
    At(20, function() cost[8042], cost[10447] = 0, 0; HiddenAdd() end) -- the next proc
    At(21, function() cost[8042], cost[10447] = 105, 160; Cast(8042); HiddenRemove() end)
    Run(22)
    Eq(ClearAlerts(), 2, "one alert a proc")
end)

-- (1.31.30) the author's 2026-11-20 16:07 log: "Clearcasting!" at 159725.558 and 159742.661, each in
-- the frame of the game's "Maelstrom Ready!" notice, "Lightning Bolt 0, was 215", no Clearcasting
-- in the game's file. That proc frees Lightning Bolt alone (271 of 271 casts in 12 game files).
Test("one spell alone at no cost is another proc's, not Clearcasting; two ranks of it are one spell", function()
    NewGame()
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    SIM.spells[15208] = {name = "Lightning Bolt", harmful = true}
    SIM.spells[10392] = {name = "Lightning Bolt", harmful = true} -- a lower rank
    local cost = {[8042] = 105, [15208] = 215, [10392] = 170}
    Costs(cost)
    At(1, function() Cast(8042) end)
    At(1.2, function() Cast(15208) end)
    At(1.4, function() Cast(10392) end)
    At(3, function() cost[15208], cost[10392] = 0, 0; HiddenAdd() end) -- "Maelstrom Ready!": Lightning Bolt is free
    Run(4)
    Eq(ClearAlerts(), 0, "Lightning Bolt alone, whatever its rank: not Clearcasting")
    At(5, function() cost[15208], cost[10392] = 215, 170; Cast(15208); HiddenRemove() end) -- used
    At(8, function() cost[15208], cost[8042] = 0, 0; HiddenAdd() end) -- Clearcasting: every spell is free
    Run(9)
    Eq(ClearAlerts(), 1, "two different spells free: Clearcasting")
end)

Test("Clearcasting isn't told from a spell never seen to cost mana, nor with highlighted spells off", function()
    NewGame()
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    local cost = {[8042] = 0}
    Costs(cost)
    At(1, function() Cast(8042); HiddenAdd() end)
    Run(2)
    Eq(ClearAlerts(), 0, "free from the first look: that says nothing")
    At(3, function() cost[8042] = 105; Cast(8042) end)
    At(5, function() G.FFT.db.showAlerts = false; cost[8042] = 0; HiddenAdd() end)
    Run(6)
    Eq(ClearAlerts(), 0, "off: not shown")
    -- a cost the game doesn't give (no table, or a hidden one) says nothing either
    At(7, function() G.FFT.db.showAlerts = true; cost[8042] = nil; HiddenAdd() end)
    Run(8)
    Eq(ClearAlerts(), 0, "no cost given: not shown")
    At(9, function() C_Spell.GetSpellPowerCost = function() return SIM.Secret({}) end; HiddenAdd() end)
    Run(10)
    Eq(ClearAlerts(), 0, "a hidden cost: not shown")
end)

Test("Clearcasting by its buff where the game doesn't hide that one; a hidden buff isn't asked for", function()
    NewGame()
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    local s = {hidden = false, on = false, asked = 0}
    C_Secrets = {ShouldSpellAuraBeSecret = function() return s.hidden end, ShouldAurasBeSecret = function() return true end}
    C_UnitAuras = {GetAuraDataByIndex = function() end, GetPlayerAuraBySpellID = function(id)
        s.asked = s.asked + 1
        if id == 16246 and s.on then return {spellId = id, name = "Clearcasting"} end
    end}
    At(1, function() s.on = true; HiddenAdd() end)
    Run(2)
    Eq(ClearAlerts(), 1, "its buff read in a fight: an alert")
    At(3, function() s.on = false; HiddenRemove() end)
    At(5, function() s.hidden, s.on, s.asked = true, true, 0; HiddenAdd() end)
    Run(6)
    Eq(ClearAlerts(), 1, "hidden: nothing shown")
    Eq(s.asked, 0, "and its buff not asked for")
    -- after the fight your buffs are readable: found then
    At(7, function() s.hidden = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(8)
    Eq(ClearAlerts(), 2, "found once readable")
    C_Secrets, C_UnitAuras = nil, nil
end)

-- (1.33.0) the author's 2026-12-26 battleground logs: 91380.237 "Preparation" ("Earth Shock 0, was 248;
-- Stormstrike 0, was 122"), 94388.200 back up at a graveyard ("Ghost Wolf 0, was 100; Lesser Healing Wave 0")
Test("a shaman's Clearcasting isn't told when everything is free (before a battleground, back up at a graveyard)", function()
    NewGame()
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    SIM.spells[10447] = {name = "Flame Shock", harmful = true}
    local cost = {[8042] = 105, [10447] = 160, [1238640] = 100, [17364] = 122}
    Costs(cost)
    local function Free(ids, v) for _, id in ipairs(ids) do cost[id] = v or 0 end; HiddenAdd() end
    local function Back() cost[8042], cost[10447], cost[1238640], cost[17364] = 105, 160, 100, 122; HiddenRemove() end
    At(1, function() Cast(8042) end)
    At(1.2, function() Cast(10447) end)
    At(3, function() Free({8042, 10447, 1238640, 17364}) end) -- everything; Ghost Wolf not cast lately
    Run(4)
    Eq(ClearAlerts(), 0, "everything free: not told")
    Ok(table.concat(ForeverFloatingTextLog.lines, " "):find("everything is free, spell 1238640", 1, true), "and the log says so")
    At(5, Back)
    At(7, function() Free({8042, 10447}) end) -- Clearcasting
    Run(8)
    Eq(ClearAlerts(), 1, "a real one after it: told")
    At(9, Back)
    At(11, function() cost[1238640] = nil; Free({8042, 10447, 17364}) end) -- Ghost Wolf's cost not given
    Run(12)
    Eq(ClearAlerts(), 1, "Stormstrike says it too")
    At(13, Back)
    -- the buff that frees everything ends as Clearcasting comes (the 91380 log's file, 09:05:07.565)
    At(15, function() Free({8042, 10447, 1238640, 17364}) end)
    At(17, function() cost[1238640], cost[17364] = 100, 122; HiddenRemove(); HiddenAdd() end)
    Run(18)
    Eq(ClearAlerts(), 2, "Clearcasting as it ends: told")
end)

Test("a spell that never cost mana doesn't say everything is free", function()
    NewGame()
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    SIM.spells[10447] = {name = "Flame Shock", harmful = true}
    local cost = {[8042] = 105, [10447] = 160, [1238640] = 0}
    Costs(cost)
    At(1, function() Cast(8042) end)
    At(1.2, function() Cast(10447) end)
    At(3, function() cost[8042], cost[10447] = 0, 0; HiddenAdd() end)
    Run(4)
    Eq(ClearAlerts(), 1, "told")
end)

-- (1.32.3) the author's 2026-12-23 log with the game's file: 2 of 6 told, as a form's own attacks cost no
-- mana and pushed the mana spells out of the six watched
Test("a druid's Clearcasting is told in a form, by two spells asked by ID; not when everything is free", function()
    NewGame()
    UnitClass = function() return "Druid", "DRUID", 11 end
    SIM.spells[16246] = {name = "Clearcasting"}
    SIM.spells[16870] = {name = "Clearcasting"}
    SIM.spells[774] = {name = "Rejuvenation", helpful = true}
    SIM.spells[2090] = {name = "Rejuvenation", helpful = true}
    SIM.spells[8921] = {name = "Moonfire", harmful = true}
    SIM.spells[770] = {name = "Faerie Fire", harmful = true}
    SIM.spells[1082] = {name = "Claw", harmful = true}
    local cost = {[774] = 25, [2090] = 105, [8921] = 25, [770] = 55, [2782] = 60, [2893] = 80}
    Costs(cost)
    At(1, function() Cast(770) end)
    At(2, function() cost[770] = 0; HiddenAdd() end) -- shifted: Faerie Fire is free in a form
    At(3, function() Cast(1082) end)
    Run(4)
    Eq(ClearAlerts(), 0, "Faerie Fire says nothing")
    At(5, function() cost[774], cost[2090], cost[8921] = 0, 0, 0; HiddenAdd() end) -- the proc: no mana spell cast yet
    Run(6)
    Eq(ClearAlerts(), 1, "told")
    At(7, function() cost[774], cost[2090], cost[8921] = 25, 105, 25; Cast(1082); HiddenRemove() end) -- the Claw used it
    At(9, function() cost[774], cost[2090] = 0, 0; HiddenAdd() end)
    Run(10)
    Eq(ClearAlerts(), 2, "one of the two is enough")
    At(11, function() cost[774], cost[2090] = 25, 105; Cast(2090); HiddenRemove() end)
    At(13, function() cost[2090] = 0; HiddenAdd() end) -- the rank last cast is the one asked
    Run(14)
    Eq(ClearAlerts(), 3, "by the rank you cast")
    At(15, function() cost[2090] = 105; HiddenRemove() end)
    At(17, function() for id in pairs(cost) do cost[id] = 0 end; HiddenAdd() end) -- "Preparation"
    Run(18)
    Eq(ClearAlerts(), 3, "everything free: not told")
    Ok(table.concat(ForeverFloatingTextLog.lines, " "):find("everything is free", 1, true), "and the log says so")
end)

Test("a druid's recording says what the last spells cost, energy too, once per change; a hidden cost stays hidden", function()
    NewGame()
    UnitClass = function() return "Druid", "DRUID", 11 end
    for _, id in ipairs({16246, 16870}) do SIM.spells[id] = {name = "Clearcasting"} end
    SIM.spells[1082] = {name = "Claw", harmful = true}
    local energy = 45
    C_Spell.GetSpellPowerCost = function(id) if id == 1082 then return {{type = 3, name = "ENERGY", cost = energy}} end end
    local function Said(text)
        local n = 0
        for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("cost now: " .. text, 1, true) then n = n + 1 end end
        return n
    end
    At(1, function() Cast(1082) end)
    At(2, function() Cast(1082); HiddenAdd() end)
    At(3, function() energy = 0; HiddenAdd() end)
    At(4, function() energy = SIM.Secret(45); HiddenRemove() end)
    Run(5)
    Eq(Said("Claw 3:45"), 1, "its cost, once")
    Eq(Said("Claw 3:0"), 1, "free")
    Eq(Said("Claw 3:<secret>"), 1, "hidden")
    Eq(ClearAlerts(), 0, "only logged: no alert by it")
end)

Test("a class without Clearcasting doesn't watch for it", function()
    NewGame()
    UnitClass = function() return "Warrior", "WARRIOR", 1 end
    SIM.spells[16246] = {name = "Clearcasting"}
    local auras = Listening("UNIT_AURA")
    HiddenAdd()
    Run(1)
    Eq(Listening("UNIT_AURA"), auras - 1, "stopped listening to your buffs for it")
    Eq(ProcsUp(), "", "nothing shown")
end)

-- kept last: it leaves C_SpellBook behind (the stub has none)
Test("without Stormstrike its resets aren't watched; learning it, or casting it, watches again", function()
    NewGame()
    local known = false
    C_SpellBook = {IsSpellKnown = function(id) return id == 17364 and known end}
    local cd, combat, feed = Listening("SPELL_UPDATE_COOLDOWN"), Listening("UNIT_COMBAT"), Listening("COMBAT_TEXT_UPDATE")
    SIM.Fire("SPELLS_CHANGED")
    Eq(Listening("SPELL_UPDATE_COOLDOWN"), cd - 1, "no cooldown updates for it")
    -- (1.31.17) one listener fewer to begin with: mobs' dodges and parries are no longer heard at all
    Eq(Listening("UNIT_COMBAT"), combat - 1, "no dodges and parries of yours for it")
    Eq(Listening("COMBAT_TEXT_UPDATE"), feed - 1, "nor the feed's")
    Eq(combat, 2, "UNIT_COMBAT is heard by the matching and by this watch only")
    known = true
    SIM.Fire("SPELLS_CHANGED") -- a talent learned
    Eq(Listening("SPELL_UPDATE_COOLDOWN"), cd, "watched again")
    Eq(Listening("UNIT_COMBAT"), combat, "watched again")
    Eq(Listening("COMBAT_TEXT_UPDATE"), feed, "watched again")
    known = false
    SIM.Fire("SPELLS_CHANGED")
    At(1, function() Cast(17364); G.SetCooldown(true) end) -- the game said no, but you cast it
    At(4.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
    Run(6)
    Eq(Listening("SPELL_UPDATE_COOLDOWN"), cd, "watched once you cast it")
    Eq(StormstrikeAlerts(), 1, "and its reset shown")
    C_SpellBook = nil
end)

------------------------------------------------------------------------
-- (1.31.13) The 2026-11-13 10:28 dungeon log (party of five, the game's file beside it)
------------------------------------------------------------------------
-- 182625.646: a 2.77 s (Flurry) swing, Stormstrike in its frame, its hit at +0.763 dropped and a
-- stranger's at +0.914 shown as "later as your Stormstrike"; 12 of 12 such swings dropped
Test("a swing time learned at 0.355 s: a cast moves its hit to 0.763 s, and a hit at 0.91 isn't it", function()
    NewGame({db = {swingAnims = {["2.77"] = {{d = 0.355, n = 30}}}}})
    At(1, function() Swing(2.77); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.763, function() Hit() end) -- yours
    At(1.914, function() Hit() end) -- someone else's
    Run(4)
    Eq(Count(Decisions("show"), "your Combat Log line"), 1, "Stormstrike's own hit")
    Eq(Count(Decisions("show"), "your swing, 0.7"), 1, "the swing's hit at 0.763")
    Eq(#Decisions("show"), 2, "nothing else")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 1, "the stranger's dropped")
end)

-- 181899.720: its own hit at +0.353 and a stranger's at +0.471 were "as close", both dropped
Test("a swing time learned at 0.355 s: a stranger's hit at 0.46 is no tie, and alone it isn't the swing's", function()
    NewGame({db = {swingAnims = {["2.77"] = {{d = 0.355, n = 30}}}}})
    At(1, function() Swing(2.77) end)
    At(1.355, function() Hit() end) -- yours
    At(1.471, function() Hit() end) -- someone else's
    At(5, function() Swing(2.77) end)
    At(5.46, function() Hit() end)  -- someone else's; yours never came (the mob died)
    Run(8)
    Eq(Count(Decisions("show"), "your swing, 0.3"), 1, "the hit at 0.355")
    Eq(#Decisions("show"), 1, "nothing else")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 2, "both strangers' dropped")
    local ties = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("another hit as close", 1, true) then ties = ties + 1 end end
    Eq(ties, 0, "no tie")
end)

-- (1.31.60) below 60 frames a second a hit's moment is off by up to a frame: two hits a frame
-- apart around the swing's moment are as close, while at 60 they aren't
Test("at 30 fps: two hits a frame apart around your swing's moment can't be told apart", function()
    for _, fps in ipairs({60, 30}) do
        NewGame({db = {swingAnims = {["2.77"] = {{d = 0.355, n = 30}}}}})
        SIM.FRAME = 1 / fps
        GetFramerate = function() return fps end
        At(1, function() Swing(2.77) end)
        At(1.334, function() Hit() end)
        At(1.367, function() Hit() end) -- 0.012 s from the learned 0.355, the other 0.021
        Run(4)
        if fps == 60 then
            Eq(Count(Decisions("show"), "your swing, 0.37"), 1, "at 60 the nearer one is the swing's")
        else
            Eq(#Decisions("show"), 0, "at 30 neither is shown")
            Eq(Count(ForeverFloatingTextLog.lines, "another hit as close"), 1, "and the log says why")
        end
    end
end)

-- 183545.919: a hit 0.959 s after the proc's lines shown for a 2.77 s swing (its own comes at 0.50 + 0.355)
Test("a swing time learned at 0.355 s: after a Windfury proc its hit comes 0.855 s after the lines, not 0.96", function()
    NewGame({db = {swingAnims = {["2.77"] = {{d = 0.355, n = 30}}}}})
    At(1, function() Swing(2.77); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.228, function() Hit() end)
    At(1.504, function() Hit() end)
    At(1.855, function() Hit() end) -- yours
    At(1.96, function() Hit() end)  -- someone else's
    Run(4)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "your swing, 0.8"), 1, "the swing's hit at 0.855")
    Eq(#Decisions("show"), 3, "nothing else")
end)

-- (1.31.41) The 2026-11-30 16:57 log (a 40-player battleground, the game's file beside it),
-- 762543.908: a hasted 3.22 s swing (delay learned 0.403) with a cast before its hit; its own crit
-- at +0.862 dropped, a stranger's at +1.043 shown as "later as your ... came with it"
Test("a swing time learned at 0.403 s: a cast moves its hit to 0.866 s, and a hit at 1.04 isn't it", function()
    NewGame({db = {swingAnims = {["3.22"] = {{d = 0.403, n = 30}}}}})
    At(1, function() Swing(3.22); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.862, function() Hit(nil, nil, "CRITICAL") end) -- yours
    At(2.043, function() Hit(nil, nil, "CRITICAL") end) -- someone else's
    Run(4)
    Eq(Count(Decisions("show"), "your Combat Log line"), 1, "Stormstrike's own hit")
    Eq(Count(Decisions("show"), "your swing, 0.8"), 1, "the swing's hit at 0.866")
    Eq(#Decisions("show"), 2, "nothing else")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 1, "the stranger's dropped")
    -- the unhasted weapon as before: its cast-delayed hit at 0.998, a hit at 0.866 isn't it
    NewGame({db = {swingAnims = {["3.70"] = {{d = 0.463, n = 30}}}}})
    At(1, function() Swing(3.70); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.866, function() Hit() end) -- someone else's
    At(1.996, function() Hit() end) -- yours
    Run(4)
    Eq(Count(Decisions("show"), "your swing, 0.9"), 1, "the swing's hit at 0.998")
    Eq(#Decisions("show"), 2, "nothing else")
end)

------------------------------------------------------------------------
-- (1.31.42) The 2026-11-30 logs (a 40-player battleground, the game's file beside them)
------------------------------------------------------------------------
Test("Windfury's line in a crowd: only the hit right after your line takes it", function()
    -- 765497.585: the totem's line, a stranger's hit before it and the totem's own right after it
    NewGame(); Shaman(true)
    At(1, function() Swing(3.22) end)
    At(1.035, function() Hit(); Line("SPELL_DAMAGE"); Hit(nil, nil, "CRITICAL") end)
    Run(3)
    Eq(Count(Decisions("show"), "your Combat Log line"), 1, "one hit takes the line")
    Eq(Count(Decisions("show"), "CRITICAL"), 1, "the one right after the line")
    -- 765464.055: the enchant's two lines; strangers' hits in their frame, none right after them
    -- on that mob; the proc's own attacks 0.21 and 0.49 s later
    NewGame(); Shaman(true)
    At(1, function() Swing(3.22) end)
    At(1.040, function() Hit(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit("nameplate2"); Hit() end)
    At(1.250, function() Hit() end)
    At(1.530, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "your Combat Log line"), 0, "no stranger's hit takes a line")
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both attacks shown")
    UnitClass = nil
end)

-- 767226.012: hasted swings only (3.22 s, 0.403 = 0.463 x 3.22 / 3.70); a stranger's hit 0.18 s
-- after the proc's lines was taken in the slot at half of 0.403, and the proc's own 0.035 s later dropped
Test("in a group Windfury's first slot goes by the weapon's unhasted delay", function()
    NewGame({db = {swingAnims = {["3.70"] = {{d = 0.463, n = 30}}, ["3.22"] = {{d = 0.403, n = 30}}}}}); Shaman(true)
    At(1, function() Swing(3.22); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.185, function() Hit() end) -- someone else's (the 1/60 s frame at 0.183)
    At(1.230, function() Hit() end) -- yours (0.217)
    At(1.490, function() Hit() end) -- yours (0.483)
    Run(4)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "[nameplate1 1.217"), 1, "the first one at 0.217")
    Eq(Count(Decisions("drop"), "[nameplate1 1.183"), 1, "the stranger's at 0.183 dropped")
    UnitClass = nil
end)

-- 767438.124: a stranger's hit in the wide late window after a cast, the swing's own not there
Test("in a raid a learned swing time's cast-delayed hit is looked for only at its own moment", function()
    local function Play(raid)
        NewGame({db = {swingAnims = {["3.22"] = {{d = 0.403, n = 30}}}}}); Shaman(true); SIM.inRaid = raid
        At(1, function() Swing(3.22); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
        At(2.000, function() Hit() end) -- someone else's; the swing's own (+0.866) never came
        Run(4)
        return Count(Decisions("show"), "your swing")
    end
    Eq(Play(true), 0, "in a raid: not the swing's")
    Eq(Play(false), 1, "in a party the wide window as before")
    SIM.inRaid = nil
    UnitClass = nil
end)

-- the 2026-11-10 18:53 log replayed with no such guard: 0.366 learned first, two swings at 0.46 lost
Test("going by learned delays alone waits until they are well known; one inside the plain window changes nothing", function()
    NewGame({db = {swingAnims = {["3.10"] = {{d = 0.366, n = 3}}, ["3.60"] = {{d = 0.464, n = 30}},
        ["2.90"] = {{d = 0.372, n = 30}, {d = 0.47, n = 2}}}}})
    At(1, function() Swing(3.10) end)  -- learned from 3 swings only
    At(1.464, function() Hit() end)
    At(5, function() Swing(2.90) end)  -- another delay seen twice: still being learned
    At(5.464, function() Hit() end)
    At(9, function() Swing(3.60); Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(9.994, function() Hit() end)
    Run(12)
    Eq(Count(Decisions("show"), "your swing, 0.4"), 2, "both swings in the plain window")
    Eq(Count(Decisions("show"), "later as your Stormstrike"), 1, "3.60 s: the cast-delayed hit as before")
    Eq(#Decisions("drop"), 0, "nothing dropped")
end)

-- 182177.122: lines 0.035 s after the swing, a rogue's two instants 0.19 s after the lines taken as
-- the attacks ("0.23s after your swing"), both real attacks (0.22 and 0.49 s after the lines) dropped
Test("Windfury lines 0.03 s after the swing (a dungeon): a hit 0.18 s after the lines isn't an attack", function()
    NewGame()
    At(1, function() Swing(3.60) end)
    At(1.04, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end) -- the frame at 1.033
    At(1.22, function() Hit() end)  -- someone else's: 0.183 s after the lines, 0.217 after the swing
    At(1.25, function() Hit() end)  -- 0.217 s after the lines
    At(1.52, function() Hit() end)  -- 0.483
    At(1.985, function() Hit() end) -- the swing's own, 0.95 s after the lines
    Run(4)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "the two attacks")
    Eq(Count(Decisions("show"), "after your swing"), 0, "none timed from the swing")
    Eq(Count(Decisions("show"), "later as your Windfury"), 1, "the swing")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 1, "the stranger's dropped")
    Eq(WindfuryAlerts(), 1, "one alert")
end)

-- 183317.268: an instant Lightning Bolt cast in the frame of a Flame Shock tick; the bolt's Nature hit
-- (its line 0.047 s before) dropped, its line read as a Windfury proc, a stranger's hit shown with "Windfury!"
Test("a tick in a spell's cast frame doesn't land the spell: its own hit is yours, its line no Windfury proc", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    ForeverFloatingTextCharDB.spellSchools = {["Lightning Bolt"] = 8, ["Flame Shock"] = 4} -- (1.31.23) the tick's school is one you deal
    At(1, function() Cast(403); Line("SPELL_PERIODIC_DAMAGE"); Hit(nil, 4) end) -- the cast, and a tick's line and hit
    At(1.15, function() Line("SPELL_DAMAGE") end) -- the bolt's line
    At(1.2, function() Hit(nil, 8) end)           -- and its hit, 0.05 s later
    At(1.667, function() Hit() end)               -- someone's physical hit 0.52 s after that line
    Run(4)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 1, "the tick")
    Eq(Count(Decisions("show"), "while your Lightning Bolt was on its way"), 1, "the bolt")
    Eq(Count(Decisions("show"), "Windfury"), 0, "no Windfury attack")
    Eq(WindfuryAlerts(), 0, "no alert")
    Eq(Count(Decisions("drop"), "no Combat Log line"), 1, "the stranger's dropped")
end)

-- 2026-11-13 20:11 log, the game's file beside it: SPELL_DAMAGE "Windfury Totem" (rank 2) 0.02-0.05 s
-- after a swing's row or a Stormstrike's; a "damage" line and a physical hit in one frame (217719.310
-- after a swing, 217937.978 after a Stormstrike). 27 of them, none told as Windfury by 1.31.14.
Test("Windfury Totem's own hit, with its line just after your swing or Stormstrike, says \"Windfury!\"", function()
    NewGame()
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    At(1, function() Swing(3.60) end)
    At(1.031, function() Line("SPELL_DAMAGE"); Hit() end) -- the totem's hit
    At(1.464, function() Hit() end)                        -- the swing's own
    At(5, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end) -- Stormstrike, its hit in its frame
    At(5.037, function() Line("SPELL_DAMAGE"); Hit() end)          -- the totem's hit
    Run(8)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 3, "both totem hits and Stormstrike's")
    Eq(Count(Decisions("show"), "your swing, 0.4"), 1, "the swing's own number as before")
    Eq(#Decisions("drop"), 0, "nothing dropped")
    Eq(WindfuryAlerts(), 2, "an alert for each totem hit")
end)

-- 2026-11-11 18:49 log: swing 39620.065, kill and damage lines and a physical crit at 39620.108,
-- SPELL_DAMAGE "Windfury Weapon" in the game's file (no totem in that run); no alert by 1.31.14
Test("a Windfury attack that kills comes with its line: \"Windfury!\" once, with nothing left to wait for", function()
    NewGame()
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    At(1, function() Swing(3.60) end)
    At(1.043, function() Line("PARTY_KILL"); Line("SPELL_DAMAGE"); Hit(nil, 1, "CRITICAL") end)
    Run(4)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 1, "the attack")
    Eq(WindfuryAlerts(), 1, "one alert")
end)

-- (1.31.63) the game's files: the enchant's attacks "Windfury Weapon" 439440, the totem's "Windfury Totem" 10610
Test("icons: Windfury Weapon's attacks a slot after their lines, the totem's with its line; none when it killed", function()
    NewGame()
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    SIM.spells[6603] = {name = "Auto Attack", icon = 1001}
    SIM.spells[439440] = {name = "Windfury Weapon", icon = 1005}
    SIM.spells[10610] = {name = "Windfury Totem", icon = 1006}
    At(1, function() Swing(3.60); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end) -- the enchant's proc
    At(1.228, function() Hit() end)
    At(1.504, function() Hit() end)
    At(1.958, function() Hit() end)                                         -- the swing's own
    At(5, function() Swing(3.60) end)
    At(5.031, function() Line("SPELL_DAMAGE"); Hit() end)                    -- the totem's hit
    At(5.464, function() Hit() end)
    At(9, function() Swing(3.60) end)
    At(9.043, function() Line("PARTY_KILL"); Line("SPELL_DAMAGE"); Hit() end) -- an attack that kills
    Run(11)
    Eq(#Decisions("show"), 6, "all shown")
    Eq(ShownFmts(), "|T1005:0|t %s | |T1005:0|t %s | |T1001:0|t %s | |T1006:0|t %s | |T1001:0|t %s | nil", "icons")
end)

Test("no \"Windfury!\" for a spell's own hit a frame after its cast, a miss, a tick, another school or class", function()
    NewGame()
    UnitClass = function() return "Shaman", "SHAMAN", 7 end
    At(1, function() Cast(17364) end)                                     -- Stormstrike, its hit a frame late
    At(1.03, function() Line("SPELL_DAMAGE"); Hit() end)
    At(5, function() Swing(3.60) end)
    At(5.02, function() Line("SPELL_MISSED", "DODGE"); Miss("nameplate1", "DODGE") end) -- a miss (the totem's or a proc's)
    At(5.464, function() Hit() end)
    At(9, function() Swing(3.60) end)
    At(9.03, function() Line("SPELL_PERIODIC_DAMAGE"); Hit() end)         -- a physical tick
    At(9.464, function() Hit() end)
    At(13, function() Swing(3.60) end)
    At(13.03, function() Line("SPELL_DAMAGE"); Hit(nil, 4) end)           -- a fire hit (a totem's pulse)
    At(13.464, function() Hit() end)
    At(17, function() Swing(3.60) end)
    At(17.2, function() Line("SPELL_DAMAGE"); Hit() end)                  -- 0.2 s after the swing: not just after it
    At(17.464, function() Hit() end)
    Run(20)
    Eq(WindfuryAlerts(), 0, "no alert on a shaman")
    Eq(#Decisions("drop"), 0, "and every hit shown as before")
    NewGame()
    UnitClass = function() return "Warrior", "WARRIOR", 1 end
    At(1, function() Swing(3.60) end)
    At(1.031, function() Line("SPELL_DAMAGE"); Hit() end)
    At(1.464, function() Hit() end)
    Run(4)
    Eq(WindfuryAlerts(), 0, "no alert on another class")
    Eq(#Decisions("show"), 2, "its hits shown all the same")
end)

Test("the probe logs what a line's text is, at a recording's start and each fight's, and shows nothing", function()
    NewGame()
    local shownBefore = #Shown()
    local function Probes(what)
        local n = 0
        for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("probe: " .. what, 1, true) then n = n + 1 end end
        return n
    end
    At(1, function()
        SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-x-1", 8042) -- (1.31.14) no longer logged
        for _ = 1, 7 do Line("SPELL_DAMAGE") end
    end)
    Run(2)
    Eq(Probes("cast of "), 0, "no cast probe")
    Eq(Probes("line text is a"), 5, "the first five lines' text")
    Eq(#Shown(), shownBefore, "nothing shown")
    At(3, function()
        SIM.Fire("PLAYER_REGEN_DISABLED") -- shows its own "entering combat" notice
        for _ = 1, 4 do Line("SPELL_DAMAGE") end
    end)
    Run(4)
    Eq(Probes("line text is a"), 7, "two more at a fight's start")
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- recording off
    local before = #ForeverFloatingTextLog.lines
    At(5, function() Line("SPELL_DAMAGE") end)
    Run(6)
    Eq(#ForeverFloatingTextLog.lines, before, "nothing logged when not recording")
end)

------------------------------------------------------------------------
-- (1.31.16) Spell schools from the Combat Log, the weapon's own delays, numbers with no plate left
------------------------------------------------------------------------
local function SchoolVotes()
    local n = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("vote for school", 1, true) then n = n + 1 end end
    return n
end

-- The author's saved schools held one spell after two weeks: only the ways used without the
-- Combat Log taught them.
Test("an instant spell's school is learned from its hit and line in its cast's frame, seen three times", function()
    NewGame({without = UNLISTED}) -- in a group
    for i = 0, 1 do
        At(1 + 3 * i, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    end
    Run(6)
    Eq(SchoolVotes(), 2, "two votes")
    Ok(not (ForeverFloatingTextCharDB.spellSchools and ForeverFloatingTextCharDB.spellSchools["Earth Shock"]), "not learned from two")
    At(7, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    Run(9)
    Eq(ForeverFloatingTextCharDB.spellSchools["Earth Shock"], 8, "learned from three")
    At(10, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    Run(12)
    Eq(SchoolVotes(), 3, "no more votes once learned")
    Eq(#Decisions("show"), 4, "all four shown")
end)

Test("no school is learned from a moment that can be something else's", function()
    NewGame({without = UNLISTED})
    -- two hits in the cast's frame; a hit on another mob; a hit in a swing's frame (its proc's);
    -- a tick's line; a miss
    At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit("nameplate1", 8); Hit("nameplate1", 4) end)
    At(4, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate2", 8) end)
    At(7, function() Swing(); Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    At(10, function() Cast(8042); Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 8) end)
    At(13, function() Cast(8042) end)
    Run(16)
    Eq(SchoolVotes(), 0, "no vote")
    Eq(ForeverFloatingTextCharDB.spellSchools, nil, "nothing learned")
end)

-- (1.31.61) a hunter's 2026-12-08 log with the game's file: Explosive Trap's blast 1.1-1.6 s after
-- its cast on each mob in it, a line each, then a tick every 2 s; all dropped once event colors
-- were on, its school never learned (the cast is neither harmful nor helpful)
Test("three traps teach their fire; from then on a trap's blast and ticks are yours", function()
    NewGame()
    SIM.spells[14317] = {name = "Explosive Trap"}
    local function Trap(t)
        At(t, function() Cast(14317) end)
        At(t + 1.2, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4); Line("SPELL_DAMAGE"); Hit("nameplate2", 4) end)
        At(t + 3.2, function() Hit("nameplate1", 4); Line("SPELL_PERIODIC_DAMAGE") end)
    end
    Trap(1); Trap(6)
    Run(10)
    Eq(#Decisions("show"), 0, "unlearned: dropped")
    Trap(11)
    Run(15)
    Eq(ForeverFloatingTextCharDB.placedSchools["Explosive Trap"], 4, "learned from three")
    local before = #Decisions("show")
    Trap(16)
    Run(20)
    Eq(#Decisions("show") - before, 3, "the blast on both and its tick")
end)

Test("a trap's vote waits for a hit no cast of yours explains, and stops after the trap's time", function()
    NewGame()
    SIM.spells[14317] = {name = "Explosive Trap"}
    At(1, function() Cast(14317) end)
    At(2, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) -- your Earth Shock's moment
    At(90, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) -- the trap is long gone
    Run(92)
    Eq(Count(ForeverFloatingTextLog.lines, "Explosive Trap, placed"), 0, "no vote for the trap")
end)

-- Lightning Bolt's line came before its hit 34 times of 39 (the author's 2026-11-13 20:11 log,
-- 0.007-0.118 s): with the school unlearned such a hit found nothing "on its way".
Test("a flying spell with no school learned: its hit after its line is yours outside a group, and teaches the school", function()
    NewGame()
    local function Bolt(t)
        At(t, function() Cast(133) end)
        At(t + 0.8, function() Line("SPELL_DAMAGE") end)
        At(t + 0.85, function() Hit("nameplate1", 4) end)
    end
    Bolt(1) -- in a group: can't be told from a stranger's
    Run(4)
    Eq(#Decisions("show"), 0, "in a group, dropped while unlearned")
    SIM.inGroup = false
    Bolt(5); Bolt(9); Bolt(13)
    Run(16)
    Eq(Count(Decisions("show"), "its school not learned yet"), 3, "outside a group, shown")
    Eq(ForeverFloatingTextCharDB.spellSchools.Fireball, 4, "and learned from the three")
    SIM.inGroup = true
    Bolt(17)
    Run(20)
    Eq(Count(Decisions("show"), "while your Fireball was on its way; icon Fireball)"), 1, "in a group, shown once learned")
end)

-- (1.31.31) a hunter's 2026-11-20 16:48 log (alone): Summon Hawk, learned physical, its line
-- 0.95-1.03 s after the cast and its hit 0.024 / 0.075 / 0.103 s after the line (17840.659,
-- 17809.317, 17818.039), each dropped: a physical hit took a line of its own frame only
local function Hunter()
    UnitClass = function() return "Hunter", "HUNTER", 3 end
    SIM.spells[1513] = {name = "Summon Hawk", harmful = true}
    ForeverFloatingTextCharDB.spellSchools = {["Summon Hawk"] = 1}
end
Test("a physical spell on its way: its hit just after its line is yours outside a group", function()
    NewGame()
    Hunter()
    local function Hawk(t, gap)
        At(t, function() Cast(1513) end)
        At(t + 1.0, function() Line("SPELL_DAMAGE") end)
        At(t + 1.0 + gap, function() Hit() end)
    end
    Hawk(1, 0.075) -- in a group: can't be told from a stranger's
    Run(4)
    Eq(#Decisions("show"), 0, "in a group, dropped")
    SIM.inGroup = false
    Hawk(5, 0.024); Hawk(9, 0.103)
    Run(12)
    Eq(Count(Decisions("show"), "while your Summon Hawk was on its way; icon Summon Hawk)"), 2, "outside a group, shown")
    Hawk(13, 0.3) -- long after its line
    At(17, function() Cast(1513) end)
    At(18, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end) -- two lines waiting
    At(18.05, function() Hit() end)
    Run(20)
    Eq(Count(Decisions("show"), "while your Summon Hawk was on its way; icon Summon Hawk)"), 2, "0.3 s after its line, or with two lines: dropped")
    UnitClass = nil
end)

-- 17817.796 there: the pet's Claw 0.79 s after the Summon Hawk cast marked the hawk as landed
Test("your pet's attack in its own frame doesn't land a spell of yours that is on its way", function()
    NewGame()
    Hunter()
    SIM.inGroup = false
    SIM.spells[16832] = {name = "Claw", harmful = true}
    SIM.AddUnit("pet", {guid = "Pet-0-1-1-1-1-pet", name = "Pet", enemy = false, owned = true})
    ForeverFloatingTextCharDB.minionSchools = {[16832] = 1}
    At(1, function() Cast(1513) end)
    At(1.8, function() -- the pet's Claw: its cast, line and hit in one frame
        SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "pet", "Cast-4-0-0-16832-1", 16832)
        Line("SPELL_CAST_SUCCESS"); Line("SPELL_DAMAGE"); Hit()
    end)
    At(2.0, function() Line("SPELL_DAMAGE") end)
    At(2.1, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "(your Combat Log line, +0.000s, pet)"), 1, "the pet's Claw, by its line")
    Eq(Count(Decisions("show"), "while your Summon Hawk was on its way)"), 1, "and the hawk's hit after it, no icon: the Claw could be it too")
    UnitClass = nil
end)

-- (1.33.1) Your pet's abilities come with lines of yours: told by the pet's cast. on: "Include pet damage"
local function PetGame(on)
    NewGame()
    Hunter()
    ForeverFloatingTextDB.showPet, ForeverFloatingTextDB.showMisses = on, true
    SIM.spells[16832] = {name = "Claw", harmful = true}
    SIM.spells[3110] = {name = "Firebolt", harmful = true}
    SIM.spells[2973] = {name = "Raptor Strike", harmful = true}
    SIM.AddUnit("pet", {guid = "Pet-0-1-1-1-1-pet", name = "Pet", enemy = false, owned = true})
    ForeverFloatingTextCharDB.minionSchools = {[16832] = 1, [3110] = 4}
    ForeverFloatingTextCharDB.spellSchools = {["Raptor Strike"] = 1, Fireball = 4}
end
local function PetCast(id)
    G.castN = G.castN + 1
    SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "pet", "Cast-4-0-0-" .. id .. "-" .. G.castN, id)
end
Test("your pet's ability: its color, and hidden with \"Include pet damage\" off", function()
    for _, on in ipairs({true, false}) do
        PetGame(on)
        At(1, function() PetCast(16832); Line("SPELL_DAMAGE"); Hit("nameplate1", 1, "", 77) end)
        At(5, function() PetCast(3110) end)
        At(5.6, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4, "", 78) end)
        At(9, function() PetCast(16832); Line("SPELL_MISSED", "DODGE"); Miss("nameplate1", "DODGE") end)
        Run(11)
        Eq(#Decisions("show"), on and 3 or 0, "shown: Claw, Firebolt, a dodged Claw")
        Eq(Count(Decisions("drop"), "your pet's ability, but pets are off"), on and 0 or 3, "dropped")
        for _, s in ipairs(Shown()) do
            if s.text ~= "+Combat" and s.text ~= DODGE then Eq(s.color, G.FFT.Color("colorPet"), "the pet's color") end
        end
        UnitClass = nil
    end
end)

Test("your pet's ability whose school isn't learned yet: told in its cast's own frame", function()
    PetGame(false)
    ForeverFloatingTextCharDB.minionSchools = {}
    At(1, function() PetCast(16832); Line("SPELL_DAMAGE"); Hit() end)
    Run(3)
    Eq(#Decisions("show"), 0, "hidden")
    UnitClass = nil
end)

Test("with pet damage off, a hit that could be yours too is still shown", function()
    PetGame(false)
    At(1, function() PetCast(16832); Cast(2973); Line("SPELL_DAMAGE"); Hit() end) -- your strike in the Claw's frame
    At(5, function() Cast(133); PetCast(3110) end) -- your Fireball and the pet's Firebolt both on their way
    At(5.8, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    At(12, function() PetCast(3110) end)
    At(12.5, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) -- the Firebolt
    At(12.8, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) -- something else of yours after it
    At(16, function() PetCast(16832); Line("SPELL_DAMAGE"); Hit() end)
    At(16.5, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) -- of another school than the Claw
    Run(19)
    Eq(#Decisions("show"), 4, "yours")
    Eq(Count(Decisions("drop"), "your pet's ability"), 2, "the pet's own Firebolt and Claw")
    UnitClass = nil
end)

-- a hunter's 2026-12-08 battleground log: the Claw's hit 0.01-0.02 s after its cast, shots in the air
Test("your pet's Claw just after its cast is told while a shot of yours is on its way, one hit a cast", function()
    PetGame(false)
    SIM.spells[19434] = {name = "Aimed Shot", harmful = true}
    ForeverFloatingTextCharDB.spellSchools["Aimed Shot"] = 1
    At(1, function() Cast(19434) end)
    At(1.5, function() PetCast(16832) end)
    At(1.517, function() Line("SPELL_DAMAGE"); Hit() end)
    At(1.525, function() Line("SPELL_DAMAGE"); Hit() end) -- the shot
    Run(3)
    Eq(Count(Decisions("drop"), "your pet's ability"), 1, "the Claw")
    Eq(#Decisions("show"), 1, "the shot")
    UnitClass = nil
end)

-- the same log, 5224.962: Multi-Shot's second mob, a Claw cast just before
Test("with pet damage off, your Multi-Shot's hit on a second mob is still shown", function()
    PetGame(false)
    SIM.spells[2643] = {name = "Multi-Shot", harmful = true}
    ForeverFloatingTextCharDB.spellSchools["Multi-Shot"] = 1
    At(1, function() Cast(2643) end)
    At(1.4, function() PetCast(16832) end)
    At(1.46, function() Line("SPELL_DAMAGE"); Hit("nameplate1") end)
    At(1.49, function() Line("SPELL_DAMAGE"); Hit("nameplate2") end)
    Run(3)
    Eq(#Decisions("show"), 2, "both")
    UnitClass = nil
end)

-- a hunter's 2026-12-08 logs, the game's file beside them: the hit after the pet's swing line was
-- the pet's 144 times of 147 in a party of two, 58 of 173 in a battleground
Test("your pet's swing takes its line in a party, not in a raid or battleground", function()
    for _, raid in ipairs({false, true}) do
        NewGame()
        Hunter()
        SIM.inGroup, SIM.inRaid = true, raid
        SIM.AddUnit("pet", {guid = "Pet-0-1-1-1-1-pet", name = "Pet", enemy = false, owned = true})
        At(1, function() Line("SWING_DAMAGE") end)
        At(1.55, function() Hit() end)
        Run(3)
        Eq(Count(Decisions("show"), "your pet's swing"), raid and 0 or 1, raid and "in a raid: dropped" or "in a party: shown")
        UnitClass = nil
    end
    SIM.inRaid = nil
end)

-- 17837.825 there: an Auto Shot's line 0.35 s after the shot, its hit 0.066 s after the line
Test("a shot's hit just after its line is yours outside a group", function()
    NewGame()
    Hunter()
    At(1, function() SIM.Fire("PLAYER_SWING", 2.12, 2) end)
    At(1.7, function() Line("SPELL_DAMAGE") end)
    At(1.766, function() Hit() end)
    Run(3)
    Eq(#Decisions("show"), 0, "in a group, dropped")
    SIM.inGroup = false
    At(5, function() SIM.Fire("PLAYER_SWING", 2.12, 2) end)
    At(5.7, function() Line("SPELL_DAMAGE") end)
    At(5.766, function() Hit() end)
    Run(8)
    Eq(Count(Decisions("show"), "while your shot was on its way)"), 1, "outside a group, shown")
    UnitClass = nil
end)

Test("outside a group an unlearned spell on its way takes no physical hit, nor a hit with two lines waiting", function()
    NewGame()
    SIM.inGroup = false
    At(1, function() Cast(133) end)
    At(1.8, function() Line("SPELL_DAMAGE") end)
    At(1.85, function() Hit("nameplate1", 1) end) -- physical: a swing's or a stranger's
    At(5, function() Cast(133) end)
    At(5.8, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(5.85, function() Hit("nameplate1", 4) end)
    Run(8)
    Eq(#Decisions("show"), 0, "neither shown")
    Eq(SchoolVotes(), 0, "no vote")
end)

local function KnownSchools()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    ForeverFloatingTextCharDB.spellSchools = {Stormstrike = 1, ["Lightning Bolt"] = 8, ["Earth Shock"] = 8}
end

-- The author's 2026-11-13 10:28 dungeon log, 181979.301: Lightning Bolt cast at one mob, a hunter's
-- Serpent Sting tick on another 0.013 s after the bolt's line shown as the bolt's, the bolt's own
-- hit 0.13 s later dropped.
Test("a spell on its way counts at the mob it was cast at: a stranger's hit of its school on another mob isn't it", function()
    NewGame()
    KnownSchools()
    At(1, function() Cast(403) end)
    At(1.5, function() Line("SPELL_DAMAGE") end)
    At(1.52, function() Hit("nameplate2", 8) end)
    At(1.6, function() Hit("nameplate1", 8) end)
    Run(3)
    Eq(#Decisions("show"), 1, "one shown")
    Eq(Count(Decisions("show"), "[nameplate1 "), 1, "the hit on the mob you cast at")
end)

-- The same log's sister (2026-11-13 20:11, 217689.774), replayed with Stormstrike's school learned:
-- a rogue's physical hit in the frame of a Lightning Bolt's line went first and took it.
Test("a physical spell that already landed gives a stranger's physical hit no edge over your spell on its way", function()
    NewGame()
    KnownSchools()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end) -- Stormstrike, landed
    At(2, function() Cast(403) end)
    At(2.166, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end) -- the bolt's line, a stranger's hit
    At(2.2, function() Hit("nameplate1", 8) end) -- the bolt's own
    Run(4)
    Eq(Count(Decisions("show"), "while your Lightning Bolt was on its way"), 1, "the bolt's hit shown")
    Eq(#Decisions("show"), 2, "Stormstrike's and the bolt's, not the stranger's")
end)

Test("an instant spell that missed is no longer on its way, with misses not shown too", function()
    NewGame() -- misses aren't shown by default: the miss itself never reaches the matching
    KnownSchools()
    At(1, function() Cast(8042); Line("SPELL_MISSED", "RESIST"); Miss("nameplate1", "RESIST") end)
    At(1.5, function() Line("SPELL_DAMAGE") end) -- a line of yours with no hit yet (a proc's)
    At(1.52, function() Hit("nameplate1", 8) end) -- a stranger's nature hit on that mob
    Run(3)
    Eq(#Decisions("show"), 0, "not taken as the Earth Shock that missed")
end)

-- The author's two dungeon logs of 2026-11-13: 9 swings decided yours after the mob's plate had
-- gone, "yours, not drawn" (positions are hidden there, so no place to draw them at).
Test("in a dungeon a number decided after its nameplate went shows at the damage position", function()
    NewGame()
    SIM.securePositions = true
    At(1, function() Swing(); Cast(36936) end)
    At(1.461, function() Hit() end)
    At(1.6, function() SIM.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1") end)
    Run(3)
    Eq(Count(Decisions("show"), "its nameplate went away, shown at the damage position"), 1, "shown")
    local numbers = Shown("damage")
    Eq(#numbers, 1, "one number at the damage position")
    Ok(numbers[1].plate == nil, "not anchored to a plate")
end)

-- The author's saved "3.13" held two weapons' swings (2026-11-14), and a replaced weapon's three
-- delays were still there for any later weapon swinging at its time.
Test("learned swing delays are the main-hand weapon's: put away with another weapon, back with the first", function()
    NewGame({db = {swingAnims = {["3.60"] = {{d = 0.464, n = 30}}}}})
    local item = 1001
    function GetInventoryItemID(_, slot) return slot == 16 and item or nil end
    local db = ForeverFloatingTextCharDB
    At(1, function() Swing(3.60) end)
    Run(2)
    Eq(db.swingWeapon, 1001, "the first weapon seen")
    Ok(db.swingAnims and db.swingAnims["3.60"], "takes what was learned before")
    item = 2002
    At(3, function() Swing(3.60) end)
    Run(4)
    Eq(db.swingAnims, nil, "another weapon starts with nothing")
    Ok(db.swingAnimsBy[1001].anims["3.60"], "the first weapon's delays put away")
    item = 1001
    At(5, function() Swing(3.60) end)
    Run(6)
    Ok(db.swingAnims and db.swingAnims["3.60"], "back with the weapon")
    Eq(db.swingAnimsBy[1001], nil, "no longer put away")
    function GetInventoryItemID() return SIM.Secret(3003) end -- hidden: nothing changes
    At(7, function() Swing(3.60) end)
    Run(8)
    Eq(db.swingWeapon, 1001, "a hidden item changes nothing")
    Ok(db.swingAnims["3.60"], "delays kept")
    SlashCmdList.FOREVERFLOATINGTEXT("forget")
    Eq(db.swingAnims, nil, "/fft forget clears them")
    Eq(db.swingAnimsBy, nil, "and the ones put away")
end)

-- The author's 2026-12-06 log from its reload at 12:13:42 (a party of two): a new weapon, 3.30 s,
-- its delays learned only under a haste buff (2.87 s 0.404, 2.21 s 0.309) that was gone by then.
-- Every Flurry swing, 2.54 s, lost its hit at +0.353-0.360, and a Parry at +0.360 (1235323.499);
-- the 1.95 s ones theirs at +0.270-0.272.
Test("a swing time not learned goes by the weapon's nearest slower learned one, scaled, when none was seen lately", function()
    local function Learned() return {["2.87"] = {{d = 0.404, n = 8}}, ["2.21"] = {{d = 0.309, n = 6}}} end
    NewGame({db = {showMisses = true, swingWeapon = 1001, swingAnims = Learned()}}) -- in a group
    At(1, function() Swing(2.54) end)
    At(1.358, function() Hit() end)
    At(4, function() Swing(2.54, "PARRY") end)
    At(4.360, function() Miss("nameplate1", "PARRY") end)
    At(7, function() Swing(1.95) end)
    At(7.271, function() Hit() end)
    Run(9)
    Eq(Count(Decisions("show"), "(your swing"), 3, "the three swings' own")
    Eq(Count(Decisions("show"), "Parry (your swing"), 1, "the Parry among them")
    Eq(#Decisions("drop"), 0, "none dropped")
    -- never from a faster swing time: a slow lengthens the swing and leaves the delay (the 2026-11-30
    -- 16:57 log, 762486.529: "weapon 3.81s", 3.70 s slowed, its hit at +0.462, a stranger's at +0.475)
    NewGame({db = {swingWeapon = 1001, swingAnims = {["3.70"] = {{d = 0.463, n = 30}}}}})
    At(1, function() Swing(3.81) end)
    At(1.468, function() Hit() end)
    At(1.485, function() Hit() end) -- someone else's, where a scaled delay would be (0.477)
    Run(3)
    Eq(Count(Decisions("show"), "(your swing"), 1, "the slowed swing's hit at the unslowed delay")
    -- with no item ID the saved delays may be several weapons': only one seen lately counts, as before
    NewGame({db = {swingAnims = Learned()}})
    At(1, function() Swing(2.54) end)
    At(1.358, function() Hit() end)
    Run(3)
    Eq(#Decisions("show"), 0, "not without the weapon's item ID")
end)

Test("a swing time not swung at for 30 days is forgotten at login", function()
    NewGame({db = {swingAnims = {["3.10"] = {{d = 0.366, n = 5}, seen = 100}, ["3.60"] = {{d = 0.464, n = 30}}}}})
    local db = ForeverFloatingTextCharDB
    Eq(db.swingAnims["3.60"].seen, 0, "one with no date gets today's at login")
    function time() return 100 + 31 * 86400 end
    At(1, function() Swing(3.60) end) -- still swung at
    Run(2)
    G.FFT:CleanLearned() -- the next login
    Eq(db.swingAnims["3.10"], nil, "31 days unused: forgotten")
    Ok(db.swingAnims["3.60"], "the one in use kept")
end)

------------------------------------------------------------------------
-- (1.31.17, 1.31.18) Reminders at login, merged alerts
------------------------------------------------------------------------
local function Said(text)
    local n = 0
    for _, l in ipairs(SIM.printed) do if l:find(text, 1, true) then n = n + 1 end end
    return n
end

-- (1.31.18) Filter.lua and GameSettings.lua are new files: a /reload with the game running loads
-- the new Core.lua without them
Test("updated with the game running (new files not loaded): no error, and login says to restart the game", function()
    NewGame({without = {["Filter.lua"] = true, ["GameSettings.lua"] = true, ["Spells.lua"] = true, ["Classes.lua"] = true}})
    At(1, function() Swing() end)
    At(1.461, function() Hit() end)
    Run(8)
    Eq(Said("close the game and start it again"), 1, "said once")
    Eq(Count(Decisions("show"), "your swing"), 1, "your hits are still told")
    SlashCmdList.FOREVERFLOATINGTEXT("status")
    SlashCmdList.FOREVERFLOATINGTEXT("cvars")
    SlashCmdList.FOREVERFLOATINGTEXT("off")
    SIM.Fire("PLAYER_LOGOUT")
    NewGame()
    Run(8)
    Eq(Said("close the game and start it again"), 0, "nothing said with every file loaded")
end)

Test("until the addon's own Combat Log filter is the one loaded, login says to /reload once", function()
    NewGame({ownFilter = false}) -- a new install: nothing written at a logout yet
    Eq(G.FFT:OwnFilterReady(), false, "not the addon's filter")
    Run(9)
    Eq(Said("/reload once to finish the setup"), 1, "said once")
    NewGame()
    Eq(G.FFT:OwnFilterReady(), true, "the addon's filter, as this version writes it")
    Run(9)
    Eq(Said("/reload once to finish the setup"), 0, "nothing said")
    -- a filter an older version wrote, before an event was added to it
    for _, f in ipairs(Blizzard_CombatLog_Filters.filters) do
        if f.name == "Forever Floating Text" then f.filters[1].eventList.SPELL_DISPEL = nil end
    end
    Eq(G.FFT:OwnFilterReady(), false, "an event this version asks for is missing")
end)

Test("a saved recording that isn't running is mentioned at login; an empty or running one isn't", function()
    NewGame() -- recording (NewGame turns it on)
    G.FFT:SavedLogReminder()
    Run(8)
    Eq(Said("is still saved"), 0, "not while recording")
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- stopped: its lines stay
    G.FFT:SavedLogReminder()
    Run(16)
    Eq(Said("is still saved"), 1, "said")
    SlashCmdList.FOREVERFLOATINGTEXT("clearlog")
    G.FFT:SavedLogReminder()
    Run(24)
    Eq(Said("is still saved"), 1, "not again once emptied")
end)

Test("a repeated alert merges into the one up and starts its time over", function()
    NewGame()
    local first
    At(1, function() first = G.FFT:ShowAlert("Purged") end)
    Run(1.5)
    SIM.RunOnUpdate(0.9) -- 0.9 s of its 1.2 s gone
    Ok(first.age > 0.8, "the first one is fading")
    local again = G.FFT:ShowAlert("Purged")
    Ok(again == first, "the same text, now x2")
    Eq(first.age, 0, "its time starts over")
end)

-- (1.31.19) The color was picked as the hit came, before anyone knew what it was: Windfury's
-- attacks as auto attacks, a swing landing just after a cast as an ability.
Test("Windfury's attacks draw in the physical color, a swing's own hit in the auto-attack color whatever was cast", function()
    NewGame()
    local phys, auto = G.FFT.Color("colorPhysical"), G.FFT.Color("colorAuto")
    At(1, function() Swing(); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.228, function() Hit() end) -- Windfury's two attacks
    At(1.504, function() Hit() end)
    At(1.958, function() Hit() end) -- the swing's own
    At(5, function() Swing() end)
    At(5.44, function() Cast(36936) end) -- a cast of yours 0.02 s before the swing's hit lands
    At(5.461, function() Hit() end)
    Run(8)
    local colors = {}
    for _, s in ipairs(G.shown) do
        if s.plate ~= nil then
            local c = s.color
            colors[#colors + 1] = (c[1] == phys[1] and c[2] == phys[2] and c[3] == phys[3]) and "physical"
                or (c[1] == auto[1] and c[2] == auto[2] and c[3] == auto[3]) and "auto" or "other"
        end
    end
    Eq(table.concat(colors, " "), "physical physical auto auto", "the numbers over the mob, in order")
end)

------------------------------------------------------------------------
-- (1.31.20) The 2026-11-14 08:47 log (solo, the game's file beside it): 12 Windfury procs in 2.3
-- minutes, 4 of them the totem and the enchant at once, 5 "Windfury!" shown and never "x2"
------------------------------------------------------------------------
local function WindfuryProcs() -- every alert, a merged "x2" too (WindfuryAlerts counts the texts)
    local n = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("Windfury proc (alert shown)", 1, true) then n = n + 1 end end
    return n
end

-- 5214.912: swing, three damage lines and one hit in its frame (the totem's), the enchant's two
-- attacks 0.23 and 0.50 s later, the swing's own 0.96 s after: one alert, for the enchant
Test("the totem's hit in your swing's own frame says \"Windfury!\"; with the enchant's proc too, two alerts", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.40); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit() end)
    At(1.228, function() Hit() end)
    At(1.503, function() Hit() end)
    At(1.96, function() Hit() end)
    Run(4)
    Eq(#Decisions("show"), 4, "the totem's hit, the enchant's two attacks, the swing's own")
    Eq(#Decisions("drop"), 0, "nothing dropped")
    Eq(WindfuryProcs(), 2, "the totem's proc and the enchant's")
    Eq(WindfuryAlerts(), 1, "merged into one text (x2)")
end)

-- 5190.267 (Stormstrike and the totem's hit in one frame, no text at all) and 5181.599 (the same
-- on the killing blow)
Test("the totem's hit in Stormstrike's own frame says \"Windfury!\": the cast's own hit first, the next is Windfury's", function()
    NewGame(); Shaman()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_DAMAGE"); Hit() end)
    Run(3)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 2, "both hits shown")
    Eq(WindfuryProcs(), 1, "one alert: Stormstrike's own hit isn't a proc")
    At(5, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("PARTY_KILL"); Line("SPELL_DAMAGE"); Hit() end)
    Run(7)
    Eq(WindfuryProcs(), 2, "and on the killing blow")
    At(9, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end) -- Stormstrike alone
    Run(11)
    Eq(WindfuryProcs(), 2, "none for a Stormstrike with no proc")
end)

-- 5118.818: the totem's and the enchant's lines 0.111 s after Stormstrike, the totem's hit with
-- them; the enchant's first attack missed 0.23 s later, its second hit 0.50 s later
Test("the totem's hit with its line 0.11 s after Stormstrike says \"Windfury!\", and the enchant's proc after it", function()
    NewGame({db = {showMisses = true}}); Shaman()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit() end)
    At(1.111, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit() end)
    At(1.341, function() Line("SPELL_MISSED", "MISS"); Miss("nameplate1", "MISS") end)
    At(1.616, function() Hit() end)
    Run(4)
    Eq(#Decisions("drop"), 0, "nothing dropped")
    Eq(WindfuryProcs(), 2, "the totem's hit, then the enchant's attack that landed")
end)

-- 5234.508: a swing that kills, with one damage line (Windfury Weapon) and no hit to come
Test("Windfury on a swing that kills (no number comes) says \"Windfury!\"; not on another class, not with a cast", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.40); Line("PARTY_KILL"); Line("SPELL_DAMAGE") end)
    Run(3)
    Eq(WindfuryProcs(), 1, "the proc on the killing swing")
    At(5, function() Swing(3.40); Line("PARTY_KILL") end) -- a killing swing with no proc
    At(9, function() Cast(8042); Line("SPELL_DAMAGE"); Line("PARTY_KILL") end) -- a Shock that kills, its number not come
    At(13, function() Swing(3.40); Line("PARTY_KILL"); Line("SPELL_PERIODIC_DAMAGE") end) -- a tick on a mob with no plate
    Run(16)
    Eq(WindfuryProcs(), 1, "none for those")
    -- a proc on a mob still alive in the frame of a kill elsewhere: one alert, not a second at its attacks
    At(17, function() Swing(3.40); Line("PARTY_KILL"); Line("SPELL_DAMAGE") end)
    At(17.228, function() Hit() end)
    Run(20)
    Eq(WindfuryProcs(), 2, "one alert for that proc")
    UnitClass = function() return "Warrior", "WARRIOR", 1 end
    At(21, function() Swing(3.40); Line("PARTY_KILL"); Line("SPELL_DAMAGE") end)
    Run(24)
    Eq(WindfuryProcs(), 2, "no alert on another class")
end)

-- 5178.577: Stormstrike hit, and the miss line in its frame was the totem's attack
Test("a miss line in the frame of a cast whose own hit came doesn't say the cast missed", function()
    NewGame({db = {showMisses = true}}); Shaman()
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit(); Line("SPELL_MISSED", "MISS"); Miss("nameplate1", "MISS") end)
    Run(3)
    Eq(#Decisions("show"), 2, "Stormstrike's hit and the totem's miss")
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        Ok(not l:find("missed, not on its way", 1, true), "Stormstrike told as missed: " .. l)
    end
    Eq(WindfuryProcs(), 0, "and Stormstrike's own hit is no Windfury proc")
end)

-- (1.31.68) the author's 2026-12-11 19:50 druid log, 20:04:22.202: Thorns fully resisted in the frame
-- his Wrath's cast ended was taken as Wrath's miss (Wrath's icon), and Wrath's hit 0.163 s later,
-- its line 0.032 s before it, dropped. A bolt's miss comes when it lands (the game's files: 58 of 58).
Test("a miss line in the frame a bolt's cast bar ends isn't the bolt's: its hit still comes", function()
    NewGame({db = {showMisses = true}}); Shaman()
    ForeverFloatingTextCharDB.spellSchools = {["Lightning Bolt"] = 8} -- learned, as Wrath was
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true, icon = 2006}
    At(1, function() SIM.Fire("UNIT_SPELLCAST_START", "player", "Cast-bolt", 403) end)
    At(2.5, function() Cast(403); Line("DAMAGE_SHIELD_MISSED", "RESIST"); Miss("nameplate1", "RESIST") end)
    At(2.631, function() Line("SPELL_DAMAGE") end)
    At(2.663, function() Hit("nameplate1", 8) end)
    Run(5)
    Eq(#Decisions("show"), 2, "the resist and the bolt's hit")
    for _, l in ipairs(ForeverFloatingTextLog.lines) do
        Ok(not l:find("missed, not on its way", 1, true), "the bolt told as missed: " .. l)
        Ok(not (l:find("   show Resist", 1, true) and l:find("icon", 1, true)), "the resist with an icon: " .. l)
    end
end)

-- (1.31.68) the author's 2026-12-11 20:38 druid log: the mob's swing on him set off Thorns as his Wrath
-- landed; both lines in one frame, Thorns' number with them and Wrath's 0.065 s later. Thorns' number
-- took the shield's line and marked Wrath landed: Wrath's number was dropped, 6 times in two fights.
Test("a damage shield's hit in the frame a bolt lands doesn't use the bolt up: its number a frame later shows", function()
    NewGame(); Shaman()
    ForeverFloatingTextCharDB.spellSchools = {["Lightning Bolt"] = 8} -- learned, as Wrath was
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    At(1, function() SIM.Fire("UNIT_SPELLCAST_START", "player", "Cast-bolt", 403) end)
    At(2.5, function() Cast(403) end)
    At(2.632, function() Line("DAMAGE_SHIELD"); Hit("nameplate1", 8); Line("SPELL_DAMAGE") end)
    At(2.71, function() Hit("nameplate1", 8) end) -- after the first is decided, as in the log
    Run(4)
    Eq(#Decisions("show"), 2, "the shield's hit and the bolt's")
    Eq(#Decisions("drop"), 0, "none dropped")
    for _, l in ipairs(Decisions("show")) do Ok(not l:find("icon", 1, true), "either may be the shield's: no icon: " .. l) end
end)

-- (1.31.68) the author's 2026-12-11 19:50 druid log: begun with /fft debug mid-session, it had no
-- "instance:" line and no line for the periods learned before it
Test("a recording started mid-session says where you are and what periods were learned", function()
    NewGame()
    SIM.instance = false
    ForeverFloatingTextCharDB.dotPeriods = {Moonfire = {period = 3, ticks = 3, school = 64, exact = true}}
    ForeverFloatingTextCharDB.healTickers = {Rejuvenation = 3}
    SlashCmdList.FOREVERFLOATINGTEXT("debug"); SlashCmdList.FOREVERFLOATINGTEXT("debug") -- off and on: a new recording
    local lines, start = ForeverFloatingTextLog.lines, nil
    for i, l in ipairs(lines) do if l:find("=== recording started", 1, true) then start = i end end
    Ok(start ~= nil, "a recording started")
    local after = table.concat(lines, "\n", start)
    Ok(after:find("  DoT periods learned: Moonfire 3.0 s x3", 1, true) ~= nil, "the DoT period")
    Ok(after:find("  heal tick periods learned: Rejuvenation 3.0 s", 1, true) ~= nil, "the heal period")
    Ok(after:find("  instance: false (heal ticks may be 0.12 s off their beat)", 1, true) ~= nil, "where you are")
end)

------------------------------------------------------------------------
-- (1.31.21) The version, where a report needs it; the options window built with no error
------------------------------------------------------------------------
-- the .toc's fields, as C_AddOns.GetAddOnMetadata gives them (the stub has none)
local function TocFields()
    local toc = READ(ADDON .. ".toc")
    C_AddOns.GetAddOnMetadata = function(_, field)
        return toc:match("## " .. field:gsub("%-", "%%-") .. ": ([^\r\n]+)")
    end
    return toc:match("## Version: ([^\r\n]+)")
end

Test("the version is in /fft status and in the first line of a recording", function()
    NewGame()
    local version = TocFields()
    Ok(version and version:find("^%d+%.%d+%.%d+$"), "the .toc has a version")
    Eq(G.FFT.Meta("Version"), version, "read from the .toc")
    Eq(G.FFT.Meta("Author"), "umibear", "and the author")
    Eq(G.FFT.Meta("Nothing-Such"), nil, "a field that isn't there")
    SlashCmdList.FOREVERFLOATINGTEXT("status")
    Eq(Said("version " .. version .. ", enabled"), 1, "/fft status says it")
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- off
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- on: a new recording
    local lines = ForeverFloatingTextLog.lines
    local first
    for _, l in ipairs(lines) do if l:find("^=== recording started") then first = l end end
    Ok(first and first:find(", version " .. version .. " ===", 1, true), "the recording's first line: " .. tostring(first))
    Ok(first:find("in group: true, raid: false", 1, true), "with what the replay reads from it, as before")
end)

-- Options.lua only builds the game's settings window, which the fake game doesn't have: here a
-- bare stand-in for the Settings API, enough to run every line of it and press the About page's buttons
Test("the options window builds with no error; its About page says the version and the author", function()
    NewGame()
    local version = TocFields()
    local pages, current = {}, nil
    local function Page(name) current = {name = name, items = {}}; pages[#pages + 1] = current; return current end
    local function Layout(page) return {AddInitializer = function(_, item) page.items[#page.items + 1] = item end} end
    local changed = {} -- key -> what the menu calls when the setting changes
    local function Setting(key)
        return {key = key, SetValueChangedCallback = function(_, fn) changed[key] = fn end, SetValue = function() end}
    end
    Settings = {
        VarType = {Boolean = "boolean", Number = "number", String = "string"},
        RegisterVerticalLayoutCategory = function(name) local p = Page(name); p.GetID = function() return 1 end; return p, Layout(p) end,
        RegisterVerticalLayoutSubcategory = function(_, name) local p = Page(name); return p, Layout(p) end,
        RegisterAddOnSetting = function(page, _, key) page.items[#page.items + 1] = {kind = "setting", name = key}; return Setting(key) end,
        CreateCheckbox = function() end, CreateSlider = function() end, CreateDropdown = function() end,
        CreateSliderOptions = function() return {SetLabelFormatter = function() end} end,
        CreateControlTextContainer = function() return {Add = function() end, GetData = function() return {} end} end,
        CreateColorSwatchInitializer = function(setting) return {kind = "swatch", name = setting.key} end,
        RegisterAddOnCategory = function() end, OpenToCategory = function() end,
    }
    function CreateSettingsListSectionHeaderInitializer(name) return {kind = "header", name = name} end
    function CreateSettingsButtonInitializer(name, text, onClick, tooltip)
        return {kind = "button", name = name, text = text, onClick = onClick, tooltip = tooltip}
    end
    -- the copy window's title is a text of the game's frame template: given one here
    local realCreate = CreateFrame
    CreateFrame = function(kind, name, ...)
        local f = realCreate(kind, name, ...)
        if name == "ForeverFloatingTextCopy" then rawset(f, "TitleText", realCreate("FontString")) end
        return f
    end
    assert(load(READ("Options.lua"), "@Options.lua"))(ADDON, G.ns)
    G.ns.CreateOptions(G.FFT)
    local about = pages[#pages]
    Eq(about.name, "About", "the last page")
    Eq(about.items[1].kind, "header", "it opens with a heading")
    Eq(about.items[1].name, ("Version %s, by umibear"):format(version), "the version and the author, from the .toc")
    local pressed = 0
    for _, item in ipairs(about.items) do
        if item.kind == "button" then
            Ok(type(item.tooltip) == "string" and #item.tooltip > 20, item.name .. " explains itself")
            item.onClick()
            pressed = pressed + 1
        end
    end
    Eq(pressed, 3, "website, how to report, status")
    Eq(ForeverFloatingTextCopy.edit:GetText(), "https://github.com/umibear/ForeverFloatingText", "the address to copy")
    Eq(ForeverFloatingTextCopy.TitleText:GetText(), "Forever Floating Text website (Ctrl+C)", "the window says what it holds")
    Eq(Said("to report a problem (version " .. version .. ")"), 1, "how to report, with the version")
    Eq(Said("version " .. version .. ", enabled"), 1, "the status")
    Ok(#pages >= 13, "every page built: " .. #pages)
    -- every setting the menu offers has a default (a typo in a key would give it none)
    for _, page in ipairs(pages) do
        for _, item in ipairs(page.items) do
            if item.kind == "setting" then
                Ok(G.FFT.DEFAULTS[item.name] ~= nil, page.name .. ": no default for the setting " .. tostring(item.name))
            end
        end
    end
    -- (1.31.44) a checkbox turned off in the menu: no longer listened for, at once
    Eq(Listening("CHAT_MSG_MONSTER_EMOTE"), 1, "emotes heard")
    ForeverFloatingTextDB.showEmotes = false
    changed.showEmotes()
    Eq(Listening("CHAT_MSG_MONSTER_EMOTE"), 0, "turned off in the menu: not heard")
    ForeverFloatingTextDB.enabled = false
    changed.enabled()
    Eq(Listening("CHAT_MSG_LOOT"), 0, "Enable off in the menu: loot not heard")
    Settings, CreateSettingsListSectionHeaderInitializer, CreateSettingsButtonInitializer = nil, nil, nil
end)

------------------------------------------------------------------------
-- (1.31.22) The 2026-11-14 11:20 log (solo, 12 minutes, the game's file beside it): a killing
-- swing's number comes through your target once the mob's nameplate is gone; 5 dropped
------------------------------------------------------------------------
-- the mob dies: its nameplate goes, it stays your target. As in game, the handover at the plate's
-- removal doesn't happen (there the reason isn't known; here "is it your target" is made to say no)
local function PlateGoes(unit)
    local real = UnitIsUnit
    UnitIsUnit = function() return false end
    SIM.Fire("NAME_PLATE_UNIT_REMOVED", unit)
    UnitIsUnit = real
    SIM.units[unit].plate = nil
end
local function AlertsLogged()
    local n = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("Windfury proc (alert shown)", 1, true) then n = n + 1 end end
    return n
end

-- 14356.922: swing with your kill line, `target WOUND` 0.461 s later, "no Combat Log line of yours"
Test("a killing swing's number, reported for your target after its nameplate went, is yours", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.40); Line("PARTY_KILL") end)
    At(1.02, function() PlateGoes("nameplate1") end)
    At(1.461, function() Hit("target") end)
    Run(3)
    Eq(Count(Decisions("show"), "your swing, 0.4"), 1, "the swing's number")
    Eq(#Decisions("drop"), 0, "not dropped")
    local atSpot = 0
    for _, s in ipairs(G.shown) do if s.plate == nil and s.key == "damage" then atSpot = atSpot + 1 end end
    Eq(atSpot, 1, "at the damage position: there is no nameplate to draw it over")
end)

-- 14656.580: the same with Windfury Weapon's line in the swing's frame and the triggered cast that
-- comes with some swings; its attack's number 0.50 s later through your target. No alert in game.
Test("Windfury on a killing swing with a triggered cast in its frame: one alert, and its attack through your target is yours", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.40); Cast(133, true); Line("PARTY_KILL"); Line("SPELL_DAMAGE") end)
    At(1.02, function() PlateGoes("nameplate1") end)
    At(1.5, function() Hit("target") end)
    Run(3)
    Eq(AlertsLogged(), 1, "one alert for the proc: at the kill, not again at its attack")
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 1, "the attack's number shown")
    Eq(#Decisions("drop"), 0, "nothing dropped")
    At(5, function() Swing(3.40); Cast(8042); Line("SPELL_DAMAGE"); Line("PARTY_KILL") end) -- a cast you sent: its own line
    Run(8)
    Eq(AlertsLogged(), 1, "none for a killing swing with your own cast's line in its frame")
end)

Test("what you did at one target is never taken over by the next target with no nameplate", function()
    NewGame(); Shaman()
    At(1, function() Swing(3.40); Line("PARTY_KILL") end)
    At(1.02, function() PlateGoes("nameplate1") end)
    At(1.2, function() -- another mob, far away, targeted
        SIM.AddUnit("other", {guid = "Creature-0-1-1-1-9-other", name = "other", enemy = true})
        SIM.units.other.plate = nil
        SIM.target = "other"
        SIM.Fire("PLAYER_TARGET_CHANGED")
    end)
    At(1.461, function() Hit("target") end) -- someone's hit on that mob
    Run(3)
    Eq(#Decisions("show"), 0, "not shown as your swing's")
end)

------------------------------------------------------------------------
-- (1.31.23) The 2026-11-14 11:55 log (solo, a paladin on the same mobs, the game's file beside
-- it): 16554.234, his Holy Strike crit in the frame of your two Windfury lines shown as yours
------------------------------------------------------------------------
------------------------------------------------------------------------
-- A mob only you are hitting (1.31.70, FFT.Owed)
------------------------------------------------------------------------
Test("alone on a mob: a swing's hit is shown at any delay, until a hit that can't be yours", function()
    NewGame()
    SIM.inGroup = false
    At(1, function() Swing(2.45) end)
    At(2.466, function() Hit() end)        -- 1.466 s after, as after a Demoralizing Roar (1711024.297)
    At(5, function() Swing(2.45) end)
    At(6.2, function() Hit() end)
    At(6.5, function() Hit() end)          -- no swing left: someone else's
    At(8, function() Swing(2.45) end)
    At(9.2, function() Hit() end)          -- and so this one may be too
    Run(12)
    Eq(Count(Decisions("show"), "only you on this mob"), 2, "two shown")
    Eq(#Decisions("drop"), 2, "then strict again")
    -- another mob has its own count, and this one is yours again after half a minute
    At(13, function() SIM.target = "nameplate2"; Swing(2.45) end)
    At(14.2, function() Hit("nameplate2") end)
    At(40, function() SIM.target = "nameplate1"; Swing(2.45) end)
    At(41.2, function() Hit() end)
    Run(43)
    Eq(Count(Decisions("show"), "only you on this mob"), 4, "both shown")
end)

Test("alone on a mob: not in a group, with a pet out, after a miss's line, nor past two seconds", function()
    local function Late(opt)
        NewGame({db = {showMisses = true}})
        SIM.inGroup = opt.group or false
        if opt.pet then SIM.AddUnit("pet", {guid = "Pet-0-1", name = "Wolf"}) end
        At(1, function() Swing(3.60, opt.missed) end)
        At(1 + (opt.after or 1.2), function() Hit() end)
        Run(5)
        return #Decisions("show")
    end
    Eq(Late({}), 1, "alone: shown")
    Eq(Late({group = true}), 0, "in a group")
    Eq(Late({pet = true}), 0, "the pet's, maybe")
    Eq(Late({missed = "DODGE"}), 0, "the swing missed")
    Eq(Late({after = 2.2}), 0, "too late for a swing")
end)

Test("alone on a mob: a line just after its hit is the hit's; a spell on its way keeps its own line", function()
    NewGame()
    SIM.inGroup = false
    At(1, function() Hit("nameplate1", 4) end)
    At(1.034, function() Line("SPELL_DAMAGE") end)
    At(5, function() Cast(133) end)
    At(5.8, function() Line("SPELL_DAMAGE") end)
    At(5.85, function() Hit("nameplate1", 1) end)
    Run(8)
    Eq(Count(Decisions("show"), "only you on this mob"), 1, "the first")
    Eq(#Decisions("drop"), 1, "not the physical hit with Fireball's line")
end)

Test("alone on a mob: a swing that killed lands within 0.8 s, later hits are someone else's", function()
    NewGame()
    SIM.inGroup = false
    At(1, function() Swing(2.85); Line("PARTY_KILL") end)
    At(2.262, function() Hit() end) -- 100240.446 in the 2026-11-22 log
    Run(4)
    Eq(#Decisions("show"), 0, "not shown")
end)

------------------------------------------------------------------------
-- What the game's spells do (1.31.70, Spells.lua)
------------------------------------------------------------------------
Test("a listed spell's numbers have its icon from its first cast, ticks too; a spell that never hits blocks none", function()
    NewGame()
    SIM.spells[8921] = {name = "Moonfire", harmful = true, icon = 1008}
    SIM.spells[9898] = {name = "Demoralizing Roar", harmful = true, icon = 1011}
    At(1, function() Cast(8921); Line("SPELL_DAMAGE"); Hit("nameplate1", 64) end)
    At(3.9, function() Cast(9898) end)
    At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 64) end)
    At(7, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 64) end)
    Run(9)
    local I = "|T1008:0|t %s"
    Eq(ShownFmts(), table.concat({I, I, I}, " | "), "Moonfire's, all three")
    Eq(ForeverFloatingTextCharDB.spellSchools["Demoralizing Roar"], nil, "and no school for the roar")
end)

-- (1.32.3) the author's 2026-12-23 log, a druid in Cat and Bear Form
Test("Swipe: its hits on the other mobs have its icon too; another class's don't", function()
    for _, class in ipairs({"DRUID", "MAGE"}) do
        NewGame(); UnitClass = function() return class, class, 1 end
        SIM.spells[769] = {name = "Swipe", harmful = true, icon = 1041}
        At(1, function()
            Cast(769)
            for _, unit in ipairs({"nameplate2", "nameplate1"}) do Line("SPELL_DAMAGE"); Hit(unit, 1) end
        end)
        At(3, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 1) end) -- long after it: not Swipe's
        Run(5)
        Eq(Count({ShownFmts()}, "|T1041:0|t %s | |T1041:0|t %s"), class == "DRUID" and 1 or 0, class .. ": both icons")
        local _, n = ShownFmts():gsub("|T1041:0|t", "")
        Eq(n, class == "DRUID" and 2 or 1, class .. ": icons in all")
    end
end)
Test("icons: a spell that only ticks (Rip) or does no damage (Faerie Fire) isn't on its way to a later hit or miss", function()
    for _, before in ipairs({9493, 9907}) do
        NewGame({db = {showMisses = true}})
        SIM.spells[9493] = {name = "Rip", harmful = true, icon = 1042}
        SIM.spells[9907] = {name = "Faerie Fire", harmful = true, icon = 1043}
        SIM.spells[5201] = {name = "Claw", harmful = true, icon = 1044}
        At(1, function() Cast(before) end)
        At(2, function() Cast(5201); Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end)
        At(2.5, function() Cast(before) end)
        At(3.2, function() Cast(5201); Line("SPELL_MISSED", "DODGE"); Miss("nameplate1", "DODGE") end)
        Run(5)
        Eq(ShownFmts(), "|T1044:0|t %s | |T1044:0|t %s", "Claw's, both")
    end
end)
Test("icons: a miss long after Rip's cast isn't Rip's; one in its frame is", function()
    NewGame({db = {showMisses = true}})
    SIM.spells[9493] = {name = "Rip", harmful = true, icon = 1042}
    At(1, function() Cast(9493) end)
    At(1.6, function() Line("SPELL_MISSED", "RESIST"); Miss("nameplate1", "RESIST") end)
    At(5, function() Cast(9493); Line("SPELL_MISSED", "DODGE"); Miss("nameplate1", "DODGE") end)
    Run(7)
    Eq(ShownFmts(), "nil | |T1042:0|t %s", "icons")
end)
Test("a weapon's Rend ticks every 2 s, the warrior's every 3: each by its own id", function()
    NewGame()
    SIM.spells[18202] = {name = "Rend", harmful = true, icon = 1045}
    SIM.spells[772] = {name = "Rend", harmful = true, icon = 1045}
    At(1, function() Cast(18202) end)
    At(3, function() Eq(ForeverFloatingTextCharDB.dotPeriods.Rend.period, 2, "the weapon's"); Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end)
    At(5, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end)
    At(20, function() Cast(772) end)
    Run(21)
    Eq(ShownFmts(), "|T1045:0|t %s | |T1045:0|t %s", "both ticks")
    Eq(ForeverFloatingTextCharDB.dotPeriods.Rend.period, 3, "the warrior's")
end)
-- (1.32.3) Spells of other classes: from the players of the game's files beside the author's recordings
local function Harmless(id) -- a cast at no mob, as a ground spell's
    local guid = "Cast-ground-" .. SIM.now
    SIM.Fire("UNIT_SPELLCAST_SENT", "player", "", guid, id)
    SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
end
Test("Hellfire: its hits are shown from the first cast on, with its icon while it is channeled", function()
    NewGame(); UnitClass = function() return "Warlock", "WARLOCK", 9 end
    SIM.spells[11684] = {name = "Hellfire", icon = 1050}
    At(1, function() Harmless(11684); SIM.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-ch", 11684) end)
    for k = 1, 3 do At(1 + k, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) end
    Run(6)
    Eq(ShownFmts(), "|T1050:0|t %s | |T1050:0|t %s | |T1050:0|t %s", "all three")
end)
Test("Flamestrike: its burning ground's hits every 2 s for 8 s have its icon, not Ignite's; later ones don't", function()
    NewGame(); UnitClass = function() return "Mage", "MAGE", 8 end
    SIM.spells[8423] = {name = "Flamestrike", icon = 1051}
    SIM.spells[412545] = {name = "Ignite", harmful = true, icon = 1052}
    At(1, function() Harmless(8423); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    -- its last one a critical strike: Ignite burns after it (1.33.1: never without one)
    for _, t in ipairs({3, 5, 9, 11}) do At(t, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4, t == 9 and "CRITICAL") end) end
    Run(13)
    Eq(ShownFmts(), "|T1051:0|t %s | |T1051:0|t %s | |T1051:0|t %s | |T1051:0|t %s | |T1052:0|t %s", "the icons")
end)
Test("Fireball: a mage's burns every 2 s from its landing; another class's (an item's) from its cast", function()
    for _, class in ipairs({"MAGE", "SHAMAN"}) do
        NewGame(); UnitClass = function() return class, class, 1 end
        SIM.spells[10150] = {name = "Fireball", harmful = true, icon = 1053}
        At(1, function() Cast(10150) end)
        At(2, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
        At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4) end)
        Run(6)
        Eq(ForeverFloatingTextCharDB.dotPeriods.Fireball.late, class == "MAGE" and 1.6 or nil, class .. ": late")
        Eq(ShownFmts(), "|T1053:0|t %s | " .. (class == "MAGE" and "|T1053:0|t %s" or "nil"), class .. ": its hit and its tick")
    end
end)
Test("a listed spell without a beat learns none, and one saved before goes at its next cast", function()
    NewGame(); UnitClass = function() return "Paladin", "PALADIN", 2 end
    SIM.spells[10318] = {name = "Holy Wrath", icon = 1054}
    SIM.spells[14278] = {name = "Ghostly Strike", harmful = true, icon = 1055}
    ForeverFloatingTextCharDB.placedBeats = {["Holy Wrath"] = {period = 1, school = 2}}
    ForeverFloatingTextCharDB.dotPeriods = {["Ghostly Strike"] = {period = 3, ticks = 4, school = 1}}
    for _, t in ipairs({1, 12, 23}) do
        At(t, function() Harmless(10318); Cast(14278) end)
        for k = 1, 4 do
            At(t + k, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 2) end)
            At(t + 2 * k + 0.5, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end)
        end
    end
    Run(35)
    Eq(ForeverFloatingTextCharDB.placedBeats["Holy Wrath"], nil, "Holy Wrath")
    Eq(ForeverFloatingTextCharDB.dotPeriods["Ghostly Strike"], nil, "Ghostly Strike")
end)
Test("a listed spell that ticks goes on learning a longer run; one an item shares its name with may learn", function()
    NewGame()
    SIM.spells[17483] = {name = "Shadow Bolt", harmful = true, icon = 1056}
    Eq(G.FFT.NeverTicks("Flame Shock"), false, "Flame Shock ticks")
    Eq(G.FFT.NeverTicks("Shadow Bolt"), false, "Shadow Bolt: an item's does")
    Eq(G.FFT.NeverTicks("Earth Shock"), true, "Earth Shock doesn't")
    Eq(G.FFT.NeverTicks("Some New Spell"), false, "not listed: learned as before")
end)
Test("Wrack on a mob: Corruption's next tick after each of its ticks comes in half the time", function()
    for _, wrack in ipairs({true, false}) do
        NewGame(); UnitClass = function() return "Warlock", "WARLOCK", 9 end
        SIM.spells[6223] = {name = "Corruption", harmful = true, icon = 1057}
        SIM.spells[1316697] = {name = "Wrack", harmful = true, icon = 1058}
        SIM.spells[686] = {name = "Shadow Bolt", harmful = true, icon = 1059}
        At(1, function() Cast(6223) end)
        if wrack then At(3.3, function() Cast(1316697) end) end
        -- its ticks: 4 (Wrack is on: half), 5.5, 7; Wrack ended by the cast at 6, so 10
        At(6, function() Cast(686); Line("SPELL_DAMAGE"); Hit("nameplate1", 32) end)
        for _, t in ipairs({4, 5.5, 7, 10}) do
            At(t, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 32) end)
        end
        Run(12)
        local _, n = ShownFmts():gsub("|T1057:0|t", "")
        Eq(n, wrack and 4 or 3, wrack and "with Wrack: all four" or "without: not the one at 5.5")
    end
end)
-- (1.32.3) What is learned is each character's own; the settings are shared
Test("another character: what the first one learned isn't there, its own is back at its next login, settings are shared", function()
    local settings, shaman, druid = {size = 23}, {}, {}
    NewGame({db = settings, learned = shaman})
    SIM.spells[5555] = {name = "Strange Bolt", harmful = true}
    for i = 0, 3 do At(1 + 3 * i, function() Cast(5555); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end) end
    Run(15)
    G.FFT.learned.minionSchools = {[3606] = 4}
    Eq(shaman.spellSchools["Strange Bolt"], 4, "learned")
    settings.showKills = true
    NewGame({db = settings, learned = druid})
    Eq((G.FFT.learned.spellSchools or {})["Strange Bolt"], nil, "not the druid's")
    Ok(not G.FFT.SchoolPossible({now = 100, plate = "nameplate1"}, 4), "fire isn't a school of the druid's")
    Eq(G.FFT.db.size, 23, "the settings are"); Eq(G.FFT.db.showKills, true, "changed ones too")
    NewGame({db = settings, learned = shaman}) -- the game doesn't know Strange Bolt here: kept all the same
    Eq(G.FFT.learned.spellSchools["Strange Bolt"], 4, "back with the shaman")
    Eq(G.FFT.learned.minionSchools[3606], 4, "its totem's too")
end)
Test("the first login after the update: the shared table's learned entries go, its settings stay, the character starts with nothing", function()
    NewGame({shared = true, db = {size = 23, alertsX = 7, spellSchools = {Claw = 1}, minionSchools = {[3606] = 4},
        swingProcs = {[4] = {0.1}}, maelstromSeen = true, learnVersion = 4}})
    for _, key in ipairs(G.FFT.LEARNED) do Eq(ForeverFloatingTextDB[key], nil, key .. " in the settings") end
    Eq(next(ForeverFloatingTextCharDB), nil, "nothing learned")
    Eq(ForeverFloatingTextDB.size, 23, "a setting"); Eq(ForeverFloatingTextDB.alertsX, 7, "a place")
    -- before the game was started again the new saved table isn't loaded or saved: it works, from nothing
    At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    Run(3)
    Eq(#Decisions("show"), 1, "a hit is shown")
end)
Test("/fft forget clears everything this character learned, and no setting", function()
    NewGame({db = {size = 23}})
    local own = ForeverFloatingTextCharDB
    for _, key in ipairs(G.FFT.LEARNED) do own[key] = {} end
    own.swingWeapon, own.maelstromSeen, own.ssCooldown, own.learnVersion = 1001, true, 8, nil
    SlashCmdList.FOREVERFLOATINGTEXT("forget")
    Eq(next(own), nil, "all of it")
    Eq(ForeverFloatingTextDB.size, 23, "the setting stays")
    Ok(G.FFT.learned == own and ForeverFloatingTextLog.learned == own, "the same table, the recording's too")
end)
Test("a recording holds what its character has learned; an emptied one only while recording", function()
    NewGame()
    Ok(ForeverFloatingTextLog.learned == ForeverFloatingTextCharDB, "in the recording")
    SlashCmdList.FOREVERFLOATINGTEXT("clearlog")
    Ok(ForeverFloatingTextLog.learned == ForeverFloatingTextCharDB, "emptied, still recording")
    SlashCmdList.FOREVERFLOATINGTEXT("debug")
    Ok(ForeverFloatingTextLog.learned, "stopped: kept with its lines")
    SlashCmdList.FOREVERFLOATINGTEXT("clearlog")
    Eq(ForeverFloatingTextLog.learned, nil, "emptied")
end)
Test("no learned table is read from or written to the settings", function()
    for _, f in ipairs({"Core.lua", "Spells.lua", "Heals.lua", "Alerts.lua", "Procs.lua", "Classes.lua", "Incoming.lua", "Options.lua", "Notices.lua"}) do
        local src = READ(f):gsub("%-%-[^\n]*", "")
        for _, key in ipairs(G.FFT.LEARNED) do
            Eq(src:find("[dD][bB]%(?%)?%." .. key .. "%f[%W]"), nil, f .. ": " .. key)
        end
    end
end)
Test("a killing swing's number 0.05-0.14 s after the kill is shown, solo; not sooner, later or in a group", function()
    for _, c in ipairs({{0.051, 1}, {0.134, 1}, {0.02, 0}, {0.17, 0}, {0.051, 0, true}}) do
        NewGame(); SIM.inGroup = c[3] or false
        At(1, function() Swing(0.98); Line("PARTY_KILL") end)
        At(1 + c[1], function() Hit() end)
        Run(3)
        Eq(Count(Decisions("show"), "after your killing blow"), c[2], c[1] .. " s" .. (c[3] and ", in a group" or ""))
    end
end)

Test("icons: a Claw parried in Thorns' frame has its icon; a resisted one there doesn't, it may be Thorns'", function()
    for _, c in ipairs({{"PARRY", 1}, {"DODGE", 1}, {"RESIST", 0}}) do
        NewGame({db = {showMisses = true}})
        SIM.spells[5201] = {name = "Claw", harmful = true, icon = 1044}
        At(1, function()
            Line("DAMAGE_SHIELD"); Hit("nameplate1", 8)
            Cast(5201); Line("SPELL_MISSED", c[1]); Miss("nameplate1", c[1])
        end)
        Run(3)
        local _, n = ShownFmts():gsub("|T1044:0|t", "")
        Eq(n, c[2], c[1])
        Eq(#Decisions("show"), 2, c[1] .. ": both shown")
    end
end)
Test("icons: Lacerate cast again and again ticks on from the first cast; not off its beat", function()
    -- 571194.552, 571196.167, 571197.608 in the log: a tick at the first cast + 3.055, in the third's
    -- frame. The cast before them missed: nothing ticks from it
    for _, c in ipairs({{5.055, 1}, {4.5, 0}}) do
        NewGame({db = {showMisses = true, spellSchools = {Lacerate = 1}}})
        SIM.spells[414647] = {name = "Lacerate", harmful = true, icon = 1046}
        ForeverFloatingTextCharDB.dotPeriods = {Lacerate = {school = 1, period = 3, ticks = 6}}
        At(0.569, function() Cast(414647); Line("SPELL_MISSED", "DODGE"); Miss("nameplate1", "DODGE") end)
        for _, t in ipairs({2, 3.615, 5.055}) do At(t, function() Cast(414647); Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end) end
        At(c[1], function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end)
        Run(7)
        local _, n = ShownFmts():gsub("|T1046:0|t", "")
        Eq(n, 4 + c[2], "icons, a tick at " .. c[1])
    end
end)
Test("a DoT's tick in a swing's window isn't the swing's, whose own hit comes just after", function()
    -- 570893.338 in the log: Rend's tick 0.503 s after the swing, the swing's hit at 0.582
    for _, c in ipairs({{true, 2}, {false, 1}}) do
        NewGame(); SIM.inGroup = false
        SIM.spells[18202] = {name = "Rend", harmful = true, icon = 1045}
        if c[1] then At(1, function() Cast(18202) end) end
        At(2.5, function() Swing(0.98) end)
        At(3, function() Hit("nameplate1", 1, nil, 11); Line("SPELL_PERIODIC_DAMAGE") end)
        At(3.085, function() Hit("nameplate1", 1, nil, 22) end)
        Run(6)
        Eq(Count(Decisions("show"), "your swing"), 1, "one swing's")
        local rend = ShownFmts():find("|T1045:0|t %s", 1, true) ~= nil
        Eq(rend, c[1], "Rend's icon only with your Rend on it")
        if c[1] then Eq(#Decisions("drop"), 0, "both shown") end
    end
end)

Test("the table puts a wrong lesson right, and a spell it doesn't list is left alone", function()
    NewGame()
    ForeverFloatingTextCharDB.spellSchools = {["Earth Shock"] = 4, Mystery = 32}
    SIM.spells[8042].name = "Earth Shock"
    At(1, function() Cast(8042) end)
    Run(2)
    Eq(ForeverFloatingTextCharDB.spellSchools["Earth Shock"], 8, "Nature")
    Eq(ForeverFloatingTextCharDB.spellSchools.Mystery, 32, "kept")
end)

Test("every row of Spells.lua: one school, and a tick period with its ticks", function()
    local src, rows = READ("Spells.lua"), 0
    local part = src:match("local FACTS = {\n(.-)\n}\n")
    for l in (part .. "\n"):gmatch("(.-)\n") do
        local id, school, rest = l:match("^    %[(%d+)%] = {(%d+)(.-)}, %-%- .+$")
        Ok(id, "a row: " .. l)
        Ok(({[1] = 1, [2] = 1, [4] = 1, [8] = 1, [16] = 1, [32] = 1, [64] = 1})[tonumber(school)] or tonumber(school) < 128, "a school: " .. l)
        Ok(rest == "" or rest:match("^, [%d.]+, %d+$") or rest:match("^, [%d.]+, %d+, [%d.]+$")
            or rest:match("^, [%d.]+, %d+, [%d.]+, class = \"%u+\"$") or rest:match("^, ground = [%d.]+, lasts = [%d.]+$"), "a period and ticks: " .. l)
        rows = rows + 1
    end
    Ok(rows > 100, "the rows")
end)

Test("Lightning Shield's number has its icon while the buff is on you; a damage shield's (Thorns) never has one", function()
    NewGame()
    SIM.spells[945] = {name = "Lightning Shield", helpful = true, icon = 1021}
    SIM.spells[467] = {name = "Thorns", helpful = true, icon = 1022}
    C_UnitAuras = {GetPlayerAuraBySpellID = function(id) return (id == 945 or id == 467) and {spellId = id} or nil end}
    At(1, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    At(3, function() Line("DAMAGE_SHIELD"); Hit("nameplate1", 8) end)
    Run(5)
    C_UnitAuras = nil
    Eq(#Decisions("show"), 2, "both shown")
    Eq(ShownFmts(), "|T1021:0|t %s | nil", "the first with its icon")
end)

Test("Regrowth's ticks have its icon, next to Rejuvenation's; never learned without the table", function()
    for _, listed in ipairs({true, false}) do
        NewGame({without = not listed and UNLISTED or nil})
        TwoFriends()
        SIM.instance = false
        SIM.spells[774] = {name = "Rejuvenation", helpful = true, icon = 2005}
        SIM.spells[8936] = {name = "Regrowth", helpful = true, icon = 2006}
        local guid = SIM.units.party1.guid
        local function HealCast(id)
            G.castN = G.castN + 1
            local cg = "Cast-3-0-0-" .. id .. "-" .. G.castN
            SIM.Fire("UNIT_SPELLCAST_SENT", "player", SIM.units.party1.name, cg, id)
            SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", cg, id)
            Line("SPELL_CAST_SUCCESS")
        end
        local function Tick() Line("SPELL_PERIODIC_HEAL"); HealOn("party1", 50) end
        At(1, function() HealCast(8936); Line("SPELL_HEAL"); HealOn("party1", 200) end)
        At(1.135, function() HealCast(774) end)
        At(4.03, Tick)  -- Regrowth's, also 0.105 s before Rejuvenation's beat (1710777.263)
        At(4.22, Tick)  -- Rejuvenation's
        At(7.0, Tick)
        At(16.0, Tick)
        Run(18)
        local R, J = "|T2006:0|t +%s %s", "|T2005:0|t +%s %s"
        if listed then
            Eq(HealFmts(), table.concat({R, R, J, R, R}, " | "), "each its own")
        else
            Eq(Count({HealFmts()}, "|T2006:0|t +%s %s | |T2006:0|t"), 0, "no tick's")
        end
    end
end)

------------------------------------------------------------------------
-- How each class fights (1.31.71, Classes.lua)
------------------------------------------------------------------------
local function As(class, race)
    UnitClass = function() return class, class, 1 end
    UnitRace = function() return race, race, 1 end
end

Test("Thunder Clap, a cast the game calls not harmful, is shown on every mob it hits", function()
    NewGame(); As("WARRIOR")
    SIM.spells[6343] = {name = "Thunder Clap", icon = 1031}
    At(1, function()
        Cast(6343)
        for i = 1, 2 do Line("SPELL_DAMAGE"); Hit("nameplate" .. i, 1) end
        Hit("nameplate2", 1) -- a stranger's, with no line
    end)
    Run(3)
    Eq(#Decisions("show"), 2, "its two hits")
    Eq(#Decisions("drop"), 1, "not the stranger's")
    Eq(ShownFmts(), "|T1031:0|t %s | |T1031:0|t %s", "with its icon")
end)

Test("a rogue's poison and Blade Flurry are shown with their icons; another class's aren't known so", function()
    for _, class in ipairs({"ROGUE", "MAGE"}) do
        NewGame(); As(class); KnownSchools()
        SIM.spells[8685] = {name = "Instant Poison II", icon = 1032}
        SIM.spells[1230700] = {name = "Blade Flurry", icon = 1033}
        At(1, function() Cast(1230700) end)
        At(3, function() Swing(1.70) end)
        At(3.1, function()
            Line("SPELL_DAMAGE"); Hit("nameplate1", 8) -- the poison, at the mob you swung at
        end)
        At(3.46, function() Hit("nameplate1", 1) end)
        At(6, function() Swing(1.70) end)
        At(6.3, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 1) end) -- Blade Flurry, at another
        At(6.46, function() Hit("nameplate1", 1) end)
        Run(9)
        local rogue = class == "ROGUE"
        Eq(Count(Decisions("show"), "[nameplate2 "), rogue and 1 or 0, class .. ": Blade Flurry's")
        Eq(Count({ShownFmts()}, "|T1032:0|t"), rogue and 1 or 0, class .. ": the poison's icon")
        Eq(Count({ShownFmts()}, "|T1033:0|t"), rogue and 1 or 0, class .. ": Blade Flurry's icon")
    end
end)

-- (1.32.1) the author's 2026-12-15 raid: Flametongue Attack shown with no icon
Test("a shaman's Flametongue Attack with the swing has its icon; another class's fire hit there doesn't", function()
    for _, class in ipairs({"SHAMAN", "MAGE"}) do
        NewGame(); As(class); KnownSchools()
        ForeverFloatingTextCharDB.spellSchools.Fireball = 4
        SIM.spells[10444] = {name = "Flametongue Attack", icon = 1036}
        At(3, function() Swing(2.60) end)
        At(3.1, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
        At(3.46, function() Hit("nameplate1", 1) end)
        Run(5)
        Eq(Count({ShownFmts()}, "|T1036:0|t"), class == "SHAMAN" and 1 or 0, class .. ": Flametongue's icon")
    end
end)

Test("Deep Wound's hits are shown; named from the second on, by its 3 s beat", function()
    NewGame(); As("WARRIOR")
    SIM.spells[412613] = {name = "Deep Wound", icon = 1034}
    At(1, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 1) end) -- (1.33.1) no critical strike of yours yet
    At(2, function() Swing() end)
    At(2.46, function() Hit("nameplate1", 1, "CRITICAL") end)
    for i = 0, 2 do At(5 + 3 * i, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end) end
    At(12, function() Hit("nameplate1", 1); Line("SPELL_DAMAGE") end) -- a stranger's, before your line
    Run(14)
    Eq(ShownFmts(), "nil | nil | |T1034:0|t %s | |T1034:0|t %s", "the swing and three shown")
    Eq(#Decisions("drop"), 2, "the strangers' dropped")
end)

Test("Multi-Shot's hit on a second mob is shown, and leaves the shot in the air at the first its own", function()
    NewGame(); As("HUNTER")
    SIM.spells[2643] = {name = "Multi-Shot", harmful = true, icon = 1035}
    SIM.spells[75] = {name = "Auto Shot", harmful = true, icon = 1036}
    ForeverFloatingTextCharDB.spellSchools = {["Auto Shot"] = 1}
    At(1, function() Cast(2643) end)
    At(1.25, function() Cast(75) end)
    At(1.82, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 1) end)
    At(1.84, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end)
    At(1.88, function() Line("RANGE_DAMAGE"); Hit("nameplate1", 1) end)
    Run(4)
    Eq(#Decisions("show"), 3, "all three")
end)

Test("a new weapon's delay is learned in a group too, from 5 swings that agree; scattered hits teach none", function()
    for _, case in ipairs({{d = 0.36, spread = 0, want = true}, {d = 0.36, spread = 0.03, want = false}}) do
        NewGame(); As("WARRIOR")
        SIM.inGroup = true
        for i = 0, 7 do
            At(1 + 4 * i, function() Swing(3.10) end)
            At(1 + 4 * i + case.d + case.spread * (i % 8 - 4), function() Hit() end)
        end
        Run(34)
        local list = (ForeverFloatingTextCharDB.swingAnims or {})["3.10"] or {}
        local known = false
        for _, c in ipairs(list) do if c.n >= 3 and math.abs(c.d - 0.36) < 0.01 then known = true end end
        Eq(known, case.want, "spread " .. case.spread)
    end
end)

Test("nothing learned yet: a hasted swing's hit is looked for at 0.464 s, less by as much", function()
    NewGame(); As("WARRIOR")
    SIM.inGroup = true
    At(1, function() Swing(3.60) end)
    At(1.464, function() Hit() end)
    At(5, function() Swing(2.77) end)
    At(5.357, function() Hit() end)
    Run(8)
    Eq(#Decisions("show"), 2, "both swings shown")
end)

-- (1.32.0) Insight, a weapon enchant's buff told in a fight by what else it could be (Procs.lua); the
-- moments are the author's 2026-12-12 16:43 dungeon recording's
local function InsightGame(class, enchant)
    NewGame(); As(class)
    GetInventoryItemLink = function(_, slot) if slot == 16 then return "|Hitem:1234:" .. (enchant or 8216) .. ":0:0|h[A Mace]|h" end end
    C_Secrets = {ShouldSpellAuraBeSecret = function() return true end, ShouldAurasBeSecret = function() return true end}
    SIM.units.player = {guid = "Player-1-0001", name = "You"}
    SIM.AddUnit("party1", {guid = "Player-1-0002", name = "Friend"})
    for id, name in pairs({[1064] = "Chain Heal", [8005] = "Healing Wave", [408521] = "Riptide", [774] = "Rejuvenation",
        [24398] = "Water Shield", [16188] = "Nature's Swiftness"}) do SIM.spells[id] = {name = name, helpful = true} end
    SIM.spells[10442] = {name = "Strength of Earth Totem"}
    SIM.spells[10448] = {name = "Flame Shock", harmful = true}
    SIM.Fire("PLAYER_EQUIPMENT_CHANGED", 16)
end
local function InsightEnd() GetInventoryItemLink, C_Secrets = nil, nil end
local insightCasts = 0
local function CastGain(t, id, target, more)
    At(t, function()
        insightCasts = insightCasts + 1
        local guid = "Cast-insight-" .. insightCasts
        SIM.Fire("UNIT_SPELLCAST_SENT", "player", target or "", guid, id)
        SIM.Fire("COMBAT_TEXT_UPDATE", "SPELL_AURA_START")
        SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
    end)
    if more then At(t + 0.012, more) end
end
local function InsightShown()
    local n = 0
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find("Insight alert shown", 1, true) then n = n + 1 end end
    return n
end
Test("Insight: a hidden buff gained with a heal, a shaman's totem or shock is its proc, shown for 4 s", function()
    InsightGame("SHAMAN")
    CastGain(1, 1064, "Friend")
    Run(4)
    Eq(InsightShown(), 1, "with a Chain Heal")
    Eq(G.FFT:ProcsUp()[1], "insight", "still up")
    Run(5.5)
    Eq(#G.FFT:ProcsUp(), 0, "gone after 4 s, not its whole 10")
    CastGain(6, 8005, "Friend")
    Run(12)
    Eq(InsightShown(), 1, "a buff while it is on isn't another")
    CastGain(13, 10442); CastGain(25, 10448, "Mob"); CastGain(37, 408521, "Friend")
    Run(50)
    Eq(InsightShown(), 4, "with a totem, a shock and a Riptide on another")
    InsightEnd()
end)
Test("Insight isn't told where another buff may have come", function()
    InsightGame("SHAMAN")
    CastGain(1, 24398); CastGain(13, 16188)
    Run(15)
    Eq(InsightShown(), 0, "the cast's own buff")
    At(16, function() SIM.Fire("COMBAT_TEXT_UPDATE", "SPELL_AURA_START") end)
    Run(17)
    Eq(InsightShown(), 0, "no cast of yours: someone's Battle Shout")
    CastGain(18, 1064, "Friend", function() SIM.Fire("UNIT_COMBAT", "player", "HEAL", "CRITICAL", SIM.Secret(1), 8) end)
    Run(20)
    Eq(InsightShown(), 0, "a critical heal on you: Ancestral Fortitude")
    SIM.spells[17038] = {name = "Winterfall Firewater", helpful = true}
    SIM.spells[99001] = {name = "Odd Elixir"} -- neither harmful nor helpful, as some items' uses
    CastGain(20.3, 17038); CastGain(20.6, 99001)
    Run(21)
    Eq(InsightShown(), 0, "an elixir is a cast of its own")
    CastGain(21, 408521, "You")
    Run(23)
    Eq(InsightShown(), 0, "Riptide on yourself: its own buff")
    CastGain(24, 1064, "Friend")
    At(24, function() CastGain(24, 24398) end)
    Run(26)
    Eq(InsightShown(), 0, "Water Shield in the same frame")
    G.FFT.db.showInsight = false
    CastGain(30, 1064, "Friend")
    Run(32)
    Eq(InsightShown(), 0, "turned off")
    InsightEnd()
    InsightGame("SHAMAN", 99)
    CastGain(1, 1064, "Friend")
    Run(3)
    Eq(InsightShown(), 0, "no such enchant on the weapon")
    InsightEnd()
    InsightGame("PRIEST")
    CastGain(1, 10448, "Mob")
    Run(3)
    Eq(InsightShown(), 0, "another class's attack may give a talent's buff")
    CastGain(4, 774, "Friend")
    Run(6)
    Eq(InsightShown(), 1, "its heals count")
    InsightEnd()
end)
Test("Insight out of combat: your buffs are read, and say it outright", function()
    InsightGame("SHAMAN")
    local on = false
    C_Secrets.ShouldSpellAuraBeSecret = function() return false end
    C_UnitAuras = {GetAuraDataByIndex = function() end, GetPlayerAuraBySpellID = function(id)
        if id == 1299796 and on then return {spellId = id} end
    end}
    CastGain(1, 1064, "Friend")
    Run(3)
    Eq(InsightShown(), 0, "not among your buffs")
    At(4, function() on = true end)
    CastGain(4, 24398)
    Run(6)
    Eq(InsightShown(), 1, "among them, whatever was cast")
    InsightEnd()
end)

Test("/fft spells names the attacks in your spellbook the addon doesn't know", function()
    NewGame()
    SIM.spells[348] = {name = "Immolate", harmful = true}
    SIM.spells[8921] = {name = "Moonfire", harmful = true}
    SIM.spells[8012] = {name = "Purge", harmful = true} -- does no damage: nothing to learn (1.32.0)
    SIM.spells[999001] = {name = "New Strike", harmful = true}
    SIM.spells[999002] = {name = "Old Strike", harmful = true}
    SIM.spells[999003] = {name = "Some Buff", helpful = true}
    ForeverFloatingTextCharDB.spellSchools = {["Old Strike"] = 1}
    local ids = {8921, 8012, 999001, 999002, 999003, 999001}
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return {itemIndexOffset = 0, numSpellBookItems = #ids} end,
        GetSpellBookItemInfo = function(slot) return {spellID = ids[slot], isPassive = false, itemType = 1} end,
    }
    local said, old = {}, print
    print = function(...) said[#said + 1] = table.concat({...}, " ") end
    SlashCmdList.FOREVERFLOATINGTEXT("spells")
    C_SpellBook = nil
    SlashCmdList.FOREVERFLOATINGTEXT("spells")
    print = old
    Ok((said[1] or ""):find("4 attack spells in your spellbook: 2 known from the start, 1 learned", 1, true), "counted: " .. tostring(said[1]))
    Ok((said[2] or ""):find("not known yet: New Strike.", 1, true), "named: " .. tostring(said[2]))
    Ok((said[3] or ""):find("can't be read", 1, true), "without the spellbook: " .. tostring(said[3]))
end)

Test("Serpent Sting's ticks, counted from the arrow's landing, have its icon", function()
    NewGame(); As("HUNTER")
    SIM.spells[1978] = {name = "Serpent Sting", harmful = true, icon = 1037}
    At(1, function() Cast(1978) end)
    for i = 1, 5 do At(1.7 + 3 * i, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 8) end) end
    Run(19)
    local I = "|T1037:0|t %s"
    Eq(ShownFmts(), table.concat({I, I, I, I, I}, " | "), "all five")
    UnitClass, UnitRace = nil, nil
end)

Test("a hit of a school you aren't known to deal takes no line of yours: your Windfury keeps both", function()
    NewGame(); Shaman(); KnownSchools()
    At(1, function() Swing(3.40) end)
    At(1.1, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit("nameplate2", 2, "CRITICAL") end) -- a paladin's, on another mob
    At(1.33, function() Hit() end)
    At(1.6, function() Hit() end)
    Run(4)
    Eq(Count(Decisions("show"), "[nameplate2 "), 0, "the holy hit isn't shown")
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 2, "both Windfury attacks have their lines")
    -- alone with one line of yours, no swing or cast of yours at that mob: still not yours
    At(5, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 64) end)
    Run(7)
    Eq(Count(Decisions("show"), "[nameplate2 "), 0, "nor an arcane hit alone with a line")
end)

Test("a school not known yet still counts while something of yours can be teaching it", function()
    NewGame(); Shaman(); KnownSchools()
    SIM.spells[8056] = {name = "Frost Shock", harmful = true}
    -- a spell of yours with no school learned, in its cast's frame
    At(1, function() Cast(8056); Line("SPELL_DAMAGE"); Hit("nameplate1", 16) end)
    -- a damage shield's own line (Thorns on you: no cast, any school)
    At(3, function() Line("DAMAGE_SHIELD"); Hit("nameplate1", 64) end)
    -- a proc of your swing, on the mob you swung at
    At(5, function() Swing(3.40) end)
    At(5.05, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 32) end)
    At(5.464, function() Hit() end)
    Run(8)
    Eq(Count(Decisions("show"), "your Combat Log line, +0.000s"), 3, "the new spell's, the shield's and the proc's hits shown")
    Eq(#Decisions("drop"), 0, "nothing dropped")
    -- once learned, the school is simply known
    At(9, function() Cast(8056); Line("SPELL_DAMAGE"); Hit("nameplate1", 16) end)
    At(12, function() Cast(8056); Line("SPELL_DAMAGE"); Hit("nameplate1", 16) end)
    Run(14)
    Eq(ForeverFloatingTextCharDB.spellSchools["Frost Shock"], 16, "learned from three casts")
    At(15, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 16) end) -- a frost hit with your line: can be yours now
    Run(17)
    Eq(Count(Decisions("show"), "[nameplate2 "), 1, "a hit of a school you deal takes its line as before")
end)

Test("ticks of a spell whose school isn't learned count while it is on the mob; a stranger's tick elsewhere doesn't", function()
    NewGame(); Shaman(); KnownSchools()
    SIM.spells[172] = {name = "Corruption", harmful = true} -- only ticks: nothing ever teaches its school
    At(1, function() Cast(172) end)
    At(4, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 32) end)
    At(7, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 32) end)
    At(8, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate2", 32) end) -- with a line of yours, on a mob you cast nothing at
    Run(10)
    Eq(Count(Decisions("show"), "[nameplate1 "), 2, "its two ticks shown")
    Eq(Count(Decisions("show"), "[nameplate2 "), 0, "not the shadow hit on the other mob")
end)

------------------------------------------------------------------------
-- (1.31.25) The 2026-11-14 14:18 dungeon log, 27050.045: Stormstrike's critical hit and a mage's
-- frost hit on one nameplate in one frame, one line of yours: one shown, one dropped, and the
-- log's two lines carried the same tag
------------------------------------------------------------------------
Test("two hits on one nameplate in one moment: the log's show / drop lines say which is which", function()
    NewGame(); Shaman(true); KnownSchools()
    ForeverFloatingTextCharDB.spellSchools["Frost Shock"] = 16 -- frost is a school you deal
    At(1, function()
        Cast(17364) -- Stormstrike
        Hit("nameplate1", 16)
        Line("SPELL_DAMAGE")
        Hit("nameplate1", 1, "CRITICAL")
    end)
    Run(3)
    local shown, dropped = Decisions("show"), Decisions("drop")
    Eq(#shown, 1, "one shown")
    Eq(#dropped, 1, "one dropped")
    Eq(Count(shown, " 1 CRITICAL]"), 1, "the cast's own hit, named by its school and kind")
    Eq(Count(dropped, " 16]"), 1, "the frost hit, named by its school")
end)

------------------------------------------------------------------------
-- (1.31.26) The same dungeon log, 26473.111: Magma Totem's lines, one for each mob it hit, and a
-- groupmate's physical hits on your target in that frame: they were shown and the totem's own
-- fire hits on the other mobs dropped. 30189.539: a groupmate's bleed in Lightning Bolt's frame.
------------------------------------------------------------------------
Test("a physical hit takes no line of its frame while nothing physical of yours is landing", function()
    NewGame(); Shaman(true); KnownSchools()
    ForeverFloatingTextCharDB.spellSchools["Flame Shock"] = 4
    SIM.target = "nameplate1"
    -- the totem's pulse on two mobs, a groupmate's two hits on your target
    At(1, function()
        Line("SPELL_DAMAGE"); Hit("nameplate1", 4)
        Line("SPELL_DAMAGE"); Hit("nameplate2", 4)
        Hit("nameplate1", 1, "CRITICAL"); Hit("nameplate1", 1)
    end)
    Run(3)
    Eq(Count(Decisions("show"), " 4]"), 2, "both fire hits have their lines")
    Eq(Count(Decisions("show"), " 1]") + Count(Decisions("show"), " 1 CRITICAL]"), 0, "neither physical hit shown")
    Eq(Count(ForeverFloatingTextLog.lines, "nothing physical of yours is landing now")
        + Count(ForeverFloatingTextLog.lines, "not the event right after your damage line"), 2, "and the log says why")
    -- a groupmate's hit in the frame of your Lightning Bolt's line: the bolt's own hit comes later
    At(5, function() Cast(403) end)
    At(5.3, function() Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end)
    At(5.35, function() Hit("nameplate1", 8) end)
    Run(8)
    Eq(Count(Decisions("show"), " 1]"), 0, "not shown as the bolt")
    Eq(Count(Decisions("show"), "while your Lightning Bolt was on its way"), 1, "the bolt's hit has its line")
end)

Test("a physical hit still takes its line with a cast, a swing, a tick or a pet of yours to explain it", function()
    NewGame(); Shaman(true); KnownSchools()
    ForeverFloatingTextCharDB.spellSchools["Flame Shock"] = 4
    SIM.spells[8050] = {name = "Flame Shock", harmful = true}
    SIM.spells[703] = {name = "Garrote", harmful = true} -- a bleed: only ticks, its school never learned
    SIM.target = "nameplate1"
    -- an instant attack of yours: its hit in its cast's frame
    At(1, function() Cast(17364); Line("SPELL_DAMAGE"); Hit("nameplate1", 1) end)
    Run(3)
    Eq(#Decisions("show"), 1, "Stormstrike's own hit")
    -- a tick's line on a mob where nothing of yours is known: as before
    At(3.5, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate2", 1) end)
    Run(3.9)
    Eq(#Decisions("show"), 2, "a tick with no spell of yours known on its mob")
    -- a bleed of yours on the mob: its tick's line and hit
    At(4, function() Cast(703) end)
    At(7, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 1) end)
    Run(9)
    Eq(#Decisions("show"), 3, "the bleed's tick")
    -- only a fire spell of yours on the other mob: a physical hit in its tick's frame isn't the tick
    SIM.target = "nameplate2"
    At(10, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate2", 4) end)
    At(13, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate2", 1) end)
    Run(15)
    Eq(#Decisions("show"), 4, "Flame Shock's hit, not the physical one in its tick's frame")
    -- with a pet out, its attacks are lines too
    SIM.units.pet = {guid = "Pet-1", name = "Pet"}
    At(20, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 1) end)
    Run(22)
    Eq(#Decisions("show"), 5, "a hit with a line while your pet is out")
end)

------------------------------------------------------------------------
-- (1.31.27) The same dungeon log, 25770.641: a groupmate's swing landed in the first Windfury
-- slot just after the proc's first attack and took its second line; the second attack, 0.27 s
-- later (25770.903), had none
------------------------------------------------------------------------
Test("Windfury: one attack a slot; a second hit just after the first isn't the proc's, two in one frame are", function()
    NewGame(); Shaman(true); KnownSchools()
    At(1, function() Swing(3.40); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(1.22, function() Hit() end)  -- the first attack
    At(1.25, function() Hit() end)  -- a groupmate's hit in the same slot
    At(1.49, function() Hit() end)  -- the second attack
    Run(4)
    local shown = Decisions("show")
    Eq(Count(shown, "your extra attack (Windfury)"), 2, "two attacks shown")
    Eq(Count(shown, "its line 0.22s before"), 1, "the first slot's")
    Eq(Count(shown, "its line 0.49s before") + Count(shown, "its line 0.48s before"), 1, "and the second slot's")
    Eq(Count(shown, "its line 0.25s before"), 0, "not the hit just after the first")
    -- both attacks in one frame (the author's log, 0.479 / 0.479 s after the lines)
    At(10, function() Swing(3.40); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE") end)
    At(10.49, function() Hit(); Hit() end)
    Run(14)
    Eq(Count(Decisions("show"), "your extra attack (Windfury)"), 4, "both of a frame are the proc's")
end)

------------------------------------------------------------------------
-- (1.31.24) The 2026-11-14 11:55 log with the game's file, 16400.804 and 16887.625: a Healing
-- Wave with its 3.0 s cast bar; the game dropped "Maelstrom Ready!" at its end, Maelstrom Weapon
-- stayed at 5 stacks and the next Lightning Bolt, 25 s later, was still instant
------------------------------------------------------------------------
Test("a spell cast with its cast bar doesn't use up the game's proc; the next instant spell does", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    SIM.spells[331] = {name = "Healing Wave", helpful = true}
    local function ReadyGone() Feed("SPELL_AURA_END", SIM.Secret("Maelstrom Ready!")) end
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(2, function() SIM.Fire("UNIT_SPELLCAST_START", "player", "Cast-hw-1", 331) end)
    At(5, function() SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-hw-1", 331); ReadyGone() end)
    Run(6)
    Eq(ProcsUp(), "game", "still up after the hard-cast heal, though an aura went with it")
    At(7, function() Cast(403); ReadyGone(); HiddenRemove() end) -- the instant bolt takes the stacks
    Run(8)
    Eq(ProcsUp(), "", "used up by the instant bolt")
    -- the same spell with no cast bar this time (made instant) does use it
    At(9, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(10, function() Cast(331); HiddenRemove() end)
    Run(11)
    Eq(ProcsUp(), "", "an instant Healing Wave with a removal uses it")
    -- a cast bar that was interrupted says nothing about a later instant cast
    At(12, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(13, function() SIM.Fire("UNIT_SPELLCAST_START", "player", "Cast-hw-2", 331) end)
    At(15, function() Cast(403); HiddenRemove() end)
    Run(16)
    Eq(ProcsUp(), "", "the bolt after an abandoned cast bar uses it")
end)

-- (1.31.36) Found reading the code, 2026-11-23: the cast bar remembered was cleared only with a
-- proc up, so with the cast GUID hidden (the name rule) a hard-cast bolt that ended before the
-- proc made the instant bolt after it one that "had a cast bar"
Test("a hard cast that ended before the proc says nothing about the instant cast after it (cast GUID hidden)", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    local function Bolt() SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 403) end -- no GUID given
    At(1, function() SIM.Fire("UNIT_SPELLCAST_START", "player", nil, 403) end) -- a hard-cast bolt, no proc up
    At(3.5, function() Bolt() end)
    At(5, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end) -- the 5th stack
    At(7, function() Bolt(); HiddenRemove() end) -- the instant bolt, 6 s after that cast bar began
    Run(8)
    Eq(ProcsUp(), "", "the instant bolt used the proc up")
    -- with the proc up the name rule still holds: the hard cast's own end doesn't use it
    At(10, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(11, function() SIM.Fire("UNIT_SPELLCAST_START", "player", nil, 403) end)
    At(13.5, function() Bolt(); HiddenRemove() end)
    Run(14)
    Eq(ProcsUp(), "game", "a bolt with its cast bar, the GUID hidden: the proc stays")
    At(15, function() Bolt(); HiddenRemove() end) -- then the instant one
    Run(16)
    Eq(ProcsUp(), "", "and the next instant bolt uses it")
end)

------------------------------------------------------------------------
-- (1.31.32) The 2026-11-22 08:58 log with the game's file, 100259.999: Cure Disease on oneself
-- took a mob's disease off 23.6 s after "Maelstrom Ready!" showed; the feed's SPELL_AURA_END_HARMFUL,
-- the cast and UNIT_AURA's removal (one id, readable out of combat) in one frame ended the text,
-- Maelstrom Weapon at 5 stacks for 9.3 s more
------------------------------------------------------------------------
local function Logged(text)
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find(text, 1, true) then return true end end
    return false
end
Test("a debuff cured off yourself doesn't use up the game's proc; a buff ending with a cast still does", function()
    NewGame()
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    SIM.spells[2870] = {name = "Cure Disease", helpful = true}
    local function DebuffGone() Feed("SPELL_AURA_END_HARMFUL", SIM.Secret("Maggot Slime")) end
    local function Removed(...) SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {...}}) end
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(2, function() DebuffGone(); Cast(2870); Removed(321) end) -- out of combat, as in the log
    At(3, function() DebuffGone(); Cast(2870); HiddenRemove() end) -- in a fight: the removal hidden
    Run(4)
    Eq(ProcsUp(), "game", "still up after both cures")
    Ok(Logged("was a debuff"), "and the log says why")
    -- a buff went in that frame too (two removals, one debuff named): that still counts
    At(5, function() DebuffGone(); Cast(2870); Removed(321, 322) end)
    Run(6)
    Eq(ProcsUp(), "", "a second aura gone with the cast ends it")
    -- the bolt uses it in the frame a debuff runs out: the feed names the buff's end too
    At(7, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(8, function() DebuffGone(); Cast(403); Feed("SPELL_AURA_END", SIM.Secret("Maelstrom Ready!")); HiddenRemove() end)
    Run(9)
    Eq(ProcsUp(), "", "used up by the Lightning Bolt")
    -- a debuff's end in an earlier frame says nothing about this one
    At(10, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(11, function() DebuffGone() end)
    At(12, function() Cast(403); HiddenRemove() end)
    Run(13)
    Eq(ProcsUp(), "", "the bolt a second after a debuff ended uses it")
end)

Test("while Maelstrom Weapon reads 5 stacks, a cast with another aura removed doesn't end its notice", function()
    NewGame({db = {maelstromSeen = true}})
    SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
    local s = {hidden = false, stacks = 5}
    Maelstrom(s)
    local function Removed(id) SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {id}}) end
    At(1, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(3, function() Cast(8042); Removed(7) end) -- a Shock, another buff of yours gone with it
    Run(4)
    Eq(ProcsUp(), "game", "5 stacks after the Shock: still up")
    Ok(Logged("still at 5 stacks"), "and the log says why")
    -- the bolt, right after the notice (before the stacks' own check counts): the count read in
    -- the cast's frame may still be 5, a frame later it isn't
    At(5, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(5.2, function() Cast(403); Removed(8); s.stacks = 4 end)
    Run(5.4)
    Eq(ProcsUp(), "", "under 5 stacks a frame after the bolt: used up")
    -- a cast that starts a fight: the stacks unreadable a frame later, decided as before
    s.stacks = 5
    At(10, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(12, function() Cast(8042); HiddenRemove(); s.hidden = true end)
    Run(13)
    Eq(ProcsUp(), "", "unreadable after the cast: a cast with a removal ends it, as in a fight")
    C_Secrets, C_UnitAuras = nil, nil
end)

------------------------------------------------------------------------
-- (1.31.33) The 2026-11-22 10:04 log with the game's file, 104106.157: an Earth Shock used up
-- Clearcasting 4.3 s after "Maelstrom Ready!" showed, the feed's buff end in its frame, and the
-- text ended; the game kept Ready! 11.2 s more, until a Lightning Bolt cast for no mana. The
-- 08:58 log: "Lightning Bolt 0, was 215" just after each of 24 notices, until the bolt's cast.
------------------------------------------------------------------------
local function ProcCosts(cost)
    Shaman()
    SIM.spells[16246] = {name = "Clearcasting"}
    SIM.spells[15208] = {name = "Lightning Bolt", harmful = true}
    Costs(cost)
    return function() cost[15208] = 0; Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")); HiddenAdd() end, -- the 5th stack
        function() Feed("SPELL_AURA_END", SIM.Secret("Clearcasting")); HiddenRemove() end -- another buff of yours gone
end
Test("a Shock using up another buff leaves the game's proc up while the proc's spell still costs no mana", function()
    NewGame()
    local cost = {[8042] = 105, [15208] = 215}
    local Notice, BuffGone = ProcCosts(cost)
    At(1, function() Cast(8042) end)
    At(1.5, function() Cast(15208) end) -- both spells' costs known from here on
    At(3, Notice)
    Run(4)
    local p = ForeverFloatingTextCharDB.procSpell
    Eq(p and p.name, "Lightning Bolt", "the proc's spell learned: the one free since the notice")
    Eq(p and p.id, 15208, "by its ID")
    At(5, function() Cast(8042); BuffGone() end) -- the Earth Shock that used up Clearcasting
    Run(6)
    Eq(ProcsUp(), "game", "still up: Lightning Bolt still free")
    Ok(Logged("still costs no mana"), "and the log says why")
    At(7, function() cost[15208] = 215; Cast(15208); BuffGone() end)
    Run(8)
    Eq(ProcsUp(), "", "used up by the Lightning Bolt")
    -- the proc gone unseen (its spell at a cost again): the next cast with a removal ends it
    At(9, Notice)
    At(10, function() cost[15208] = 215 end)
    At(11, function() Cast(8042); BuffGone() end)
    Run(12)
    Eq(ProcsUp(), "", "Lightning Bolt costs mana again: ended")
    Ok(Logged("costs mana again"), "and the log says so")
end)

-- (1.31.37) The 2026-11-23 17:55 log with the game's file: the notice at 213856.002 as a fight
-- ended; a boss pulled, the encounter restriction hid the buffs (213885.433) and Maelstrom Weapon
-- ran out 0.58 s later (213886.012: two feed aura ends, a hidden removal, no cast); the text
-- stayed 12.5 s with 0-4 stacks. Lightning Bolt read as costing mana again 7 ms after.
Test("stacks that run out with buffs hidden and no cast end the text once the proc's spell costs mana again", function()
    NewGame({db = {maelstromSeen = true, procSpell = {id = 15208, name = "Lightning Bolt"}}})
    local cost = {[8042] = 105, [15208] = 215}
    local Notice = ProcCosts(cost)
    local s = {hidden = false, stacks = 5}
    Maelstrom(s)
    local function AuraGone() Feed("SPELL_AURA_END", SIM.Secret("a buff")); HiddenRemove() end
    At(1, Notice) -- the 5th stack: Lightning Bolt free from here
    At(20, function() s.hidden = true; SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 1) end) -- the boss is pulled
    At(22, AuraGone) -- another buff of yours runs out: the bolt still free
    Run(23)
    Eq(ProcsUp(), "game", "an aura gone, Lightning Bolt still free: up")
    Ok(Logged("still costs no mana after an aura of yours went"), "and the log says why")
    At(25, function() s.stacks = nil; cost[15208] = 215; AuraGone() end) -- the stacks run out, hidden
    Run(25.2)
    Eq(ProcsUp(), "", "the stacks gone with no cast: ended a frame later, not 12 s on")
    Ok(Logged("costs mana again"), "and the log says so")
    -- at the 30 s with buffs hidden: the cost is asked there too (the stacks went with no aura event seen)
    s.stacks = 5
    At(40, Notice)
    At(50, function() s.stacks = nil; cost[15208] = 215 end)
    Run(69.5)
    Eq(ProcsUp(), "game", "nothing seen to go: up until its 30 s")
    Run(70.5)
    Eq(ProcsUp(), "", "at the 30 s, hidden, Lightning Bolt at a cost: ended")
    -- a player whose proc's spell was never learned: as before, kept while buffs can't be read
    ForeverFloatingTextCharDB.procSpell = nil
    s.stacks = 5
    At(80, function() Feed("SPELL_CAST", SIM.Secret("Maelstrom Ready!")) end)
    At(85, function() s.stacks = nil; AuraGone() end)
    Run(111)
    Eq(ProcsUp(), "game", "no spell learned: nothing to ask, the text stays while hidden")
    C_Secrets, C_UnitAuras = nil, nil
end)

Test("the proc's spell is kept over a /reload; never learned, or freed by something else, it decides nothing", function()
    -- right after a /reload: no spell cast yet, the saved one asked by its ID
    NewGame({db = {procSpell = {id = 15208, name = "Lightning Bolt"}}})
    local Notice, BuffGone = ProcCosts({[8042] = 105, [15208] = 215})
    At(1, Notice)
    At(2, function() Cast(8042); BuffGone() end)
    Run(3)
    Eq(ProcsUp(), "game", "the saved spell still free: up")
    -- never learned (the 10:04 log's first proc: no Lightning Bolt cast since the /reload): as before
    NewGame()
    Notice, BuffGone = ProcCosts({[8042] = 105, [15208] = 215})
    At(1, Notice)
    At(2, function() Cast(8042); BuffGone() end)
    Run(3)
    Eq(ForeverFloatingTextCharDB.procSpell, nil, "nothing watched: nothing learned")
    Eq(ProcsUp(), "", "a cast with a removal ends it, as before")
    -- a spell already free when the notice comes (Clearcasting on you, one spell watched) isn't the proc's
    NewGame()
    local cost = {[8042] = 105, [15208] = 215}
    Notice = ProcCosts(cost)
    At(1, function() Cast(8042) end)
    At(2, function() cost[8042] = 0; HiddenAdd() end) -- Clearcasting
    At(3, Notice)
    Run(4)
    Eq(ForeverFloatingTextCharDB.procSpell, nil, "free before the notice: not learned")
    -- two spells free from the notice's frame on: Clearcasting came with it, nothing learned
    NewGame()
    cost = {[8042] = 105, [15208] = 215}
    Notice = ProcCosts(cost)
    At(1, function() Cast(8042) end)
    At(1.5, function() Cast(15208) end)
    At(3, function() cost[8042] = 0; Notice() end)
    Run(4)
    Eq(ForeverFloatingTextCharDB.procSpell, nil, "two spells free at once: not learned")
end)

-- (1.31.34) The 2026-11-22 18:29 log with the game's file, 135034.591: Clearcasting came with a
-- Fire Nova, "Earth Shock 0, was 248; one spell alone: not told" and no alert: the Lightning Bolt
-- cast 35 s before was no longer among the six spells watched.
Test("one watched spell free and the proc's spell free by its ID: Clearcasting; not while that one costs mana", function()
    NewGame({db = {procSpell = {id = 15208, name = "Lightning Bolt"}}})
    local cost = {[8042] = 105, [15208] = 215}
    ProcCosts(cost)
    At(1, function() Cast(8042) end) -- an Earth Shock: the one spell watched, no Lightning Bolt cast yet
    At(3, function() cost[8042] = 0; HiddenAdd() end) -- freed alone, Lightning Bolt still at its cost
    Run(4)
    Eq(ClearAlerts(), 0, "the proc's spell costs mana: one spell alone says nothing")
    At(5, function() cost[8042] = 105; HiddenRemove() end)
    At(7, function() cost[8042], cost[15208] = 0, 0; HiddenAdd() end) -- Clearcasting: both free
    Run(8)
    Eq(ClearAlerts(), 1, "Lightning Bolt free too, asked by its ID: Clearcasting")
    Ok(Logged("asked by its ID"), "and the log says how")
    At(9, function() cost[8042], cost[15208] = 105, 215; Cast(8042); HiddenRemove() end) -- used up
    -- "Maelstrom Ready!": Lightning Bolt free, the Earth Shock not
    At(11, function() cost[15208] = 0; HiddenAdd() end)
    Run(12)
    Eq(ClearAlerts(), 1, "the proc's spell free alone: not Clearcasting")
    -- the proc's spell never learned: one spell alone says nothing, as before
    NewGame()
    cost = {[8042] = 105, [15208] = 215}
    ProcCosts(cost)
    At(1, function() Cast(8042) end)
    At(3, function() cost[8042], cost[15208] = 0, 0; HiddenAdd() end)
    Run(4)
    Eq(ClearAlerts(), 0, "nothing learned: not told")
end)

------------------------------------------------------------------------
-- (1.31.43) What the game says it hides (FFT.Probe.Hidden and the others): log and /fft status only
------------------------------------------------------------------------
local function LogLines(text)
    local list = {}
    for _, l in ipairs(ForeverFloatingTextLog.lines) do if l:find(text, 1, true) then list[#list + 1] = l end end
    return list
end
local function Holds(line, text, what) Ok(line and line:find(text, 1, true), what .. ": " .. tostring(line)) end

Test("the hidden-values probe logs the game's answers at a fight's start, again a second in when they changed, and shows nothing", function()
    NewGame()
    -- the stub has no C_Secrets: NewGame's own fight said so
    Eq(#LogLines("probe: the game says not answered (the game has no C_Secrets)"), 1, "no C_Secrets: said so")
    Run(1.5) -- past that fight's second look, still with no C_Secrets: no second line
    Eq(#LogLines("probe: a second into the fight"), 0, "the same answer a second in: not logged again")
    local s = {combat = false}
    C_Secrets = {
        ShouldAurasBeSecret = function() return s.combat end,
        ShouldCooldownsBeSecret = function() return false end,
        ShouldUnitStatsBeSecret = function() error("not in this client") end, -- an error: not answered
        ShouldUnitPowerBeSecret = function() return SIM.Secret(true) end,     -- a hidden answer: not answered
        ShouldUnitIdentityBeSecret = function(unit) return unit ~= "player" end,
        ShouldUnitThreatValuesBeSecret = function(_, mob) return mob == "nameplate1" end,
        ShouldTotemSlotBeSecret = function(slot) return slot == 2 end,
    }
    C_RestrictedActions.GetAddOnRestrictionState = function(kind) return kind == 0 and 1 or kind == 4 and 2 or 0 end
    At(2, function() SIM.Fire("PLAYER_REGEN_DISABLED") end)
    At(2.5, function() s.combat = true end)
    Run(4)
    local first = LogLines("probe: the game says hidden")
    Eq(#first, 1, "one line at the fight's start")
    Holds(first[1], "hidden: target name, nameplate1 name, your threat on nameplate1, totem slot 2; readable: auras, "
        .. "cooldowns, your threat on target, totem slot 1, totem slot 3, totem slot 4; not answered: stats, your power, ",
        "what is hidden, readable and not answered")
    Holds(first[1], "restrictions: Combat activating, Map active", "the restrictions with their state")
    local again = LogLines("probe: a second into the fight the game says")
    Eq(#again, 1, "once more: the auras became hidden")
    Holds(again[1], "hidden: auras, target name", "the changed answer")
    At(5, function() SIM.Fire("PLAYER_REGEN_DISABLED") end)
    Run(7)
    Eq(#LogLines("probe: the game says hidden"), 2, "the next fight's line")
    Eq(#LogLines("probe: a second into the fight"), 1, "nothing changed in its first second: no second line")
    for _, shown in ipairs(G.shown) do
        Ok(not tostring(shown.text):find("the game says", 1, true), "nothing of it shown")
    end
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- recording off
    local before = #ForeverFloatingTextLog.lines
    At(8, function() SIM.Fire("PLAYER_REGEN_DISABLED") end)
    Run(10)
    Eq(#ForeverFloatingTextLog.lines, before, "nothing logged when not recording")
    C_Secrets = nil
end)

Test("the hidden-values probe logs the power types' and the proc buffs' levels once a recording, each spell at its first cast", function()
    NewGame()
    C_Secrets = {
        HasSecretRestrictions = function() return true end,
        GetPowerTypeSecrecy = function(kind) return ({[0] = 2, [1] = 0, [4] = 0, [7] = 1})[kind] end,
        GetSpellCastSecrecy = function() return 0 end,
        GetSpellCooldownSecrecy = function(id) return id == 17364 and 2 or 0 end,
        GetSpellAuraSecrecy = function(id) return id == 408505 and 1 or nil end,
    }
    Enum.PowerType = {Mana = 0, Rage = 1, Energy = 3, ComboPoints = 4, SoulShards = 7}
    SIM.spells[408505] = {name = "Maelstrom Weapon"}
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- off
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- a new recording
    local fixed = LogLines("probe: the game hides values in this client")
    Holds(fixed[#fixed], "in this client: true; power types hidden: never: Rage, ComboPoints; by context: Mana; "
        .. "always: SoulShards; not answered: Energy", "the power types by level, in the enum's order")
    Eq(#LogLines("probe: Maelstrom Weapon (408505) hidden as a cast never, as a cooldown never, as an aura always"), 1,
        "a proc buff's levels")
    Eq(#LogLines("probe: ? (16246) hidden as a cast never, as a cooldown never, as an aura ?"), 1,
        "a spell with no name and no answer")
    At(1, function() Cast(17364) end)
    At(2, function() Cast(17364); Cast(8042) end)
    Run(3)
    Eq(#LogLines("probe: Stormstrike (17364) hidden as a cast never, as a cooldown by context, as an aura ?"), 1,
        "a spell's levels at its first cast only")
    Eq(#LogLines("probe: Earth Shock (8042) hidden"), 1, "each spell")
    SlashCmdList.FOREVERFLOATINGTEXT("debug")
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- another recording: asked anew
    At(4, function() Cast(17364) end)
    Run(5)
    Eq(#LogLines("probe: Stormstrike (17364) hidden"), 2, "once in each recording")
    C_Secrets = nil
end)

Test("/fft status says what the game hides, and says so when the game can't be asked", function()
    NewGame()
    SlashCmdList.FOREVERFLOATINGTEXT("status")
    Eq(Said("the game says not answered (the game has no C_Secrets)"), 1, "no C_Secrets: said, no error")
    Eq(Said("power types hidden: not answered"), 1, "the power types too")
    C_Secrets = {
        ShouldAurasBeSecret = function() return true end,
        GetPowerTypeSecrecy = function(kind) return kind == 0 and 2 or 0 end,
    }
    Enum.PowerType = {Mana = 0, Rage = 1}
    SlashCmdList.FOREVERFLOATINGTEXT("status")
    Eq(Said("the game says hidden: auras; readable: nothing; not answered: cooldowns"), 1, "the game's answers")
    Eq(Said("power types hidden: never: Rage; by context: Mana"), 1, "the power types by level")
    C_Secrets = nil
end)

-- (1.31.49) the threat probe of 1.31.45-1.31.48 is gone: a threat update reads nothing for the log
Test("a threat update while recording logs no threat read", function()
    NewGame()
    local read = 0
    UnitDetailedThreatSituation = function() read = read + 1 end
    At(1, function() SIM.Fire("UNIT_THREAT_LIST_UPDATE", "nameplate1") end)
    At(1.5, function() SIM.Fire("UNIT_THREAT_LIST_UPDATE", "target") end)
    Run(2)
    Eq(#LogLines("probe: your threat"), 0, "no probe line")
    Ok(read <= 2, "only the addon's own two reads (yours and your pet's): " .. read)
end)

------------------------------------------------------------------------
-- (1.31.44) No work that isn't needed: the Combat Log's switch heard instead of looked at, your
-- buffs read when the game says they can be, and listeners only while what they're for is on
------------------------------------------------------------------------
Test("the Combat Log's lines come back a frame after the game turns them off; a look every 2 s only in a fight", function()
    NewGame()
    Eq(SIM.clogOn, true, "on from login")
    -- the Combat Log window hides: the game's own code turns the lines off (its OnHide)
    At(1, function() C_CombatLog.SetFilteredEventsEnabled(false) end)
    Run(1.1)
    Eq(SIM.clogOn, true, "on again a frame later")
    Eq(#LogLines("had gone off (its window hid?): turned back on (ok), seen by the switch"), 1, "logged, with what saw it")
    -- gone off with no call (not seen in game): the fight's look finds it within 2 s
    At(3, function() SIM.clogOn = false end)
    Run(3.9)
    Eq(SIM.clogOn, false, "not yet")
    Run(4.1)
    Eq(SIM.clogOn, true, "on again at the fight's next look")
    Eq(#LogLines("seen by the fight's check"), 1, "logged as the look's find")
    -- out of a fight nothing looks; the next fight's start turns them on
    At(5, function() SIM.Fire("PLAYER_REGEN_ENABLED") end)
    At(6, function() SIM.clogOn = false end)
    Run(12)
    Eq(SIM.clogOn, false, "no look out of a fight")
    At(13, function() SIM.inCombat = true; SIM.Fire("PLAYER_REGEN_DISABLED") end)
    Run(13.1)
    Eq(SIM.clogOn, true, "on at the next fight's start")
    -- the addon turning them on is no reason to look, and with the addon off they stay off
    Eq(#LogLines("had gone off"), 2, "no line for the addon's own calls")
    At(14, function() SlashCmdList.FOREVERFLOATINGTEXT("off"); C_CombatLog.SetFilteredEventsEnabled(false) end)
    Run(20)
    Eq(SIM.clogOn, false, "left off while the addon is off")
    Eq(#LogLines("had gone off"), 2, "and nothing logged")
end)

Test("your buffs are read a frame after a restriction ends, not half a second after combat", function()
    NewGame()
    local hidden = true
    C_Secrets = {ShouldAurasBeSecret = function() return hidden end}
    C_UnitAuras = {GetAuraDataByIndex = function(_, i)
        if i == 1 then return {name = "Lightning Shield", auraInstanceID = 7, isFromPlayerOrPlayerPet = true} end
    end}
    Run(0.5)
    local before = #LogLines("your buffs read")
    -- combat ends in a boss fight: the Combat restriction is over, the encounter's still hides them
    At(1, function() SIM.inCombat = false; SIM.Fire("PLAYER_REGEN_ENABLED") end)
    Run(2.5)
    Eq(#LogLines("your buffs read (a restriction over): auras are hidden now, kept as they were"), 1, "asked a frame later: still hidden")
    Eq(#LogLines("your buffs read (after combat)"), 0, "no read half a second after combat")
    At(3, function() hidden = false; SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0) end)
    Run(3)
    Eq(#LogLines("your buffs read (a restriction over): 1 of yours"), 0, "not in the event's own frame")
    Run(3.1)
    Eq(#LogLines("your buffs read (a restriction over): 1 of yours"), 1, "read once the encounter's is over")
    -- one becoming active: no read; two ending in one frame: one read
    At(4, function() SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 1) end)
    At(5, function()
        SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
        SIM.Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    end)
    Run(6)
    Eq(#LogLines("your buffs read") - before, 3, "three reads in all")
    C_Secrets, C_UnitAuras = nil, nil
end)

Test("with Enable off your swings, casts and the mobs' threat aren't followed; on again, threat starts from now", function()
    NewGame()
    SIM.inGroup = false
    local threat = 100
    UnitDetailedThreatSituation = function(who) return false, 1, 0, 0, who == "player" and threat or 0 end
    SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1") -- read: 100
    Run(1)
    SlashCmdList.FOREVERFLOATINGTEXT("off")
    local lines, shown = #ForeverFloatingTextLog.lines, #Shown()
    At(2, function()
        SIM.Fire("PLAYER_SWING", 3.30, 0)
        SIM.Fire("UNIT_SPELLCAST_SENT", "player", "Mob", "Cast-3-0-0-8042-1", 8042)
        SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-8042-1", 8042)
        threat = 500 -- a groupmate's pet taunts off, you hit on: whatever happened while off
        SIM.Fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
        SIM.Fire("UNIT_COMBAT", "nameplate1", "WOUND", "", SIM.Secret(100), 1)
    end)
    Run(3)
    Eq(#ForeverFloatingTextLog.lines, lines, "nothing worked out, so nothing logged")
    Eq(#Shown(), shown, "and nothing shown")
    SlashCmdList.FOREVERFLOATINGTEXT("on")
    At(4, function() SIM.Fire("UNIT_THREAT_LIST_UPDATE", "nameplate1") end) -- still 500: no rise since it's on
    Run(5)
    Eq(#LogLines("threat rose"), 0, "the reading from before it was off isn't compared with")
    At(6, function() threat = 600; SIM.Fire("UNIT_THREAT_LIST_UPDATE", "nameplate1") end)
    Run(7)
    Eq(#LogLines("nameplate1 threat rose"), 1, "a rise from here on is one")
end)

Test("loot, gains, emotes and crowd control are listened for only while shown, the buff probe only while recording", function()
    NewGame()
    local db, FFT = ForeverFloatingTextDB, G.FFT
    local function Set(key, value) db[key] = value; FFT:Listen() end -- as an options checkbox does
    Eq(Listening("CHAT_MSG_LOOT"), 1, "loot: on by default")
    Eq(Listening("CHAT_MSG_MONEY"), 1, "money too")
    Eq(Listening("CHAT_MSG_COMBAT_XP_GAIN"), 1, "experience")
    Eq(Listening("CHAT_MSG_MONSTER_EMOTE"), 1, "emotes")
    Eq(Listening("LOSS_OF_CONTROL_ADDED"), 0, "crowd control: off by default, not heard")
    Eq(Listening("LOSS_OF_CONTROL_UPDATE"), 0, "nor its end")
    Set("showCrowdControl", true)
    Eq(Listening("LOSS_OF_CONTROL_ADDED"), 1, "turned on: heard")
    Set("showMoney", false)
    Eq(Listening("CHAT_MSG_MONEY"), 0, "money off")
    Eq(Listening("CHAT_MSG_LOOT"), 1, "loot still on")
    Set("showMoney", true)
    Set("showLoot", false)
    Eq(Listening("CHAT_MSG_LOOT") + Listening("CHAT_MSG_MONEY"), 0, "loot off: neither")
    Set("showLoot", true)
    Set("showExperience", false)
    Eq(Listening("CHAT_MSG_COMBAT_XP_GAIN"), 0, "experience off")
    Eq(Listening("CHAT_MSG_COMBAT_HONOR_GAIN"), 1, "honor still on")
    Set("showEmotes", false)
    Eq(Listening("CHAT_MSG_MONSTER_EMOTE"), 0, "emotes off")
    -- your casts: for cooldowns and for dispels; cooldown updates only for cooldowns
    local casts, updates = Listening("UNIT_SPELLCAST_SUCCEEDED"), Listening("SPELL_UPDATE_COOLDOWN")
    Set("showCooldowns", false)
    Eq(Listening("UNIT_SPELLCAST_SUCCEEDED"), casts, "casts still heard for dispels")
    Eq(Listening("SPELL_UPDATE_COOLDOWN"), updates - 1, "cooldown updates not")
    Set("showDispels", false)
    Eq(Listening("UNIT_SPELLCAST_SUCCEEDED"), casts - 1, "neither: casts not heard for them")
    Set("showCooldowns", true); Set("showDispels", true)
    -- the log-only buff probe: only while recording
    local auras = Listening("UNIT_AURA")
    SlashCmdList.FOREVERFLOATINGTEXT("debug") -- recording off
    Eq(Listening("UNIT_AURA"), auras - 1, "not recording: the probe doesn't listen")
    SlashCmdList.FOREVERFLOATINGTEXT("debug")
    Eq(Listening("UNIT_AURA"), auras, "recording again: it does")
    -- the whole addon off, and on again
    Set("showEmotes", true); Set("showExperience", true)
    SlashCmdList.FOREVERFLOATINGTEXT("off")
    Eq(Listening("CHAT_MSG_LOOT") + Listening("CHAT_MSG_COMBAT_XP_GAIN") + Listening("CHAT_MSG_MONSTER_EMOTE")
        + Listening("LOSS_OF_CONTROL_ADDED"), 0, "/fft off: none of them")
    SlashCmdList.FOREVERFLOATINGTEXT("on")
    Eq(Listening("CHAT_MSG_LOOT") + Listening("CHAT_MSG_COMBAT_XP_GAIN") + Listening("CHAT_MSG_MONSTER_EMOTE")
        + Listening("LOSS_OF_CONTROL_ADDED"), 4, "/fft on: all four again")
    -- and they still work after being turned on again
    At(1, function() SIM.Fire("CHAT_MSG_MONSTER_EMOTE", "%s goes into a frenzy!", "Mob") end)
    Run(2)
    Eq(#LogLines("emote of your target: Mob goes into a frenzy!"), 1, "an emote heard after /fft on")
end)

-- (1.31.46) names in other alphabets: a readable text with such letters is set with that
-- alphabet's stock file; every other text by the chosen file, exactly as before
Test("a text with another alphabet's letters is set with that alphabet's file, every other text as before", function()
    local function Text()
        local t = {calls = 0}
        function t:SetFont(font, size, outline)
            self.calls = self.calls + 1
            if font == "bad.ttf" then return false end
            self.set = {font, size, outline}
            return true
        end
        function t:SetFontObject() error("no text is set by a font object") end
        return t
    end
    local FRIZ, CYR = "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT___CYR.TTF"
    local RU, KO, ZH = "\208\152\208\188\209\143", "\236\157\180\235\166\132", "\229\144\141\229\173\151"
    local FILES = "korean Fonts\\2002.TTF, simplifiedchinese Fonts\\ARKai_T.ttf, traditionalchinese Fonts\\blei00d.TTF, "
        .. "russian Fonts\\FRIZQT___CYR.TTF"
    -- the game's font families are left alone, whatever the game offers
    CreateFontFamily = function() error("no font family is made") end
    NewGame()
    local FFT = G.FFT
    local function FileFor(font, sample)
        local t = Text()
        FFT.SetFont(t, font, 20, "OUTLINE", sample)
        return t.set and t.set[1], t
    end
    local file, a = FileFor(FRIZ, "+500 " .. RU)
    Eq(table.concat(a.set, " "), CYR .. " 20 OUTLINE", "Cyrillic: Friz Quadrata's Russian file, same size and outline")
    file, a = FileFor(FRIZ, "+500 Name")
    Eq(table.concat(a.set, " "), FRIZ .. " 20 OUTLINE", "Latin: the chosen file")
    Eq(a.calls, 1, "set once, as before")
    Eq(FileFor(FRIZ, {SIM.Secret(500), KO}), "Fonts\\2002.TTF", "Korean, in a formatted text's values beside a hidden amount")
    Eq(FileFor(FRIZ, ZH), "Fonts\\ARKai_T.ttf", "Chinese")
    Eq(FileFor("Fonts\\ARIALN.TTF", RU), "Fonts\\ARIALN.TTF", "Arial Narrow has its own Cyrillic")
    Eq(FileFor("Fonts\\MORPHEUS.TTF", RU), "Fonts\\MORPHEUS_CYR.TTF", "Morpheus has a Russian file")
    Eq(FileFor("Fonts\\SKURRI.TTF", RU), CYR, "Skurri has none: Friz Quadrata's")
    Eq(FileFor(FRIZ, SIM.Secret(RU)), FRIZ, "a hidden text can't be looked at: the chosen file")
    Eq(FileFor(FRIZ, {SIM.Secret(500), SIM.Secret(RU)}), FRIZ, "nor hidden values")
    Eq(FileFor(FRIZ, "caf\195\169 \226\128\166"), FRIZ, "accented Latin and punctuation: the chosen file")
    Eq(FileFor(FRIZ, nil), FRIZ, "no sample given: the chosen file")
    Eq(FileFor("bad.ttf", "+500 Name"), STANDARD_TEXT_FONT, "a file that can't be used: the game's standard font, as before")
    -- /fft status and /fft names say the files; /fft names shows a sample per alphabet
    SlashCmdList.FOREVERFLOATINGTEXT("status")
    Eq(Said("fonts for other alphabets: " .. FILES), 1, "status says the files")
    local shown = #Shown()
    SlashCmdList.FOREVERFLOATINGTEXT("names")
    Run(SIM.now + 3)
    local texts = {}
    for i = shown + 1, #Shown() do texts[#texts + 1] = Shown()[i].text end
    Eq(table.concat(texts, " | "), ("+500 %s | +500 %s | +500 %s"):format(RU, KO, ZH), "the samples")
    Eq(Said("fonts for other alphabets: " .. FILES), 2, "and the files again")
    Eq(#LogLines("fonts for other alphabets, with " .. FRIZ .. ": " .. FILES), 1, "logged once")
    -- a file the game can't use is left out: its letters keep the chosen font
    FFT.fonts.ok, FFT.fonts.files = {}, {} -- asked anew
    SIM.FontAnswer = function(name) if name == "Fonts\\2002.TTF" then return false end end
    local files = FFT.AlphabetFiles("Fonts\\ARIALN.TTF")
    Eq(files.korean, nil, "the Korean file can't be used: left out")
    Eq(files.russian, "Fonts\\ARIALN.TTF", "the others stay")
    Eq(FileFor("Fonts\\ARIALN.TTF", KO), "Fonts\\ARIALN.TTF", "a Korean name: the chosen file, as before")
    Eq(#LogLines("korean Fonts\\2002.TTF (the game can't use it)"), 1, "logged")
    CreateFontFamily = nil
end)

------------------------------------------------------------------------
-- (1.33.0) the author's 2026-12-26 battleground log
------------------------------------------------------------------------
local function InterruptedAt() -- the plates that said "Interrupted", in order
    local list = {}
    for _, s in ipairs(G.shown) do
        if s.text == "Interrupted" then
            for u, info in pairs(SIM.units) do if info.plate and info.plate == s.plate then list[#list + 1] = u end end
        end
    end
    return table.concat(list, " ")
end
local function ChannelStop(unit, by) SIM.Fire("UNIT_SPELLCAST_CHANNEL_STOP", unit, "Cast-3-channel", 15407, by) end
local function ShockLines() Line("SPELL_DAMAGE"); Hit("nameplate1", 8); Line("SPELL_INTERRUPT") end

Test("a channel you interrupt says \"Interrupted\"; one that ran out or another player cut doesn't", function()
    NewGame()
    At(1, function() Cast(8042); ShockLines(); ChannelStop("nameplate1", SIM.Secret("Player-1-0001")) end) -- 90967.370
    Run(2)
    Eq(InterruptedAt(), "nameplate1", "yours")
    At(3, function() ChannelStop("nameplate1", SIM.Secret("Player-1-0002")) end)
    Run(4)
    Eq(InterruptedAt(), "nameplate1", "another player's: no line of yours")
    At(5, function() Cast(8042); ShockLines(); ChannelStop("nameplate2", nil) end)
    Run(6)
    Eq(InterruptedAt(), "nameplate1", "it ran out as you interrupted something else")
    ForeverFloatingTextDB.showInterrupts = false
    At(7, function() Cast(8042); ShockLines(); ChannelStop("nameplate1", SIM.Secret("Player-1-0001")) end)
    Run(8)
    Eq(InterruptedAt(), "nameplate1", "off")
end)

Test("channels stopping in one moment: \"Interrupted\" on the one your cast was at, once; a cast you interrupted goes first", function()
    NewGame()
    At(1, function()
        ChannelStop("nameplate2", SIM.Secret("Player-1-0002"))
        Cast(8042); ShockLines(); ChannelStop("nameplate1", SIM.Secret("Player-1-0001"))
    end)
    Run(2)
    Eq(InterruptedAt(), "nameplate1", "your cast's mob")
    At(3, function()
        ChannelStop("nameplate1", SIM.Secret("Player-1-0002"))
        Line("SPELL_INTERRUPT"); SIM.Fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate2", "Cast-3-x", 133, SIM.Secret("Player-1-0001"))
    end)
    Run(4)
    Eq(InterruptedAt(), "nameplate1 nameplate2", "the cast's, not the channel's")
end)

Test("a hit all absorbed says \"Absorb\", yours and on you, its hidden 0 not drawn; a partly absorbed one its number", function()
    NewGame({db = {showMisses = true}})
    ABSORB = "Absorb"
    At(1, function() Cast(8042); Line("SPELL_MISSED", "ABSORB"); Hit("nameplate1", 8, "ABSORB", 0) end) -- 91216.845
    At(3, function() Hit("player", 1, "ABSORB", 0) end)
    Run(4)
    local texts = {}
    for _, s in ipairs(G.shown) do
        if s.key ~= "alerts" then texts[#texts + 1] = tostring(s.text) .. (#s.args > 0 and "(" .. tostring(s.args[1]) .. ")" or "") end
    end
    Eq(table.concat(texts, " | "), "Absorb | Absorb", "both, no 0")
    local before = #G.shown
    At(5, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8, "", 70) end)
    Run(6)
    Eq(#G.shown, before + 1, "the partly absorbed one's number")
    Ok(G.shown[before + 1].text ~= "Absorb", "not a word")
    ABSORB = nil
end)

Test("a DoT tick's line just after a swing isn't a Windfury proc: the real one's attacks and the swing are shown (92104.835)", function()
    NewGame({db = {swingAnims = Learned0327()}}); Shaman(true)
    SIM.FRAME = 1 / 150 -- the log's frames: the tick in one of its own
    At(1, function() Swing(2.77) end)
    At(1.013, function() Line("SPELL_PERIODIC_DAMAGE") end) -- on a player with no nameplate
    At(1.044, function() Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Line("SPELL_DAMAGE"); Hit() end) -- the totem's, and two
    At(1.262, function() Hit() end)
    At(1.536, function() Hit() end)
    At(1.898, function() Hit("nameplate1", 1, "CRITICAL") end)
    Run(3)
    Eq(#Decisions("show"), 4, "all four of yours")
    Eq(#Decisions("drop"), 0, "none dropped")
end)

Test("a weapon's Stun proc in a spell's frame doesn't cost the hit its icon", function()
    NewGame({db = {showStunProc = false}}); As("SHAMAN")
    SIM.spells[17364] = {name = "Stormstrike", harmful = true, icon = 1041}
    SIM.spells[23454] = {name = "Stun", harmful = true, icon = 1042}
    At(1, function() Cast(17364); Cast(23454, true); Line("SPELL_DAMAGE"); Hit() end)
    Run(2)
    Eq(ShownFmts(), "|T1041:0|t %s", "Stormstrike's icon")
end)

Test("an ended glow that names no spell isn't logged; one with a spell is", function()
    NewGame()
    SIM.Fire("SPELL_ACTIVATION_OVERLAY_HIDE", nil)
    Eq(#LogLines("overlay off"), 0, "no spell")
    SIM.Fire("SPELL_ACTIVATION_OVERLAY_HIDE", 8042)
    Eq(#LogLines("overlay off"), 1, "a spell")
end)

Test("\"BONK!\" over the enemy your weapon's proc stuns: once a proc, by its spell's ID, not when off", function()
    NewGame()
    SIM.spells[23454] = {name = "Stun", harmful = true}
    SIM.spells[20170] = {name = "Stun", harmful = true}
    local function Bonks()
        local list = {}
        for _, s in ipairs(G.shown) do
            if s.text == "BONK!" then
                for u, info in pairs(SIM.units) do if info.plate and info.plate == s.plate then list[#list + 1] = u end end
            end
        end
        return table.concat(list, " ")
    end
    At(1, function() Cast(23454, true); Swing(3.60) end) -- 94739.708
    At(1.46, function() Hit() end)
    Run(2)
    Eq(Bonks(), "nameplate1", "over your target")
    Eq(Count(Decisions("show"), "your swing"), 1, "the swing's own number too")
    At(3, function() Cast(20170, true) end)
    At(3.5, function() SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate2", "Cast-3-other", 23454) end)
    Run(4)
    Eq(Bonks(), "nameplate1", "another stun of yours, and another player's proc: none")
    At(5, function() SIM.target = "nameplate2"; SIM.Fire("PLAYER_TARGET_CHANGED"); Cast(23454, true) end)
    Run(6)
    Eq(Bonks(), "nameplate1 nameplate2", "over the new target")
    ForeverFloatingTextDB.showStunProc = false
    At(7, function() Cast(23454, true) end)
    Run(8)
    Eq(Bonks(), "nameplate1 nameplate2", "off")
end)

-- (1.33.0) sticky crits: each text drawn, with where it is and its size
local function Drawn()
    local list = {}
    local show = G.FFT.Show
    G.FFT.Show = function(...)
        local t = show(...)
        t.SetPoint = function(self, point, _, _, x, y) self.at = {point, x, y} end
        t.SetTextScale = function(self, scale) self.scaled = scale end
        list[#list + 1] = t
        return t
    end
    return list
end
local function Up(list) -- the crits still up: their plate, step and layer, oldest first
    local out = {}
    for _, t in ipairs(list) do
        if t:IsShown() and t.sticky then
            out[#out + 1] = ("%s:%d/%d"):format(t.plate == SIM.units.nameplate1.plate and "1" or "2", t.sticky, t.layer)
        end
    end
    return table.concat(out, " ")
end
local function StickyCrit(t, unit) At(t, function() Cast(8042); Line("SPELL_DAMAGE"); Hit(unit, 8, "CRITICAL") end) end

Test("a crit bursts in over its nameplate, settles and holds still for its own time, while a plain number rises and goes", function()
    NewGame()
    local list = Drawn()
    StickyCrit(1)
    Run(1.2)
    SIM.RunOnUpdate(0.1)
    local crit = list[1]
    Eq(crit.scaled, 1.55, "big at first")
    Ok(math.abs(crit.at[2]) <= 15, "where the other numbers start: across")
    Eq(crit.at[3], ForeverFloatingTextDB.offsetY, "and up")
    local x, y = crit.at[2], crit.at[3]
    At(1.5, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
    Run(2)
    SIM.RunOnUpdate(0.1)
    local plain = list[2]
    local low = plain.at[3]
    Eq(plain.at[1], "BOTTOM", "a plain number as before")
    SIM.RunOnUpdate(1.05)
    Ok(crit.at[2] == x and crit.at[3] == y, "the crit hasn't moved")
    Ok(plain.at[3] > low + 20, "the plain number rose")
    Eq(crit.scaled, 0.75, "settled")
    Eq(plain.scaled, nil, "a plain number keeps its size")
    Ok(crit:IsShown(), "1.25 s: the crit is up")
    SIM.RunOnUpdate(0.1)
    Ok(not plain:IsShown(), "1.25 s: the plain number is gone")
    Ok(crit:IsShown(), "1.35 s: the crit still up")
    SIM.RunOnUpdate(0.4)
    Ok(not crit:IsShown(), "1.75 s: gone")
end)

Test("sticky crits overlap at one place, each newer one over the others and a step up; each nameplate its own", function()
    NewGame()
    local list = Drawn()
    StickyCrit(1); StickyCrit(1.5); StickyCrit(2)
    Run(1.2)
    SIM.RunOnUpdate(0.5)
    Run(2.3)
    Eq(Up(list), "1:0/1 1:1/2 1:2/3", "all three up")
    SIM.RunOnUpdate(0.01)
    local a, b = list[1].at, list[2].at
    Ok(b[3] > a[3] and b[3] - a[3] < 0.75 * list[1].__font[2], "a step up, less than their height: they overlap")
    At(2.4, function() SIM.target = "nameplate2"; SIM.Fire("PLAYER_TARGET_CHANGED") end)
    StickyCrit(2.6, "nameplate2")
    Run(2.8)
    Eq(Up(list), "1:0/1 1:1/2 1:2/3 2:0/1", "another enemy's at its own place")
    SIM.RunOnUpdate(1.3) -- the first one's time is up, the others' isn't
    Eq(Up(list), "1:1/2 1:2/3 2:0/1", "gone only when its time is up")
    At(3, function() SIM.target = "nameplate1"; SIM.Fire("PLAYER_TARGET_CHANGED") end)
    list[1] = {IsShown = function() end} -- its text is used again
    StickyCrit(3.2)
    Run(3.5)
    Eq(Up(list), "1:1/2 1:2/3 2:0/1 1:0/4", "the next on the free step, over the others")
end)

Test("a number right after a sticky crit starts above it, a later one at the same place", function()
    NewGame()
    local db = ForeverFloatingTextDB
    local plate = SIM.units.nameplate1.plate
    local function Show(crit) return G.FFT:Show(plate, "1", {1, 1, 1}, crit) end
    Run(1)
    local crit = Show(true)
    Eq(crit.y0, db.offsetY, "the crit")
    Eq(Show(false).y0, db.offsetY + 0.9 * db.size, "a number right after it")
    Run(2)
    Eq(Show(false).y0, crit.y0, "a later one")
end)

Test("more crits than steps: the oldest one's step again; a used text is back on the plain numbers' layer", function()
    NewGame()
    local plate = SIM.units.nameplate1.plate
    local function Crit() return G.FFT:Show(plate, "1", {1, 1, 1}, true) end
    local t
    for i = 0, 3 do t = Crit(); Eq(t.sticky, i, "step") end
    t = Crit()
    Eq(t.sticky, 0, "a fifth on the oldest one's step")
    for _ = 1, 5 do t = Crit() end
    Eq(t.layer, 7, "no layer past the game's highest")
    SIM.RunOnUpdate(2)
    for _ = 1, 10 do Eq(G.FFT:Show(plate, "1", {1, 1, 1}).layer, 0, "a plain number's") end
end)

Test("a sticky crit shrinks evenly to three quarters, never under a plain number's size", function()
    NewGame()
    local db = ForeverFloatingTextDB
    db.critScale = 2
    Eq(G.FFT.StickyScale(0), 1.55, "the burst")
    Eq(G.FFT.StickyScale(0.12), 1.55, "held a moment")
    Ok(math.abs(G.FFT.StickyScale(0.26) - 1.15) < 0.001, "halfway")
    Eq(G.FFT.StickyScale(0.4), 0.75, "settled")
    db.critScale = 1.25
    Eq(G.FFT.StickyScale(1), 0.8, "a plain number's size")
    db.critScale = 1
    Eq(G.FFT.StickyScale(1), 1, "the same")
end)

Test("sticky crits: not a tick's, not when off", function()
    NewGame()
    local list = Drawn()
    SIM.spells[8050] = {name = "Flame Shock", harmful = true}
    At(0.1, function() Cast(8050); Line("SPELL_DAMAGE"); Hit("nameplate1", 4) end)
    for i = 1, 3 do At(0.1 + 3 * i, function() Line("SPELL_PERIODIC_DAMAGE"); Hit("nameplate1", 4, "CRITICAL") end) end
    Run(10)
    Eq(#list, 4, "the cast's hit and three crit ticks shown")
    ForeverFloatingTextDB.stickyCrits = false
    StickyCrit(15)
    Run(15.5)
    Eq(#list, 5, "all shown")
    for i, t in ipairs(list) do Ok(not t.sticky, "scrolls: " .. i) end
end)

local function HealCrit(unit) SIM.Fire("UNIT_COMBAT", unit, "HEAL", "CRITICAL", SIM.Secret(500), 8) end
-- a crit: bursts, holds still, is up after a plain number is gone, then goes
local function Sticks(t, what)
    Ok(t and t.sticky == 0 and t.layer == 1, what .. ": sticky, on the first step")
    SIM.RunOnUpdate(0.05)
    Eq(t.scaled, 1.55, what .. ": the burst")
    local x, y = t.at[2], t.at[3]
    SIM.RunOnUpdate(1.3)
    Ok(t:IsShown() and t.at[2] == x and t.at[3] == y, what .. ": held still")
    Eq(t.scaled, 0.75, what .. ": settled")
    SIM.RunOnUpdate(0.4)
    Ok(not t:IsShown(), what .. ": gone")
end

Test("sticky crits with no nameplate: in the scrolling area, and for a target that has none", function()
    NewGame({db = {damageWhere = "spot"}})
    local list = Drawn()
    StickyCrit(1)
    Run(1.2)
    Eq(#list, 1, "shown")
    Eq(list[1].plate, nil, "in the scrolling area")
    Sticks(list[1], "scrolling area")
    NewGame()
    list = Drawn()
    NoPlateTarget("mob")
    StickyCrit(1, "target")
    Run(1.2)
    Eq(#list, 1, "shown")
    Eq(list[1].plate, nil, "at the damage spot")
    Sticks(list[1], "no nameplate")
end)

Test("sticky crits of your heals: over a friend's nameplate and at the damage spot; a tick's scrolls", function()
    NewGame()
    TwoFriends()
    SIM.spells[331] = {name = "Healing Wave", helpful = true}
    local list = Drawn()
    At(1, function() CastOn(331, "Friend"); Line("SPELL_HEAL"); HealCrit("party1") end)
    Run(1.2)
    Eq(#list, 1, "shown")
    Eq(list[1].plate, nil, "at the damage spot")
    Sticks(list[1], "a heal")
    local real = G.FFT:Show(SIM.units.nameplate1.plate, nil, {1, 1, 1}, true, {fmt = "+%s", args = {SIM.Secret(5)}})
    Sticks(real, "over a nameplate")
    local n = #list
    At(5, function() Line("SPELL_PERIODIC_HEAL"); HealCrit("party1") end)
    Run(5.2)
    Eq(#list, n + 1, "the tick shown")
    Ok(not list[n + 1].sticky, "a tick scrolls")
end)

Test("sticky crits on you: damage and heals you take, at the incoming position; a heal's known tick scrolls", function()
    NewGame()
    local list = Drawn()
    At(1, function() SIM.Fire("UNIT_COMBAT", "player", "WOUND", "CRITICAL", SIM.Secret(300), 1) end)
    Run(1.2)
    Eq(#list, 1, "the hit shown")
    Sticks(list[1], "a hit on you")
    list[1] = nil
    At(4, function() Feed("HEAL_CRIT", SIM.Secret("Priest"), SIM.Secret(500)); HealCrit("player") end)
    Run(4.2)
    Eq(#list, 1, "the heal shown")
    Sticks(list[1], "a heal on you")
    list[1] = nil
    At(7, function() Feed("PERIODIC_HEAL_CRIT", SIM.Secret("Priest"), SIM.Secret(500)); HealCrit("player") end)
    Run(7.2)
    Eq(#list, 1, "the tick shown")
    Ok(not list[1].sticky, "a tick scrolls")
end)

Test("sticky crits at one spot overlap, your heal's over your hit's; the incoming position has its own steps", function()
    NewGame()
    local function Crit(key) return G.FFT:Show(nil, "1", {1, 1, 1}, true, {anchorX = 1, anchorY = 1, key = key}) end
    local a, b, c = Crit("damage"), Crit("damage"), Crit("incoming")
    Eq(("%d/%d %d/%d %d/%d"):format(a.sticky, a.layer, b.sticky, b.layer, c.sticky, c.layer), "0/1 1/2 0/1", "steps")
end)

Test("a sticky crit stays where it was when its nameplate goes, and /fft test shows them too", function()
    NewGame()
    local list = Drawn()
    StickyCrit(1)
    Run(1.2)
    local plate = SIM.units.nameplate1.plate
    plate.GetCenter = function() return 500 end
    plate.GetTop = function() return 300 end
    plate.GetEffectiveScale = function() return 1 end
    UIParent.GetEffectiveScale = function() return 1 end
    PlateGoes("nameplate1")
    SIM.RunOnUpdate(0.1)
    Ok(list[1]:IsShown() and list[1].plate == nil, "still up, no longer on the plate")
    Ok(math.abs(list[1].at[2] - 500) <= 15 and list[1].at[3] > 300, "where the plate was, with its up to 15 pixels aside")
    local before = #list
    At(3, function() SIM.target = "nameplate2"; SIM.Fire("PLAYER_TARGET_CHANGED"); G.FFT:Test() end)
    Run(6)
    local sticky = 0
    for i = before + 1, #list do if list[i].sticky and list[i].plate then sticky = sticky + 1 end end
    Eq(sticky, 2, "the two sample crits over the nameplate")
end)

------------------------------------------------------------------------
-- (1.33.1) Whose hits and heals: the review's issues
------------------------------------------------------------------------
do
    -- as Blizzard_CombatLog_QuickButton_OnClick does; temp: the right-click menu's, currentFilter as it was
    local function Pick(f, temp)
        local F = Blizzard_CombatLog_Filters
        if not temp then
            F.filters[#F.filters + 1] = f
            F.currentFilter = #F.filters
        end
        C_CombatLog.ApplyFilterSettings(f)
    end
    local function ToMe()
        return {name = "What happened to me?", settings = {lineColoring = true, lineColorPriority = 1},
            colors = {}, filters = {{destFlags = {[COMBATLOG_FILTER_MINE] = true}, eventList = {}}}}
    end
    Test("a Combat Log filter picked in a fight is noticed at once, and the addon's again when it's back", function()
        NewGame()
        local index = Blizzard_CombatLog_Filters.currentFilter
        local own = Blizzard_CombatLog_Filters.filters[index]
        At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
        At(2, function() Pick(ToMe()) end)
        local active
        At(3, function() active = G.FFT:ClogActive() end)
        At(4, function() Blizzard_CombatLog_Filters.currentFilter = index; Pick(own, true) end)
        At(5, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
        Run(6)
        Eq(active, false, "with the other filter")
        Ok(G.FFT:ClogActive(), "with the addon's again")
        Eq(#Decisions("show"), 2, "both Earth Shocks")
    end)
    Test("a temporary Combat Log filter that lets others' lines in is noticed too", function()
        NewGame()
        At(1, function() Pick({settings = {}, colors = {}, filters = {{}}, isTemp = true}, true) end)
        Run(2)
        Eq(G.FFT:ClogActive(), false, "everyone's actions")
    end)
    Test("a line of a color the addon's filter doesn't use stands for no hit, and doesn't count as yours", function()
        NewGame()
        At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
        for i = 1, 4 do -- casts that bring no line
            At(2 + i, function() SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-8042-x" .. i, 8042) end)
        end
        At(7, function() SIM.Fire("COMBAT_LOG_MESSAGE", "|Ky9|k", 0.75, 0.05, 0.05, 0); Hit("nameplate2", 8) end)
        Run(8)
        Eq(#Decisions("show"), 1, "only your Earth Shock")
        Eq(G.FFT:ClogActive(), false, "your last four casts brought none")
    end)

    -- Heals
    local function Rejuvenation() SIM.spells[774] = {name = "Rejuvenation", helpful = true, icon = 2003} end
    local function TwoHeals(lines, heals)
        NewGame()
        At(1, function()
            for _ = 1, lines do Line("SPELL_HEAL") end
            for i = 1, heals do HealOn("player", 15 * i) end
        end)
        Run(2)
        return ("yours %d, received %d"):format(#Shown("damage"), #Shown("incoming"))
    end
    Test("two heals of yours on you in one frame with no cast behind them (a leech on two mobs): both yours", function()
        Eq(TwoHeals(2, 2), "yours 2, received 0", "two lines")
        Eq(TwoHeals(1, 2), "yours 1, received 1", "one line, and someone else's")
        Eq(TwoHeals(2, 3), "yours 1, received 2", "two lines, three heals: can't tell")
    end)
    local function TickOn(buff)
        NewGame(); TwoFriends(); SIM.instance = true; Rejuvenation()
        SIM.spells[9910] = {name = "Thorns", helpful = true, icon = 2004}
        SIM.spells[959] = {name = "Healing Wave", helpful = true}
        At(1, function() CastOn(774, "Friend") end)
        At(8.5, function() CastOn(buff, "Other"); if buff == 959 then Line("SPELL_HEAL"); HealOn("party2", 300) end end)
        At(10, function() Line("SPELL_PERIODIC_HEAL"); HealOn("party2", 900); HealOn("party1", 80) end)
        Run(11)
        return ShownOn()
    end
    Test("a tick's line goes to the one your spell ticks on, not to one you just cast something else at", function()
        Eq(TickOn(9910), "Friend", "Thorns on another")
        Eq(TickOn(959), "Other Friend", "a heal at once on another: that heal, then the tick")
    end)
    local function NoLines(id, name, unlisted)
        NewGame(); TwoFriends(); SIM.spells[id] = {name = name, helpful = true}
        SIM.spells[959] = {name = "Healing Wave", helpful = true}
        SIM.clogOn = true
        for i = 1, 6 do
            At(i * 3, function()
                SIM.Fire("UNIT_SPELLCAST_SENT", "player", "Friend", "c" .. i, id)
                SIM.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c" .. i, id)
                if id == 331 then HealOn("party1", 500) end
            end)
        end
        Run(20)
        return G.FFT:ClogActive()
    end
    Test("a healer whose Combat Log lines stopped coming: matched without them, and told so once", function()
        Eq(NoLines(331, "Healing Wave"), false, "given up")
        Ok(#Shown("damage") > 0, "heals shown")
        local said = 0
        for _, l in ipairs(SIM.printed) do if l:find("brought no lines", 1, true) then said = said + 1 end end
        Eq(said, 1, "said once")
        Eq(NoLines(9910, "Thorns"), true, "a buff needn't bring a line")
    end)
    local function NoClog() NewGame(); TwoFriends(); ForeverFloatingTextDB.useCombatLog = false; G.FFT:ClogStart() end
    local function Amounts()
        local a = {}
        for _, s in ipairs(Shown("damage")) do a[#a + 1] = tostring(s.args[1]) end
        return table.concat(a, ",")
    end
    Test("without the Combat Log: Renew's cast claims no heal, its ticks are yours", function()
        NoClog()
        SIM.spells[6074] = {name = "Renew", helpful = true}; SIM.spells[10929] = {name = "Renew", helpful = true}
        At(1, function() CastOn(6074, "Friend") end)
        At(1.4, function() HealOn("party1", 900) end)
        At(4, function() HealOn("party1", 80) end)
        Run(6)
        Eq(Amounts(), "80", "only the tick")
    end)
    Test("without the Combat Log: a heal on someone else in your heal's moment isn't yours", function()
        NoClog()
        SIM.spells[959] = {name = "Healing Wave", helpful = true}
        At(1, function() CastOn(959, "Friend"); HealOn("party2", 900); HealOn("party1", 500) end)
        Run(2)
        Eq(Amounts(), "500", "on the one you cast at")
    end)
    -- a spell Spells.lua doesn't know, solo without the Combat Log: n casts, each with two ticks
    local function Learn(id, name, n)
        NoClog(); SIM.inGroup = false
        SIM.spells[id] = {name = name, helpful = true}
        for i = 0, n - 1 do
            At(1 + 20 * i, function() CastOn(id, "You") end)
            At(3 + 20 * i, function() HealOn("player", 14) end)
            At(5 + 20 * i, function() HealOn("player", 14) end)
        end
        Run(20 * n)
        local l = (ForeverFloatingTextCharDB.learnedHots or {})[name]
        return l and ("%.1f"):format(l.period)
    end
    Test("without the Combat Log: a heal's rhythm is learned from three casts, never one that only heals at once", function()
        Eq(Learn(99901, "Slow Bloom", 2), nil, "two casts")
        Eq(Learn(99901, "Slow Bloom", 3), "2.0", "three casts")
        Eq(Learn(959, "Healing Wave", 4), nil, "Healing Wave")
    end)
    Test("/fft heals lists the rhythms in use", function()
        NewGame(); SIM.inGroup = false; Rejuvenation()
        At(1, function() CastOn(774, "You") end)
        Run(2)
        local n = #SIM.printed
        SlashCmdList.FOREVERFLOATINGTEXT("heals")
        local said = table.concat(SIM.printed, "\n", n + 1)
        Ok(said:find("Rejuvenation: tick every 3.0s, up to 5 ticks", 1, true), said)
    end)

    -- What a setting leaves out is still matched
    for _, scope in ipairs({"mine", "target"}) do
        Test("Chain Lightning's second mob isn't a Windfury proc, with \"Show damage\" at " .. scope, function()
            NewGame({db = {scope = scope}}); Shaman(true)
            SIM.spells[421] = {name = "Chain Lightning", harmful = true}
            At(1, function() Swing() end)
            At(1.2, function() Cast(421)
                Line("SPELL_DAMAGE"); Hit("nameplate1", 8); Line("SPELL_DAMAGE"); Hit("nameplate2", 8) end)
            At(1.43, function() Hit() end)
            At(1.994, function() Hit() end)
            Run(4)
            Eq(WindfuryAlerts(), 0, "alerts")
            Eq(Count(Decisions("show"), "(your swing, "), 1, "your swing")
            Eq(Count(Decisions("show"), "[nameplate2 "), scope == "mine" and 1 or 0, "the second mob's")
            UnitClass = nil
        end)
    end
    Test("a dodged swing takes no groupmate's hit, with misses shown or not", function()
        for _, on in ipairs({true, false}) do
            NewGame({db = {showMisses = on}})
            At(0.5, function() SIM.clogOn = false end)
            At(1, function() SIM.Fire("PLAYER_SWING", 3.30, 0) end)
            At(1.46, function() Miss("nameplate1", "DODGE") end)
            At(1.50, function() Hit("nameplate1", 1) end)
            Run(3)
            local shown = Decisions("show")
            Eq(#shown, on and 1 or 0, "misses " .. tostring(on))
            Ok(not shown[1] or shown[1]:find("Dodge", 1, true), "only the dodge")
        end
    end)

    -- Learning a spell's school
    local function SoulFire(learned)
        NewGame({learned = learned}); SIM.spells[6353] = {name = "Soul Fire", harmful = true}
        At(0.5, function() SIM.clogOn = false end)
        At(1, function() Cast(6353); Hit("nameplate1", 1) end)
        At(3, function() SIM.clogOn = true; SIM.inGroup = false end)
        for i = 0, 3 do
            At(5 + 10 * i, function() Cast(6353) end)
            At(5.9 + 10 * i, function() Line("SPELL_DAMAGE") end)
            At(5.95 + 10 * i, function() Hit("nameplate1", 4) end)
        end
        Run(40)
        return Count(Decisions("show"), "5.950"), ForeverFloatingTextCharDB.spellSchools["Soul Fire"]
    end
    Test("one groupmate's hit doesn't teach a spell's school, and a wrong one learned before is corrected", function()
        local n, school = SoulFire()
        Eq(school, 4, "learned from its own hits")
        Eq(n, 4, "all four shown")
        n, school = SoulFire({spellSchools = {["Soul Fire"] = 1}})
        Eq(school, 4, "saved as physical before")
        Eq(n, 4, "all four shown then too")
    end)
    Test("/fft forget clears the votes too", function()
        NewGame(); SIM.spells[6353] = {name = "Soul Fire", harmful = true}
        local c = function() return {name = "Soul Fire", spell = 6353} end
        G.FFT.VoteSchool(c(), 1, "test"); G.FFT.VoteSchool(c(), 1, "test")
        SlashCmdList.FOREVERFLOATINGTEXT("forget")
        G.FFT.VoteSchool(c(), 1, "test")
        Eq((ForeverFloatingTextCharDB.spellSchools or {})["Soul Fire"], nil, "one vote since")
        G.FFT.VoteSchool(c(), 1, "test"); G.FFT.VoteSchool(c(), 1, "test")
        Eq((ForeverFloatingTextCharDB.spellSchools or {})["Soul Fire"], 1, "three")
    end)

    -- A shield spike
    local function Rogue(class, shield, attacked)
        NewGame(); As(class)
        SIM.spells[24239] = {name = "Hammer of Wrath", harmful = true, icon = 1040}
        SIM.spells[9784] = {name = "Iron Shield Spike", icon = 1041}
        function GetInventoryItemID(_, slot) return slot == 17 and 7777 or nil end
        C_Item = {GetItemInventoryTypeByID = function(id) return id == 7777 and shield and 14 or 23 end}
        if attacked then At(0.5, function() SIM.Fire("UNIT_COMBAT", "player", "WOUND", "", SIM.Secret(9), 1) end) end
        At(1, function() Cast(24239) end)
        At(1.3, function() Line("SPELL_DAMAGE"); Hit("nameplate2", 1) end)
        At(1.7, function() Hit("nameplate1", 2) end)
        Run(3)
        UnitClass, C_Item, GetInventoryItemID = nil, nil, nil
        return Count(Decisions("show"), "[nameplate2 ")
    end
    Test("a stranger's physical hit after your holy line: a shield's spike only with a shield, as you're attacked", function()
        Eq(Rogue("MAGE", true, true), 0, "a mage")
        Eq(Rogue("PALADIN", false, true), 0, "a paladin with no shield")
        Eq(Rogue("PALADIN", true, false), 0, "a paladin no one attacks")
        Eq(Rogue("PALADIN", true, true), 1, "a paladin with a shield, attacked: may be the spike")
    end)

    -- A nameplate's frame given to another mob
    Test("a number up in a dungeon doesn't go on over the next mob on its nameplate", function()
        NewGame(); SIM.securePositions = true
        local plate = SIM.units.nameplate1.plate
        local shown = Drawn()
        At(1, function() Cast(8042); Line("SPELL_DAMAGE"); Hit("nameplate1", 8) end)
        At(1.2, function()
            Eq(shown[1].plate, plate, "over its mob")
            SIM.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1"); SIM.units.nameplate1 = nil
            SIM.units.nameplate3 = {guid = "Creature-0-1-1-1-3-MOB", name = "Next", enemy = true, plate = plate}
            SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
        end)
        Run(1.3)
        SIM.securePositions = nil
        Eq(shown[1].plate, nil, "no longer over the frame")
        local x, y = G.FFT:SpotAnchor("damage")
        Eq(("%s %s"):format(shown[1].anchorX, shown[1].anchorY), ("%s %s"):format(x, y), "at the damage position")
    end)
    local function Reuse(same, back)
        NewGame()
        At(1, function() Swing() end)
        At(1.1, function() SIM.target = "nameplate2"; SIM.Fire("PLAYER_TARGET_CHANGED") end)
        At(1.2, function()
            local old = SIM.units.nameplate1
            SIM.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1"); SIM.units.nameplate1 = nil
            SIM.AddUnit("nameplate3", {guid = back and old.guid or "Creature-0-1-1-1-3-MOB", name = "Next", enemy = true})
            if same then SIM.units.nameplate3.plate = old.plate end
            SIM.Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
        end)
        At(1.46, function() Hit("nameplate3") end)
        Run(3)
        return #Decisions("show")
    end
    Test("your swing at a mob isn't at the next one on its nameplate", function()
        Eq(Reuse(false), 0, "another nameplate")
        Eq(Reuse(true), 0, "the same one, a stranger's hit")
        Eq(Reuse(true, true), 1, "the same mob back on it: yours")
    end)

    Test("two casts cut short in one moment: \"Interrupted\" over the mob you cast at", function()
        NewGame()
        At(1, function() SIM.Fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate2", "x", 133) end)
        At(1.03, function() Cast(8042); ShockLines(); SIM.Fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "y", 133) end)
        Run(2)
        Eq(tostring(InterruptedAt()), "nameplate1", "yours")
    end)
end

------------------------------------------------------------------------
-- (1.33.1) The hide list, notices, and what goes on after /fft off: the review's issues
------------------------------------------------------------------------
do
    local function Slash(text) SlashCmdList.FOREVERFLOATINGTEXT(text) end
    local function Gain(name, id, extra)
        Feed("SPELL_AURA_START", SIM.Secret(name))
        extra = extra or {}
        extra.duration = extra.duration or 600
        SIM.Fire("UNIT_AURA", "player", {addedAuras = {TotemAura(name, id, extra)}})
    end

    Test("/fft hide leaves out the feed's buffs too, coming and going; the others still show", function()
        NewGame()
        ForeverFloatingTextDB.showAuraFades = true
        Slash("hide lightning shield")
        At(1, function() Gain("Lightning Shield", 600) end)
        At(2, function() Gain("Water Shield", 601) end)
        At(3, function() -- both in one moment
            Gain("Fortitude", 602, {isFromPlayerOrPlayerPet = false, sourceUnit = "party1"})
            Gain("Lightning Shield", 603)
        end)
        At(4, function()
            SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {603}})
            Feed("SPELL_AURA_END", SIM.Secret("Lightning Shield"))
        end)
        At(5, function()
            Feed("SPELL_AURA_END", SIM.Secret("Water Shield"))
            SIM.Fire("UNIT_AURA", "player", {removedAuraInstanceIDs = {601}})
        end)
        Run(6)
        Eq(table.concat(AuraTexts(), " | "), "<Water Shield> | <Fortitude> | <Water Shield> fades", "buffs")
    end)

    Test("a hidden buff's name in a fight can't be read: it shows, at once", function()
        NewGame()
        Slash("hide Lightning Shield")
        C_Secrets = {ShouldAurasBeSecret = function() return true end}
        local soon
        At(1, function() Feed("SPELL_AURA_START", SIM.Secret("Lightning Shield")); HiddenAdd(); soon = #AuraTexts() end)
        Run(2)
        C_Secrets = nil
        Eq(soon, 1, "shown without a wait")
        Eq(#AuraTexts(), 1, "once")
    end)

    Test("a cooldown over 15 minutes is told at its end, looked at twice a second", function()
        NewGame()
        SIM.spells[8177] = {name = "Grounding Totem"}
        local n = 0
        At(1, function() Cast(8177); G.SetCooldown(true, false) end)
        At(2, function()
            local real = C_Spell.GetSpellCooldown
            C_Spell.GetSpellCooldown = function(...) n = n + 1; return real(...) end
        end)
        At(1201, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
        Run(1203)
        Eq(AlertTexts(), "Grounding Totem ready!", "20 minutes")
        Ok(n < 3500, n .. " looks")
    end)

    Test("a cooldown that ends under the next cast's global one is told when that is over", function()
        NewGame()
        SIM.spells[8050] = {name = "Flame Shock", harmful = true}
        SIM.spells[403] = {name = "Lightning Bolt", harmful = true}
        At(1, function() Cast(8050); G.SetCooldown(true, false) end)
        At(5.6, function() Cast(403); G.SetCooldown(true, true); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
        At(7.1, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
        Run(9)
        Eq(AlertTexts(), "Flame Shock ready!", "6 s, the shortest told being 5")
    end)

    Test("cast after cast, a cooldown is told at most a global one late", function()
        NewGame()
        SIM.spells[8050] = {name = "Flame Shock", harmful = true}
        At(1, function() Cast(8050); G.SetCooldown(true, false) end)
        At(9, function() G.SetCooldown(true, true) end) -- and never free of one again
        Run(12)
        local at
        for _, s in ipairs(Shown("alerts")) do if s.text and s.text:find("ready!") then at = s.t end end
        Ok(at and at >= 10.4 and at <= 10.8, "told at " .. tostring(at))
    end)

    local function Potion(fn)
        C_Container = {UseContainerItem = function() end, GetContainerItemID = function() return 118 end,
            GetItemCooldown = function() return 1, 120, 1 end}
        NewGame()
        C_Item = {GetItemNameByID = function() return "Potion" end, GetItemIconByID = function() end}
        for i = 1, 7 do At(1 + i, function() C_Container.UseContainerItem(0, 1) end) end
        if fn then At(60, fn) end
        Run(125)
        local got, drawn = AlertTexts(), ""
        for _, f in ipairs(SIM.frames) do
            if type(f.__text) == "string" and f.__text:find("Potion") then drawn = f.__text end
        end
        C_Container, C_Item = nil, nil
        return got, drawn
    end
    Test("an item pressed again while on cooldown is told ready once, and not with the addon off", function()
        local got, drawn = Potion()
        Eq(got, "Potion ready!", "told")
        Eq(drawn, "Potion ready!", "drawn")
        Eq(Potion(function() Slash("off") end), "", "off meanwhile")
        Eq(Potion(function() ForeverFloatingTextDB.showCooldowns = false end), "", "its option off meanwhile")
    end)

    Test("/fft off in a fight brings the game's numbers back at once", function()
        NewGame({cvars = OWN})
        SIM.inCombat = true
        Slash("off")
        for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k) end
    end)

    Test("a setting the game doesn't take in a fight is set after it, the player's own kept", function()
        NewGame({cvars = OWN})
        local real = C_CVar.SetCVar
        C_CVar.SetCVar = function() if not SIM.inCombat then return end error("blocked") end
        SIM.inCombat = true
        Slash("off")
        Eq(SIM.cvars.floatingCombatTextCombatDamage_v2, "0", "not taken")
        SIM.inCombat, C_CVar.SetCVar = false, real
        SIM.Fire("PLAYER_REGEN_ENABLED")
        for k, v in pairs(OWN) do Eq(SIM.cvars[k], v, k) end
    end)

    Test("/fft off, or its option off, ends what stays on screen", function()
        local function Up(turnOff)
            NewGame()
            local state = {}
            Warrior(state)
            At(1, function() state.Overpower = {true}; Usable() end)
            At(2, function() state.Overpower = {false}; Usable() end)
            At(3, function() state.Overpower = {true}; Usable() end)
            At(4, function() if turnOff then turnOff() end end)
            Run(5)
            return ProcsUp()
        end
        Eq(Up(), "spell:Overpower", "on")
        Eq(Up(function() Slash("off") end), "", "/fft off")
        Eq(Up(function() ForeverFloatingTextDB.showReactives = false; G.FFT:Listen() end), "", "its option")
    end)

    Test("with the addon off nothing is read for Clearcasting or Stormstrike, and on again both work", function()
        NewGame()
        Shaman()
        SIM.spells[16246] = {name = "Clearcasting"}
        Slash("off")
        local costs, cooldowns = 0, 0
        C_Spell.GetSpellPowerCost = function() costs = costs + 1; return {{type = 0, name = "MANA", cost = 105}} end
        local real = C_Spell.GetSpellCooldown
        C_Spell.GetSpellCooldown = function(...) cooldowns = cooldowns + 1; return real(...) end
        At(1, function() Cast(8042); Cast(17364); G.SetCooldown(true, false) end)
        for i = 1, 10 do At(2 + i * 0.1, HiddenAdd) end
        At(7, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
        Run(12)
        Eq(costs, 0, "mana costs read while off")
        Eq(cooldowns, 0, "cooldowns read while off")
        At(13, function() Slash("on"); Cast(17364); G.SetCooldown(true) end)
        At(16, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
        Run(17)
        Eq(ProcsUp(), "stormstrike", "on again, reset")
    end)

    Test("the Combat Log's messages are turned on only with the addon on", function()
        NewGame({ownFilter = false, db = {enabled = false}})
        SIM.clogOn = false
        SIM.Fire("PLAYER_LOGIN")
        Run(6)
        Eq(SIM.clogOn, false, "off")
        Slash("on")
        Eq(SIM.clogOn, true, "turned on with it")
    end)

    Test("two crowd controls: the one that ended early goes, one the game doesn't show never comes", function()
        NewGame({db = {ccOff2 = true, showCrowdControl = true}})
        local list = {{spellID = 118, displayText = "Polymorphed", locType = "CONFUSE", timeRemaining = 10, displayType = 2},
            {spellID = 339, displayText = "Rooted", locType = "ROOT", timeRemaining = 10, displayType = 2},
            {spellID = 7, displayText = "Quiet", locType = "NONE", timeRemaining = 10, displayType = 0}}
        C_LossOfControl = {GetActiveLossOfControlDataByUnit = function(_, i) return list[i] end,
            GetActiveLossOfControlDataCountByUnit = function() return #list end}
        At(1, function() for i = 1, 3 do SIM.Fire("LOSS_OF_CONTROL_ADDED", "player", i) end end)
        local both, hidden
        At(1.5, function() both = #G.procs; SIM.Fire("LOSS_OF_CONTROL_UPDATE", "player") end)
        At(2, function()
            table.remove(list, 1)
            list[1].spellID, list[1].displayText = SIM.Secret(339), SIM.Secret("Rooted")
            SIM.Fire("LOSS_OF_CONTROL_UPDATE", "player")
            hidden = ProcsUp()
        end)
        At(3, function() list[1].spellID = 339; SIM.Fire("LOSS_OF_CONTROL_UPDATE", "player") end)
        Run(4)
        local up = ProcsUp()
        C_LossOfControl = nil
        Eq(both, 2, "shown")
        Ok(hidden:find("cc:118", 1, true) and hidden:find("cc:339", 1, true), "none ended while hidden: " .. hidden)
        Eq(up, "cc:339", "only the root is left")
    end)

    Test("Stormstrike's reset on a client that isn't English", function()
        NewGame()
        Shaman()
        SIM.spells[17364] = {name = "Sturmschlag", harmful = true}
        At(1, function() Cast(17364); G.SetCooldown(true) end)
        At(4.5, function() G.SetCooldown(false); SIM.Fire("SPELL_UPDATE_COOLDOWN") end)
        Run(5)
        Eq(ProcsUp(), "stormstrike", "reset shown")
        Ok(G.procs[1].text:find("Sturmschlag!", 1, true), "by its own name")
        At(5.5, function() Cast(17364) end)
        Run(7)
        Eq(ProcsUp(), "", "gone with the next cast")
    end)

    Test("your totem's resisted bolt doesn't make the mob someone else's too", function()
        NewGame()
        SIM.inGroup = false
        At(1, function() Swing(2.95) end)
        At(1.27, function() Line("SPELL_MISSED", "RESIST") end)
        At(1.30, function() SIM.Fire("UNIT_COMBAT", "nameplate1", "RESIST", "", SIM.Secret(0), 4) end)
        At(3.95, function() Swing(2.95) end)
        At(5.45, function() Hit("nameplate1", 1) end) -- late: only as nobody else is on this mob
        Run(7)
        Eq(#Decisions("drop"), 0, "nothing dropped")
        Eq(#Decisions("show"), 1, "the swing")
    end)

    Test("Shank's combo point isn't energy", function()
        NewGame()
        ENERGY, COMBO_POINTS = "Energy", "Combo Points"
        function UnitPowerType() return 3, "ENERGY" end
        SIM.spells[1329283] = {name = "Shank", harmful = true}
        At(1, function() Feed("ENERGIZE", SIM.Secret(1), SIM.Secret("COMBO_POINTS")); Cast(1329283) end)
        Run(2)
        local n = #PowerShown()
        ENERGY, COMBO_POINTS = nil, nil
        Eq(n, 0, "gains shown")
    end)
end

------------------------------------------------------------------------
-- Run them
------------------------------------------------------------------------
-- `lua5.3 sim/tests.lua <text>` (or lua5.1): only the tests whose name holds the text, with the addon's log
-- printed when one fails
local ONLY = arg and arg[1]
local failed = 0
local ran = 0
for _, t in ipairs(tests) do
  if not ONLY or t.name:find(ONLY, 1, true) then
    ran = ran + 1
    local ok, err = xpcall(t.fn, debug.traceback)
    if ok and SIM and #SIM.errors > 0 then ok, err = false, "a Lua error in the game: " .. SIM.errors[1] end
    if ok then
        PRINT("ok    " .. t.name)
    else
        failed = failed + 1
        PRINT("FAIL  " .. t.name .. "\n      " .. tostring(err):gsub("\n", "\n      "))
        if ONLY and ForeverFloatingTextLog then
            for _, l in ipairs(ForeverFloatingTextLog.lines) do PRINT("      | " .. l) end
        end
    end
  end
end
PRINT(("%d tests, %d failed"):format(ran, failed))
if failed > 0 and os and os.exit then os.exit(1) end
return failed
