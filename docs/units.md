# Unit frames, cast bar, swing timer, regen and experience

Six files restyle frames the game already has: `Units.lua`, `Party.lua`, `CastBar.lua`, `Swing.lua`, `Regen.lua` and `Experience.lua`. None of them builds a replacement. Edit Mode still places and sizes the frames, clicks and menus still work, and the game still fills the bars and decides when they show. Serene changes the art, the colours and the positions of the frames' own child regions. The general techniques they rely on (putting art away without `Hide()`, the `holding` flag, permanent hooks) are explained in [architecture.md](architecture.md).

Health, power and cast numbers can be secret in combat, and these files never read them. The game fills its own bars; Serene only picks colours, and those come from who the unit is (class, reaction, tapped, dead), read through `Clean(Safe(...))`.

## Units.lua

Units.lua restyles the frames listed in `FRAMES`: the player, pet, target and its target, focus and its target. Each becomes a card of flat bars on glass with a round portrait at one end, the name above the bars and the level at the end of the name row. Elites and rares get a small mark and, optionally, the game's dragon fitted around the smaller portrait. Two parts of a card are drawn by other files: the heal prediction on its health bar by UnitHeals.lua, and the target's and focus's cast bars under their cards by CastBar.lua.

### How it runs

`Init` returns early unless `units` is on, which is why switching it needs a reload. Otherwise it calls `DressAll`, which runs `Dress(frame, name)` for each frame that exists and keeps the result in `dressed[frame]`. That record, called `d` throughout the file, holds everything Serene knows about one card: the game's parts it found, the textures it added, and flags such as `d.reversed` (bars fill right to left), `d.dirty` (needs a relayout) and `d.later` (a move that has to wait for the end of combat).

From then on three things drive it. Events (target, focus and pet changes, faction and classification changes, vehicles, portraits, entering the world) re-dress or recolour. `Watch` hooks `SetPoint` and `SetSize` on the parts, so when the game moves something, `d.dirty` is set and a single `C_Timer.After(0)` relayouts after the game has finished. And a 0.25 s `OnUpdate` calls `ColourAll`, because a target being tapped, dying or the target of target changing doesn't always fire an event.

### Finding the parts

The frame tree differs between client versions and isn't documented, so nothing is addressed by a fixed path. `Each(frame, keys)` does `rawget` lookups and recurses into the holder keys in `HOLDERS` (`PlayerFrameContent`, `HealthBarsContainer` and so on). `HealthBar` and `PowerBar` try the modern keys first and the old `_G[name .. "HealthBar"]` globals after; portraits, name and level text work the same way.

### Putting art away

