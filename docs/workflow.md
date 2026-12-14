# Working on Serene

A change normally goes through three steps: the static check, the tests, and then the game itself. The first two run outside the game and catch errors and wrong logic. Neither can tell you whether something looks right, and both rely on a stub of the client, so anything visual or anything that depends on how the real client behaves is checked in game with `/reload`.

Both tools need two Python packages, at the versions GitHub uses (below). Install them outside the addon folder, since WoW scans everything under `AddOns/`:

```sh
pip install --target ~/.cache/serene-tools/py lupa==2.8 luaparser==4.2.0
```

## The static check

```sh
python3 tools/check.py             # every .lua file; exits with 1 on a problem
python3 tools/check.py Auras.lua   # one file
python3 tools/check.py --list      # each file's globals, to read through
python3 tools/check.py --calls     # the game's functions called by name, how often and where
```

`check.py` parses every file and walks it with Lua's scoping rules, so it knows which names are locals at each point. It reports parse errors, any global a file reads that isn't listed in `tools/globals.txt` (usually a typo), a local read above the line that declares it or outside the block it was declared in (it would be nil there), and any assignment that creates a global by accident, which almost always means a missing `local`. Only the names under `# Serene writes` in `globals.txt` may be assigned.

It holds the files to the rule that a game function which might not exist on this client is called through `pcall` or `Safe`: a game function called by name is reported unless the call is guarded (`X and X(...)`) or `globals.txt` lists the function under `# The game's functions called by name`, those always there (`CreateFrame`, `GetTime`, `InCombatLockdown`, `C_Timer`...). Add one there only when it exists on every client this runs on.

It also reports what is left over: a local function no one calls, a local no one reads (a parameter or loop variable may go unread; a local meant to be unread is named `_`), and, on a run over every file, an `ns.X` that is set but read nowhere, neither in the addon nor anywhere under `tools/test`. An export that exists only for the tests is read by a spec, so it counts as used. A full run also reports a name in `globals.txt` that no file uses any more, outside its section of Lua's own names: take it out once the code that used it is gone.

When a file starts using a game API on purpose, add the name to `globals.txt` in its section, after making sure it exists on this client ([forever-client.md](forever-client.md) describes how). Names looked up by string, `_G["X"]` or `rawget(_G, "X")`, don't need to be listed.

## The tests

```sh
python3 tools/test/run.py             # every spec in tools/test/spec
python3 tools/test/run.py loot bags   # specs whose file name contains one of these words
python3 tools/test/run.py -k roll     # only tests whose name contains this
python3 tools/test/run.py -v          # also list the globals the addon read that the stub doesn't define
```

The runner uses `lupa` to run the addon under Lua 5.1, the version the game uses. Each test gets a fresh Lua state with a fresh copy of the stub and the addon, so tests can't affect each other; a spec's top-level code (loading the addon, filling in items) runs again before every test.

