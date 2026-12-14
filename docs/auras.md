# Auras

Four files handle buffs and debuffs, and they split the work by whose auras they are and how they get at them.

| | Auras.lua | AuraFrame.lua | UnitAuras.lua | PartyAuras.lua |
|---|---|---|---|---|
| How | restyles the game's own aura buttons through hooks | Serene's own AuraContainers, filled by the game | Serene's own AuraContainers, filled by the game | Serene's own AuraContainers, filled by the game |
| Your buffs, debuffs, weapon enchants | only with `auraFrame = "game"` | with `auraFrame = "serene"` (the default) | | |
| Target and focus | the game's holder, which UnitAuras silences | | with `auraUnits` on | |
| Party and raid | | | | with `party` and `partyAuras` on |
| Nameplates | with `auraPlates` on | | | |

`auras` switches all three: Auras.lua's `Init` returns at once without it, AuraFrame starts only when `ns.SereneAuraFrame()` is true (`auras` on and `auraFrame = "serene"`), and UnitAuras needs both `auras` and `auraUnits`. Each of these needs a reload.

The split follows from what this client lets an addon read. In combat the player's aura data is out of reach and other units' is secret (the details are in [forever-client.md](forever-client.md)), so nothing that works by reading aura data keeps working once a fight starts. An AuraContainer avoids the problem: the addon builds the icon widgets, the container is set to a unit, and the game fills the widgets itself, in combat too. AuraFrame and UnitAuras are built on that. Auras.lua takes the other route and dresses the game's own buttons, passing on whatever the game sets on them without looking at it. None of the three reads aura data in a fight.

## The shared look

`Look()` in Auras.lua turns the aura settings into one table, exported as `ns.AuraStyle.Look`. All three files build their icons from it, so changing a setting changes every aura on screen.

