# Forever Floating Text

Floating combat text for **WoW: Forever** that shows only your own numbers.

In groups and dungeons the game hides who hit what. This addon works it out from your own
Combat Log lines and the timing of your swings and casts, so other players' hits seldom show up
as yours. How well that works in a crowd is under [Limits](#limits).

## What it shows

- Your damage over the enemy's nameplate, in spell school colors, damage-over-time ticks smaller,
  or all in one scrolling area if you prefer (Damage options); your misses too if you want them
- Critical hits and heals, yours and those on you, burst in big and hold still for a moment (can be
  turned off)
- The spell's icon before a number when only one thing of yours can have made it: your swings,
  shots, a spell in its cast's moment or on its way, your damage-over-time ticks, Windfury,
  your totem's pulses on their beat (Magma Totem), Fire Nova, your channel's hits while it runs
  (Volley), Lightning Shield, and what your class deals without a cast (a rogue's poisons and Blade
  Flurry, a paladin's seals, Deep Wound, Ignite)
- Your heals, heal-over-time ticks included, with their spell's icon: a heal in its cast's moment,
  a tick on its spell's beat (known for the common spells, learned from your casts for others); icons can be turned off apart from damage's
- Damage and heals you take, with who healed you on direct heals; damage your pet takes
- Mana, rage and energy you gain (potions, Life Tap; Mana Spring Totem and other gains that come every
  few seconds if you want them)
- Alerts: Windfury, your weapon's stuns, your dispels, cooldowns ready, your target's emotes, entering and leaving combat
  (killing blows if you want them)
- Buffs and debuffs you gain, at their own position (fades and your own totems' buffs if you want
  them; `/fft hide <buff>` leaves one out)
- Procs that stay on screen until you use them: the game's own proc notices ("Maelstrom Ready!"),
  spells it lights up ("Clearcasting!"), reactive abilities while you can use them (Overpower, Revenge,
  Execute, Riposte, Counterattack, Hammer of Wrath...), Stormstrike reset;
  the Insight weapon enchant's proc, for 4 seconds
- Items and money you loot, items in their quality color
- Experience, honor, reputation, skill gains and currency, with your loot
- Crowd control on you with the procs, kept while it lasts, if you want it (the game shows it
  already); icons where the spell or item is known
- Health / Mana Low as a brief alert when you drop under 20%

Keep enemy nameplates on, even with the scrolling area: the game reports hits on an enemy
through its nameplate. With them off only your current target's damage can show (at the
scrolling area's position).

Blizzard's own floating numbers are hidden while a feature replaces them, and come back when
you turn it off. Some of the game's text over your character (procs, reactive abilities, buffs)
needs a `/reload` to come back. Every logout puts your own settings back, so they're yours again
if you remove the addon. The Combat Log is the exception: while the addon is on, every logout
selects the addon's own filter there. After removing the addon, pick another on its tab.

## Limits

The game doesn't tell addons whose hit a number was, so with other players on the same enemies
some of yours are missed and some of theirs show as yours. In the project's own simulator (a
simulated fight, not the game):

| Other players in the fight | Your hits shown | Others' hits among those shown |
|---|---|---|
| 0 | about 99% | none |
| 5 | about 96% | about 2% |
| 10 | about 93% (86-89% at 30 frames a second) | 4-6% |
| 39 | 80-84% (76-79% at 30 frames a second) | 10-14% |

- In a fight the game hides your buffs' names, so a buff on your hide list may still show there.
- In a fight a combo point can show as "+1 Energy" when no attack of yours in the addon's list
  gave it (a talent's point from a finisher).
- Some texts are in English on every client: "Windfury!", "Killing Blow!", "Hand of Justice!",
  "... ready!", "Purged", "Cleansed", "Stolen".

## Install

1. Download the latest `ForeverFloatingText-….zip` from
   [Releases](https://github.com/umibear/ForeverFloatingText/releases) (not GitHub's green
   "Code" button: its folder name won't load in the game).
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\`, so you get
   `AddOns\ForeverFloatingText\ForeverFloatingText.toc`.
3. Start the game and type `/reload` once (the addon says so in chat until it is done). It sets
   up its own Combat Log filter on reload or logout.

## Commands

| Command | What it does |
|---|---|
| `/fft` | Options; their About page says the version and where new ones are |
| `/fft test` | Sample numbers at every position |
| `/fft move` | Show the six fixed positions (damage and healing, incoming and resources, alerts, buffs, procs, loot and gains) to drag them; also the Move frames button on the options' General page |
| `/fft lock` | Lock them all again (or click Lock all, or right-click any box) |
| `/fft hide <buff>`, `/fft unhide <buff>` | Leave a buff out of the buffs position, or bring it back; `/fft hide` lists them. In a fight it may still show (see Limits) |
| `/fft on`, `/fft off` | Turn the addon on or off |
| `/fft status` | The version, and what the addon is using right now |
| `/fft clog` | Combat Log state; turns its messages back on |
| `/fft heals` | Learned heal-over-time and damage-over-time rhythms |
| `/fft spells` | The attacks in your spellbook the addon doesn't know yet |
| `/fft names` | Sample names in Russian, Korean and Chinese letters, to see that your font draws them |
| `/fft forget` | Forget everything learned on this character: spell schools, damage and heal rhythms, weapon procs, swing delays, buffs. Settings and other characters stay |
| `/fft cvars` | Blizzard's combat text settings and their defaults |
| `/fft reset` | Put Blizzard's combat text settings back to their defaults |
| `/fft debug` | Start or stop recording a debug log |
| `/fft copy` | Show the debug log to copy |
| `/fft clearlog` | Empty the saved debug log |

## Reporting a problem

Type `/fft debug`, play until it happens, type `/reload`, and send
`WTF\Account\<your account>\SavedVariables\ForeverFloatingText.lua`.
The log has your character's name in a few lines.

## License

MIT, see [LICENSE](LICENSE).