`tools/test/wow.lua` is the stub. Its frames keep their state (size, points, shown, alpha, text, scripts, a status bar's colour and fill direction) and report it back, but nothing is drawn and the layout is crude. Around the frames it provides events (`wow.fire`), a fight (`wow.fight`, whose `PLAYER_REGEN_DISABLED` comes just before the lockdown, as in game), time and timers (`wow.advance`, which runs the due timers and then the `OnUpdate` of every shown frame that has one, in the order the frames were made, every 0.1 s unless given a step), the mouse (`wow.hover`), bags, items, spells, auras and the merchant as plain tables a test fills in (`wow.bags`, `wow.items`...), the bars' actions, the macros and the spellbook (`wow.actions`, `wow.put`, `wow.macroList` and their bodies in `wow.macroBodies`, `wow.book`; making or changing a macro in a fight is refused and noted in `wow.blocked`, as the game refuses it), one cursor that picking up and placing go through (`wow.cursor`: `{ kind, id }`, placing an action fires `ACTIONBAR_SLOT_CHANGED` on the next frame), item tooltips written as the game writes them (`SetItemByID`, `SetHyperlink`, `SetBagItem`: the item's `wow.tooltipData` lines or its name, then the `TooltipDataProcessor` post-calls), the nameplates up (`wow.nameplates`), chat filters with `wow.say`, and slash commands with `wow.slash`. `wow.load()` loads the addon's files in TOC order into one namespace and `wow.login(saved)` runs `ADDON_LOADED` and `PLAYER_LOGIN`. A global the stub doesn't define reads as nil, as it would on a client without it. A frame's unknown key reads as nil too, unless it starts with a verb and a capital (`CancelButton`): then it reads as a method, so a part with such a key has to be made in the stub or the spec. Indexing it then fails with an error that says so.

Secret values are imitated too. `wow.secret(v)` makes one: arithmetic, ordering comparisons, indexing, calling and `#` on it raise an error, concatenating gives another secret, `type()` reports the hidden type and `issecretvalue()` is true. `wow.secretFight(true)` starts a fight in which the calls the client hides behave as they do in game: the player's aura queries return nothing, other units' auras, health, power and cast info come back secret, and so do cooldowns, usability and range (`C_ActionBar`'s cooldown keeps `isActive` and `isOnGCD`, as the client's does, when a spec has made `C_ActionBar`). The game's duration objects are `wow.duration(seconds)`: the time left runs with `wow.now` and is sampled through a curve (`C_CurveUtil.CreateCurve`, step or linear, `Evaluate`) as the game does; in a secret fight the calls a spec hands them out from give them back hidden (`wow.duration(seconds, true)`: every answer secret but `HasSecretValues`). A cooldown frame keeps the duration object it is given, and a status bar the one its timer runs on (`wow.state(frame).durationObject`, `.timer`). What the stub can't imitate is an error on `==` or on a truth test (`if secret then`), because plain Lua won't allow it; those mistakes still only show in game.

`tools/test/harness.lua` provides what specs are written in: `test`, `eq`, `ok`, `no`, `near` (a number within a tolerance), `raises`, `skip`, and `clean()`, which fails if any error was caught in the addon's scripts, timers or hooks, or if a module's `init` failed; and two readers, `said(pattern)` for the first line printed in chat with a pattern, and `tipLines(tooltip)` for a tooltip's lines as left and right words.

`tools/test/spec/lib/` holds what several specs share, each file `dofile`d at a spec's top: `items.lua`, the items the specs carry, put into `wow.items` (a spec that needs one different changes it afterwards), and `world.lua`, the busy world the smoke and secrets specs run (`World`: bags, spells, actions, a buff, a target in a fight; `Storm`: every event Serene listens to; `Through`: the events of a fight). The runner runs only the folder's own files as specs.

The specs:

| Spec | What it covers |
|---|---|
| `smoke.lua` | The whole addon: login, every module's refresh, every switch and setting, the debug commands, the mouse over every Serene frame, a long list of game events |
| `secrets.lua` | Fights with secret values, the long list of events among them, in several looks and settings; what can't be read in them dims no button, lights no hint and makes no buff missing, yours or a party member's |
| `settings.lua` | Settings agree across files: what files read is declared, every default and every `ns.STATE` key is used, no setting doubles as saved state, the panel, the setup and `/serene` touch real settings, `ns.RELOAD` agreeing with the comments and the switches' notes, a renamed setting carried over and the dropping of old keys |
| `chat*.lua`, `items.lua`, `bags*.lua`, `vendor.lua`, `mail.lua`, `tooltip.lua` | The logic of chat and loot lines, items (kinds of bags and their room, sections, the bags' cells in their sections, the player's marks), the bags with their rows of slots and tabs, make room and the menu, opening containers (BagOpen.lua), the merchant (junk, every stack of an item from the bags' menu) and full stacks (Stacks.lua), the mailbox (reading, collecting, locks, one mail by hand, the send page), and the tooltips |
| `dock.lua` | The row of windows to the left of the bags (Window.lua's dock): the bank first and the merchant's or the mailbox's after it, in that order whichever opened first, closing up when one hides, a window placed elsewhere left out, the mailbox's where the game's opens with the bags closed |
| `visits.lua` | The merchant's and the mailbox's windows through a visit, the same tests for both (Window.lua's stand): shown with the visit and gone with it, the game's window open out of sight, closing Serene's ending the visit through the game, the interaction manager's events of other kinds ignored, the setting switched in the middle of a visit, the game's panel layout |
| `actions*.lua`, `bars_*.lua`, `fade.lua`, `modes.lua`, `hints.lua` | The action button model, the bar modules, fading, rest mode, hints |
| `chat_card.lua` | The card over a player's name in the chat, hovered as the game tells the window: the speaker from the line's GUID, players remembered from chat, target, mouse, plates and /who (a /who line too), the level's age, your group (zone, offline, an unreadable connection not offline), guild roster and friends, `card` and `chat` off (nothing listened to), secret senders |
| `bars_cooldowns.lua` | A button's cooldown in each look (the game's sweep, the line, the ring) and by `barCooldown`, painted back after the game, the pet's sweep, the numbers by `barCooldownText` (the last seconds sampled by the game), the global cooldown left off the buttons and its line under Action Bar 1, a new look waiting for a fight's end, secret durations handed on |
| `bars_supplies.lua` | The supply macros: made when asked and put on the cursor, the best of each kind (conjured, level, your level, Well Fed food last, healthstones first, the smaller stack, what you can use), following the bags, the last one kept, never edited in a fight (`wow.blocked`) and caught up after, `barSupplies` off, a macro made by hand |
| `regen.lua` | The five-second rule's line: started by a cast and the mana it took (either first), growing with its notches and fading at five seconds, not for a drain, a free cast, another's cast or another power, ended by full mana, away while the bar shows no mana (unknown counts as mana), the spell's cost where the mana is secret, from the portrait's rim, `manaRegen` off, a power bar found late |
| `experience.lua` | A gain: `ns.XPGained` for five seconds, the game's bar never written; the copy of its fill standing in where it jumps (its art, colour, the gold run in, the sweep, the fill given back), the gold ahead where it moves itself, a level from the start, gains one after another, `xpGain` off, no bar found, the experience secret |
| `unit_auras.lua` | The target's and focus's containers: their unit, their three groups and filters (`!PLAYER` refused: every debuff), a refused group leaving the game's icons, their place and growth, the game's holder silenced, `UpdateAllAuras` on a new target or focus, the icons (sizes, round, picture and count handed over, the kind's ring on debuffs), a new look waiting for a fight's end, switched off, a secret fight |
| `inventory.lua` | The counts in item tooltips, written as the game writes them: another character's bags and bank, stacks added up, in the class's colour, you first and the others by name, nothing for your own bags alone, your bank once seen, the chat's link tooltip but not the comparisons, `bagCounts` and `bags` off; a character's entries remembered; a secret item id |
| `aura_icons.lua` | Auras.lua's icons for Serene's containers (`ns.AuraIcon`): a ring's width by the look, the debuffs' colours by kind (quiet or the game's), what your class can remove (learned afresh, the felhunter's), the plain icons sized and all laid out again when the look changes |
| `auras_plates.lua` | Auras.lua on nameplates (`wow.nameplates`): a plate's aura dressed (its icon on a face, round, the game's square border put away), the game's swirl made the darkening, auras arriving later found by the half-second look, the look followed, `auraPlates` off, frames that are no aura left alone, a secret fight |
| `flight.lua` | Flight times on the map's tooltips (classic's, summed by hops, flown), the band on a flight (under the top bar, sliding with the menu's words, the top bar kept through rest mode; or at the cast bar), learning a route, a client without ids, a loading screen on the way, the switch |
| `swing.lua`, `aura_frame.lua` | The swing timer's lines through swings and speed changes; Serene's buff frame: its groups and filters, short buffs learned, the missing buffs' place beside the top row |
| `party.lua` | The raid-style tiles as Party.lua dresses them (art away, colours, the hairline for your target and for aggro, the bars inside it, a tile made in a fight waiting for its end), their auras (groups, filters, place, following a new member, clicks through, the game's icons away), a party member's card, and secret fights |
| `cast_bar.lua`, `units.lua` | Your cast bar's look, colours, sizes and words, its time, lag and ticks, its flash and fade, with its numbers secret; a target card as Units dresses it: its colours, art away, portrait side and fill direction, PvP crest, mirrored heal prediction, the target of target held until a fight ends, its cast bar in its row and the overheal mark |
| `setup.lua` | The setup: when it opens (first login, an update, never again once seen), the presets, the reload at its end, and its lists agreeing with the panel and the TOC |
| `layouts.lua` | Edit Mode imitated as the game drives it (this client's enum names): every template placing what exists, a layout made on a copy of the player's own as the character's and put in place with a reload owed, another replacing it on their own again, the way back with the top bar and buffs, refused in a fight, with Edit Mode open or with the layouts full, a setting's value from another of the game's lists by its name, the chat narrowing on a narrow screen, the setup's cards (in place at once, the reload on leaving the page or closing the window, the setup again at the page it was going to), no page without Edit Mode |
| `top_bar.lua` | The money kept per character and the gold tooltip; the room in your bags on the band and on the menu band; the queues; zone, coordinates and clock with the compass off |
| `minimap.lua` | The compass's round buttons and the game's pieces on its ring: the mail, the calendar with its day and night, the game's day-and-night dial put away |
| `characters.lua` | Who you are for what Serene keeps per character (`ns.Me`, `ns.Who`): the first name and the surname, and what was kept under the first name alone taken over once |
| `client_rules.lua` | Rules of this client checked in the source, such as no `"TRILINEAR"` texture filter |
| `stub.lua` | The stub's own rules, where a spec could trip over them, and its secrets behaving as the client's |
| `captured.lua` | Chat lines and tooltips recorded from the real client (below), and `Capture.lua` itself |

When a test fails because the stub is too simple, improve the stub, or stub the missing piece at the top of the spec. When it fails because of the addon, fix the addon. A test's expectation should never be changed to match a bug. While working, run only the specs for the area you touched; run the whole suite and `check.py` once at the end.

GitHub runs `check.py` and the whole suite on every push to `main` or `dev` and every pull request (`.github/workflows/check.yml`), with the same versions of `lupa` and `luaparser`. It has no fixtures, so the tests that need them skip.

### Branches and releases

Work happens on `dev`; `main` holds what is released, and a release is merging `dev` into `main`. When the check and the suite pass, the same workflow packs the addon with the [BigWigs packager](https://github.com/BigWigsMods/packager) and uploads it to CurseForge:

- A push to `dev` uploads an **alpha**, named after the last tag, the commits since it and the commit (`v1.1.0-12-g3184e65`). CurseForge offers alphas only to players who ask for them.
- A push to `main` releases the TOC's `## Version`: it tags the commit `v<version>` and starts a run on that tag, which uploads a **release** and makes a GitHub release with the zip. If that tag exists already, nothing is uploaded, so raise the version on `dev` before merging. (The tag starts its own run because the packager won't pack a branch whose commit is tagged, and a tag pushed with the workflow's token starts no run by itself.)
- A tag pushed by hand uploads too, as an alpha or beta if its name says so.

The project is the TOC's `X-Curse-Project-ID`; the game version comes from its `Interface`, which the packager knows as the Forever client (`16xxx`). `.pkgmeta` names the folder in the zip and leaves out `docs/`, `tools/`, `README.md` and `CLAUDE.md` (dot files stay out on their own). The upload needs a CurseForge API token in the repository secret `CF_API_TOKEN`; without it the packager builds the zip and skips CurseForge.

If you change a large file with a script, check that each search string occurs exactly once before replacing it; many of these files repeat similar lines.

`tools/test/globalstrings.lua` holds the game's English sentences that Serene refers to, taken from the classic-era GlobalStrings. After a file starts using a new one, regenerate it with `python3 tools/test/gen_globalstrings.py`.

### Data from the real client

`/serene capture on` (Capture.lua) records the game's own chat sentences (loot, rolls, money, experience, reputation, system messages) and the lines of item tooltips into `SereneDB.capture`, until `/serene capture off`. What players write is never stored: for player chat it keeps only the shape of the message, the channel and flags, and whether it contained a link or a web address. To turn a capture into test data, play for a while, `/reload` so the game writes the SavedVariables file, then run `python3 tools/test/import_saved.py`. That writes `tools/test/fixtures/`: your saved settings, and the captured lines and tooltips. `run.py captured` replays them; without a capture those tests are skipped. The fixtures are not committed, because they contain character names.

`settings.lua` also logs in with `saved_settings.lua`, so the loading and every module run against a real `SereneDB` rather than only the defaults.

## Testing in game

`/reload` picks up Lua changes, and the settings that need a reload. New or changed `.tga` files need a full restart of the game.

Most problems on this client only appear in a fight, because of secret values and combat lockdown, so test in and out of combat; a training dummy or any mob will do. Many of the frames Serene restyles are Edit Mode systems, so try with Edit Mode open as well. `/fstack` names the frames under the mouse. For Lua errors, use BugSack and BugGrabber or turn on the game's script errors (`/console scriptErrors 1`). For "Serene has been blocked from an action" or "Interface action failed", turn on the taint log (`/console taintLog 2`): the game writes `Logs/taint.log` as it goes, a `/reload` starts it afresh, and each entry naming Serene carries the stack that led to it. Lines about `BINDING_*` globals, `CHAT_FRAME_TAB_*_ALPHA` and the windows in `UISpecialFrames` are expected and harmless. Not every block reaches the log, so Serene says each one in chat itself (the action the game refused, whether in a fight, the frame under the mouse, and the line of Serene's that made the call, or "the game's own code" when the game's code was refused for something of Serene's it read on the way: then `/serene debug taint` over the same frame names what) and keeps the last 20 in `SereneDB.probeBlocked` (Core.lua). A bag item button whose own parts (the template's methods, `SetItem`, `OnClick`...) come out written by an addon as it is made is said in chat too, with the time and whether in a fight, and kept with the stack that made it in `SereneDB.probeButtons` (Bags.lua's `Born`): one made in a fight comes out so, and food from it is refused until a reload.

## Debug commands

`/serene debug` prints one or more lines from each module, in the order below. Each module defines its own `ns.XDebug` function, and Core's `Debugs` names them all; the larger dumps further down are in its `Dumps`.

| Module | What it prints |
|---|---|
| Fade | needed, wanted and alpha per group; the frames found and those not used |
| Minimap | addon buttons in the panel, the LibDBIcon registry, queue-eye candidates |
| Chat | the selected window's rect, the Edit Mode box, widening |
| Hints | quiet state, buffs, the food check per button, the class-buff plan |
| ActionBars | dressed buttons, bars this client doesn't have |
| Ready | on/when, buttons found, how many are faint and why, which cooldown read was used |
| BarCooldowns | the cooldown look and numbers setting, the global line, buttons per look |
| BarKeys | learning on, keys bound, known, bright |
| Ranks | on/by itself, spells at top rank, old ranks waiting and on how many buttons |
| Reagents | on, the threshold, buttons low and which reagents |
| BarPing | on, the threshold, cooldowns followed, pings so far |
| BarSets | on, actions in the copy, how many left the bars, the sets |
| BarSupplies | on, the item chosen for each kind, which macros exist |
| BarUse | on, hours of play, slots followed, unused now, swaps suggested |
| BagOpen | each step of the last run of opening containers: each use, loot event, error and stop, with the time |
| Totems | on and your class, the totem bar shown, its page and elements, each totem button's slot and what it holds, whether each element's totem and its time can be read, the game's calls found |
| Experience | bar found, last mode, last fade |
| Swing | frames found and how, the CVar, attack state, speeds |
| Vendor | the ammo slot's item, the ammo taken as yours and where from, its family and stack, your quivers and pouches (bag, free slots, family), and what "fill quiver" would buy or why not |
| Mail | whether a mailbox is open, the mails read of all of them, whether the server has answered, the game's window and whether it is aside, the locks, collecting under way; the page shown, what is attached, the postage and what keeps a mail from going |
| Flight | on or off, the last map's destinations read by id or by name, the ids the client gives now, routes learned, the flight under way; each destination's route and time |
| Units | per frame: art, badges, emblems, portrait, side |
| CastBar | bars dressed and the game's fades found on each; your lag, measured or the game's |
| Auras | buttons dressed (yours, target/focus, plates); the nameplates up and how many of them are forbidden (out of addons' reach) |
| AuraFrame | Serene's buff frame or why it isn't used; counts per group; missing buffs; known short buffs; what you can dispel |
| UnitAuras | target/focus containers made, or why not |
| Party | tiles dressed and how many show power, groups restyled, tiles waiting for a fight to end |
| PartyAuras | tiles and cards with Serene's auras, the game's aura holders put away, the game's raid-frame icon CVars, the missing buffs shown, the lanes' sizes on one tile and one card (an empty one should be 0 wide), what you can remove, or why not |
| Bags | shown state, protected buttons, each bank tab with its size and the bag it holds |
| MenuBar | micro buttons with their labels and state |
| TopBar | geometry, alpha, mouse-over now and after 3 s, Fade's view of it |
| Toasts | anchor, alert systems found, and per toast its parts, icon, masks and any game art still showing |
| Layouts | the screen's size in units, the Edit Mode layout in use, Serene's template and the layout to go back to, what the last one couldn't place or narrowed |

Some words after `debug` produce larger dumps:

| Command | What it does |
|---|---|
| `/serene debug units [frame]` | every region and child of a unit frame (size, position, alpha, art, anchor), saved to `SereneDB.unitsDump`; any frame by its name or path, in any case: `compactraidframe1`, `partyframe.memberframe1` |
| `/serene debug auras` | the same as AuraFrame's debug line |
| `/serene debug mouse` | the frames under the mouse with their parents, saved to `probeMouse` |
| `/serene debug menu` | MenuBar's line only |
| `/serene debug totems` | Totems' lines only |
| `/serene debug glow` | the shown parts of the action button under the mouse, naming any glow Serene doesn't know, saved to `probeGlow` |
| `/serene debug taint [frame]` | the keys of a frame (named, or under the mouse) and of its parent that an addon wrote, and by whom, then the same for the game's globals a bag item's click reads (`issecurevariable`); which of the windows that send a right-click down the bank's branch are shown, and the keys an addon wrote on `BankFrame`, its `BankPanel`, `MailFrame` and `MerchantFrame`; saved to `probeTaint` |

## Getting data out of the client

Chat output is short and awkward to copy, so anything bigger is written into `SereneDB` from a debug command (`SereneDB.probeX = lines`). A `/reload` writes it to `WTF/Account/<account>/SavedVariables/Serene.lua`, where it can be read. Units clears its `unitsDump` at the next `init`; the `probe*` dumps from Auras and ActionBars stay in the file until you clear them, so remove them once read. Something that disappears before you could type a command can record itself shortly after it appears: Toasts describes each toast half a second after it shows, into a local table that `/serene debug` prints.

When something misbehaves, measure it this way before deciding on a cause. Behaviour that looks like the game's often turns out to be Serene's own, and the other way round.

## Reference sources

Blizzard's UI source for this build, other addons that run on this client, and the source of the game's strings are listed in [forever-client.md](forever-client.md#finding-out-what-the-client-does).

## Textures

`Media/*.tga` are 32-bit uncompressed TGAs with alpha: one colour throughout, the shape in the alpha. The scripts in `tools/media/` make them, in plain Python with no packages, sharing the file format in `tga.py`:

- `softdisc.py`: a white disc with a smoothly feathered edge, `AuraDisc`; `--size=` and `--feather=` bake one for another size, as for `WornDisc`: `--size=64 --feather=4.5`, about a screen pixel of feather at 14px.
- `discs.py`: the other discs and rings: `Disc`, `BadgeDisc`, `BadgeRim`, `DiscSoft`, `RoundMask` and `Ring`.
- `shapes.py`: `Pill`, `Track`, `Grip`, `ToastNotch` and `Blank`.
- `compass.py`: the minimap's `CompassRing` and `CompassShadow`.
- `panelmasks.py`: `HoleMask` (an opaque square with a round hole, used by Minimap's addon panel and by Units) and `DiscMask` (which together with it draws the panel's one-pixel arc).
- `badgesky.py`: the calendar badge's rim, sky, sun and moon (`CalendarRim`, `BadgeSky`, `IconSun`, `IconMoon`).
- `copyicon.py` and `lockicon.py`: the copy icon and the lock (`IconCopy`, `IconLock`).
- `roundglow.py`: the profile of `Glow.tga` turned into the round `GlowRound.tga`.

`Glow` and the icons `IconAddons`, `IconChannels`, `IconDown`, `IconMenu` and `IconTracking` have no script. `discs.py`, `shapes.py`, `compass.py`, `panelmasks.py` and `badgesky.py` write into `Media/`, or a folder given as the argument; the others take the output path, e.g. `python3 tools/media/softdisc.py Media/Out.tga`.

Some shapes are drawn several times over and shrunk with Pillow's Lanczos filter, which leaves a faint ripple just outside the edge. `draw.py` draws them the way Pillow does, step for step, so they come out the same to the byte without Pillow installed.

To check a change to a script, make its textures into a scratch folder and compare them with `Media/`: `python3 tools/media/compare.py /tmp/media` says which are identical and fails on any texel off by more than 2. Restart the game after changing a texture: `/reload` doesn't load changed textures.

Smooth round shapes come from soft edges baked into the texture, not from filtering; [forever-client.md](forever-client.md#textures) explains why, and which filter crashes this client.
