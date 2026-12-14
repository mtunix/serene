# Architecture

Serene is nearly sixty Lua files that share one namespace. Most of them take a piece of the game's interface (the chat, the unit frames, the action bars) and restyle it in place; a few build windows of their own (bags, bank, merchant, mailbox, the menu band, the buff frame). This page covers what all of them have in common: how they load, how settings and saved data work, the helpers in `Core.lua`, the usual shape of a module, and the handful of techniques you'll see in nearly every file. The area pages assume you've read it, and it assumes you've read [forever-client.md](forever-client.md), which explains the client these techniques work around.

## Files and the namespace

Every file starts with `local ADDON, ns = ...` (or `local _, ns = ...`). `ns` is the addon's private table and the only way files talk to each other: a file puts a function on it (`ns.Items`, `ns.ShowTip`) and others call it.

Serene creates very few globals: the saved variables (`SereneDB`); the `/serene` slash command (`SLASH_SERENE1`); for the key bindings in `Bindings.xml`, their labels (`BINDING_HEADER_SERENE` and the `BINDING_NAME_SERENE_*` strings, set in Fade, Names and Tracker) and the functions they call (`Serene_Peek`, `Serene_ToggleTracker`, `Serene_ToggleNames`); and named frames such as `SereneTopBar`, `SereneAuras` and `SereneBags`, which other files look up by name. `tools/check.py` fails on any other global a file assigns.

Most files start by copying the helpers they use into locals, e.g. `local Safe, Clean = ns.Safe, ns.Clean`. Lua resolves a name that isn't a local in scope as a global, so a local function used above the line that defines it is `nil` when it's called. `tools/check.py` catches that too.

## Loading

`Core.lua` loads first and sets up the module list. Every file that does something at login ends by registering itself:

```lua
table.insert(ns.modules, { init = Init, refresh = Refresh })
```

`Actions.lua`, `Items.lua`, `Window.lua` and `Layouts.lua` are the exception: they are libraries that other files call, with nothing to set up, so they don't register. Nor do `BagMenu.lua`, `BagSlots.lua`, `BagRoom.lua`, `BagOpen.lua`, `MailSend.lua` and `UnitHeals.lua`, which Bags, Mail and Units drive, nor `FlightTimes.lua`, Flight's data.

