-- Forever Floating Text: what the game's spells do (1.31.70), so nothing about them has to be learned from
-- your own casts first. Before, a spell's school took 3 casts and its ticks' period 2 or 3 to learn,
-- and until then its numbers had no icon and could leave another spell's without one.
-- The game has no API for a spell's school or how often it ticks. These come from the game's own
-- combat log files beside the author's recordings (2026-11-08 to 2026-12-12, players of all nine
-- classes in them): a spell is listed with 3 events or more, all of one school, and a period when 7
-- of 10 of its ticks came that far apart. Made by a script from those files, not by hand.
-- By the id of one rank: its name is asked of the game, so every rank and language is covered. A
-- spell not listed is learned as before.
local _, ns = ...
local FFT = ns.FFT

-- id = {school (a mask: 1 physical, 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane),
--       seconds between ticks, ticks at most, seconds its ticks can start late: Serpent Sting's count from
--       the arrow's landing, 0.3-1.1 s after the cast (1.31.71); the others' from the cast}
-- Not a wand's Shoot (1.31.71): the files call it physical, its damage is the wand's own school.
local FACTS = {
    [20900] = {1}, -- Aimed Shot
    [11268] = {1}, -- Ambush
    [1265634] = {64}, -- Ancient Power
    [1239696] = {64}, -- Arcane Blast
    [1449] = {64}, -- Arcane Explosion
    [8418] = {64}, -- Arcane Missiles
    [3044] = {64}, -- Arcane Shot
    [1326079] = {64}, -- Arcane Wrath
    [75] = {1}, -- Auto Shot
    [11281] = {1}, -- Backstab
    [6217] = {32, 2, 12}, -- Bane of Agony
    [1306816] = {1, 2, 7}, -- Bigger Rock to the Face
    [1230700] = {1}, -- Blade Flurry
    [13020] = {4}, -- Blast Wave
    [1279949] = {16}, -- Blizzard
    [1299943] = {1}, -- Blood Siphon
    [23894] = {1}, -- Bloodthirst
    [17148] = {1}, -- Brain Hacker
    [10605] = {8}, -- Chain Lightning
    [5201] = {1}, -- Claw
    [845] = {1}, -- Cleave
    [1300240] = {8, 2, 9}, -- Cloud of Chained Essence
    [8492] = {16}, -- Cone of Cold
    [18931] = {4}, -- Conflagrate
    [6223] = {32, 3, 6}, -- Corruption
    [17496] = {1}, -- Crest of Retribution
    [1292675] = {32}, -- Cursed Murloc Eye
    [11354] = {8, 3, 3}, -- Deadly Poison IV
    [6789] = {32}, -- Death Coil
    [1325758] = {1}, -- Death Mark
    [412613] = {1}, -- Deep Wound
    [23063] = {4}, -- Dense Dynamite
    [19277] = {32, 3, 8}, -- Devouring Plague
    [709] = {32, 1, 5}, -- Drain Life
    [8289] = {32}, -- Drain Soul
    [8042] = {8}, -- Earth Shock
    [1293675] = {2}, -- Enraged Light
    [9853] = {8, 3, 9}, -- Entangling Roots
    [2098] = {1}, -- Eviscerate
    [20647] = {1}, -- Execute
    [10313] = {2}, -- Exorcism
    [13812] = {4, 2, 10}, -- Explosive Trap
    [25997] = {2}, -- Eye for an Eye
    [1295065] = {1}, -- Fatal Bite
    [16549] = {1}, -- Fatal Wound
    [22568] = {1}, -- Ferocious Bite
    [13897] = {4}, -- Fiery Weapon
    [8412] = {4}, -- Fire Blast
    [408426] = {4}, -- Fire Nova
    [11351] = {4}, -- Fire Shield
    [10150] = {4}, -- Fireball
    [27655] = {4}, -- Flame Lash
    [8053] = {4, 3, 6}, -- Flame Shock
    [8423] = {4}, -- Flamestrike
    [10444] = {4}, -- Flametongue Attack
    [29639] = {4}, -- Flaming Cannonball
    [1302247] = {64}, -- Force Imbued
    [18398] = {16}, -- Frost Blast
    [122] = {16}, -- Frost Nova
    [8056] = {16}, -- Frost Shock
    [116] = {16}, -- Frostbolt
    [16352] = {16}, -- Frostbrand Attack
    [401502] = {20}, -- Frostfire Bolt
    [8633] = {1, 3, 8}, -- Garrote
    [14278] = {1}, -- Ghostly Strike
    [13279] = {1}, -- Gnomish Death Ray
    [13241] = {4}, -- Goblin Sapper Charge
    [11286] = {1}, -- Gouge
    [1315996] = {8}, -- Grounded Electroshock
    [24239] = {2}, -- Hammer of Wrath
    [1715] = {1}, -- Hamstring
    [3700] = {32, 1, 10}, -- Health Funnel
    [4062] = {4}, -- Heavy Dynamite
    [16511] = {1}, -- Hemorrhage
    [78] = {1}, -- Heroic Strike
    [12543] = {4}, -- Hi-Explosive Bomb
    [15261] = {2, 2, 5}, -- Holy Fire
    [27801] = {2}, -- Holy Nova
    [20927] = {2}, -- Holy Shield
    [25902] = {2}, -- Holy Shock
    [678] = {2}, -- Holy Strike
    [10318] = {2}, -- Holy Wrath
    [1278759] = {8}, -- Hurricane
    [400640] = {16}, -- Ice Lance
    [1298414] = {16}, -- Iceblade Hacker
    [412545] = {4}, -- Ignite
    [2941] = {4, 3, 5}, -- Immolate
    [14298] = {4, 3, 5}, -- Immolation Trap
    [24977] = {8, 2, 7}, -- Insect Swarm
    [8685] = {8}, -- Instant Poison II
    [8689] = {8}, -- Instant Poison III
    [11335] = {8}, -- Instant Poison IV
    [11336] = {8}, -- Instant Poison V
    [11337] = {8}, -- Instant Poison VI
    [20253] = {1}, -- Intercept Stun
    [4068] = {4}, -- Iron Grenade
    [9784] = {1}, -- Iron Shield Spike
    [20963] = {2}, -- Judgement of Command
    [20271] = {2}, -- Judgement
    [20412] = {2}, -- Judgement of Fury
    [20283] = {2}, -- Judgement of Righteousness
    [1766] = {1}, -- Kick
    [414647] = {1, 3, 6}, -- Lacerate
    [403] = {8}, -- Lightning Bolt
    [26363] = {8}, -- Lightning Shield
    [6807] = {1}, -- Maul
    [8106] = {32}, -- Mind Blast
    [17312] = {32, 1, 3}, -- Mind Flay
    [9782] = {1}, -- Mithril Shield Spike
    [694] = {1}, -- Mocking Blow
    [14269] = {1}, -- Mongoose Bite
    [8921] = {64, 3, 4}, -- Moonfire
    [12294] = {1}, -- Mortal Strike
    [2643] = {1}, -- Multi-Shot
    [1241586] = {1}, -- Mutilate
    [16528] = {8, 1, 10}, -- Numbing Pain
    [7887] = {1}, -- Overpower
    [8313] = {8, 3, 3}, -- Poison
    [11790] = {8, 3, 4}, -- Poison Cloud
    [9824] = {1, 3, 6}, -- Pounce Bleed
    [1238069] = {1}, -- Primal Bite
    [6552] = {1}, -- Pummel
    [12526] = {4, 3, 4}, -- Pyroblast
    [1282385] = {4}, -- Rain of Fire
    [1823] = {1, 3, 3}, -- Rake
    [2973] = {1}, -- Raptor Strike
    [6785] = {1}, -- Ravage
    [772] = {1, 3, 7}, -- Rend
    [20240] = {1}, -- Retaliation
    [7379] = {1}, -- Revenge
    [9493] = {1, 2, 6}, -- Rip
    [14251] = {1}, -- Riposte
    [11273] = {1, 2, 9}, -- Rupture
    [1293539] = {2}, -- Scarlet Retribution
    [19503] = {1}, -- Scatter Shot
    [8446] = {4}, -- Scorch
    [20424] = {2}, -- Seal of Command
    [20415] = {2}, -- Seal of Fury
    [25713] = {2}, -- Seal of Righteousness
    [17921] = {4}, -- Searing Pain
    [17196] = {8, 2, 5}, -- Seeping Willow
    [1978] = {8, 3, 5, 1.1}, -- Serpent Sting
    [1106] = {32}, -- Shadow Bolt
    [1309633] = {32}, -- Shadow Word: Death
    [589] = {32, 3, 8}, -- Shadow Word: Pain
    [29640] = {32}, -- Shadowbolt
    [28382] = {32}, -- Shadowguard
    [1329283] = {1}, -- Shank
    [72] = {1}, -- Shield Bash
    [23922] = {1}, -- Shield Slam
    [1308777] = {1}, -- Shield Spike
    [7919] = {1}, -- Shoot Crossbow
    [7918] = {1}, -- Shoot Gun
    [9830] = {1}, -- Shred
    [1291099] = {8}, -- Sigmoid Revenge
    [1757] = {1}, -- Sinister Strike
    [18265] = {32, 3, 10}, -- Siphon Life
    [8820] = {1}, -- Slam
    [1300783] = {1}, -- Slaughter
    [17283] = {4}, -- Smokey's Lighter
    [1310785] = {1}, -- Sniper Shot
    [12419] = {4}, -- Solid Dynamite
    [1310222] = {1}, -- Spearing Strike
    [1293714] = {1}, -- Spellsever
    [1292039] = {1}, -- Spikes
    [9875] = {64}, -- Starfire
    [17364] = {1}, -- Stormstrike
    [17291] = {2}, -- Stratholme Holy Water
    [1317257] = {1}, -- Strider Kick
    [1293241] = {1}, -- Summon Hawk
    [12723] = {1}, -- Sweeping Strikes
    [769] = {1}, -- Swipe
    [16624] = {1}, -- Thorium Shield Spike
    [1293333] = {8}, -- Thorncurse
    [2764] = {1}, -- Throw
    [6343] = {1}, -- Thunder Clap
    [1320269] = {1}, -- Toofbreak
    [2943] = {32}, -- Touch of Weakness
    [1260198] = {32}, -- Touch of the Grave
    [402927] = {1}, -- Victory Rush
    [1279715] = {64}, -- Volley
    [1680] = {1}, -- Whirlwind
    [8516] = {1}, -- Windfury Totem
    [439440] = {1}, -- Windfury Weapon
    [2974] = {1}, -- Wing Clip
    [17407] = {1, 1, 10}, -- Wound
    [1316697] = {32, 1, 6}, -- Wrack
    [5176] = {8}, -- Wrath
}
-- Spells that only heal: id = seconds between their ticks (for Heals.lua's icons)
local HEALS = {
    [16488] = 2, -- Blood Craze
    [363881] = 1, -- CHUG! CHUG! CHUG! CHUG!
    [20578] = 2, -- Cannibalize
    [746] = 1, -- First Aid
    [3111] = 1, -- Mend Pet
    [1260270] = 1, -- Rapid Regeneration
    [8936] = 3, -- Regrowth
    [774] = 3, -- Rejuvenation
    [6074] = 3, -- Renew
    [408521] = 3, -- Riptide
    [1261483] = 2, -- Thrill of Adventure
    [408120] = 1, -- Wild Growth
}
-- Totems that pulse: {school, seconds between pulses, counted from the cast}. All 5239 hits of Magma
-- Totem in those files came so.
local PULSES = {
    [10581] = {4, 2}, -- Magma Totem
    [1280345] = {2, 1}, -- Consecration (1.31.71): 7208 hits, on every second from the cast
}
-- Attacks of totems and pets, by the attack's own id (Searing Totem's are called "Attack"): school.
-- Not a pet's Claw and Bite: known from the start, they took the icon of 9 of the hunter's Multi-Shots
-- and extra attacks in Alterac Valley (2026-12-08)
local MINIONS = {
    [3606] = 4, [6351] = 4, [6352] = 4, [10435] = 4, [10436] = 4, -- Searing Totem
    [7800] = 4, [11762] = 4, [7816] = 32, [11780] = 32,           -- Firebolt, Lash of Pain
}
local SEARING_TOTEM, SEARING_ATTACK = 3599, 3606
-- Traps of FACTS: their hits come when a mob walks in, and go on from there
local TRAPS = {13812, 14298} -- Explosive Trap, Immolation Trap
-- Cast there and never a damage event: no number is theirs, only a miss. 10 casts or more each, but Fear, Hex of
-- Weakness, Mind Soothe, Pick Pocket, Premeditation and Sap 4 to 8 (added with Purge, 67 casts, 1.32.0)
local NO_DAMAGE = {
    [8983] = true, -- Bash
    [2094] = true, -- Blind
    [1161] = true, -- Challenging Shout
    [11578] = true, -- Charge
    [1833] = true, -- Cheap Shot
    [12809] = true, -- Concussion Blow
    [5116] = true, -- Concussive Shot
    [2139] = true, -- Counterspell
    [18223] = true, -- Curse of Exhaustion
    [1311677] = true, -- Curse of the Elements
    [9898] = true, -- Demoralizing Roar
    [11556] = true, -- Demoralizing Shout
    [676] = true, -- Disarm
    [14273] = true, -- Disengage
    [1725] = true, -- Distract
    [11198] = true, -- Expose Armor
    [9907] = true, -- Faerie Fire
    [6213] = true, -- Fear
    [16979] = true, -- Feral Charge (Bear)
    [414924] = true, -- Feral Charge (Cat)
    [6795] = true, -- Growl
    [10308] = true, -- Hammer of Justice
    [19285] = true, -- Hex of Weakness
    [14325] = true, -- Hunter's Mark
    [5246] = true, -- Intimidating Shout
    [8643] = true, -- Kidney Shot
    [10953] = true, -- Mind Soothe
    [921] = true, -- Pick Pocket
    [12323] = true, -- Piercing Howl
    [12826] = true, -- Polymorph
    [14183] = true, -- Premeditation
    [10890] = true, -- Psychic Scream
    [8012] = true, -- Purge
    [20066] = true, -- Repentance
    [11297] = true, -- Sap
    [11597] = true, -- Sunder Armor
    [355] = true, -- Taunt
    [20549] = true, -- War Stomp
}
-- Buffs that strike with a direct hit of their own when you are struck: Lightning Shield
local STRIKES = {
    {school = 8, 324, 325, 905, 945, 8134, 10431, 10432},
}

