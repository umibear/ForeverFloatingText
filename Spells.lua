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
-- class: only that class's flies so; the others' spell of the name is an item's, there at once (1.32.3)
-- ground, lasts: besides its own hit it burns the ground, a hit every so many seconds for that long (1.32.3)
-- (1.32.3) From the game's files up to 2026-12-23 too: Bane of Havoc, Blood Sacrifice, Incinerate, Power
-- Overwhelming, Shadowburn, and
--   Death Mark: one tick, 127 of 128 of them 6 s after its cast, never a direct hit
--   Fireball's burn: 632 of 634 ticks 2 s apart; it and Pyroblast flew 0.2 to 1.5 s
--   Flamestrike's ground: 838 hits, at 2, 4, 6 and 8 s after its cast
--   Hellfire: 1932 hits, one a second; 1259 of one warlock's 1319 were dropped, as fire wasn't known to be the warlock's
-- (A row's comment is the spell's name alone: the replays read it.)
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
    [1243339] = {32}, -- Bane of Havoc
    [1306816] = {1, 2, 7}, -- Bigger Rock to the Face
    [1230700] = {1}, -- Blade Flurry
    [13020] = {4}, -- Blast Wave
    [1279949] = {16}, -- Blizzard
    [1294645] = {32, 2, 3}, -- Blood Sacrifice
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
    [1325758] = {1, 6, 1}, -- Death Mark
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
    [10150] = {4, 2, 4, 1.6, class = "MAGE"}, -- Fireball
    [27655] = {4}, -- Flame Lash
    [8053] = {4, 3, 6}, -- Flame Shock
    [8423] = {4, ground = 2, lasts = 8.5}, -- Flamestrike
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
    [11684] = {4}, -- Hellfire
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
    [1293813] = {4}, -- Incinerate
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
    [1293537] = {16}, -- Power Overwhelming
    [1238069] = {1}, -- Primal Bite
    [6552] = {1}, -- Pummel
    [12526] = {4, 3, 4, 1.6}, -- Pyroblast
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
    [18871] = {32}, -- Shadowburn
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
-- (1.32.1) How many ticks each of these has at most, counted from the cast, in those files (Riptide 1-5
-- 2,000 times, never a 6th): a tick line on a later beat is something else's (Heals.lua's icons; the
-- author's 2026-12-15 raid log, a Healing Stream Totem tick on Riptide's 7th beat took its icon)
local HEAL_TICKS = {
    [363881] = 5, -- CHUG! CHUG! CHUG! CHUG!
    [20578] = 5, -- Cannibalize
    [746] = 8, -- First Aid
    [1260270] = 6, -- Rapid Regeneration
    [8936] = 9, -- Regrowth
    [774] = 5, -- Rejuvenation
    [6074] = 5, -- Renew
    [408521] = 5, -- Riptide
    [408120] = 7, -- Wild Growth
}
-- (1.32.2) Ticks once in its cast's own frame too, before its beats (a tick there isn't counted in
-- HEAL_TICKS): Riptide 49 of 49 casts in the author's 2026-12-16 dungeon file, its first day; none of
-- 377 in the files before. Heals.lua gives that tick the spell's icon; before, 27 of them were shown
-- with the Healing Stream Totem's.
local TICK_AT_CAST = {
    [408521] = true, -- Riptide
}
-- (1.32.1) Ticks on others than its target: Wild Growth 1211 of 1211 in those files (Regrowth,
-- Rejuvenation, Renew, Riptide 6 of 7000)
local HEAL_SPREADS = {
    [408120] = true, -- Wild Growth
}
-- (1.32.2) Cast at a friend or yourself and only ever a heal at once in those files (SPELL_HEAL of its
-- name 8 times or more, never a SPELL_PERIODIC_HEAL of it): never a tick's spell (Heals.lua). Before,
-- a Lesser Healing Wave or Healing Wave whose own line wasn't told in a crowded moment counted as
-- "a period not known" for 30 s and kept the totem's ticks on its target from their icon.
local NO_TICK = {
    [2061] = true, -- Flash Heal
    [19942] = true, -- Flash of Light
    [22842] = true, -- Frenzied Regeneration (its heals come as SPELL_HEAL)
    [2060] = true, -- Greater Heal
    [2055] = true, -- Heal
    [2024] = true, -- Healing Potion
    [5185] = true, -- Healing Touch
    [959] = true, -- Healing Wave
    [1026] = true, -- Holy Light
    [27801] = true, -- Holy Nova
    [20930] = true, -- Holy Shock
    [10310] = true, -- Lay on Hands
    [2050] = true, -- Lesser Heal
    [8008] = true, -- Lesser Healing Wave
    [402289] = true, -- Penance
    [996] = true, -- Prayer of Healing
    [1240827] = true, -- Prayer of Mending (its jumps come as SPELL_HEAL)
    [18562] = true, -- Swiftmend
}
-- (1.32.1) Cast at a friend or at no one 8 times or more in those files and never a heal at once (no
-- SPELL_HEAL of its name from its caster): a heal line in its frame is another cast's (Heals.lua). Made
-- from the files; crafts, attacks at no mob and item uses left out by hand. Those that tick are the ones
-- HEALS lists (Rejuvenation, Renew, Wild Growth, First Aid, Mend Pet, Cannibalize); the rest never healed
-- at all. Not Riptide: it had no heal at once in the files up to 2026-12-15, the game gave it one on
-- 2026-12-16 (the author).
local NO_HEAL = {
    [552] = true, -- Abolish Disease
    [2893] = true, -- Abolish Poison
    [13750] = true, -- Adrenaline Rush
    [18288] = true, -- Amplify Curse
    [10157] = true, -- Arcane Intellect
    [5118] = true, -- Aspect of the Cheetah
    [14322] = true, -- Aspect of the Hawk
    [13159] = true, -- Aspect of the Pack
    [18247] = true, -- Baked Salmon
    [22812] = true, -- Barkskin
    [11551] = true, -- Battle Shout
    [2457] = true, -- Battle Stance
    [5487] = true, -- Bear Form
    [18499] = true, -- Berserker Rage
    [2458] = true, -- Berserker Stance
    [20554] = true, -- Berserking
    [19574] = true, -- Bestial Wrath
    [7836] = true, -- Blackmouth Oil
    [13877] = true, -- Blade Flurry
    [1044] = true, -- Blessing of Freedom
    [20217] = true, -- Blessing of Kings
    [19838] = true, -- Blessing of Might
    [10278] = true, -- Blessing of Protection
    [19854] = true, -- Blessing of Wisdom
    [1953] = true, -- Blink
    [20572] = true, -- Blood Fury
    [2687] = true, -- Bloodrage
    [6499] = true, -- Boiled Clams
    [7755] = true, -- Bristle Whisker Catfish
    [883] = true, -- Call Pet
    [66842] = true, -- Call of the Elements
    [20577] = true, -- Cannibalize
    [768] = true, -- Cat Form
    [4987] = true, -- Cleanse
    [3326] = true, -- Coarse Grinding Stone
    [14177] = true, -- Cold Blood
    [10140] = true, -- Conjure Water
    [11730] = true, -- Create Healthstone
    [3420] = true, -- Crippling Poison
    [3421] = true, -- Crippling Poison II
    [2870] = true, -- Cure Disease
    [526] = true, -- Cure Poison
    [9821] = true, -- Dash
    [27869] = true, -- Dark Rune
    [2837] = true, -- Deadly Poison II
    [11357] = true, -- Deadly Poison III
    [11358] = true, -- Deadly Poison IV
    [12328] = true, -- Death Wish
    [71] = true, -- Defensive Stance
    [16666] = true, -- Demonic Rune
    [11735] = true, -- Demon Armor
    [16641] = true, -- Dense Sharpening Stone
    [10293] = true, -- Devotion Aura
    [9634] = true, -- Dire Bear Form
    [2641] = true, -- Dismiss Pet
    [988] = true, -- Dispel Magic
    [20216] = true, -- Divine Favor
    [1020] = true, -- Divine Shield
    [14818] = true, -- Divine Spirit
    [11449] = true, -- Elixir of Agility
    [17538] = true, -- Elixir of the Mongoose
    [5277] = true, -- Evasion
    [12051] = true, -- Evocation
    [10942] = true, -- Fade
    [6346] = true, -- Fear Ward
    [11350] = true, -- Fire Shield
    [18610] = true, -- First Aid
    [16342] = true, -- Flametongue Weapon
    [1238640] = true, -- Ghost Wolf
    [25898] = true, -- Greater Blessing of Kings
    [13361] = true, -- Greater Magic Essence
    [11448] = true, -- Greater Mana Potion
    [8177] = true, -- Grounding Totem
    [10463] = true, -- Healing Stream Totem
    [10841] = true, -- Heavy Mageweave Bandage
    [7929] = true, -- Heavy Silk Bandage
    [1239570] = true, -- Holy Shield
    [10220] = true, -- Ice Armor
    [13033] = true, -- Ice Barrier
    [10952] = true, -- Inner Fire
    [14751] = true, -- Inner Focus
    [29166] = true, -- Innervate
    [8687] = true, -- Instant Poison II
    [8691] = true, -- Instant Poison III
    [11341] = true, -- Instant Poison IV
    [11343] = true, -- Instant Poison VI
    [19577] = true, -- Intimidation
    [15861] = true, -- Jungle Stew
    [12975] = true, -- Last Stand
    [25120] = true, -- Lesser Mana Oil
    [11689] = true, -- Life Tap
    [10432] = true, -- Lightning Shield
    [3275] = true, -- Linen Bandage
    [7753] = true, -- Longjaw Mud Snapper
    [22783] = true, -- Mage Armor
    [10840] = true, -- Mageweave Bandage
    [10497] = true, -- Mana Spring Totem
    [1325256] = true, -- Mana Tide Totem
    [9885] = true, -- Mark of the Wild
    [13544] = true, -- Mend Pet
    [17528] = true, -- Mighty Rage
    [17329] = true, -- Nature's Grasp
    [16188] = true, -- Nature's Swiftness
    [16589] = true, -- Noggenfogger Elixir
    [8166] = true, -- Poison Cleansing Totem
    [10060] = true, -- Power Infusion
    [10937] = true, -- Power Word: Fortitude
    [10901] = true, -- Power Word: Shield
    [14185] = true, -- Preparation
    [9913] = true, -- Prowl
    [438273] = true, -- PvP Trinket
    [425336] = true, -- Rage of the Farseer
    [3045] = true, -- Rapid Fire
    [1719] = true, -- Recklessness
    [9841] = true, -- Rejuvenation
    [2782] = true, -- Remove Curse
    [475] = true, -- Remove Lesser Curse
    [10929] = true, -- Renew
    [10058] = true, -- Replenish Mana
    [17531] = true, -- Restore Mana
    [20230] = true, -- Retaliation
    [10301] = true, -- Retribution Aura
    [25780] = true, -- Righteous Fury
    [3320] = true, -- Rough Grinding Stone
    [2660] = true, -- Rough Sharpening Stone
    [25804] = true, -- Rumsey Rum Black Label
    [20422] = true, -- Seal of Fury
    [20164] = true, -- Seal of Justice
    [20293] = true, -- Seal of Righteousness
    [20357] = true, -- Seal of Wisdom
    [20308] = true, -- Seal of the Crusader
    [15604] = true, -- Second Wind
    [1291103] = true, -- Serenity
    [15473] = true, -- Shadowform
    [16138] = true, -- Sharpen Blade V
    [1299026] = true, -- Shatter Curse
    [2565] = true, -- Shield Block
    [871] = true, -- Shield Wall
    [7928] = true, -- Silk Bandage
    [9920] = true, -- Solid Grinding Stone
    [3400] = true, -- Soothing Turtle Bisque
    [21175] = true, -- Spider Sausage
    [18238] = true, -- Spotted Yellowtail
    [8696] = true, -- Sprint
    [1787] = true, -- Stealth
    [17551] = true, -- Stonescale Oil
    [10408] = true, -- Stoneskin Totem
    [10442] = true, -- Strength of Earth Totem
    [23161] = true, -- Summon Dreadsteed
    [5784] = true, -- Summon Felsteed
    [1296534] = true, -- Summon Forsaken Charger
    [1279399] = true, -- Summon Warhorse
    [12292] = true, -- Sweeping Strikes
    [1311015] = true, -- Templar's Bulwark
    [9910] = true, -- Thorns
    [437009] = true, -- Totemic Call
    [36936] = true, -- Totemic Recall
    [19883] = true, -- Track Humanoids
    [783] = true, -- Travel Form
    [8143] = true, -- Tremor Totem
    [20906] = true, -- Trueshot Aura
    [1857] = true, -- Vanish
    [408510] = true, -- Water Shield
    [546] = true, -- Water Walking
    [1238215] = true, -- Wild Growth
    [7744] = true, -- Will of the Forsaken
    [10614] = true, -- Windfury Totem
    [16362] = true, -- Windfury Weapon
    [17038] = true, -- Winterfall Firewater
}
-- (1.32.1) Totems whose ticks heal your group ("heals"), and the casts that put them away ("ends"): in the
-- files a Healing Stream Totem's ticks stopped at your Totemic Recall, Mana Tide or Poison Cleansing
-- Totem, or your next Healing Stream Totem; Mana Spring Totem is a water totem too, one at a time (never
-- cast while one ticked there). Its ticks come every 2 s, but their moment moves in a
-- totem's life (by 0.5-0.9 s in most of those files' 38 totems), so no beat is kept.
local HEAL_TOTEMS = {
    [10463] = "heals", -- Healing Stream Totem
    [36936] = "ends", -- Totemic Recall
    [1325256] = "ends", -- Mana Tide Totem
    [8166] = "ends", -- Poison Cleansing Totem
    [10497] = "ends", -- Mana Spring Totem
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
-- Weakness, Mind Soothe, Pick Pocket, Premeditation and Sap 4 to 8 (added with Purge, 67 casts, 1.32.0).
-- Stun is a weapon's proc: 75 in the author's logs, none with damage (1.33.0)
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
    [23454] = true, -- Stun
    [11597] = true, -- Sunder Armor
    [355] = true, -- Taunt
    [20549] = true, -- War Stomp
}
-- (1.32.3) Only ever tick, from their cast on: no direct hit in the game's files (15 to 3,031 ticks each), and
-- their misses, as NO_DAMAGE's, always in the cast's own frame (178 of 178, and 299 of 299). So nothing of
-- theirs is on its way after it. Not Serpent Sting: the arrow flies, its misses came later (22 of 22).
local TICK_ONLY = {
    [6217] = true, -- Bane of Agony
    [6223] = true, -- Corruption
    [1325758] = true, -- Death Mark
    [19277] = true, -- Devouring Plague
    [8633] = true, -- Garrote
    [24977] = true, -- Insect Swarm
    [772] = true, -- Rend
    [9493] = true, -- Rip
    [11273] = true, -- Rupture
    [589] = true, -- Shadow Word: Pain
    [18265] = true, -- Siphon Life
    [1316697] = true, -- Wrack
}
-- (1.32.3) A spell of the same name as one in FACTS but with another beat, by its own id: a weapon's Rend
-- ticks every 2 s, the warrior's every 3 (the author's 2026-12-23 log with the game's file)
local OWN_FACTS = {
    [18202] = {1, 2, 7}, -- Rend
    [17483] = {32, 2, 3}, -- Shadow Bolt: an item's, 239 of 241 ticks every 2 s; the warlock's never ticks
}
-- (1.32.3) While Wrack is on a mob, these of yours tick there twice as often: each tick sets the time to the
-- next, half when Wrack is on it then. 1452 of 1584 pairs of ticks in the game's files; not Immolate. By
-- their plain beat 6 of 10 were on it, and took each other's icon.
local HASTENS = {1316697} -- Wrack
local HASTENED = {6217, 6223, 18265} -- Bane of Agony, Corruption, Siphon Life
local HASTE_LASTS = 6 -- seconds, or until your next cast
-- (1.32.3) Attacks that give combo points, in their cast's own frame (FFT.GivesCombo). In the game's files a real
-- energy gain came in the frame of one of them once in some 4,000 casts. Not the finishers: Ruthlessness
-- gives a point there too, but so does Relentless Strikes energy.
local COMBO = {
    [11269] = true, -- Ambush
    [11281] = true, -- Backstab
    [1833] = true, -- Cheap Shot
    [9850] = true, -- Claw
    [8633] = true, -- Garrote
    [14278] = true, -- Ghostly Strike
    [11286] = true, -- Gouge
    [16511] = true, -- Hemorrhage
    [1241584] = true, -- Mutilate
    [9827] = true, -- Pounce
    [14183] = true, -- Premeditation
    [9904] = true, -- Rake
    [9867] = true, -- Ravage
    [1329283] = true, -- Shank (1.33.1)
    [9830] = true, -- Shred
    [11293] = true, -- Sinister Strike
}
-- Buffs that strike with a direct hit of their own when you are struck: Lightning Shield
local STRIKES = {
    {school = 8, 324, 325, 905, 945, 8134, 10431, 10432},
}