On `ADDON_LOADED`, Core notes whether `SereneDB` existed at all (`ns.fresh` is true on the account's first login, for the setup), lets go of every saved key that is neither a setting nor in `ns.STATE` (below), fills `SereneDB` from `ns.DEFAULTS` (the `Fill` function recurses into nested tables and never overwrites a value the player already has), and sets `ns.db = SereneDB`. Before it lets go, a setting saved under an old name has its value carried to its new one (`RENAMED` maps old key to new: `vendor` → `buyStacks`), so the player's choice survives the rename. After filling, a word setting saved with a word that isn't one of its choices (`auraTime`, `unitBorder`) goes back to its default.

On `PLAYER_LOGIN`, Core calls each module's `init` in TOC order, each inside `pcall`. A module that fails prints its error in red and the rest carry on. `init` builds frames and installs hooks; it runs once. `refresh` is optional and re-applies settings. `ns.Refresh()` calls every module's `refresh` (also inside `pcall`) and runs after every `/serene` switch and every change in the settings panel.

## Anatomy of a module

CastBar.lua is a typical restyle, about 800 lines, and most files follow its shape.

The header comment says what the player sees, which settings exist and which `/serene` words apply. Below it come constants (sizes, colours, the candidate frame names in `NAMES`) and the file's own state: `dressed`, a table mapping each game cast bar to the parts Serene made for it; `holding`, the guard described below; `hidden`, a frame that is never shown, used as a parking place for the game's art; and `active`, set once the module has started.

`Init` returns at once if the module's setting (`castBar`) is off, which is why that setting needs a reload. Otherwise it calls `DressAll`, which looks for the bars by name and through Edit Mode's registry, and registers `PLAYER_ENTERING_WORLD` so a pet's or vehicle's bar that appears later gets dressed too.

`Dress(bar)` does the real work, once per bar. It finds the bar's icon, text and fill, then goes through its steps: `Tuck` moves the game's art onto `hidden`, `MakeParts` adds Serene's glass, hairline, spark, time, lag and flash, and `FindFades` finds the fading parts of the game's own fade animations, so `Retime` can give them Serene's pace. With all of it recorded in `dressed[bar]`, `HookGame` hooks the game's setters on the bar (`SetStatusBarColor`, `SetStatusBarTexture`, `SetSize`, `SetWidth`...) so that whenever the game repaints or resizes the bar, Serene's `Paint` and `Layout` run straight after it, and the game's own methods for ending a cast so the flash follows them. Its `OnUpdate` hook calls `Tick`, which moves the spark with the fill and writes the time. From then on the game drives everything; Serene only reacts.

`Refresh` re-runs `Paint`, `Layout` and `Retime` on every dressed bar, which is how settings like the height and width apply without a reload. `ns.CastDebug` prints which bars were found for `/serene debug`, and the file ends with the `table.insert(ns.modules, ...)` line.

Larger files add more of the same pieces: an events frame that schedules a scan for the next frame, a polling ticker for changes the game doesn't announce, a `pending` flag for work that has to wait until a fight ends. The sections below explain each.

## Settings and saved data

`ns.DEFAULTS` in `Core.lua` lists every setting with its default and a one-line comment. It's the reference for what a setting does. For a word setting the comment lists its choices in quotes (`castText = "in", -- "in" the bar, "under" it, or "none"`); the tests read those quotes, so keep that form.

Modules read booleans with `ns.On(key)`, which falls back to the default before `ns.db` exists, and everything else straight from `ns.db`. A setting that applies live is re-read in the module's `refresh`. Some settings only take effect after a `/reload`, because the module either returns early from `init` when it's off or installs `hooksecurefunc` hooks, which can't be removed. They are listed once, in `ns.RELOAD` in `Core.lua`: the settings panel offers a reload when one of them changes, and the setup ends with one if any did.

Adding a setting means: an entry in `ns.DEFAULTS` with its comment, the module reading it, a control in `Settings.lua` (which binds controls to settings by a path string, `"fade"` or `"groups.bars"`; a control for a setting that needs a reload says so in its note), and optionally a word for `/serene` in Core's `SWITCHES` and `ORDER` and, when the word differs from the setting's key, `KEYS`. The `Toggle`, `Choice` and `Slider` calls in `Settings.lua`'s pages show how a control is declared; [shell.md](shell.md) describes the panel. A setting that needs a reload also goes in `ns.RELOAD`, its comment in `ns.DEFAULTS` says "a reload" and its switch's note "reload" (`tools/test/spec/settings.lua` checks the three agree); a new feature for the players who already have Serene gets its rows in the next version's entry of Setup.lua's `NEWS` (see [shell.md](shell.md#setuplua)).

`SereneDB` also holds data that isn't a setting. A few of these have an empty default in `ns.DEFAULTS` so `Fill` creates them (`inv`, `bagPins`, `bagCats`, `bagKeep`, `hintLast`); the rest are created by their module when first needed and are listed in `ns.STATE` in `Core.lua`:

| Key | Kept by | What it holds |
|---|---|---|
| `inv` | Bags | every character's bags, bank, money and class, as realm → name → data |
| `gold` | TopBar | every character's money, as realm → name → `{ money, class }` |
| `bagPins`, `bagCats`, `bagKeep` | Items | sections given to items (by item id), your own sections (a list), items never suggested by "make room" |
| `hintLast`, `keyLearn`, `ranks`, `barSetsBy`, `barUseBy`, `supplies` | Hints, BarKeys, Ranks, BarSets, BarUse, BarSupplies | per character, keyed `"Realm-Name"` (`ns.Who`) |
| `toastAt`, `auraAt`, `auraDebuffFree`, `topPos`, `bagsPos`, `bankPos` | Toasts, AuraFrame, TopBar, Bags | where you dragged something |
| `mailLocks` | Mail | the mails, senders and kinds kept in the mailbox when collecting |
| `mailRecent` | MailSend | per realm, the names last written to |
| `flightTimes` | Flight | each route's time as flown, by the points it passes |
| `flightNow` | Flight | the flight under way, taken up again after a `/reload` on it |
| `auraShortSpells` | AuraFrame | buffs seen to be short, by spell id |
| `settingsPage` | Settings | the panel page last open |
| `layoutsBy` | Layouts | per character (`ns.Who`): the template of Serene's layout, the player's own layout to go back to, where they had the top bar and the buffs, and their `compassBand` |
| `setupSeen` | Setup | the newest version whose news has been shown |
| `setupResume` | Setup | the page to open the setup at after a layout's reload, the one it was going to |
| `partyGameIcons` | PartyAuras | the game's raid-frame icon options, given back when Serene's party auras go |
| `namesSaved`, `namesKeyGiven`, `tipCompare`, `tipCompareDone`, `merchantNoted`, `bagsNoted` | Names, Tooltip, Vendor, Bags | one-time flags and values to give back |
| `unitsDump`, `probeMouse`, `probeGlow`, `capture`, `capturing` | Units, Auras, ActionBars, Capture | debug dumps and captured test data |
| `probeBlocked`, `probeTaint` | Core | the last actions the game blocked Serene from, and what `/serene debug taint` found ([workflow.md](workflow.md#testing-in-game)) |
| `probeSamples` | AuraFrame, PartyAuras | what Edit Mode's aura samples came to each time it opened and closed, and why they couldn't be drawn, with the stack ([auras.md](auras.md#edit-modes-samples)) |
| `probeButtons` | Bags | the last bag item buttons born with the game's own parts written by an addon, with the code that made them ([workflow.md](workflow.md#testing-in-game)) |

A character's name in these keys is `ns.Me`'s: the first name and the surname, since on Forever only the two together are one character ([forever-client.md](forever-client.md#things-only-this-client-has)). At login, before the modules' `init`, Core's `Adopt` moves an entry kept under the first name alone to the full name, unless the full name has one already, and drops the old entry, so another character with the same first name starts afresh. Of BarSets' entry only the named sets go along: its copy of the bars was each such character's in turn, so its `lost` would hold the other one's spells, and the copy is taken again at that login.

Saved data must never reuse a setting's key: `barUse` is BarUse's on/off switch, so its per-character data lives under `barUseBy`. A key that is neither a setting nor in `ns.STATE` is dropped at every login, so new saved state must be added there. `tools/test/spec/settings.lua` fails on anything a file reads that is neither a setting nor in `ns.STATE`, and on an `ns.STATE` key no file uses.

## Shared helpers in Core.lua

The palette is a few colours used everywhere: `ns.SOFT` (warm white for text), `ns.MUTED` (grey for quiet detail), `ns.GOLD_TEXT` (the game's gold), `ns.INK` (the dark glass) and `ns.LINE` (soft gold for hairlines). `ns.SOFT_RGB` and `ns.MUTED_RGB` are the first two as number triples. `ns.GOLD_RGB` is not `GOLD_TEXT`'s triple but the hairlines' softer gold at full strength, for gold fills, words and rules; `ns.LINE` is the same gold at alpha 0.45. `ns.ClassHex(class)` gives a class's colour as a text colour code (an addon's `CUSTOM_CLASS_COLORS` first, warm white for an unknown class).

`ns.Pixel(region)` returns the size of one physical screen pixel in the region's own units, so a line drawn with it stays one pixel thick at any UI scale. `ns.Hairline(frame, color, layer)` uses it to draw a 1px border just inside a frame; call `:Fit()` on the result again when the scale changes. `ns.Band(frame, dark, rule, fade)` draws the bands' glass (the top bar, the menu's words, a flight): dark across the middle, fading out at both ends, a gold rule along the bottom, returned as its three parts; `ns.Gradient` fills a texture with a colour fading across it. A gradient carries its opacity in its own colours and ignores `SetAlpha`, so fading one means calling `ns.Gradient` again with new alphas ([forever-client.md](forever-client.md#textures)).

The rest are for reading the game safely:

| Helper | What it does |
|---|---|
| `ns.Safe(fn, ...)` | Calls `fn` in `pcall`, returns its results or nil |
| `ns.G(name)` | One of the game's globals by name, or nil where this client hasn't it; a name looked up this way needn't be in `tools/globals.txt` |
| `ns.GetVar(name)`, `ns.SetVar(name, value)` | Reads (clean, or nil) and writes a CVar through `C_CVar` or the old globals, whichever this client has |
| `ns.Clean(v)` | `v`, or nil if it is a secret value |
| `ns.IsSecret` | `issecretvalue`, or a stand-in that always says false |
| `ns.Over(frame, ...)` | `IsMouseOver` that can't error and is false for hidden frames |
| `ns.Approach(cur, target, elapsed, fadeIn, fadeOut)` | One step of a fade toward `target` |
| `ns.IsRegion(v)`, `ns.IsTexture(v)`, `ns.IsFontString(v)` | Whether a value found among a frame's keys is a region, a texture, a text |
| `ns.Me()`, `ns.Who()` | The realm and your name with its surname; the two as `"Realm-Name"`, the key of the per-character stores |
| `ns.Silence(frame)` | Makes one of the game's frames unseen and too small to catch the mouse, again whenever the game resets it (see below) |
| `ns.OnEditMode(fn)` | Calls `fn(true, from)` as Edit Mode opens and `fn(false, from)` as it closes, from the game's `EditMode.Enter` and `EditMode.Exit` callbacks and from its window being shown and hidden; either may come first, and `fn` hears both (AuraFrame and PartyAuras show their samples) |
| `ns.Print(text)` | A line in chat, headed "Serene" |
| `ns.Traced(problem)`, `ns.Keep(key, line)` | An error handler for `xpcall` that adds the stack; a line kept in the saved data under a probe's key, the last five with the time |
| `ns.KeyFor(which)`, `ns.Bind(action, key)`, `ns.Unbind(action)`, `ns.KeysOf(action)`, `ns.KeyText(key)` | The key suggested for this keyboard; one key given to a binding, or none; a binding's keys, a key as the game writes it ([shell.md](shell.md#keys)) |

`/serene` on its own opens the settings panel, `/serene help` lists the switches, and `/serene debug` calls every module's `*Debug` function. The debug words are listed in [workflow.md](workflow.md).

## Working with the game's frames

### Restyle, don't rebuild

Serene finds the game's frame and changes only how it looks: textures, colours, alpha, fonts, the points of the frame's own child regions, and extra textures of its own on top. The game keeps filling, showing, hiding and placing the frame, through Edit Mode where it applies. That's what keeps Serene working in combat, in Edit Mode and through the game's own updates, and it's the default for anything new. Bags, bank, merchant, mailbox, the menu band and the buff frame are Serene's own windows because they do things the game's frames can't. Replacing another game frame is a design decision, not an implementation detail.

### Finding the parts

This client's frames differ from both retail and classic in their key names, and nothing documents them. So the code searches rather than hardcodes: `rawget` over a list of candidate keys, recursing into known holder keys; the old `_G[name .. suffix]` globals as a fallback; shape tests such as "a square texture of 48px or less whose texture is secret is an aura icon"; and Edit Mode's registry (`EditModeManagerFrame.registeredSystemFrames`, matched on `system == Enum.EditModeSystem.X`), as CastBar's `DressAll` does. It uses `rawget` rather than `frame.key` because some of these frames have `__index` metatables.

### Putting the game's art away

Serene never calls `Hide()` on the game's regions, because the game calls `Show()` on them again. Depending on the region it uses one of these instead:

| Technique | Used for | Where |
|---|---|---|
| Alpha 0, held there by hooks | Regions the game keeps re-showing or re-fading | Units and Party (`PutAway`), MenuBar (`Away`), ActionBars |
| Reparented to a frame that's never shown | Art with animations, which would restore its alpha | CastBar, Chat and Minimap (`Tuck`, into `hidden`), Toasts (`PutAway`, into `attic`) |
| Silenced: alpha 0 and scale 0.01, re-applied from `SetAlpha`/`SetScale` hooks | Frames that must stay shown and keep working but must not catch the mouse | The game's aura containers (AuraFrame, UnitAuras), through `ns.Silence` in Core |
| The whole window reparented into a hidden frame | Bag windows: `IsShown()` still reports true, so the game's open/closed state can drive Serene's | Bags |
| Alpha 0 and moved off-screen | A window that has to stay really open, with its right-click selling, confirmations and closing | `ns.Window.Aside` in Window.lua: Vendor (MerchantFrame) and Mail (MailFrame) through `Window.Stand`, which keeps the window aside for a visit and out of the game's panel layout; Bags (the game's bank page, while it buys a new bank's first tab) |

Function names aren't consistent between files, so read the function before assuming what it does. `PutAway` holds alpha at 0 in Units.lua and Party.lua but reparents into an attic in Toasts.lua; `Hold` sets alpha 0 in Units and Party but saves a region's points in Stacks; `Look` is the aura look in Auras and PartyAuras but the pass over what to show in Fade, Hints and Ready; `Words` and `Text` mean something different in nearly every file that has one.

### The `holding` flag

When Serene hooks one of the game's setters to keep a region the way it wants, say `hooksecurefunc(region, "SetAlpha", ...)` to hold it at 0, its own calls to that setter would trigger the hook as well. Files that do this keep a file-local flag:

```lua
local holding = false -- (Serene's own calls, not heard by its hooks)
holding = true; region:SetAlpha(0); holding = false
-- and in the hook: if holding then return end
```

The flag is called `holding` in every file that has one (CastBar, Units, Party, Auras, BarCooldowns, Tooltip, MenuBar, Tracker, Toasts, Chat, and `ns.Silence` in Core); ActionBars' key texts each keep their own. Every new `Set*` call on a hooked region needs the same wrapping, or the hook can recurse or keep re-laying out the frame. The small helpers that do the wrapping are CastBar's and Units' `Place` and `Size`, CastBar's `Font` and `Paint`, Units' and Party's `Hold`, Units' `GiveBack`, MenuBar's `Away`, and the setters in Auras.lua (`Font`, `Tint`, `Flatten`, `SwipeColor`). They all set the flag back to false rather than restoring the previous value, so they can't be nested.

### Hooks, never replacements

Serene only post-hooks the game's functions with `hooksecurefunc`. A post-hook runs after the game's code and doesn't taint it; assigning over a Blizzard function would. The exceptions are places the game leaves open to addons: `GetMinimapShape` (Minimap.lua, for the square edge), the `CHAT_FRAME_TAB_*_ALPHA` constants (Chat.lua), and the minimap's `OnMouseWheel` script, which Minimap.lua sets only when the game hasn't set one. Hooks can't be removed, so each one first checks the setting or an `active` flag before doing anything.

### Waiting a frame

The game often updates its buttons after the same event Serene is listening to. Code that needs the game's result therefore runs on the next frame, through `C_Timer.After(0, ...)` or a one-frame ticker that folds many events into a single refresh. Auras' `Request`, Bags' `Dirty`, Units' `Watch` and ActionBars' `QueueSlots` all work like that.

### Polling as a safety net

Some changes fire no event: the target of target changing, a mob being tapped, the game re-showing art, a new chat window, a button the game moved back. A few cheap periodic checks catch them:

| Module | What it checks | How often |
|---|---|---|
| Units | colours | 0.25 s |
| Chat | line alignment; re-dressing windows | 0.25 s; 2 s |
| Fade | collecting the frames it fades | 3 s |
| Minimap | gathering addon buttons | 2 s |
| MenuBar | layout | 1 s |

Each one caches the last state and returns early when nothing changed. Don't put a sweep over all frames (`EnumerateFrames`) on a timer: there are around 21,000 of them and it causes visible hitches.

## Secret values

In combat the client hands addons many values as secrets: the player's aura data, health and power in some cases, frame sizes, and more ([forever-client.md](forever-client.md) lists what is known). A secret can be passed on to a widget method, but comparing it (even `~= nil`), doing arithmetic with it or using it as a table key raises an error. The code deals with this in a few consistent ways:

- Values are read through `Clean(Safe(...))`, which turns a secret into nil, and nil means "unknown". Unknown is never taken as a fact: buffs that can't be read are not "no buffs", so nothing glows for a missing buff, and unreadable health is not "hurt".
- When the table itself might be secret, fields are read inside a closure: `Clean(Safe(function() return data.spellId end))`.
- Values that only need to be displayed are passed straight back to the game without being looked at. Auras.lua hands the game's border colour back through `SetVertexColor`; Units hands overheal to `SetAlphaFromBoolean`.
- Where possible the game does the work through its secret-safe APIs: AuraContainer filling Serene's widgets, `SetDurationCooldown`, `SetDurationText` with a colour curve, `AddDispelTypeTexture`, `SetAlphaFromBoolean`, and `UnitGetDetailedHealPrediction` with a calculator.
- Some code keeps the last clean value; Chat remembers each window's last readable width.

## Combat lockdown

While `InCombatLockdown()` is true, protected frames can't be moved, shown, hidden or have their attributes changed. That covers action buttons, secure unit frames like the target of target, secure buttons and, on this client, bag item buttons. `SetAlpha` is still allowed, which is why Fade works by changing opacity. Its one exception is the minimap: the engine can't draw the map half-transparent, so Fade hides and shows the `Minimap` frame itself.

Anything that would touch a protected frame in combat waits for the fight to end:

```lua
if InCombatLockdown() then pending = true return end
-- on PLAYER_REGEN_ENABLED: if pending then pending = false; Apply() end
```

`PLAYER_REGEN_DISABLED` fires just before lockdown starts, so it's the last chance to hide secure things; AuraFrame and PartyAuras hide their ghost buffs there. A protected frame also must not be anchored to something Serene moves in combat, which is why the target of target hangs from TargetFrame itself rather than from Serene's bars.

## State on game frames, and secure actions

Taint is how the game keeps addon code away from protected actions. Anything an addon writes (a global, a field on a frame, a replaced function) is marked as tainted, and if the game's own secure code later reads tainted data during combat, it refuses the protected action, which shows up as "Interface action blocked" or a button that does nothing.

So the code is careful about where it keeps its own state for a game frame. The aura files keep it in their own tables keyed by the frame: `dressed[button]` in Auras.lua, and `made` in AuraFrame.lua and UnitAuras.lua, which is weak-keyed because the containers' icons come and go. Elsewhere it is stored on the frame itself under a `serene` prefix so it can't collide with the game's keys: `sereneColor` on unit frame bars, `sereneCell` on bag buttons, `sereneGlass` and `sereneCue` on tooltips, `sereneRoom` on chat windows. Never write an unprefixed field onto a game frame, and prefer a table of your own for frames the game treats as secure.

Secure actions go through the game's own buttons. MenuBar's words are `SecureActionButtonTemplate` buttons with `type="click"` that click the hidden micro buttons; Bags uses the game's `ContainerFrameItemButtonTemplate`; the ghost buffs are secure buttons with `type="spell"`. Purchases that need a confirmation go through the game's own dialogs: Vendor's `Proxy` stands in for a merchant button so `MerchantFrame_ConfirmExtendedItemCost` can be used, and bank tabs are bought through a button of the game's `BankPanelPurchaseButtonScriptTemplate`, whose click puts up the game's own question (BagSlots.lua). A new bank's free first tab is bought by the game's own bank page, which Bags.lua lets the game show, out of sight, until the bank has a tab.

## How the files depend on each other

Fade decides how visible each part of the interface is: it sorts frames into groups, works out each time it updates whether a group is needed, and moves the group's opacity toward full or toward the `rest` setting (see [shell.md](shell.md)). Nothing tells Fade to wake up; it asks other modules:

| Function | From | Answers |
|---|---|---|
| `ns.XPGained` | Experience | experience was just gained |
| `ns.HintRevealBars` | Hints | which bars a glow should bring back |
| `ns.TopNeeded` | TopBar | whether the top bar should show |
| `ns.QueueFrames`, `ns.CompassParts`, `ns.CompassOpen`, `ns.CompassDecor` | Minimap | the queue eye, the compass parts, whether the addon panel is open |

It also fades `SereneAuras`, `SereneDebuffs`, `SereneTopBar` and `SereneMenuBar`, looked up by name.

Two libraries answer questions several files need to agree on, so those files ask them instead of reading the game again:

- `ns.Actions` (Actions.lua) knows the action buttons and their slots: which buttons exist (whether or not Serene's action bars are on), the slot a button shows, what a slot holds (`What`, in a stable form that BarUse saves), what it casts, and whether it's usable, in range, in use, on cooldown or procced. ActionBars, Ready, Hints, BarCooldowns, BarPing, BarUse, BarSets, Ranks, Reagents and Totems use it. See [action-bars.md](action-bars.md).
- `ns.Items` (Items.lua) reads bag slots and the bank's containers, decides an item's section in the bags and sorts the bags' cells into their sections. `IsJunk` means "shown under Junk", so the merchant sells exactly what the bags show there. It also gives sell prices, coin text, what kind of room a bag holds and the room left in the bags (one count for every file), and keeps the player's marks on items: the section given an item, their own sections, and what "make room" never suggests. The bag files, Inventory, Vendor, Stacks, Mail, MailSend, Tooltip, TopBar and MenuBar use it. See [bags-merchant.md](bags-merchant.md).

Neither moves or changes anything in the game; Items keeps only the player's marks on items. `ns.Inventory` (Inventory.lua) is the store beside them: what every character carries, kept and shown by Bags, and read by Mail and MailSend for your characters' names; Inventory.lua itself adds the counts to item tooltips. `ns.Window` (Window.lua) holds what Serene's own windows share: the glass, words, lists and one-frame draws, and the game's windows set aside out of sight (`Aside`, `Stand`). Bags, BagSlots, BagRoom, BagMenu, Vendor, Mail, MailSend and TopBar's menu use it ([bags-merchant.md](bags-merchant.md#windowlua-what-the-windows-share)).

The other exports:

| Export | From | Used by |
|---|---|---|
| `ns.IsPeeking` | Fade | Modes, Ready, Tooltip |
| `ns.SetupOpen` | Setup | Fade (everything in sight on the layouts' page), Modes (no rest while the setup is open) |
| `ns.FadeTopDebug` | Fade | TopBar (its debug line: the top bar as Fade sees it) |
| `ns.ModeNow` | Modes | Hints |
| `ns.HintsDirty` | Hints | Modes, Settings, Setup |
| `ns.MissingClassBuffs` | Hints | AuraFrame (ghost buffs) |
| `ns.MissingGroupBuffs` | Hints | PartyAuras (a member's ghost buffs) |
| `ns.HintSoon`, `ns.HintGlow` | Hints | ActionBars |
| `ns.HintButtons` | Hints | ActionBars (its own glow on them), Ready (kept at full) |
| `ns.HINT_FAINT` | Hints | ActionBars, Totems (one strength for the still glow of something running out) |
| `ns.MakesWellFed` | Hints | BarSupplies |
| `ns.BarStyleOf`, `ns.BAR_RIM` | ActionBars | BarCooldowns, BarPing, Totems (a button's look; its ring's distance from the icon) |
| `ns.BarsEach` | ActionBars | BarCooldowns, BarKeys (every dressed button) |
| `ns.BarsKey` | ActionBars | BarKeys (a key's colour again, once learnt or being learnt) |
| `ns.BarsOwnGlow` | ActionBars | Hints (a look that lights its own glow) |
| `ns.BarsEdge` | ActionBars | Totems (the line or ring painted again once a button has its element) |
| `ns.StepCurve` | ActionBars | BarCooldowns, Totems (a curve the game samples for the last seconds) |
| `ns.BarPill` | ActionBars | Ranks, BarSets (the quiet button over the bars) |
| `ns.BAR_KEYS` | ActionBars | Settings (the bars and their names) |
| `ns.CooldownLook` | BarCooldowns | ActionBars (a button's cooldown in its look) |
| `ns.KeyLook` | BarKeys | ActionBars |
| `ns.OnBarPress` | BarKeys | BarUse |
| `ns.ReagentLow` | Reagents | Vendor (a reagent the merchant sells that runs low) |
| `ns.BarSetsMine` | BarSets | BarUse |
| `ns.BarSetSave`, `ns.BarSetLoad` | BarSets | Settings, and `/serene sets` in Core |
| `ns.SUPPLY_KINDS`, `ns.SupplyPickup` | BarSupplies | Settings; `SupplyPickup` also `/serene supply` in Core |
| `ns.BarUseFaded` | BarUse | Ready |
| `ns.BarReview`, `ns.BarUseUnkeep` | BarUse | Settings; `BarReview` also `/serene review` in Core |
| `ns.TotemTint`, `ns.TotemLook` | Totems | ActionBars (a totem button's colour; its parts placed for a new look) |
| `ns.ShowTip`, `ns.HideTip` | Tooltip | most files with a tooltip of their own |
| `ns.TipHint` | Tooltip | Bags, BagSlots, BarSets, ChatCard, ChatLines, Mail, MailSend, Minimap, Ranks, TopBar |
| `ns.TipHints`, `ns.TipLater` | Tooltip | Stacks |
| `ns.chat` | Chat | ChatLines, ChatShell (only exists if `chat` was on at login) |
| `ns.ChatBox` | Chat | ChatShell (a window's Edit Mode box) |
| `ns.FormatMatch` | ChatLoot | Chat, ChatCard, Mail |
| `ns.RollTooltip` | ChatLoot | Chat (a roll's link under the mouse) |
| `ns.LinesPolish`, `ns.ChatFadeIn`, `ns.UrlTooltip` | ChatLines | Chat (a window's lines, a new line's fade, a web address under the mouse) |
| `ns.PlayerCard` | ChatCard | Chat (a player's name under the mouse) |
| `ns.ShellDress`, `ns.ShellOver` | ChatShell | Chat, ChatLines (the window's look again; the mouse over its controls) |
| `ns.QueueShown`, `ns.OpenCalendar` | Minimap | TopBar |
| `ns.Coordinates`, `ns.Clock`, `ns.ZoneColor` | Minimap | TopBar (the same place, time and zone colour, with the compass off) |
| `ns.MinimapEdge` | Minimap | Settings, and `/serene edge` in Core |
| `ns.ToastMove`, `ns.ToastReset`, `ns.ToastTest` | Toasts | Settings, and `/serene toasts` in Core |
| `ns.PlayerPowerBar`, `ns.PlayerPortrait` | Units | Regen |
| `ns.UnitHealthColor`, `ns.UnitPowerColor` | Units | Party (defined at load, so with `units` off too) |
| `ns.UnitHeals` | UnitHeals | Units |
| `ns.DressUnitCast`, `ns.LayoutUnitCast` | CastBar | Units |
| `ns.Unmask` | CastBar | Units (the game's mask taken off a bar's fill) |
| `ns.CAST_WIDTH_GAME`, `ns.CAST_FONT_AUTO` | CastBar | Settings |
| `ns.AuraStyle` | Auras | AuraFrame, UnitAuras, PartyAuras (the aura look and its colours) |
| `ns.AuraIcon` | Auras | AuraFrame, UnitAuras, PartyAuras (an icon's parts, made and dressed in that look; Edit Mode's samples on them) |
| `ns.SereneAuraFrame` | Auras | AuraFrame |
| `ns.AuraContainers` | Auras | UnitAuras |
| `ns.AURA_FONT_AUTO` | Auras | AuraFrame, Settings |
| `ns.AuraIconMaker`, `ns.AuraIconsDress` | UnitAuras | PartyAuras (the same icons, sized for a tile or a card; the maker hands back an icon's parts, for Edit Mode's samples) |
| `ns.AuraKindColors` | AuraFrame | UnitAuras |
| `ns.AuraCanRemove` | AuraFrame | PartyAuras |
| `ns.AuraMove`, `ns.AuraReset` | AuraFrame | Settings; `AuraMove` also `/serene aurasmove` in Core |
| `ns.PartyAurasTile`, `ns.PartyAurasPlace` | PartyAuras | Party (each tile it dresses, and lays out again) |
| `ns.PartyFloor` | Party | PartyAuras (where a tile's health bar starts) |
| `ns.MerchantBuyStack` | Stacks | Vendor |
| `ns.bags` | Bags | BagSlots, BagRoom (the windows' measures, words and refresh) |
| `ns.BagSlotsRow`, `ns.BankTabsRow`, `ns.BagSlotsHover`, `ns.BankTabsDebug` | BagSlots | Bags |
| `ns.BagRoom` | BagRoom | Bags |
| `ns.BagOpen` | BagOpen | Bags (the menu's rows for opening containers) |
| `ns.VendorRows` | Vendor | Bags (the menu's row for selling every stack of an item, at a merchant) |
| `ns.BagMenu`, `ns.BagMenuHide` | BagMenu | Bags, Mail, MailSend |
| `ns.mail` | Mail | MailSend (the window's measures) |
| `ns.MailSend` | MailSend | Mail (the send page: made, shown, drawn, told the events) |
| `ns.MailAttachAll` | MailSend | Bags (Shift-right-click on an item at the send page) |
| `ns.FlightTimes` | FlightTimes | Flight (classic's times, by flight point ids) |
| `ns.FlightOnTop` | Flight | TopBar (a flight's band under it keeps it in view) |
| `ns.fresh` | Core | Setup |
| `ns.RELOAD` | Core | Settings, Setup (the settings that take a reload) |
| `ns.SettingsRows`, `ns.SettingsKit`, `ns.SettingsApply` | Settings | Setup (`SettingsKit`: the panel's controls, `Key` among them, and its `Label`) |
| `ns.OpenSettings` | Settings | Core (`/serene` on its own) |
| `ns.OpenSetup` | Setup | Core (`/serene setup`, `/serene news`, `/serene layout`), Settings |
| `ns.LAYOUTS`, `ns.LayoutReady`, `ns.LayoutNow`, `ns.LayoutPick`, `ns.LayoutBack`, `ns.LayoutChanged` | Layouts | Setup (the layouts' cards; a reload owed) |

Core's `/serene` also calls a few functions no other file uses (`ns.CopyHistory`, `ns.BarSetList`, `ns.BarSetDelete`, `ns.BarSetsRestore`, `ns.Capture`, `ns.PingTest`), and each module's `ns.XDebug` and the larger dumps ([workflow.md](workflow.md#debug-commands)), which it looks up by name in `Debugs` and `Dumps`.

Exports are defined when a file loads, and callers look them up when they need them and check for nil, so load order rarely matters. The exceptions are things created in `init`: `ns.chat`, and the named frames Fade collects (it re-collects them every 3 seconds for that reason).

Some `ns.*` names exist only so the tests can reach a file's locals (`ns.LootRead`, `ns.FadeStep`, `ns.CastParts`...). They're marked `-- (tests)`.

## Code style

Functions are named with short English verbs: `Dress`, `Place`, `Silence`, `PutAway`, `Tuck`, `Paint`, `Layout`. Indentation is tabs.

Comments describe what the player sees and why the code does what it does, in plain sentences, often in parentheses: `-- (the game sets their opacity now and then)`. They're where most of the knowledge about this client lives, so keep them when you change the code around them.

Any call into the game that might not exist on this client goes through `pcall`, and so does every event registration (`pcall(f.RegisterEvent, f, "X")`), since some events don't exist either. Where the old and new APIs differ, the code tries both: `C_Container` and the old globals, `C_Bank` tabs and `BANK_CONTAINER`, `TooltipDataProcessor` and `OnTooltipSetItem`.