-- Names are asked once; one the game doesn't have yet is asked again, at most once a second
local byName, noDamage = {}, {}
local toAsk, askedAt
local function Ask()
    local now = GetTime()
    if askedAt and (not toAsk or now - askedAt < 1) then return end
    askedAt = now
    if not toAsk then
        toAsk = {}
        for id, f in pairs(FACTS) do toAsk[id] = f end
        for id, f in pairs(HEALS) do toAsk[id] = f end
        for id, f in pairs(PULSES) do toAsk[id] = {pulse = f} end
        for id in pairs(NO_DAMAGE) do toAsk[id] = false end
    end
    for id, f in pairs(toAsk) do
        local ok, name = pcall(C_Spell.GetSpellName, id)
        name = ok and ns.Plain(name)
        if type(name) == "string" and name ~= "" then
            if f then byName[name] = f else noDamage[name] = true end
            toAsk[id] = nil
        end
    end
    if next(toAsk) == nil then toAsk = nil end
end

function FFT.NoDamage(name)
    if not noDamage[name] then Ask() end
    return noDamage[name] == true
end

-- Your cast of a listed spell: what the addon would learn about it, set from the first one on (and a
-- wrong lesson put right)
function FFT.SeedSpell(name)
    local db = FFT.db
    if not db or type(name) ~= "string" then return end
    if not byName[name] and not noDamage[name] then Ask() end
    if noDamage[name] then
        if db.spellSchools then db.spellSchools[name] = nil end
        return
    end
    local f = byName[name]
    if not f then return end
    if type(f) == "number" then -- a heal: never a source of damage
        db.healTickers = db.healTickers or {}
        db.healTickers[name] = f
        return
    end
    if f.pulse then
        db.placedBeats = db.placedBeats or {}
        db.placedBeats[name] = {school = f.pulse[1], period = f.pulse[2]}
        return
    end
    db.spellSchools = db.spellSchools or {}
    db.spellSchools[name] = f[1]
    if not f[2] then return end
    db.dotPeriods = db.dotPeriods or {}
    local d = db.dotPeriods[name]
    if d then d.late = f[4] end -- (1.31.71)
    if not (d and d.school == f[1] and math.abs(d.period - f[2]) <= 0.1) then
        db.dotPeriods[name] = {school = f[1], period = f[2], ticks = f[3], late = f[4]}
    elseif (d.ticks or 0) < f[3] then
        d.ticks = f[3]
    end