`PutAway(region)` sets a region's alpha to 0 and hooks `SetAlpha`, `Show` and `SetShown` to put it back to 0 whenever the game changes it. It's applied to the keys in `ART`, the old globals in `OLD_ART` (only those starting with the frame's own name), any texture keyed Reputation or NameBackground, and any texture whose atlas ends in `-type`, the reaction-colour strip. The game re-shows the reputation band in ways the hooks don't catch, so `KeepAway` runs on the 0.25 s tick and zeroes anything that got through.

The level badge has no reliable key on this client, so `FindBadges` finds it by shape once, at the first layout (`Measure`): anything with "level" in its atlas, or a small, nearly square texture under the level text or on the portrait. `KEEP` lists the icons it must not touch (PvP, leader, rest, role and similar). If it takes the wrong thing, `/serene debug units <frame>` shows what each region is.

### Bars

`Paint` gives a bar a flat white fill in Serene's colour, and `Unmask` takes off the slanted mask the game's art puts on it (`ns.Unmask`, CastBar.lua's, which does the same for the cast bars; Units.lua loads first, so it is looked up when a bar is painted). `HookBar` hooks `SetStatusBarTexture` and `SetStatusBarColor` on the bar so the game can't put its own look back, and `HookFill` hooks `SetAtlas`, `SetTexture` and `SetVertexColor` on the fill texture as well, because the target frame's classification update sets the atlas on the fill directly, without going through the bar (see [forever-client.md](forever-client.md)).

### Layout

`Layout(d)` anchors everything to the game's health bar. The power bar is re-anchored to the same edges, because the game's mana bar is wider than its health bar and would otherwise stick out.

With `unitBorder = "line"` (`LayoutLined`), the card is a piece of glass in a 1px hairline with the round portrait sitting on its end and a gold disc one pixel larger behind the portrait as its ring. Bar-coloured stubs (`Stubs`) extend each bar to the portrait's centre, so the bars seem to come out of the portrait instead of ending in a square edge. Target and focus fill in reverse, mirroring the player's card. With `unitBorder = "none"` (`LayoutCapsule`) there's no box: the glass is a capsule made of a slab and half of `Media\Disc` meeting at the portrait's centre. Those two must not overlap, or the seam shows darker.

`Layout` leaves its measures on the card, and the rows under it are placed from them: the target of target (`PlaceCompact`) and the cast bar (`LayoutCast`, then CastBar's `ns.LayoutUnitCast`). `d.below` is the lowest bar shown; `d.margin` how far the glass reaches beyond the bars (a pixel more in the hairline look); `d.top` the name row's height above the bars; `d.floor` how far the card's lowest edge is under its bars (the margin, and in the hairline look the portrait's rim reaching below the box); `d.spine` how far the portrait's middle is from the bars' end (the margin without a portrait); `d.size` the portrait's size, nil without one.

Fade fades a card through its frame's alpha, but the game applies that alpha to each texture separately; there's no group compositing. Halfway through a fade, everything behind the portrait (the box and its hairline, the stubs, the gold disc) would show through the face. `Carve` prevents that by putting a `Media\HoleMask` mask, centred on the portrait with a radius one pixel under half its size, on each of those parts. Only areas the face covers completely are cut, so at full opacity nothing changes. Anything new you draw behind the portrait needs the same hole in `MakeHoles`. When portraits are off the masks are removed.

`Round(d)` swaps the portrait's masks for Serene's `Media\BadgeDisc`. It runs on every tick because the game occasionally puts its own mask back.

### Anchoring traps

The pet's health bar is anchored to the pet's portrait, so anchoring the portrait to the bar would make a loop that makes the frame disappear (see [forever-client.md](forever-client.md)). Before the portrait is moved, the health bar is therefore re-hung from the frame at the offset it had (`Unhang`, `d.healthAt`). Look for this kind of loop whenever you anchor one of the game's regions to another.

The target of target is a secure unit frame, so it can only be moved out of combat. `MoveCompact` returns early in combat and sets `d.later`; `PLAYER_REGEN_ENABLED` marks those cards dirty and they're placed then. Its bars are protected in a fight too, and the game moves them now and then, which would start a layout: `Place` and `Size` leave a part alone while it reports `IsProtected` in combat, and `Layout` then sets `d.later` so the card is laid out again once the fight ends. It's anchored to TargetFrame itself rather than to anything Serene moves, since a protected frame must never hang from something that moves in a fight.

### Elite dragon and PvP crest

`Dragon` and `FitDragon` keep the game's elite or rare dragon (`BossPortraitFrameTexture`) on target and focus (`CLASSIFIED`). They measure the game's portrait before anything moves, then re-centre the dragon on Serene's smaller portrait at the same relative offset and scale it by the size ratio. It's only shown on the right-hand side, and `unitElite` turns it off.

`FindEmblems` finds the PvP crest by texture name (pvp, alliance, horde, prestige, honorsystem) and runs twice after a unit change, because the game sets the crest a moment later. `PlaceEmblems` pins it to the portrait's rim at 45 degrees; left alone, it would stay where the game's larger portrait used to be.

### The party's cards

With `party` on as well, the party's portrait frames are dressed like the others: the frames Edit Mode shows when "Use Raid-Style Party Frames" is off. The game makes them from a pool, so they have no global names; `Find` reaches them by their path, `PartyFrame.MemberFrame1` to `MemberFrame4` (`PARTY`), and `Names()` adds them to `FRAMES` while `party` is on. Their parts sit under keys the other frames don't use: the health bar inside `HealthBarContainer`, the status glow inside `PartyMemberOverlay` (both walked into through `HOLDERS`), and the ring art under the plain keys in `PARTY_ART` (`Texture`, `VehicleTexture`, `Status`), which are looked for on the party's frames only. They have no level, so the name has the row to itself (short of the role's icon at its end). `GROUP_ROSTER_UPDATE` dresses a frame the pool makes later.

They speak the raid tiles' language rather than the target's (`d.party` in `Layout`, then `PlaceParty`):

- The game's two bars (10 and 7 high) become one bar of health, `PARTY_HEALTH` (14) high, and a power line of `PARTY_POWER` (3) under it, a pixel apart, so health and power never read as two equal bars, even when their colours are alike (a rogue's yellow and energy's). The game places the health bar by one corner and a size, so its length is Serene's: `partyWidth` (70 to 200; Edit Mode only scales the cards). The frame is the game's secure button, 120 wide, so its click is widened to the glass's end with `SetHitRectInsets`, out of a fight.
- One number of Serene's (`Number`) inside the bar's end replaces the game's (`BAR_TEXTS` put away on both bars): with `partyText` the health in percent or what is missing (`Short`: 1.5k, 12k), nothing at full health, and the words for dead or offline. Where the health is secret, the game formats it unread: `UnitHealthPercent` with `CurveConstants.ScaleTo100`, or `AbbreviateNumbers(UnitHealthMissing(unit))`; whether it is full can't be known then, so the number shows. It is written on every look and at once on `UNIT_HEALTH`, `UNIT_MAXHEALTH` and `UNIT_CONNECTION` for a party unit.
- `Edge` colours the hairline and the portrait's rim as one: `TARGETED` on the member you target, `THREAT` on one a mob is after (`UnitThreatSituation` 2 or more, also on `UNIT_THREAT_SITUATION_UPDATE`), the soft gold otherwise.
- The leader's crown (or the guide's) sits on the portrait's rim, up on its outer side (`LEADER`, 0.36 of the portrait); the role's icon at the end of the name's row, a little faint; the game's "not here" sign (`NotPresentIcon`: another phase or instance, kept because it matters) on the portrait. Their auras, and the buffs of yours they lack, are PartyAuras.lua's (see [auras.md](auras.md)); the game's own debuffs under them are silenced there. A member's pet keeps the game's look.

