# Bags, bank and merchant

Ten files work together here. `Items.lua` reads the bags and the bank's containers, decides what an item is and keeps the player's marks on items; `Inventory.lua` remembers what every character carries; `Window.lua` holds what Serene's own windows share (here and in [mail.md](mail.md)); `Bags.lua` draws the bags and bank windows, `BagSlots.lua` the rows of bag slots and bank tabs under their headers, `BagRoom.lua` "make room" above the bags, `BagMenu.lua` the small menu they open and `BagOpen.lua` the opening of containers from it; `Vendor.lua` draws the merchant window and sells junk and repairs at every merchant; `Stacks.lua` buys full stacks and restyles the game's how-many popup.

The merchant's two files and their settings:

| File | Part | Switched by |
|---|---|---|
| `Vendor.lua` | Serene's merchant window | `merchant` |
| | junk selling, repairs | `sellJunk`, `autoRepair` (with or without the window) |
| `Stacks.lua` | full-stack buying, the "Alt-click" hint | `buyStacks` |
| | the restyled stack-split popup | `merchant` |

The bags, bank and merchant are Serene's own windows. The game's windows still exist and open and close as the game decides, only out of sight; [architecture.md](architecture.md) describes how each is put away.

## Items.lua

`ns.Items` is the one place that answers "what is in this slot and where does it belong". Bags, Vendor, Stacks and Tooltip all go through it.

`Items.Bags()` lists the player's containers: bags 0 to `NUM_BAG_SLOTS`, plus the reagent bag and the keyring where the client has them. `Items.Carried(bag)` says whether a container is one of the bags you carry, not the keyring (the menu's rows of BagOpen and Vendor are only for those). `Items.FreeSlots(bag)` gives the room left in a bag and its family (what kind of bag it is). `Items.Kind(bag, family)` says what kind of room a bag holds: nil for room for any item, else a word: `"keys"` for the keyring, `"reagents"` for the reagent bag, and for a special bag the word of a bit of its family (`FAMILY`: `"quiver"`, `"soul"`, `"herbs"`...). It walks `FAMILY` with `pairs`, so a bag whose family has several bits set gets an arbitrary one of them as its kind. `Items.Room()` adds up the room for any item in the ordinary bags (those `Kind` gives no word) and lists the special ones (a quiver, a soul bag) on their own; it is the one count of room: TopBar's and MenuBar's bag words, Mail's collecting and "make room" opening by itself all use it, and the bags' foot counts by the same `Kind`. `Items.BankTabs()` lists the character's purchased bank tabs, and `Items.BankBags()` every container of the bank: the tabs, or on a bank of the older kind its own slots and its bags.