| Setting | Choices |
|---|---|
| `auraShape` | `"round"` or `"square"` |
| `auraRing`, `auraRingSize` | ring on `"all"`, `"debuffs"` or `"none"`; 1 to 3 px |
| `auraColors` | debuff colours `"quiet"` (Serene's shades) or `"game"` |
| `auraEdge` | a dark hairline outside the ring |
| `auraDim` | darken the elapsed part of the icon |
| `auraDrain` | on the game's buttons, the ring drains as the aura runs out |
| `auraTime`, `auraTimeAt`, `auraTimeSize` | time text `"outline"`, `"plate"` or `"none"`; `"under"` or `"on"` the icon; font size (0 for automatic) |

Every round part, whether mask, ring, edge or swirl, is the same texture, `Media/AuraDisc.tga`, so the parts line up exactly and stay smooth at small sizes. Its edge is soft in the file itself, and `Smooth()` sets CLAMP wrapping and turns pixel snapping off. The quiet debuff colours are in `KINDS`: magic blue, curse violet, disease ochre, poison green, anything else soft red.

## Auras.lua: the game's buttons

### Finding them

The game's aura buttons use different key names from build to build, so no part is read from a fixed key. `IconOf(button)`, for example, first tries the keys `Icon` and `icon`, then the old global `<button name>Icon`, and finally any key containing the word "Icon" that holds a texture and isn't a border, highlight or similar (`NOT_ICON`). `CountOf`, `DurationOf` and `CooldownOf` follow the same pattern through the shared helpers `Part` and `KeyWith`.

When a button has no useful keys at all, two shape tests take over. `LooseIcon` picks the largest square texture. `SecretIcon` picks a square texture of 48 px or less whose texture is secret; this works because the game sets aura icons as secret textures and none of its frame art.

`ScanPlayer` walks `BuffFrame`, `DebuffFrame` and `TemporaryEnchantFrame` (their `auraFrames` lists first, then their children), falling back to the old `BuffButtonN` globals. `ScanUnits` does the same for TargetFrame and FocusFrame through their pools, the holders `ns.AuraContainers` finds, and the secret-icon walk. `ScanPlates` goes through `C_NamePlate.GetNamePlates()` to each plate's `UnitFrame.AurasFrame`, and `PlateExtras` tucks away the unkeyed square border art there. `Walk` skips any frame flagged `sereneOwn`, which is how UnitAuras marks its own containers; their icons are secret textures too and would otherwise be dressed a second time.

Scans are driven by hooks on the holders' update methods and by events: target and focus changes, `UNIT_AURA` for player, target and focus, Edit Mode and scale changes. `Request()` sets `pending` and folds everything that arrives in the same frame into one `C_Timer.After(0, Scan)`, so the scan runs once, after the game has filled its buttons for the same event. The focus needs a second event frame because `RegisterUnitEvent` takes at most two units. Nameplates are also rescanned on a 0.5 s ticker while any are shown.

### Dressing a button

`Dress(button, kind)` builds the parts and keeps them in `dressed[button]`, a plain table in the file:

- `a.face` is a frame two levels above the button. The game's icon is reparented onto it, its masks swapped for the round `AuraDisc` mask, and its baked-in edge trimmed by `TRIM`.
- `a.dim` is a Cooldown of Serene's over the icon, reversed and black at `DIM` (0.55), which darkens the part of the aura's time that has passed.
- `a.top` holds the game's count and duration text above everything else.
- `a.rim` and `a.edge` are slightly larger discs behind the icon, so only a hairline of each shows: the ring colour, then a dark edge.
- The game's own border (debuff kind, weapon enchant) is flattened into that hairline and recoloured.
- The game's own cooldown becomes a ring around the icon (`Ring`), its swipe in the ring's colour. While it runs, `Track` dims the static rim to 0.22, so the ring reads as draining over a quiet track.

There are two swirls because one Cooldown can't be both a ring around the icon and a shade over it. The game's swirl becomes the ring, and `a.dim` has to be driven with the same timing. At file load Auras.lua hooks every timing method on the shared Cooldown metatable (`IsTimingCall` decides which) and records each call's arguments in `lastTiming[swirl]`, secrets included. `Replay(from, to)` repeats those calls on `a.dim` without reading the values. It hooks every timing-like method rather than a fixed list because the 12.x Cooldown API has several ways to set a time, and it does so at load because an aura's swirl can be set before Serene gets to dress it.

### Nameplates

Cooldown timing on nameplates never passes through Lua, so neither the hooks nor `Replay` see anything there. For plates (`a.gameDims`) the game's own cooldown is turned into the darkening instead: reversed, black at `DIM`, covering the icon and ring. `SwipeColor`, `Ring`, `Dim` and `Track` all step aside for plate icons, so plate icons have no draining ring.

### Colours and time text

`HookBorder` catches the game's `SetVertexColor` on a debuff border. If the colour can be read, `Quieter` matches it against `DebuffTypeColor` (within 0.02) and the border gets Serene's quieter shade for that kind. If it's secret, the game's values are handed on unread. When the game swaps the border's art rather than its colour, the kind comes from the atlas name (`KindOfName`), which is never secret.

The time text is shrunk and muted. Serene can't read the remaining time, but the game switches the text to near-white when an aura is running low, so `HookDuration` watches for that colour and turns it into Serene's soft white. `TimeLook` places the text on or under the icon, outlined or on a small `Media\Pill`.

`QuietArrow` shows the game's buff-collapse arrow only under the mouse while `auraArrow` is on. `Font`, `Tint` and `SwipeColor` wrap their calls in the `holding` flag described in [architecture.md](architecture.md).

### Exports

Auras.lua also provides what the other files build on: `ns.AuraStyle` (`Look`, `KINDS`, `Quieter`...), `ns.AuraIcon`, everything about an icon on Serene's own containers, the same for AuraFrame, UnitAuras and PartyAuras: `Make` and `Dress`, its parts and its look (each file passes its ring's colour, whether a debuff's ring takes its kind's colour, whether the swirl darkens and where the count sits); `Ring(look, harmful)`, how thick a ring is for the look, and `Whole(size, harmful)`, an icon's size with it; `KindColors(look)`, the colours the game gives a debuff's ring by its kind (Serene's quieter shades in `KINDS`, or the game's own `DebuffTypeColor` with `auraColors = "game"`); `Removable()`, the kinds of debuff your class can remove, learned afresh from `DISPELS`, a hand-kept table of each class's cleansing spells (classic spell IDs, any rank, by name too, plus the warlock's felhunter from the pet's spellbook); `Maker(size, harmful)`, a container's `initializeFrame` for the plain icons the target's, the focus's, the party's and the raid's share (a soft gold ring on a buff, a debuff's by its kind, the swirl darkening; the parts handed back), kept in Auras.lua's weak table `plain`, and `DressAll()`, which lays every one of them out again when the look changes, whichever file made it; `Problem()`, why a plain icon couldn't be dressed; `Sample` and `Picture` for Edit Mode's samples, below. Each file that learns what you can remove keeps its own copy and compares, so two files learning on the same event never take each other's news. `ns.SereneAuraFrame()` (whether AuraFrame takes over the player's auras), `ns.AuraContainers(frame)` (the game's aura holders under a frame) and `ns.AURA_FONT_AUTO`. `/serene debug mouse`, which describes the frames under the mouse and dresses one that looks like an aura, lives here as well.

## AuraFrame.lua: your buffs and debuffs

With `auraFrame = "serene"`, the player's auras are drawn on two containers, `SereneAuras` and `SereneDebuffs`. They have global names because Fade looks them up by name. The game's own frame stays available as `auraFrame = "game"`, where Auras.lua restyles it instead.

On screen the buffs are split into rows. Short buffs, the ones worth watching, are shown at full size; long, steady buffs such as an armor or a blessing step back into a row of small rings; world buffs get a shelf of their own, folded into one icon with the others counted on it, and weapon enchants come first. A long buff that counts charges, such as Lightning Shield, never steps back, since a small ring shows no count: it stands at full size beside the weapon enchants.

`Init` creates both containers (if either fails, `problem` says why and the game's frame is left alone), works out what the class can dispel (`LearnDispels`) and which buffs are known to be short (`LearnShort`), places the containers (`PlaceHolders`), adds the aura groups and the weapon-enchant slots, puts the game's frames away (`PutGameAway`), folds the world shelf (`Fold`) and builds the ghost row (`Ghosts`). After that it listens for a handful of events. `PLAYER_REGEN_DISABLED` folds the world shelf and hides the ghost row before lockdown; spell and pet changes re-learn dispels; Edit Mode, scale and world changes put the game's frames away again. Everything else is batched into one pass 0.3 s later, and only out of combat: it re-learns short buffs and either re-applies the layout (`Apply`) or just counts the world buffs again and refreshes the ghosts. A layout change asked for during a fight sets `pending` and waits for `PLAYER_REGEN_ENABLED`.

### Settings

| Setting | Effect |
|---|---|
| `auraFrame` | `"serene"` for this frame, `"game"` for the game's restyled one (reload) |
| `auraSize` | icon size of the full row and world shelf (16 to 64) |
| `auraPerRow` | icons in a row once you've placed them (by `BuffFrame`, a row is as wide as Edit Mode's box) |
| `auraTiers` | long buffs go into the small row (not those that count charges); off, every buff is full size |
| `auraShort` | a buff lasting less than this many seconds stays full size (needs `auraTiers`) |
| `auraSmall` | icon size of the small row (8 to 32) |
| `auraTimeWhen` | the time text `"always"`, `"soon"` (only in the last stretch) or `"never"` |
| `auraSoon` | the last stretch, in seconds |
| `auraWorld` | world buffs on their own shelf |
| `auraWorldFold` | that shelf folded into its first icon, the others counted on it; the mouse over it spreads them out (needs `auraWorld`) |
| `auraGhosts` | missing class buffs as ghosts |
| `auraDispel` | debuffs you can remove in their kind's colour, the rest grey |
| `auraDebuffSize` | debuff icon size |
| `auraDebuffAt` | debuffs `"buffs"` (under them), `"game"` (at Edit Mode's debuff frame), `"portrait"` (by yours) or `"free"` (where you dragged them) |

### Groups

The game applies the filters itself, so they work on secret data. Which groups exist depends on the settings (`Enabled`, `Filters`):

| Container | Group | Exists when | Filter |
|---|---|---|---|
| buffs (`HELPFUL`) | kept | `auraTiers` | `includeSpellIDs` = `KEEP` (every rank of Lightning Shield) |
| | world | `auraWorld` | `includeSpellIDs` = `WORLD` (Rallying Cry, Warchief's Blessing, Might of Stormwind, Spirit of Zandalar, Songflower, the Dire Maul tributes, Sayge, Chronoboon) |
| | full | always | excludes `WORLD` when `auraWorld` is on; with `auraTiers`, excludes `KEEP` and has `maxDuration = auraShort` |
| | small | `auraTiers` | excludes the spells in `ns.db.auraShortSpells` and `KEEP`, and `WORLD` when `auraWorld` is on |
| debuffs (`HARMFUL`) | removable | `auraDispel` and you can remove something | `includeDispelTypes` = what you can remove |
| | other | always | `excludeDispelTypes` = the same, under the same condition; otherwise every debuff |

Weapon enchants are added with `AddItemEnchantment` and laid out before the buff groups. Each entry of `BUFF_GROUPS` says whether its group starts a line of its own (`forceNewLine`; the game starts one whenever anything, the enchants too, was placed before it): kept and world continue the enchants' line, full and small each start a new one. So with nothing kept and no world buffs the rows are as they were without the kept group, and Lightning Shield, when up, stands on the top line with the weapon enchants.

The small row needs the learned list because a container can't keep an aura out of one group just because another group shows it. "Full" can use the game's `maxDuration` filter, which works in combat, but there is no minimum-duration filter for "small". So "small" excludes every spell Serene has seen to be short, and `LearnShort` adds to that list out of combat. A short buff Serene has never seen can therefore show in both rows the first time. For the same reason a long buff stays in the small row as it runs out: the groups are decided by filters, not by reading durations.

What you can remove comes from `ns.AuraIcon.Removable()` (Auras.lua); `LearnDispels` keeps it in `canRemove` and says whether it changed.

### Icons

The game calls each group's `initializeFrame`, which is `Maker(kind)`. It keeps one icon's parts in the weak table `made[button]`: Auras.lua's `ns.AuraIcon.Make` builds the edge, ring, picture, mask, swirl and count and hands the picture and count to the game with `SetIcon` and `SetApplicationCount`; AuraFrame adds the time text and `SetCancelAuraButtons`. `Dress` then sizes everything from `Measure(kind)` through `ns.AuraIcon.Dress`, which hands over the swirl with `SetDurationCooldown` (and a debuff's ring with `AddDispelTypeTexture`), and hands over the time text with `SetDurationText`. `Apply` runs `Dress` again on every made button when a setting changes.

| Kind | Size | Differences |
|---|---|---|
| full, kept | `auraSize` | |
| small | `auraSmall` | 1 px ring, no time, no count, no darkening |
| world | `auraSize` | gold ring one pixel thicker, time always shown |
| enchant | `auraSize` | violet ring |
| removable, other | `auraDebuffSize` | ring coloured by the debuff's kind |

Debuff rings are coloured by the game through `AddDispelTypeTexture` with the colour map from `KindColors(look)`, because the kind may be secret. With `auraDispel` on, debuffs you can't remove get a grey ring. The darkening is the game's own swirl through `SetDurationCooldown`. The time text is coloured by a curve (`TimeCurve`) over the remaining duration: soft white in the last 10 seconds, muted before that, and with `auraTimeWhen = "soon"` fully transparent until the last `auraSoon` seconds. Hiding the time until it matters has to happen inside the curve, because Lua can't read the time.

### Placement

`PlaceHolders` anchors the buffs at the game's `BuffFrame`, which Edit Mode positions, and they grow the way Edit Mode's settings for it say. `Grow` reads that through `Ways` from the game's own container inside `BuffFrame`, where Edit Mode keeps it as `addIconsToTop` ("Icon Wrap" up) and `addIconsToRight` ("Icon Direction" right). The buffs start from the same corner the game's icons would (`Corner`), and the container's flow layout grows away from that corner (`Flow`). So a buff frame set over your frame with its wrap up grows up from its foot. A right-hand corner is taken 15 in from `BuffFrame`'s own (`ARROW`): the frame's right 15 is its collapse arrow, which Edit Mode's box leaves out ([forever-client.md](forever-client.md#edit-mode)). Growing up needs one more thing. The game sets each icon at the corner of its cell, so growing up the icon sits at the bottom of its cell. The time hanging under it then falls into the empty top of the cell below, and under the lowest row it would fall out of the container. `Lift` gives the flow layout that much padding at the bottom.

A line is as long as Edit Mode's box for the buff frame is wide (`BuffLine`, through `Box`): the game sizes `BuffFrame` by its "Icon Limit", "Icon Size" and "Icon Padding" ([forever-client.md](forever-client.md#edit-mode)), and the box is that less the arrow's 15. So every row wraps where the box ends, the small row too, which holds more rings to a line than the full row holds icons; Serene's icons aren't the game's size, so how many fit is Serene's, the width is Edit Mode's. A container has one longest line for all its groups (`SetFlowLayoutMaximumLineSize`), so the small row can't have a width of its own. If you've moved the buffs (`auraAt`), they hang from their top-right corner there and grow down and to the left whatever Edit Mode says, because that corner is the one their mover saves, and a line holds `auraPerRow` full icons; so it does when `BuffFrame`'s width can't be read.

Debuffs go beyond the buffs' last row (under them, or over them when the buffs grow up) and wrap where the buffs' box ends; at Edit Mode's own debuff frame (`"game"`), from the corner its icons would start at and growing as its own "Icon Wrap" and "Icon Direction" say (`Ways` on `DebuffFrame`), wrapping where its box ends (it has no arrow); or beside your portrait, or wherever you dragged them (`auraDebuffFree`), `auraPerRow` to a row. `DebuffsAt` gives their anchor and `DebuffCorner` the corner their rows start from. Changing the wrap, direction, orientation, icon limit, size or padding of either frame while Edit Mode is open reaches Serene through hooks on their `UpdateSystemSetting*` methods (`Regrow`, a frame later, once the game has sized the frame, and after the fight if one has started); a layout put in place reaches it through `EDIT_MODE_LAYOUTS_UPDATED`. `/serene aurasmove` (`ns.AuraMove`) shows two movers to drag; they have a fixed size because the containers' own size can be secret. `ns.AuraReset` returns both to the default place.

`PutGameAway` doesn't touch `BuffFrame`, `DebuffFrame` or `TemporaryEnchantFrame` themselves. It silences the `AuraContainer` inside each (`ns.Silence`: alpha 0 and scale 0.01, re-applied from `SetAlpha` and `SetScale` hooks) and makes the collapse arrow invisible and unclickable. The outer frames stay shown and in place, which is what lets Edit Mode keep positioning `BuffFrame`, and Serene's buffs follow it. Only a frame with no inner container is reparented to a hidden frame instead.

### World buffs folded

A raid night's eight world buffs make the top line long, and they are the buffs you least need to watch. With `auraWorldFold` the shelf shows only its first icon, the world buff running out soonest, with "+7" in gold at its top right for the others (`Badge`). The game does the folding: `Fold` sets the most the world group may show (`SetAuraGroupMaxFrameCount`, 1 or `math.huge`), and the game releases the icons past it. So the icon shown is always the game's own, with its time and its tooltip. A right click still cancels it, in a fight too.

The count comes from your buffs, read out of a fight (`Recount`, through `Counted`), and is kept through one: world buffs seldom change in a fight. With one world buff there is nothing to count. With the shelf off (`auraWorld`) the world buffs are among the others and nothing folds.

The mouse spreads them out. The game's icons refuse addons' scripts ([forever-client.md](forever-client.md#auracontainer)), so Serene can't hook their `OnEnter`. Instead `feel` (`SereneAuraWorld`), a frame of Serene's that doesn't take the mouse, is laid over where the world icons stand. `Feel` works that place out as `TopRow` does (`Lines` over the counts, the world shelf as folded or spread out). It anchors by the buffs' own anchor (`BuffsAt`), as the samples do, a gap wider all round so the mouse can cross from one icon to the next. `Watch`, its `OnUpdate`, asks `IsMouseOver` every frame. The mouse over it spreads the shelf out and `feel` grows to cover every world icon; `LINGER` (0.5 s) after the mouse leaves, the shelf folds again. Because the frame isn't under the mouse, the game's icons keep their tooltips and right click. `TopRow` counts the world shelf as folded or spread out, so the ghost row steps aside as the shelf spreads and back as it folds.

All of this happens out of a fight only. `PLAYER_REGEN_DISABLED` folds the shelf and hides `feel`; the batched pass after the fight shows it again. `Apply` and the batched pass keep the shelf as it is, so a refresh under the mouse doesn't fold it; spread out with no mouse there, it folds `LINGER` later. `/serene debug` says whether the shelf is folded, how many world buffs were counted and whether the mouse is being felt.

### Ghost buffs

`ns.MissingClassBuffs()` from Hints.lua lists the class buffs you're missing. Each is drawn as a faint grey copy of its icon to the left of the top row, and each is its own `SecureActionButtonTemplate` button with `type1 = "spell"`, so a click casts it. They can't share one button laid over the container, because Serene can't read where the container put its icons. Ghosts are only built out of combat and are hidden on `PLAYER_REGEN_DISABLED`.

Placing the ghost row is the fiddly part. `PlaceGhostRow` needs the width of the top row (the line the buffs start on), but the container's width is that of its widest row, and it may be secret anyway. The row goes beyond that line's end, on the side the buffs grow toward. When the buffs grow up, their first line is the lowest one, so the row also needs that line's icon height, over `Lift`'s room for their time. `TopRow` therefore runs the flow layout by hand (`Lines`, over `BuffSteps`: the steps of icons each group makes) from the number of icons in each group and takes its first line. `Lines` has to agree with `Layout`: both read from `BUFF_GROUPS` which groups start a new line (the game's flow layout does that whenever anything was placed before it, enchants included), and both take a cell's height from `Cell`. If you change one, change the other; `Lines` also copies the game's flow-layout rules and would need to follow any change there. The counts come from `Shown()`, which counts the made buttons that are shown. Some effects make even `IsShown` secret, and then `Counted()` works the counts out from your buffs and weapon enchants instead, which can be read out of combat.

`/serene debug` prints a "buff frame" line: each group's count and where it came from, the world shelf, how many ghosts and known short buffs there are, and the kinds you can dispel; and while Edit Mode is open, that its samples are shown.

### Edit Mode's samples

While Edit Mode is open the game fills its aura containers, Serene's too, with a few samples of its own ([forever-client.md](forever-client.md#edit-mode)): a handful of buffs and two debuffs, too few to show how far the rows can reach. So for as long as Edit Mode is open (`ns.OnEditMode`, Core.lua), `Sampling` hides both containers and the ghost row, and `Samples` draws a full raid night's auras on two frames of Serene's (`samples.buffs`, `samples.debuffs`), as many as the game shows (`MOST_BUFFS`, 32; classic shows 16 debuffs): every world buff one can carry at once (8; folded as yours are, one with "+7" on it), the charges, six short buffs and the rest (17) long, in the small row; both enchants beside them, which don't count; eight debuffs, half of them ones you can remove when you can remove any; and three ghosts. `SampleCounts` gives a switched-off group's share to the group that would show those buffs: without tiers all 32 are full size, without the world shelf there are more long ones.

The rows are laid out by `Lines`, the same as `TopRow`, from the same corner as the container, lifted by `Lift` when they grow up; the buffs' frame takes the anchor the container is given (`BuffsAt`, which `PlaceHolders` uses too), so it follows Edit Mode's buff frame as it's dragged. Nothing is read back from a container: its place reads back secret, even out of a fight ([forever-client.md](forever-client.md#edit-mode)), and the game refuses a secret anchor. Their lines are as long as the containers' (`BuffLine`, `DebuffLine`), so the samples wrap where Edit Mode's boxes end. The frame is sized to what its rows reach, so the debuffs' frame hangs from it as the debuffs hang from the buffs; or, at Edit Mode's debuff frame, by your portrait or where you dragged them, it takes their anchor (`DebuffsAt`) and lays its rows out from their corner (`DebuffCorner`). The ghosts stand beyond the top line, where `PlaceGhostRow` and `Ghosts` would put them. Each icon is made by `ns.AuraIcon.Make` and dressed by the file's own `Dress`, as a container's are; `ns.AuraIcon.Sample` then gives it a picture (`ns.AuraIcon.Picture`, from Auras.lua's `SAMPLES`: classic spells, their icons read from the game), a debuff kind's colour on its ring (those you can remove first, `SampleKinds`), part of its time darkened and held still, and a count on the charges. Its time text is written by hand (`Clock`, the game's `SecondsToTimeAbbrev` where it has it), shown as `auraTimeWhen` and `auraSoon` would show it. The samples take no clicks and show no tooltips.

`Apply` and `Regrow` draw them again, so settings and Edit Mode's wrap and direction show at once. If drawing them fails, the containers come back with the game's few samples, and the reason is said once in the chat and in `/serene debug`, and kept with its stack in `probeSamples` to read after a `/reload`, which otherwise says how many samples are shown, where the buffs' frame is, its size and whether it is visible. PartyAuras does the same for a frame whose samples fail. `PLAYER_REGEN_DISABLED` ends them before the fight (the containers come back), and none start in one.

## UnitAuras.lua: target and focus

The target's and focus's aura icons live in frames addons can't usefully reach, and their aura data is secret in combat, so UnitAuras gives each unit an AuraContainer of its own: `SereneTargetAuras` and `SereneFocusAuras`. Each is parented to its unit frame, flagged `sereneOwn` so Auras.lua leaves its icons alone, anchored above the card at the name's top-left, and grows right and up, eight icons to a row.

It has three groups, in this order:

| Group | Filter |
|---|---|
| mine (23 px) | `HARMFUL\|PLAYER\|INCLUDE_NAME_PLATE_ONLY` |
| debuffs (18 px) | `HARMFUL\|!PLAYER\|INCLUDE_NAME_PLATE_ONLY` |
| buffs (18 px) | `HELPFUL` |

`INCLUDE_NAME_PLATE_ONLY` matches what the game itself shows on the target. If the client refuses the `!PLAYER` filter, `AddGroups` falls back to all debuffs, and your own then appear twice. Its icons are Auras.lua's plain icons (`ns.AuraIcon.Maker`), your debuffs on it at 23 and the rest at 18: debuff rings coloured by kind through `AddDispelTypeTexture`, icons darkened by `SetDurationCooldown`, and no time text. Like AuraFrame, a layout change in a fight waits for `PLAYER_REGEN_ENABLED`.

A container only hears `UNIT_AURA` for its unit, so on `PLAYER_TARGET_CHANGED` and `PLAYER_FOCUS_CHANGED` the file calls `UpdateAllAuras()`. The game's own holder (`TargetFrameContent.TargetFrameContentContextual.Auras`, or the first holder `ns.AuraContainers` finds) is silenced the same way as the player's frames. Auras.lua still dresses that silenced holder and runs its secret-icon walk there, which costs a little and shows nothing.

Because nameplates use the game's swirl and target and focus use UnitAuras, the draining ring (`auraDrain`) only appears on the player's buttons with `auraFrame = "game"`.

Its `Apply` lays every plain icon out again through `ns.AuraIcon.DressAll()`.

## PartyAuras.lua: party and raid

The party's and the raid's auras go on containers of Serene's too, since the game's own on the raid-style tiles are drawn by the client itself and can't be restyled ([forever-client.md](forever-client.md#the-games-frames)). It needs `party` and `partyAuras` (both reload), and it starts before Party.lua in the TOC, because Party.lua hands it each tile as it dresses it (`ns.PartyAurasTile`).

| Kind | Filter | On a tile | On a card |
|---|---|---|---|
| removable | `HARMFUL`, `includeDispelTypes` = what you can remove | the foot's lane, from the left, larger, up to 3 | the lower lane, 18 px, 3 |
| other | `HARMFUL`, excluding those kinds when you can remove any | hanging from the end of those, smaller, up to 2 (5 alone) | the same, 14 px, 2 (5 alone) |
| mine | `HELPFUL\|PLAYER`, `maxDuration` 60 | the foot's lane, from the right, 3 | the upper lane, 14 px, 3 |

"Mine" is meant for heals over time and shields: your own buffs that last a minute or less, so a long Fortitude doesn't crowd a tile. What you can remove comes from `ns.AuraIcon.Removable()` (Auras.lua), learned again by `Learn` on the events above. With nothing you can remove there is no "removable" lane and the others stand alone (`alone`, 5). On `SPELLS_CHANGED` or a new pet, `Filter` sets each container's candidate filters and enabled group again, out of a fight, and places each frame again, which makes its lanes again when what they hold changed.

### Lanes

Each kind is a container of its own (`Container`, one group each): within one container, every group after the first starts a new line, so two kinds in one container never share a row. The containers of a row are chained: "other" hangs from the end of "removable" (`BOTTOMLEFT` to its `BOTTOMRIGHT` on a tile, `TOPLEFT` to `TOPRIGHT` on a card). The game sizes each container to its icons, so the others start where those you can remove end, in a fight too, with nothing read. This rests on an empty container being nothing wide: `/serene debug` prints the lanes' sizes of one tile and one card that show someone, to see it.

`Plan` works out a frame's lanes: each kind's icon size, how many fit in a row, and a key of all of it. A tile's row runs from `SIDE` (6) in on the left to its heals' corner on the right, as wide as all three heals: one of each kind of debuff first, whatever the room, so none is ever left out, then more of those you can remove, then more of the others, while they fit. A card's lanes are beyond its glass, so only the counts limit them. A lane's count is also the length of its row, so it never wraps; with `partyAuraWrap` ("A second row when full", off by default) each holds twice as many and the rest go on a second row: upwards on a tile and on the card's upper lane, downwards on its lower lane.

A tile's icons are sized from the tile's height (`BIG` and `SMALL`, 34 and 26 percent of it) times Edit Mode's "Debuff Size" for the debuffs and "Buff Size" for your heals and the missing buffs. The game hands each tile its aura sizes, `NATIVE_AURA` (11) times those scales, through `GetDebuffAuraSize` and `GetBuffAuraSize`, and `EditMode` divides them back out (0.5 to 2; 1 when unreadable). A card's icons keep their fixed sizes: Edit Mode has none for the portrait frames.

An icon's size and a lane's count are set once, when the container's group is added. So when a frame's plan changes (Edit Mode's sizes or the tile's width, the second row, what you can remove), `Rebuild` makes new containers and puts the old ones away for good: disabled, hidden and forgotten. Out of a fight only; in one the frame is marked `stale` and rebuilt on `PLAYER_REGEN_ENABLED`. `/serene debug` counts the rebuilds.

### On a tile

The lane stands along the tile's foot, which leaves its top right to the game: the client draws its dispel status there (cursed, diseased, magic, poison), and nothing of Serene's may cover it. The debuffs start `SIDE` in from the left edge, the heals `INSET` (3) from the right. The row stands on the health bar, above where Party.lua laid it out (`ns.PartyFloor`) by the icons' dark edge (a pixel outside them) and `FOOT_GAP` (4), a margin above the power line; with no power line it stands by the tile's edge. Each time Party.lua lays a tile out it calls `ns.PartyAurasPlace`, which places the lanes at once and the row of missing buffs out of a fight.

The game puts a tile's health text a third of the way up, across the whole tile, which is where the icons are, and a tile is too short for a band of its own between the name and the icons' row. `Text` centres it on the health bar instead (the tile's middle, raised by half of `ns.PartyFloor`, so the power line doesn't count) and moves it, once and out of a fight, onto a frame of Serene's (`h.over`) above the containers, with a soft dark shadow. Icons may pass under it; none can cover it. The game keeps writing the text and its size; only its place and its parent are Serene's.

`Name` puts the game's name at the top left, `SIDE` in like the debuffs, left-aligned, and ends it short of the top right, where the client draws the dispel status at the tile's debuff size. When the tile shows a role's icon, the icon goes at the margin and the name after it; a hook on `CompactUnitFrame_UpdateRoleIcon` places both again when the icon comes or goes. The name and the health text are the game's own regions on a secure frame: a region the client reports as protected (`Locked`) is left where it is in a fight.

The game's own icons on a tile are drawn by the client itself, with nothing in Lua to silence ([forever-client.md](forever-client.md#the-games-frames)), so `GameIcons` turns off the game's raid-frame options for them (the CVars `raidFramesDisplayBuffs` and `raidFramesDisplayDebuffs`) while `party` and `partyAuras` are on. What they were is kept in `partyGameIcons` and given back at the first login with either off. A CVar is only changed out of a fight; at a login in one, it waits for `PLAYER_REGEN_ENABLED`. Turning them on again in the game's options lasts until the next login.

A tile's icons don't take clicks (`SetMouseClickEnabled(false)`, clicks passed on to the tile), so clicking anywhere on a tile still targets the member or casts through a click-casting addon. The game reuses tiles for other members as it sorts them, so a hook on `CompactUnitFrame_SetUnit` points the containers at the new unit, and hides them while the tile shows nobody.

### On a card

A party card's two lanes are beyond its glass's right end (`CARD_DOCK`, 7 beyond the health bar's end, which follows `partyWidth`): the debuffs on the lower lane, their tops level with the bars' top (the bars are as tall as a large debuff), your heals on the upper lane, standing a unit above the bars, level with the name. The game's `AuraFrameContainer` under the card is silenced. Cards are made at login and on `GROUP_ROSTER_UPDATE`, out of a fight.

### What they lack of yours

With `partyGhosts` on (it switches live), the class buffs you give others that a member lacks are drawn as ghost buffs: the same faint grey rings as AuraFrame's, from `ns.MissingGroupBuffs(unit)` in Hints.lua ([action-bars.md](action-bars.md)). On a tile they sit on the foot's row, growing left, the size of your own heals there and just left of them: `Heals` counts your buffs on the member that run out within `SHORT`, as the heals' container's own filter does (read out of a fight, where they can be: the container's icons can't say whether they show; anything unreadable counts as all three), and `Place` moves the row past them each time the missing buffs are drawn. On a card they follow your heals the same way on its upper lane, at the heals' size. Each is a `SecureActionButtonTemplate` button with `type1 = "spell"`, the spell, and the member's unit, so a click casts it on them; the tooltip says who lacks it.

### Edit Mode's samples

While Edit Mode is open the game shows the party and raid frames with you on each of them, and fills the lanes' containers with its few samples of your auras. As AuraFrame does, `Sampling` puts every frame's containers and missing buffs away for as long as Edit Mode is open, and each frame shows its lanes full instead: `Samples` makes, from the frame's `Plan`, a frame of Serene's per lane holding as many icons as the lane may show (twice as many with the second row), made through Auras.lua's `ns.AuraIcon.Maker`, which hands back their parts. `Lane` places a sample lane exactly where it places the container (`TileLanes`, `CardLanes`), and `Arrange` lays its icons out from the same corner, rows as long as the container's, and sizes the lane to them, so "other" hangs from the end of "removable" as it does on the containers. Debuffs you can remove take those kinds' colours in turn, the others the rest (`SampleKinds`). The samples are made again when the plan changes (Edit Mode's sizes, the tile's width), as the containers are, and a fight ends them.

Secure buttons can't be shown, hidden or given another unit in a fight, so the rings are drawn only out of one and put away on `PLAYER_REGEN_DISABLED` (`PutGhostsAway`). `Soon` folds what may change them into one look `LATER` (0.3 s) on: `UNIT_AURA`, `UNIT_HEALTH`, `UNIT_CONNECTION`, `UNIT_FLAGS` and `UNIT_DISPLAYPOWER` for a unit some frame shows (or you), a tile showing another member, the roster, your spells, mounting and the end of a fight. When a member's buffs can't be read, `MissingGroupBuffs` returns nil and the rings shown stay.

`ns.PartyAurasDebug` prints the tiles and cards that have Serene's auras, how many frames were rebuilt, the lanes' sizes on one tile and one card, how many of the game's holders were put away, the game's two icon CVars, how many missing buffs are shown, and what you can remove.