end

function FFT.SeedMinion(id)
    local db = FFT.db
    if not (db and MINIONS[id]) then return end
    db.minionSchools = db.minionSchools or {}
    db.minionSchools[id] = MINIONS[id]
end

-- A spell cast at no mob: the school of its hits in that moment (Fire Nova), false when none come
-- then, nil when it isn't listed
function FFT.MomentFact(name)
    if not byName[name] and not noDamage[name] then Ask() end
    local f = byName[name]
    if noDamage[name] or type(f) == "number" or (f and f.pulse) then return false end
    return f and f[1]
end

-- Which of these buffs is on you, by school. While the game hides your buffs (fights in a group), what
-- was last read.
local worn = {}
local function Worn(id)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local asked, hidden = pcall(C_Secrets.ShouldAurasBeSecret)
        if not asked or ns.Plain(hidden) ~= false then return nil end
    end
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if not ok or ns.IsSecret(a) then return nil end
    return type(a) == "table"
end
local function Wearing(list, school)
    for _, s in ipairs(list) do
        if s.school == school then
            local read, on = false, nil
            for _, id in ipairs(s) do
                local has = Worn(id)
                if has ~= nil then read = true end
                if has then on = id end
            end
            if read then worn[s] = on end
            return worn[s]
        end
    end