### Settings and exports

| Setting | Effect |
|---|---|
| `units` | the whole file (reload) |
| `party` | the party's cards here, and the tiles in Party.lua (reload) |
| `partyText` | a party card's number: `"percent"`, `"lost"` or `"none"` |
| `partyWidth` | a party card's bars, how long |
| `unitPortraits` | portraits on or off |
| `unitElite` | the elite and rare dragon |
| `unitBorder` | `"line"` or `"none"`; CastBar reads it too |

`ns.UnitHealthColor` and `ns.UnitPowerColor` are the colours of the cards, defined at load, for Party.lua's tiles. `ns.PlayerPowerBar()` and `ns.PlayerPortrait()` give Regen the player's power bar (even with `units` off) and portrait (nil unless dressed with portraits on). Units.lua hands each card's record, `d`, to `ns.UnitHeals.Dress` and, for target and focus, to `ns.DressUnitCast`, and works out where the cast bar's row goes under the card (`LayoutCast`: beside the target of target when that's shown) before `ns.LayoutUnitCast` draws it there. `ns.UnitsDump(frame)` backs `/serene debug units <frame>`: it writes every region and child of a frame (any frame, by its name or a path such as `PartyFrame.MemberFrame1`, in any case, since `/serene` lowers what is typed), with size, position, alpha, art and anchor, into `SereneDB.unitsDump`, which you read from the SavedVariables file after a `/reload`. The badge and crest detection are heuristics, and `d.measured` and `d.healthAt` are taken once, so a client update that renames atlases or moves parts can break them without an error.

## Party.lua

Party.lua restyles the game's raid-style frames: Edit Mode's raid frames, and its party frames when "Use Raid-Style Party Frames" is on. Each member's frame (a CompactUnitFrame, see [forever-client.md](forever-client.md#the-games-frames)) becomes a tile: its own piece of glass in a 1px hairline of soft gold, the health bar flat in the member's quieter class colour, power as a 3px line under it, the name in warm white and the words in the middle muted. The hairline turns bright gold on the tile you target and soft red on a member a mob is after. The groups' ornate borders go away and their titles turn quiet. Edit Mode keeps placing, sizing and sorting the frames, and its debuff and buff sizes size Serene's icons on them; the game keeps filling them and fading a member who is out of range. With Serene's auras on, PartyAuras.lua also moves the tile's name in to the debuffs' margin and centres its health text above the icons (see [auras.md](auras.md)).

### How it runs

`Init` returns unless `party` is on. The tiles are created by the game as the group changes, so nothing is dressed by a fixed list alone. `Init` post-hooks `DefaultCompactUnitFrameSetup` and `DefaultCompactMiniFrameSetup`, which the game runs on each tile when it sets it up and again on every full update, so a new tile is dressed and a known one is laid out again straight after the game. The setup functions are only used for the raid-style frames (nameplates have their own), so nothing else gets dressed. `DressAll` also looks the tiles up by the names the game gives them (`CompactPartyFrameMemberN`, `CompactPartyFramePetN`, `CompactRaidGroupNMemberM`, and `CompactRaidFrameN` while it finds them), at login and on the next frame after `GROUP_ROSTER_UPDATE`.

The game's colour, name and highlight updates are shared with the nameplates, so the hooks on `CompactUnitFrame_UpdateHealthColor`, `_UpdatePowerColor`, `_UpdateName`, `_UpdateStatusText`, `_UpdateSelectionHighlight` and `_UpdateAggroHighlight` only act on a frame in `dressed`. The frame a hook receives may be secret ([forever-client.md](forever-client.md#what-is-secret-in-combat)), so `TileOf` checks before using it as a key.

### A tile

The tiles are secure unit buttons, so Serene keeps their state in its own table, `dressed`, rather than on the frame ([architecture.md](architecture.md#state-on-game-frames-and-secure-actions)). `Dress` puts the game's background, its aggro glow and its target frame away with `PutAway` (alpha 0, held there by hooks), and the power bar's background too. It draws the glass as a texture on the tile itself, in the lowest BACKGROUND sublayer, because a child frame of Serene's would sit above the bars, which share the tile's frame level. The hairline is `ns.Hairline` on the tile. The bars are painted like the cards' (`HookBar`, `HookFill`): flat, in the colour Serene keeps for each bar in `colorOf`, and painted again whenever the game sets its own colour or fill. These helpers, `PutAway` and `Movable` are twins of Units.lua's, kept apart because each works on its own file's `holding`, `hooked` and `active`; Units.lua's `Paint` also takes the art's slanted mask off the fill (`Unmask`) and its `HookFill` also hooks `SetColorTexture`, neither known to be needed on a tile. Colours come from `ns.UnitHealthColor` and `ns.UnitPowerColor` (Units.lua); a member who is offline is grey, but only when `UnitIsConnected` says so readably.

Whether a mob is after a member is the game's decision: its aggro glow is still shown and hidden by the game, only held at alpha 0, so `Edge` reads its `IsShown` (a secret answer counts as no aggro). `PLAYER_TARGET_CHANGED` re-checks every tile's edge.

`Layout` hangs the health bar inside the hairline, two pixels in, and the power bar under it with a pixel between, as wide. Without a power bar (Edit Mode's power bar setting, or a role without one) the health reaches the bottom. Where the health starts above the tile's edge is kept in `t.floor`, and whether a power line is under it in `t.powered` (`ns.PartyFloor(tile)` gives both), and every layout ends with `ns.PartyAurasPlace(tile)`, so the auras' lower row stands on the health, never on the power line.

### In a fight

Creating textures on a secure frame waits for the end of a fight. A tile the game sets up in a fight is noted in `waiting` and keeps the game's look until `PLAYER_REGEN_ENABLED`, when `DressAll` runs on the next frame. Moving a tile's bars is allowed in a fight unless the bar reports `IsProtected`; `Movable` checks that, as in Units.lua.

`ns.PartyDebug` prints how many tiles are dressed, how many show power, the groups restyled and the tiles waiting for a fight to end. The setting is `party` (reload).

## UnitHeals.lua

UnitHeals.lua takes over a card's health bar's heal prediction once Units.lua has dressed the card (`ns.UnitHeals.Dress(d)`), and shows or hides the overheal mark each time Units looks at the card's colours, and whenever the game updates its prediction (`ns.UnitHeals.Overheal(d, unit)`). `Dress` also gives the card its `d:Segments()` method, which Units calls when the bars change direction.

`Dress` flattens the heal prediction parts (MyHealPrediction, OtherHealPrediction, HealAbsorb, TotalAbsorb) and strips every mask except each segment's own `FillMask`. On reversed bars the game's segments would grow the wrong way, outside the bar, so `Hang` re-anchors them to grow left and `Mirror` flips their glows and shadows. `MakeMark` makes the overheal mark below, and `PlaceMark` puts it at the bar's full end, which `d:Segments()` moves with the bar's direction.

The overheal mark is a bright line with a fade at the full end of the bar, shown while one of your heals would overflow it. `Overheal` gets that from `CreateUnitHealPredictionCalculator` and `UnitGetDetailedHealPrediction`. The answer can be secret, and a secret can't even be compared with `~= nil`, so it goes straight into `SetAlphaFromBoolean` on the mark's holder frame. The mark is shown and hidden through that frame's alpha rather than the texture's, because the game re-sets the texture's gradient on relayout, which would bring it back. A hook on `UnitFrameHealPredictionBars_Update` re-checks the mark whenever the game updates its prediction.

## CastBar.lua

CastBar restyles your own cast bar (`PlayerCastingBarFrame`), the pet and vehicle bars, and any frame Edit Mode registers as a cast bar system. Each becomes a slim flat bar on glass with the spell's icon at the start, the name inside, the time on the right and a soft spark at the moving end. On your own bars it adds your lag at the cast's end and a channel's ticks; every bar gets a soft flash as it ends and comes and goes in Serene's rhythm.

All of the bar's art is reparented to `hidden`, a frame that's never shown (`Tuck`). Reparenting matters here: the cast bar's flash and glow animations keep setting their textures' alpha, but nothing under a hidden parent is drawn whatever its alpha. Child frames go to alpha 0, except Edit Mode's `Selection`, which you need to drag the bar. The game paints the bar and its fill for each cast, so the colour is re-applied from hooks on both (`HookGame`), using `CastColor` (below). Layout re-runs from `SetSize`, `SetWidth`, `SetHeight` and `SetLook` hooks, the last because Edit Mode's "lock to player frame" switches the bar to another look. Position and scale stay Edit Mode's; `c.gameWidth` remembers Edit Mode's width for when `castWidth` is 0, and `Layout` keeps the size it gave the bar in `c.width` and `c.height`, which the lag and the ticks are placed by (`GetWidth` can be secret). Nothing protected is touched, so it all works in combat.

### Every frame

The bar's `OnUpdate` hook runs `Tick`. `Read` takes the game's state once: `casting`, `channeling` and `reverseChanneling` with `rawget`, and the value and its range through `Clean`, so a secret leaves them nil and nothing below is drawn from them. Then:

- `Spark` sits on the fill's moving end while a cast goes on.
- `Time` writes the time in a font string of Serene's own (`c.time`). The game's `CastTimeText`, and any other text on the bar, is held at alpha 0, so Edit Mode's "Show Cast Time" no longer decides; `castTime` does. A cast's time left is the range minus the value, a channel's is the value, since a channel counts down. When the cast ends the last words stay while the bar fades.
- `Zone` is the lag: a muted strip as wide as your lag is long, over the fill, which dims through it. A cast ends at the fill's far end, a channel at its start (the fill empties towards it), and a reversed fill swaps the sides. The lag is measured from `UNIT_SPELLCAST_SENT` to the `UNIT_SPELLCAST_START` or `_CHANNEL_START` after it (`Measure`, at most `LAG_MOST`, so an instant spell's leftover send doesn't count); until a cast has measured it, the game's world latency from `GetNetStats` stands in.
- `Ticks` marks where a channel's ticks land. `TICKS` gives the seconds between them by each spell's first rank; `TickEvery` turns those into names through the game, so every rank and any language matches, and the channel is named by `UnitChannelInfo` (or the bar's `spellID`). A channel Serene doesn't know gets no marks. They are looked up once per channel, keyed by its spell and length, so a pushback that shortens it places them again.
- `Flash` and `FadeIn` run the two animations below.

The lag and the ticks are only drawn on a bar whose `unit` is the player (or which has none); the pet's bar has neither.

### How a cast ends

This client's cast bar is the mixin from the game's `CastingBarFrame.lua`, and it ends a cast through its own methods, which CastBar post-hooks:

- `PlayFadeAnim` runs when a spell lands: a light flash (`LANDED`) over the whole bar, fading out.
- `PlayInterruptAnims` runs when it's interrupted or fails: the same in `FAILED` red, slower.
- `ApplyAlpha(1)` runs when a cast starts. It puts out the last cast's flash. With `castFade` on, if the bar was away (not visible), it is set to 0 and `FadeIn` brings it to full over `IN_TIME`. A bar still fading from the last cast comes back at once.

The way out is the game's own animations, `FadeOutAnim` (a 0.2 s delay, then 0.3 s to nothing) and `HoldFadeOutAnim` (a 1 s hold after an interrupt, then 0.3 s). When the fade finishes, the game hides the bar. `FindFades` keeps their fading parts (an `Alpha` animation to 0) with the game's durations in `c.fades`, and `Retime` sets them to `OUT_TIME`, Fade's 0.9 s, or gives the game's times back when `castFade` goes off. The game also shakes the bar on an interrupt (`InterruptShakeAnim`), which a hook on its `Play` stops at once while `castFade` is on; with it off, the bar shakes as the game has it, and fades in the game's time. A bar without these methods keeps the game's ending.

### The target's and focus's cast bars

`ns.DressUnitCast(d, relayout)` turns the target's and focus's cast bars into a slim line under their cards; Units.lua calls it for each card that has a target of its own, with the function that places the row again when the game moves the bar. `ns.LayoutUnitCast(d, narrow, y)` draws it in the row Units.lua worked out: `narrow` is the room left for the target of target, `y` the row's top. These bars follow `units`, not `castBar`. Its colour comes from `CastColor`: newer cast bars say what they show in `barType`, older ones only colour the bar, so the raw colour is classified (red for a failed cast, grey for one that can't be interrupted, green for a channel). Your own cast bar uses the same `CastColor`, so the two always match.

Settings: `castBar` (reload), `castHeight`, `castWidth` (0 for Edit Mode's width; `ns.CAST_WIDTH_GAME` is where the panel's slider shows "Edit Mode's"), `castIcon`, `castText` (`"in"`, `"under"` or `"none"`), `castFont` (0 for automatic, shown in the panel as `ns.CAST_FONT_AUTO`), `castTime` (`"left"`, `"both"` or `"none"`), `castLatency`, `castTicks`, `castFlash` and `castFade`. All but `castBar` apply live. `ns.CastDebug` prints the bars dressed, how many of the game's fades each had, and your lag and whether it was measured.

## Swing.lua

This client has a swing timer of its own, an Edit Mode system with a frame for each hand, driven by the `PLAYER_SWING` event (see [forever-client.md](forever-client.md)). Swing.lua restyles it rather than running a timer of its own.

The frames' names aren't documented, so `FromEditMode` looks them up in `EditModeManagerFrame.registeredSystemFrames` by `system == Enum.EditModeSystem.SwingTimer`, and if that finds nothing, `FromNames` searches `_G` for names containing "SwingTimer", at most every 5 seconds until both are found.

`HideIn` sets the game's art to alpha 0: the frames' top-level regions and children, and deeper down only regions that ignore their parent's alpha. The old alphas go into `hiddenArt` so `ShowArt` can restore them, which is why `swing` switches off without a reload. Serene's own drawing, `lines`, is a child of UIParent placed on the main-hand frame's centre, copying that frame's scale and alpha every frame. It has a row for the main hand (warm white), the off hand (fainter) and Auto Shot or a wand (gold, with the last half second tinted, where a hunter has to stand still), each with the weapon's icon at its start.

`PLAYER_SWING` starts each row's timer. `UNIT_ATTACK_SPEED` and `UNIT_RANGEDDAMAGE` rescale a swing in progress while keeping the part already done. Whether you're attacking comes from `PLAYER_ENTER_COMBAT` and `PLAYER_LEAVE_COMBAT` (melee) and `START_AUTOREPEAT_SPELL` and `STOP_AUTOREPEAT_SPELL` (Auto Shot and wands); after a `/reload` it is seeded from `IsCurrentSpell(6603)` (Attack) and `IsAutoRepeatSpell(75)` (Auto Shot).

`Paint` runs every frame. The lines are only drawn while one of the game's swing frames is visible, which is the game's `showSwingTimer` option at work, and they take on that frame's alpha. They fade in while you're attacking or a swing is running and fade out `LINGER` (1.5 s) after the last swing. While Edit Mode is open, each row shows a fixed demo position so the frames can be placed.

Settings: `swing`, `swingRanged` (the Auto Shot row) and `swingSize` (50 to 300 percent; it changes thickness, the width is Edit Mode's).

## Regen.lua

Regen draws the five-second rule: after you spend mana, a thin gold line under your mana bar grows over five seconds, with a notch at each second, until full regeneration starts again. It begins at the round portrait's rim, and `Reach` works out where the line meets the circle. The line is a child of the power bar from `ns.PlayerPowerBar()`, so it follows Units' layout and the fade.

Mana counts as spent when a `UNIT_SPELLCAST_SUCCEEDED` of yours and a drop in mana arrive within `PAIR` (0.5 s) of each other, in either order. A mana drain from someone else, or a cast made free by Clearcasting, doesn't start the line. When the mana value is secret, the spell's cost from `C_Spell.GetSpellPowerCost` decides instead. If the power type itself is secret, the bar is assumed to show mana; only a known non-mana form such as bear or cat hides the line.

The setting is `manaRegen`, and it switches live.

## Experience.lua

When you gain experience, Fade brings the experience bar back for five seconds (it asks `ns.XPGained()`), and Experience.lua animates the gain on it: a gold fill runs from the old value to the new one with a glowing tip, then the bar's own colour sweeps in over the gold.

Serene never writes to the game's bar, since setting its value from outside leaves it empty (see [forever-client.md](forever-client.md)). Everything is drawn on an overlay instead. On the first `OnUpdate` after the event, once the game has handled the same gain, it picks one of two modes. In "cover" mode the game has jumped straight to the new value, so Serene copies the fill's atlas, colour and blend mode, hides the game's fill, animates its copy and then hands the game's fill back; they're the same pixels, so nothing pops. In "follow" mode the game is animating its own bar, and the gold runs just ahead of it. The glow has a frame of its own and fades through that frame's alpha, which looks smoother than fading the texture.

The bar is found by searching the status-tracking containers (`CONTAINERS`) for a visible status bar whose maximum equals `UnitXPMax("player")`. A level-up is handled 0.2 s late, because the new level's numbers arrive after the event.

The setting is `xpGain`. `/serene debug` (`ns.XPDebug`) prints whether the bar was found, the last mode used and timing for the last fade.