`Items.Slot(bag, slot)` reads one slot through `C_Container.GetContainerItemInfo` (or the old global) and returns a plain table with `bag`, `slot`, `link`, `id`, `icon`, `count`, `quality`, `locked`, `quest`, `noValue` and `loot` (it opens: the game's `hasLoot`), or nil for an empty slot. Every value goes through `Clean`, so a secret comes back as nil rather than raising an error later.

`Items.Describe(entry)` adds the item's class, subclass, equip slot and name, and decides whether its stacks merge into one cell. Stackable items merge; gear never does, because each piece can be different. It works on saved entries of other characters too, which only carry a link, count and quality.

`Items.Section(entry)` decides the section. A pin the player set (`bagPins[itemID]`) wins as long as the section still exists, either built-in or one of the player's own in `bagCats`. Without a valid pin, `AutoSection` decides: quest items go to Quest (so a grey quest item is never junk), quality 0 goes to Junk, bags and quivers to Other, anything equippable to Equipment, and the rest by item class. `Items.IsJunk(entry)` is simply `Section(entry) == "Junk"`, which gives the one rule both windows use: what you see under Junk is what gets sold, and nothing else.

`Items.Sort(entries)` puts entries as the bags show them: it merges stacks into cells (`Cells`) and groups the cells by `Section`, the player's own sections first in their saved order, then the built-in ones in the order of `Items.SECTIONS`, leaving out a section with nothing in it. Within a section `Earlier` sorts by quality, class, subclass, name and count, then by where the stack lies, so equal cells don't swap between redraws.

Items also keeps the player's marks on items, in `SereneDB`: `Pin(id, name)` gives an item a section (nil: back to its own) and `Pinned(id)` reads it (`bagPins`); `Own()` lists the player's own sections (`bagCats`), `AddSection(name)` adds one (not a built-in name, nor one twice) and `RemoveSection(name)` takes it away with every pin pointing at it; `Keep(id, on)` and `Kept(id)` mark an item "make room" never suggests (`bagKeep`). Bags.lua's menu writes them and draws the bags again; BagRoom.lua reads `Kept` and keeps an item from its own "keep".

`Items.SellPrice(item)` returns what a vendor pays for one (0 if nothing), and `Items.Coins(copper, red, short)` formats money with the game's coin icons, in a quiet red for an amount you can't pay. The short form is for a word on a band (TopBar's money): the gold with its silver once there is gold, else silver and copper; the game has no short form, so it is built here.

## Inventory.lua

`ns.Inventory` keeps what every character carries in `SereneDB.inv`. Bags.lua stores every scan of the player's own bags or bank with `Remember`, keyed by realm and character name (with the surname, `ns.Me`):

```lua
inv[realm][name] = {
	class = "MAGE", money = 123456,
	bags = { { link, count, quality }, ... }, bagsFree = 12, bagsSpecial = { quiver = 4 }, bagsAt = time(),
	bank = { ... }, bankFree = ..., bankSpecial = ..., bankAt = time(),
}
```

`bankAt` here is a timestamp and has nothing to do with the `bankAt` setting. The bags are remembered whenever they change, even while closed; the bank only while the player is at a banker, since that's the only time it can be read. Clicking the name in the header switches the window to another character (`CharacterMenu`, `win.viewing`), and the "bank" word opens the remembered bank from anywhere.

The same data feeds the item tooltip counts (`bagCounts`), which Inventory.lua adds itself: its module's `init` hooks the tooltips when `bags` is on. `OnItemTooltip` is a `TooltipDataProcessor` post-call (or an `OnTooltipSetItem` hook on older clients). It uses an index built lazily by `Index` and thrown away on every `Remember`, and it only adds lines for what the player wouldn't see anyway: the bank, and other characters.

## Window.lua: what the windows share

The windows are built from the same few pieces, so they look and behave alike: `ns.Window.Make(name, width, height)` makes one (above the world, kept on the screen, hidden until shown, on glass); `Glass(frame, alpha)` lays the dark glass and the soft gold rule along the top (the small menu a touch darker, 0.94); `FootLine(win, pad, foot)` the faint line that sets the merchant's and the mailbox's foot apart; `Text` makes a line of text; `Word(parent, text, onClick, tip)` a word to click, muted, gold while its `on` is set (`Paint`), white under the mouse, with a tooltip of what a click does (Bags.lua wraps it so its words take a drop and a drag like the glass around them); `HideTooltip` puts the game's tooltip away. `Scroll(win, width, step)` makes a list the mouse wheel moves a few rows at a time, with its thumb, a thin gold line at the right (`win.thumb`, placed again by `Thumb` after each draw), and `Wheel` is the wheel alone (the send page's letter). `Soon(Draw, Win)` folds a window's events into one draw on the next frame, as long as the window shows. `Dock(win, order, Wanted)` and `Docked(win)` keep the row of windows to the left of the bags ([How the windows sit together](#how-the-windows-sit-together)).

`ns.Window.Aside(frame, away, home)` puts one of the game's windows out of sight while it stays open: alpha 0, at x = −10000, and clamp-to-screen turned off (clamping would pull it back on screen; it is given back with the window). `Aside(frame, false)` restores the points it had. Its state is kept per frame, so the bank page, the merchant's and the mailbox's never mix. The points are saved only when the window isn't already aside, told by its x being beyond half of −10000 rather than equal to it ([forever-client.md](forever-client.md#the-games-frames)): saved from the off-screen place, `Aside(false)` would put the window back out of sight. With `home`, a window that had no point of its own goes back where the game's left panel opens.

`ns.Window.Stand(spec)` is the pattern of the merchant's and the mailbox's windows, where Serene's window stands in for the game's through a visit and the game's stays open underneath. The stand follows the visit itself, so a module hands it only what is its own. Given the game's window by name, the setting, the events that start and end a visit (`starts`, `ends`), the visit's `Enum.PlayerInteractionType` (`interaction`: the interaction manager's events count only for that kind), the game's call that ends a visit (`quit`), and the module's `Window`, `Make`, `Place`, `Draw`, `Begin` and `Finish`, it:

- keeps whether a visit is under way in `stand.open`, which the module reads (Vendor's selling and buying, Mail's collecting);
- at a visit's start calls `Begin` (the module's fresh state for the visit), and with the setting on sets the game's window aside with `Aside`, makes or shows or draws Serene's, and a frame later sets the game's aside again and places Serene's again (the game's window can come a moment after the event, and the bags it opens with it, to stand beside);
- at its end calls `Finish` and hides Serene's window; when you close Serene's window instead, its cross or Escape, it ends the visit with `quit` (`CloseMerchant`, `CloseMail`), as the game's own window would;
- with `Follow()`, for `init`: listens for the events, takes the game's window out of the game's panel layout while Serene's is used and gives back its listed `area` when it isn't (`Unlist`, see [Vendor.lua](#the-window-and-the-games-frame)), sets the game's window aside from its `OnShow` and from `UpdateUIPanelPositions` (which re-places the game's panels), and ends the visit a frame after it hides (`opens`: its showing starts a visit, should the event not have come yet);
- with `Refresh()`, the module's `refresh`: the setting switches live, even in the middle of a visit, swapping the two windows;
- `IsAside()` says whether the game's window is out of sight, for `/serene debug`.

`tools/test/spec/visits.lua` runs the same visit against both windows.

## Bags.lua

### The windows

There are two windows, `SereneBags` and `SereneBank`, both made by `MakeWindow`. Along the top runs a header: the character's name (click it to look at another character's bags), then the words "bank", "bags" and "make room" on the bags window, "tabs" on the bank, and a close cross. Below it come the sections, a cell for free space at the foot, and a row of bag slots that the "bags" or "tabs" word opens. The bank opens beside the bags or where the player put it (`bankAt`); Shift-drag moves a window, and dragging the bank while it sits beside the bags moves both. Positions are saved in `bagsPos` and `bankPos`.

A window is redrawn by `Refresh(win)`. For the player's own bags it calls `Scan` over the live containers; for another character, or the bank away from a banker, it uses `Remembered`. Either way the entries go through `Items.Sort`, which merges stacks into cells and groups them in sections ([Items.lua](#itemslua)). `Layout` places the cells and draws section headers.

A merged cell keeps all its stacks in `cell.slots` and shows the button of the first stack that isn't locked (`cell.live`). A stack that is in a mail or a trade is locked, so the next one answers clicks, and the cell only turns grey when every stack is locked.

Events don't redraw directly. `OnEvent` calls `Dirty(win)`, which marks the window and shows a one-frame ticker; the ticker refreshes each marked window once, however many bag events arrived in that frame. When the bags are closed, the ticker still scans and remembers them.

### Following the game's windows

`HideGameWindows` reparents `ContainerFrameCombinedBags`, `ContainerFrame1..N` and `BankFrame` into a frame that is never shown (`BankFrame` through `Stow`, which leaves it out while the bank has no tab yet, see [BagSlots.lua](#bagslotslua)). A frame inside a hidden parent still reports `IsShown()` as true, so the game's open/closed logic keeps working unchanged. Serene follows it: the global bag functions (`OpenAllBags`, `ToggleBag` and the rest) and the game frames' `Show`/`Hide` are hooked to `Sync`, which shows Serene's bags whenever any of the game's bag frames is open. That's why B, the bag buttons, merchants and bankers open and close Serene's bags without any special handling.

The reverse also has to hold. When Serene's bags close, `OnHide` calls `CloseAllBags` (with the `syncing` flag set, so `Sync` doesn't react), because otherwise the invisible game window would stay open and the next B would close it instead of opening the bags.

The banker is the one case the game doesn't cover: its bank window is out of sight, so it no longer opens the bags itself. On `BANKFRAME_OPENED` Serene shows the bank, opens the bags if they weren't open (and remembers that in `bagsByBank` so it closes them again on `BANKFRAME_CLOSED`). Closing Serene's bank ends the banker interaction through `CloseBankInteraction`.

### Item buttons

The cells for live slots are the game's own item buttons (`ContainerFrameItemButtonTemplate`, made in `LiveButton`), so clicking, dragging, using, splitting, selling and right-click-to-bank all work without Serene calling anything protected. The template reads its bag from its parent, so each button sits in a per-bag holder frame (`Holder`) that has `SetID(bag)`, `GetBagID()` and `IsCombinedBagContainer()`. `Dress` hides the template's art (the `HIDE` list) and `Decorate` adds Serene's: a faint ground, a quality line for uncommon and better (gold for quest items), the new-item glow, a free count and the gold "keep" dot. Serene's own clicks on them (the Alt-right-click menu, the Shift-right-click at the send page) are `OnItemClick`, set as the button's `PostClick` and never hooked onto its `OnClick`, so the game's click runs without Serene's code in it. A button is never made in a fight: made then, its template's parts come out written by Serene, and the game refuses food and the like from it until a reload ([forever-client.md](forever-client.md#the-games-frames)). So `Warm` makes the button of every slot of the bags you carry beforehand, out of a fight, whenever the bags are scanned (at login, on each bag event, open or closed) and when a fight ends. A cell whose slot has no button yet in a fight (the bank's, at a banker) is drawn as a plain cell, as a remembered one is, and the window is marked `pending` and laid again when the fight ends. `Born` looks at each button as it is made: one whose template parts came out written by an addon is said in chat and kept in `probeButtons` ([workflow.md](workflow.md#testing-in-game)). Cells of another character's bags are plain buttons (`OfflineButton`) that show the item's tooltip by hyperlink. At the mailbox, while the mail window's send page is open, `OnItemClick` gives a Shift-right-click to `ns.MailAttachAll`, which puts every stack of the item onto the mail ([mail.md](mail.md#the-send-page)).

The free cell at the foot is the game's button for the first free slot, so an item dropped on it goes there. The rest of the glass takes a drop too: `Drags` gives the window, its words, its section headers and the "make room" panel an `OnReceiveDrag` and an `OnMouseUp` (for an item picked up with a click and clicked onto the glass) that call `PutDown`. That scans the live containers again and puts what the cursor holds into the first free slot that takes any item, with `C_Container.PickupContainerItem`; a merchant's item on the cursor is bought that way, as on the game's own empty slot. It does nothing on another character's window, on the bank away from a banker, or with no free slot, so the item stays on the cursor. A drop can arrive both as the end of a drag and as a mouse-up, so `PutDown` sets `win.droppedAt` and ignores a second one within 0.2 seconds; the same mark keeps a word from taking the drop as a click. Dropped on an item's cell, it is the game's button that answers (a swap, or a stack merged).

Whether the item buttons are protected is read from the first button made (`protectedButtons`); on this client they aren't. Were they, a live window that needs a refresh in combat would only be marked `pending` and refreshed on `PLAYER_REGEN_ENABLED`. The buttons that exist keep working in a fight either way.

### Sections and the menu

Alt-right-click on an item opens Serene's own small menu (`ns.BagMenu` in BagMenu.lua, not UIDropDownMenu; it also lists whose bags or bank to look at): the player's sections, the built-in ones, "A section of your own..." (`Items.AddSection`), "Back to its own section" and "Never suggest deleting" (`Items.Keep`). Picking a section is `Items.Pin`; each change draws the bags again. On an item in your bags that opens, the rows of [BagOpen.lua](#bagopenlua-opening-containers) come first, under its name, and at a merchant Vendor.lua's "Sell all of these" after them ([Junk and repairs](#junk-and-repairs)). Right-clicking the header of one of the player's own sections offers "Remove this section", which calls `Items.RemoveSection`, dropping every pin pointing at it.

### Settings

`bags` needs a reload. `bagColumns` is clamped to 4–24 in `Columns` (the panel offers 6–16). `bagCounts` turns the tooltip counts on, `bankAt` places the bank. `bagPins`, `bagCats`, `bagKeep` and `inv` are data rather than settings, as are `bagsPos`, `bankPos` and `bagsNoted`.

A few things to be aware of: a bag put on in a fight gets its buttons only when the fight ends, so its items are plain cells till then. A refresh that arrives while a window is being dragged is dropped rather than deferred (`win.moving`).

## BagSlots.lua

The row under each window's header is drawn here: `ns.BagSlotsRow(win, live)` for the bags, `ns.BankTabsRow(win, live)` for the bank, and `ns.BagSlotsHover(win)` after each refresh so the tooltip and the faded cells follow what changed under the mouse. Bags.lua calls them from `Refresh` and shares its measures as `ns.bags`, the way Chat.lua shares `ns.chat`. Each row sets `win.rowHeight`, which `Layout` starts the sections under.


The row of bag slots lets the player put on, swap and take off bags (`PutOn` and `TakeOff`: `PutItemInBag` and `PickupBagFromSlot` for an inventory slot, `C_Container.PickupContainerItem` for a bank tab's bag; `Holds` says whether a slot takes a bag); hovering a slot highlights that bag's items with `Spotlight`. The bank comes in two kinds. An older bank has its own slots plus bag slots to buy (`BankBagSlots`). This client's bank is tabbed: `Items.BankTabs` reads the purchased tabs from `C_Bank.FetchPurchasedBankTabData`, and `BankTabSlots` gives a slot for each, as the game's own page does: the first tab is the bank's own room and holds no bag (`own`), and each later one holds a bag in the game's container of tabs' bags, `Enum.BagIndex.Characterbanktab`, at the tab's number. `ReadSlot` reads it there, the tooltip shows it with `SetBagItem`, and `PutOn` and `TakeOff` pick it up or put it down there (see [forever-client.md](forever-client.md#classic-content-retail-engine)); `/serene debug` prints each tab with its bag. Serene never buys a tab itself: `C_Bank.PurchaseBankTab` is the game's alone (see [forever-client.md](forever-client.md#the-games-frames)). `Buyer` lays a button of the game's `BankPanelPurchaseButtonScriptTemplate` over the "buy a tab" word and over the "+" slot (`win.buyTab` says it's there); a click on it is the game's, which asks with its own `CONFIRM_BUY_BANK_TAB` and buys on "Yes". A new character's bank has no tab yet and its first is free; the game's own page buys it as it shows (`PurchaseFirstSlot`), and only when the game itself shows it. So while `NoTabYet` holds (no tab known from the game, and none remembered: the bank in `inv` has no items and no room), `Stow` (in Bags.lua) leaves `BankFrame` under `UIParent` rather than in the hidden frame. At the banker the game shows its page and buys the tab, and a hook on the page's `OnShow` (and on `UpdateUIPanelPositions`, and a frame later) sets it aside with `Aside` ([Window.lua](#windowlua-what-the-windows-share)): no opacity, off the screen, as Vendor.lua does with the merchant's. The game's panel layout keeps the left place for it during that visit. When the page hides, `Stow` puts it in the hidden frame once the bank has a tab; it never moves the page while it's shown, since leaving the screen would close the bank (its `OnHide` calls `C_Bank.CloseBankFrame`). Should the free tab still be there ("buy a tab  free"), the word buys it like any other. A bag slot of the older bank, or a tab where the client has no such template, is bought on the game's own page: the "buy" word calls the bank window's `Reveal` (in Bags.lua), which sets `revealing`, takes it out of `Aside`, puts the game's `BankFrame` back under `UIParent` and hides Serene's bank, so the purchase happens there with its own confirmation. `BANKFRAME_CLOSED` puts the frame away again (`Stow`).

## BagRoom.lua: make room

"make room" suggests the stack a vendor pays least for, in a small glass panel above the bags (`MakeRoom`, `Suggest`, `Cheapest`). Bags.lua drives it through `ns.BagRoom`: the word calls `Toggle`, each refresh calls `Suggest(win, live)`, opening the bags calls `OpenIfFull`, and the cell of `Suggested()` glows. It draws with the bags' own words and measures from `ns.bags`, so its words drag the bags and ignore the click at the end of a drag like theirs. It skips anything a vendor won't buy, quest items, locked items, the keyring and kept items (`Items.Kept`). Delete, skip (for this opening only) or keep are the choices. It opens by itself when the bags open completely full (`BagsFull`: no room left in `Items.Room`, which counts only bags that take any item).

`Delete` is careful because it destroys an item: it reads the slot again and gives up if the link, count or lock changed since the suggestion, picks the item up and checks that the cursor holds that item, calls `DeleteCursorItem`, and checks the cursor is empty afterwards.

## BagOpen.lua: opening containers

Alt-right-click on a clam, a pouch or any item in your bags that opens puts two rows at the top of the menu, under the item's name (`ns.BagOpen.Rows(id, bag)`): "Open all of these" with how many of that item you carry, shown when there is more than one, and "Open every container" with how many openable items there are in all, shown when that is more. The bank's items and other characters' get neither. While it is opening, the one row is "Stop opening".

An item opens when `Items.Slot` says `loot` (where the client gives no `hasLoot`, when its tooltip has the game's `ITEM_OPENABLE` line). One whose tooltip says `LOCKED`, a lockbox not yet picked, is never counted or opened. The keyring is passed over.

`Start` opens the first one with `UseContainerItem` from the menu's click; the rest are opened by `Next`, out of the click, one step after another (`run.phase`, looked at every `STEP`, 0.1 s, by `Tick`):

| Phase | Waits for | Then |
|---|---|---|
| opening | `LOOT_OPENED`, at most `WAIT` (3 s) | looting; too long: it stops ("one didn't open") |
| looting | `LOOT_CLOSED` | settling |
| settling | the stack opened to show one fewer (or be gone) and no longer locked (`Settled`), at most `SETTLE` (5 s) | pausing; too long: it stops ("one still holds loot": its loot window was closed with loot left in it) |
| pausing | `PAUSE` (0.5 s) | `Next` opens the next |

Opened straight after the last one's loot window closed, the next is refused with the game's "Internal Bag Error" (`ERR_INTERNAL_BAG_ERROR`); the wait for the bags and the pause are for that. Should it still come while opening, the same is tried again after `AGAIN` (1 s), up to `RETRIES` (2) times, before it stops and says so.

On `LOOT_OPENED` the loot is the game's when its auto loot is on (the event's first argument); otherwise `TakeRest` takes what is still in the window `TAKE` (0.2 s) later with `LootSlot`, last first. `Next` looks for the item again each time (`Find`), so stacks that moved or emptied don't matter, and the count shown grows when a container gives another.

It also stops, with one line in the chat saying how many of how many were opened and why, when the game says the bags are full (`UI_ERROR_MESSAGE` with `ERR_INV_FULL`; the loot window stays open on what didn't fit), when a fight begins (`PLAYER_REGEN_DISABLED`), and on "Stop opening". Finished, the line is the item's link and how many, or the number of containers. It never starts in a fight, and opens at most `MOST` (200) in one go. Its events are registered only while it runs. Each step of the last run (each use, loot event, error and stop, with the time) is kept for `/serene debug`.

## Vendor.lua: the merchant window

### The window and the game's frame

`SereneMerchant` is one scrolling list of the merchant's goods, with a search and "usable only" filter over it (`merchantSearch`, `merchantUsable`) and the buy/buyback tabs, repair cost, junk worth and money in the foot. Each row shows the icon, the name in its quality colour, the price, and a short note: how many the merchant has left, how many you have in your bags and bank (`merchantCounts`), "running low" for a reagent from Reagents.lua, or a red reason you can't use it. The window's height is set from the merchant's total number of goods (between `FEWEST` and `MOST` rows), so it doesn't change size while you search. It sits in the row to the left of the bags, after the bank when that is there ([How the windows sit together](#how-the-windows-sit-together)), or where the game's window would open (`merchantAt`).

The game's `MerchantFrame` stays genuinely open the whole time, because right-click selling from the bags, the game's purchase confirmations and closing the visit all depend on it. Vendor.lua keeps it through a stand (`stand`, from `ns.Window.Stand`, see [Window.lua](#windowlua-what-the-windows-share)), which sets it aside for the visit and gives it back after. It is set aside again from the frame's `OnShow`, from `UpdateUIPanelPositions` and once more a frame after `MERCHANT_SHOW`, because the game's window can appear a moment after the event.

Out of sight, the game's window would still hold its place in the game's panel layout: `UIPanelWindows` lists it with `area = "left"`, so the professions, the spellbook or the character window would open beside an empty space. The stand's `Unlist` clears its `area` with the game's `SetUIPanelAttribute` while `merchant` is on (with no area, `ShowUIPanel` and `HideUIPanel` just show and hide it) and gives back the listed area when it's off. It does so at login, on every refresh and when the game's window hides, but never while that window is open, since the layout keeps a window it has placed until the window closes.

A visit starts on `MERCHANT_SHOW` and ends on `MERCHANT_CLOSED`, on `PLAYER_INTERACTION_MANAGER_FRAME_HIDE` for the merchant, or when the game's frame hides; the stand follows it ([Window.lua](#windowlua-what-the-windows-share)). `Begin` clears the per-visit caches and, a frame later, calls `Arrive`. Closing Serene's window calls `CloseMerchant()`. The `merchant` setting switches live: the stand's `Refresh` swaps between the two windows even in the middle of a visit.

### Reading the goods

`Offer(index)` reads one item through `C_MerchantFrame.GetItemInfo` (or `GetMerchantItemInfo`) into a table with the price, lot size, supply, max stack, extended costs (tokens and items) and whether you can afford it. `Gather` builds the list for the current page and search, and `Draw` fills the rows. Merchant events go through a one-frame ticker (`Soon`, from `ns.Window.Soon`) like the bags.

The red reason comes from `Reason`. It reads the item's tooltip lines (`C_TooltipInfo.GetMerchantItem`, or a hidden scanning tooltip), takes the first red line after the name and shortens it with `Short`. The patterns in `Short` are built from the game's own localized strings (`ITEM_MIN_LEVEL`, `ITEM_MIN_SKILL`, `ITEM_REQ_REPUTATION`, `ITEM_CLASSES_ALLOWED`...), so "Requires Level 40" becomes "level 40" in any language. Recipes the player already knows read "known". Reasons are cached for the visit, except when the tooltip had no lines yet, so a reason that wasn't loaded is asked for again on the next draw.

### Buying

Row clicks follow the game's own merchant buttons: right-click buys, a plain left click or a drag picks the item up, Shift opens the how-many popup (`HowMany`, using the game's `StackSplitFrame` with the row as its owner), Ctrl and other modified clicks go to `HandleModifiedItemClick`, and Alt buys a full stack through `ns.MerchantBuyStack`. Dropping an item from the bags on the window sells it (`DropSell`).

`Buy` checks with `Still` that the merchant still sells the same item at that index, then buys whole lots. Items with extended costs or that can't be returned, and purchases above the game's `MERCHANT_HIGH_PRICE_COST`, go through the game's own confirmations: `MerchantFrame_ConfirmExtendedItemCost` and `MerchantFrame_ConfirmHighCostItem` expect one of the game's merchant buttons, so `Proxy` builds a hidden button carrying the same fields (`price`, `extendedCost`, `link`, `count`...). Where the game has no confirmation for a case, `Ask` shows Serene's own popup. A purchase larger than the merchant sells at once goes through `Parts`, in parts of `GetMerchantItemMaxStack`.

When the merchant sells the ammo you shoot, the header shows "fill quiver" (or "fill pouch", for bullets) with its price, left of the cross. `AmmoInUse` reads the ammo slot, and when that gives no projectile it takes the ammo your quivers hold most of. `AmmoPlan` finds it among his goods and `QuiverRoom` measures what your quivers or ammo pouches (`Quivers`: the bags of family 1 or 2) still take of it: the free slots of every one whose family shares a bit with the ammo's (`GetItemFamily`, or the projectile's subclass where the game gives no family), plus what its stacks there still hold. Ordinary bags never count, so filling never spills into them. The count is whole lots, cut to what you can pay for and what he has. Items paid with tokens keep the game's own buying. `AmmoPlan` returns why when there is nothing to buy, and `/serene debug` prints it with each step's finding. The click (`FillQuiver`) buys through `Parts`, or asks first above `MERCHANT_HIGH_PRICE_COST`, and puts the word away for a moment and a half so a second click can't buy again before the bags have the ammo.

### Junk and repairs

`Arrive` runs at the start of every visit, whether the player uses Serene's window or the game's, and does nothing if Shift is held. With `sellJunk` on it sells the junk, then with `autoRepair` on it repairs.

`FindJunk` collects every slot `Items.IsJunk` says is junk and that sells for something, skipping locked items and items without value, up to `MAX_SELL` (120) slots, each a whole stack. Selling is refused in combat and when the merchant doesn't buy, which the game shows by whether `MerchantSellAllJunkButton` is shown; that's why `Arrive` runs a frame after the window appears. `Sell` puts the items in a queue that an `OnUpdate` works through one item every 0.15 seconds (`SellNext`), reading each slot again first so an item that moved or changed isn't sold by mistake. After the last sale it waits half a second for the money to arrive, prints one line with the total and only then calls the repair.

The same queue sells one item on request. At a merchant who buys, the bags' Alt-right-click menu on an item in your bags (`ns.VendorRows(id, bag)`, called by Bags.lua) has "Sell all of these" with how many you carry: every stack of it that sells for something and isn't locked (`FindAll`, at most `MAX_SELL` stacks), found again at the click. `Sell`'s third argument names what is sold, the item's link, for the line after ("sold 7 [Linen Cloth] for 91c"). There is no row for the bank's items, another character's, an item that sells for nothing, or while something is being sold, and the click sells nothing in a fight.

With `repairGuild` on, `Repair` uses the guild's money when the guild allows repairs and the player's withdrawal allowance covers the whole cost (−1 means no limit). Otherwise the player's own gold pays for all of it; the cost is never split up front. The server answers a guild repair asynchronously, so `JudgeGuild` looks again after 1.5 seconds and pays whatever is still damaged with the player's gold. Without enough money, nothing is repaired and a line says so.

`merchantNoted` records that the one-time note about another merchant window (Wanderer's) has been checked; Bags.lua does the same for other bag addons with `bagsNoted`.

## Stacks.lua: full stacks

`Plan(index)` works out what "a full stack" of a merchant item means: the item's max stack size, limited by what the player can pay and by the merchant's supply, rounded down to whole lots. It returns nil for items paid with tokens or other items, and for items that don't stack; those keep the game's normal buying. `Purchase` then buys the count in parts of `GetMerchantItemMaxStack`, because a merchant sells at most that many in one call, and says so when money or supply cut the stack short. A stack that costs `MERCHANT_HIGH_PRICE_COST` or more goes through `Confirm`, Serene's popup `SERENE_MERCHANT_STACK`. On accept it checks the merchant still offers the same item at that index and plans the stack again before buying.

There are three ways in: Alt-click on the game's merchant buttons (hooked in `HookButtons`, on the buy tab only), Alt-click on Vendor's rows (`ns.MerchantBuyStack`), and a "Stack" button added to the game's `StackSplitFrame` when the popup's owner is a merchant item. The owner check in `Owner` accepts the game's `MerchantItem%dItemButton` buttons and Vendor's rows, which mark themselves with `sereneMerchantRow` and carry `SetID(index)` and a `SplitStack` method like the game's buttons do. The merchant item tooltip gets an "Alt-click: buy N for X" hint, deferred through `ns.TipLater` when calm tooltips hold how-to lines back.

With `merchant` on, the stack-split popup itself is restyled in glass wherever it opens, the bags' split included. `Dress` and `LayoutSerene` move the popup's own regions; `Hold` records each region's original points and size the first time it moves, and `LetGo` restores them, so switching the setting off gives back exactly the game's layout. The popup frame's own position is never touched, because the game anchors it to each item it opens for.

## How the windows sit together

The bank, the merchant's and the mailbox's windows sit in a row to the left of the bags, bottom edges level, right to left in a fixed order: the bank, then the merchant's or the mailbox's. The row is Window.lua's dock: each window joins it with `ns.Window.Dock(win, order, Wanted)` once its own scripts are set, and its `Place` asks `ns.Window.Docked(win)` first, which lays the row out again with the window in it, or says it doesn't sit there now so the window goes elsewhere. `Wanted` says whether it sits there now: the bank unless `bankAt` is `"free"`, the merchant's unless `merchantAt` is `"game"`, the mailbox's while the bags are open. Each window hangs from the one before it and the first from the bags, never the other way round, so no two anchor to each other in a loop. When one hides the rest close up (the dock hooks each window's `OnHide`), and a window that sits elsewhere is left out of the row.