-- Names are asked once; one the game doesn't have yet is asked again, at most once a second
local byName, noDamage = {}, {}
local healTicks, noHeal, healTotems, healSpreads = {}, {}, {}, {} -- (1.32.1) by name, from HEAL_TICKS, NO_HEAL, HEAL_TOTEMS, HEAL_SPREADS
local noTick, tickAtCast = {}, {} -- (1.32.2) by name, from NO_TICK and TICK_AT_CAST
local tickOnly, combo = {}, {} -- (1.32.3) by name, from TICK_ONLY and COMBO
local shared, traps, hastens, hastened = {}, {}, {}, {} -- (1.32.3) by name, from OWN_FACTS, TRAPS, HASTENS, HASTENED
local toAsk, askedAt
local moreToAsk -- (1.32.1) {id, into, value} not named yet
local function Ask()
    local now = GetTime()
    if askedAt and ((not toAsk and not moreToAsk) or now - askedAt < 1) then return end
    askedAt = now
    if not toAsk and not moreToAsk then
        toAsk, moreToAsk = {}, {}
        for id, f in pairs(FACTS) do toAsk[id] = f end
        for id, f in pairs(HEALS) do toAsk[id] = f end
        for id, f in pairs(PULSES) do toAsk[id] = {pulse = f} end
        for id in pairs(NO_DAMAGE) do toAsk[id] = false end
        for id, n in pairs(HEAL_TICKS) do moreToAsk[#moreToAsk + 1] = {id, healTicks, n} end
        for id in pairs(NO_HEAL) do moreToAsk[#moreToAsk + 1] = {id, noHeal, true} end
        for id, v in pairs(HEAL_TOTEMS) do moreToAsk[#moreToAsk + 1] = {id, healTotems, v} end
        for id in pairs(HEAL_SPREADS) do moreToAsk[#moreToAsk + 1] = {id, healSpreads, true} end
        for id in pairs(NO_TICK) do moreToAsk[#moreToAsk + 1] = {id, noTick, true} end
        for id in pairs(TICK_AT_CAST) do moreToAsk[#moreToAsk + 1] = {id, tickAtCast, true} end
        for id in pairs(TICK_ONLY) do moreToAsk[#moreToAsk + 1] = {id, tickOnly, true} end
        for id in pairs(COMBO) do moreToAsk[#moreToAsk + 1] = {id, combo, true} end
        for id in pairs(OWN_FACTS) do moreToAsk[#moreToAsk + 1] = {id, shared, true} end
        for _, id in ipairs(TRAPS) do moreToAsk[#moreToAsk + 1] = {id, traps, true} end
        for _, id in ipairs(HASTENS) do moreToAsk[#moreToAsk + 1] = {id, hastens, true} end
        for _, id in ipairs(HASTENED) do moreToAsk[#moreToAsk + 1] = {id, hastened, true} end
    end
    for id, f in pairs(toAsk or {}) do
        local ok, name = pcall(C_Spell.GetSpellName, id)
        name = ok and ns.Plain(name)
        if type(name) == "string" and name ~= "" then
            if f then byName[name] = f else noDamage[name] = true end
            toAsk[id] = nil
        end
    end
    if toAsk and next(toAsk) == nil then toAsk = nil end
    for i = #(moreToAsk or {}), 1, -1 do
        local m = moreToAsk[i]
        local ok, name = pcall(C_Spell.GetSpellName, m[1])
        name = ok and ns.Plain(name)
        if type(name) == "string" and name ~= "" then
            m[2][name] = m[3]
            table.remove(moreToAsk, i)
        end
    end
    if moreToAsk and #moreToAsk == 0 then moreToAsk = nil end
end

-- (1.32.1) For Heals.lua's icons, by the spell's name: a spell that never heals at once (NO_HEAL), how many
-- ticks it has at most (HEAL_TICKS, nil when not listed), a totem that heals or one that ends it (HEAL_TOTEMS)
function FFT.NoHeal(name)
    if noHeal[name] == nil then Ask() end
    return noHeal[name] == true
end
function FFT.HealTicks(name)
    if healTicks[name] == nil then Ask() end
    return healTicks[name]
end
function FFT.HealTotem(name)
    if healTotems[name] == nil then Ask() end
    return healTotems[name]
end
function FFT.HealSpreads(name)
    if healSpreads[name] == nil then Ask() end
    return healSpreads[name] == true
end
-- (1.32.2) a heal that only ever heals at once (NO_TICK)
function FFT.NoTick(name)
    if noTick[name] == nil then Ask() end
    return noTick[name] == true
end
-- (1.32.2) a heal over time that ticks in its cast's frame too (TICK_AT_CAST)
function FFT.TickAtCast(name)
    if tickAtCast[name] == nil then Ask() end
    return tickAtCast[name] == true
end

function FFT.NoDamage(name)
    if not noDamage[name] then Ask() end
    return noDamage[name] == true
end

-- (1.32.3) a spell that never hits at once: it does no damage, or only ticks
function FFT.NoDirectHit(name)
    if FFT.NoDamage(name) then return true end
    if tickOnly[name] == nil then Ask() end
    return tickOnly[name] == true
end

-- (1.32.3) an attack that gives combo points as it is cast (COMBO)
function FFT.GivesCombo(name)
    if combo[name] == nil then Ask() end
    return combo[name] == true
end

-- (1.32.3) What the lists say isn't learned again from the hits. A spell with no beat learned one from
-- others' hits that fell on its steps: Holy Wrath every 1 s, a seal, Holy Shield, Ghostly Strike as a
-- bleed. Consecration's, Garrote's and Rupture's hits then had two spells they could be, and no icon.
-- FixedBeat: no beat from its cast to learn. A trap has one, from when a mob walks in.
function FFT.FixedBeat(name)
    if byName[name] == nil and not noDamage[name] then Ask() end
    return (byName[name] ~= nil or noDamage[name] == true) and not traps[name]
end
-- NeverTicks: not for a name that an item's ticking spell has too (OWN_FACTS)
function FFT.NeverTicks(name)
    if not FFT.FixedBeat(name) or shared[name] then return false end
    local f = byName[name]
    return type(f) ~= "table" or not (f[2] or f.pulse)
end

-- (1.32.3) Wrack on a mob (HASTENS). at: the mob's plate, nil for a cast at no mob
local hasted = {} -- {plate, t, stop}
function FFT.NoteHaste(name, at, now)
    local h = hasted[#hasted]
    if h and h.stop > now then h.stop = now end
    if at and hastens[name] then hasted[#hasted + 1] = {plate = at, t = now, stop = now + HASTE_LASTS} end
    while hasted[1] and now - hasted[1].t > 60 do table.remove(hasted, 1) end
end
-- How far now is from the nearest tick of this DoT, when Wrack was on its mob since its cast; nil if it wasn't
function FFT.HastenedOff(plate, d, period, now)
    if not hastened[d.name] then return nil end
    local on = {}
    for _, h in ipairs(hasted) do
        if h.plate == plate and h.stop > d.t0 then on[#on + 1] = h end
    end
    if #on == 0 then return nil end
    local at, before = d.t0, nil
    while at < now do
        before = at
        local step = period
        for _, h in ipairs(on) do
            if at >= h.t - 0.005 and at < h.stop - 0.005 then step = period / 2 end
        end
        at = at + step
    end
    if before == nil or before == d.t0 or at - now < now - before then return now - at end
    return now - before
end

-- Your cast of a listed spell: what the addon would learn about it, set from the first one on (and a
-- wrong lesson put right). spellID: for one that only shares its name (OWN_FACTS)
function FFT.SeedSpell(name, spellID)
    local own = FFT.learned
    if not own or type(name) ~= "string" then return end
    if not byName[name] and not noDamage[name] then Ask() end
    if noDamage[name] then
        if own.spellSchools then own.spellSchools[name] = nil end
        return
    end
    local f = spellID and OWN_FACTS[spellID] or byName[name]
    if not f then return end
    if type(f) == "number" then -- a heal: never a source of damage
        own.healTickers = own.healTickers or {}
        own.healTickers[name] = f
        return
    end
    if f.pulse then
        own.placedBeats = own.placedBeats or {}
        own.placedBeats[name] = {school = f.pulse[1], period = f.pulse[2]}
        return
    end
    own.spellSchools = own.spellSchools or {}
    own.spellSchools[name] = f[1]
    -- (1.32.3) its burning ground's beat; a beat or ticks learned wrongly before go
    if f.ground then
        own.placedBeats = own.placedBeats or {}
        own.placedBeats[name] = {school = f[1], period = f.ground, lasts = f.lasts}
    elseif own.placedBeats and FFT.FixedBeat(name) then
        own.placedBeats[name] = nil
    end
    if own.dotPeriods and FFT.NeverTicks(name) then own.dotPeriods[name] = nil end
    if not f[2] then return end
    local late = f[4]
    if f.class and ns.Plain(select(2, UnitClass("player"))) ~= f.class then late = nil end
    own.dotPeriods = own.dotPeriods or {}
    local d = own.dotPeriods[name]
    if d then d.late = late end -- (1.31.71)
    if not (d and d.school == f[1] and math.abs(d.period - f[2]) <= 0.1) then
        own.dotPeriods[name] = {school = f[1], period = f[2], ticks = f[3], late = late}
    elseif (d.ticks or 0) < f[3] then
        d.ticks = f[3]
    end
end

function FFT.SeedMinion(id)
    local own = FFT.learned
    if not (own and MINIONS[id]) then return end
    own.minionSchools = own.minionSchools or {}
    own.minionSchools[id] = MINIONS[id]
end

-- A spell cast at no mob: the school of its hits in that moment (Fire Nova), false when none come
-- then, nil when it isn't listed
function FFT.MomentFact(name)
    if not byName[name] and not noDamage[name] then Ask() end
    local f = byName[name]
    if noDamage[name] or type(f) == "number" or (f and f.pulse) then return false end
    return f and f[1]
end

-- (1.33.1) The school FACTS gives a spell's damage, nil when it isn't listed (learned from its hits then)
function FFT.SchoolFact(name, spellID)
    if not byName[name] and not noDamage[name] then Ask() end
    local f = spellID and OWN_FACTS[spellID] or byName[name]
    return type(f) == "table" and f[1] or nil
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
    local own, listed, learned, unknown = FFT.learned, 0, 0, {}
    askedAt = nil -- names not answered before are asked again now
    Ask()
    for _, name in ipairs(names) do
        if byName[name] or noDamage[name] then listed = listed + 1
        elseif (own.spellSchools and own.spellSchools[name]) or (own.dotPeriods and own.dotPeriods[name]) then learned = learned + 1
        else unknown[#unknown + 1] = name end
    end
    ns.Print(("%d attack spells in your spellbook: %d known from the start, %d learned from your casts"):format(
        #names, listed, learned))
    if #unknown > 0 then
        ns.Print(("not known yet: %s. If they do damage, their icons come after you've cast them a few times"):format(table.concat(unknown, ", ")))
    end
end