end
function FFT.BuffStrikes(school) return Wearing(STRIKES, school) end
local function NameOf(id)
    local ok, name = pcall(C_Spell.GetSpellName, id)
    name = ok and ns.Plain(name)
    return type(name) == "string" and name or nil
end
-- The trap of yours a hit of this school is from, nothing else of yours explaining it: the only
-- kind of that school set in the last PLACED_WINDOW seconds
function FFT.TrapFor(now, school)
    local found
    for _, c in ipairs(FFT.placed) do
        if now - c.t <= FFT.PLACED_WINDOW then
            for _, id in ipairs(TRAPS) do
                if FACTS[id][1] == school and NameOf(id) == c.name then
                    if found and found.name ~= c.name then return nil end
                    found = c
                end
            end
        end
    end
    return found
end
-- A fire attack's line with no cast of yours and no totem seen casting: your Searing Totem's, its
-- nameplate not on screen, when it is the last fire totem you set (one at a time) and you have no pet
function FFT.UnseenSearing(now)
    local ok, pet = pcall(UnitExists, "pet")
    if not ok or ns.Plain(pet) ~= false then return nil end
    local searing, last = NameOf(SEARING_TOTEM), nil
    for _, c in ipairs(FFT.placed) do
        local f = byName[c.name]
        if now - c.t <= 60 and (c.name == searing or (f and type(f) == "table" and f.pulse)) then last = c end
    end
    return last and last.name == searing and SEARING_ATTACK or nil
end

-- (1.31.71) /fft spells: the attacks in your spellbook the addon knows nothing of yet, neither from the
-- table nor from your casts. C_SpellBook as SpellBookDocumentation.lua (forever) has it. Only spells the
-- game calls harmful: an attack with no target (Thunder Clap) isn't among them and can't be told from a buff.
local AUTO_ATTACK = 6603
local function Attacks()
    local book, E = C_SpellBook, Enum
    if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo) then return nil end
    local bank = E and E.SpellBookSpellBank and E.SpellBookSpellBank.Player or 0
    local spellType = E and E.SpellBookItemType and E.SpellBookItemType.Spell
    local names, seen = {}, {}
    for i = 1, ns.Plain(book.GetNumSpellBookSkillLines()) or 0 do
        local line = book.GetSpellBookSkillLineInfo(i)
        local first, n = line and ns.Plain(line.itemIndexOffset), line and ns.Plain(line.numSpellBookItems)
        if first and n and not line.offSpecID then
            for slot = first + 1, first + n do
                local item = book.GetSpellBookItemInfo(slot, bank)
                local id = item and ns.Plain(item.spellID)
                if id and id ~= AUTO_ATTACK and not item.isPassive and (spellType == nil or item.itemType == spellType)
                    and ns.Plain(C_Spell.IsSpellHarmful(id)) then
                    local name = ns.Plain(C_Spell.GetSpellName(id))
                    if type(name) == "string" and not seen[name] then
                        seen[name] = true
                        names[#names + 1] = name
                    end
                end
            end
        end
    end
    table.sort(names)
    return names
end
function FFT:SpellStatus()
    local ok, names = pcall(Attacks)
    if not ok or not names then return ns.Print("your spellbook can't be read in this client") end
    local db, listed, learned, unknown = FFT.db, 0, 0, {}
    askedAt = nil -- names not answered before are asked again now
    Ask()
    for _, name in ipairs(names) do
        if byName[name] or noDamage[name] then listed = listed + 1
        elseif (db.spellSchools and db.spellSchools[name]) or (db.dotPeriods and db.dotPeriods[name]) then learned = learned + 1
        else unknown[#unknown + 1] = name end
    end
    ns.Print(("%d attack spells in your spellbook: %d known from the start, %d learned from your casts"):format(
        #names, listed, learned))
    if #unknown > 0 then
        ns.Print(("not known yet: %s. If they do damage, their icons come after you've cast them a few times"):format(table.concat(unknown, ", ")))
    end
end
