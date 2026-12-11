# Mail

`Mail.lua` draws Serene's mail window, `SereneMail`: every mail in one scrolling list, the money in the mails summed in the foot, three ways to collect, and locks that keep a mail in the mailbox. `MailSend.lua` draws its send page. It is switched by `mail` and switches live, like the merchant's window. Its patterns are Vendor.lua's ([bags-merchant.md](bags-merchant.md#vendorlua-the-merchant-window)); read that first.

## The game's window

The game's `MailFrame` stays open the whole visit, because sending, its confirmations and the mailbox itself depend on it. `Aside(true)` sets it to alpha 0 at x = −10000 without clamping, as Vendor.lua does with the merchant's, from its `OnShow`, from `UpdateUIPanelPositions` and once more a frame after the visit starts. `UIPanelWindows` lists `MailFrame` with `area = "left"` too, so `Unlist` takes it out of the game's panel layout while `mail` is on (see [forever-client.md](forever-client.md#the-games-frames)).

A visit starts on `MAIL_SHOW`, on `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` for `Enum.PlayerInteractionType.MailInfo`, or when the game's window shows, whichever comes first. It ends on `MAIL_CLOSED`, on the interaction's hide, or when the game's window hides. Closing Serene's window calls `CloseMail()`. The game opens the bags with its window, and the mail window sits beside Serene's bags (`Place`, again a frame later once the bags are open), or where the game's window would open.

The window has two pages, `page`: the inbox and the send page. `Page` switches between them: "send" in the foot opens the send page and reads "inbox" there, and "reply" on an unfolded mail opens it with the sender's name and the subject after the game's `MAIL_REPLY_PREFIX`. On the send page `Draw` sets the title and the foot, hides the list and the ways of collecting (a run under way keeps "stop") and leaves the rest to `ns.MailSend.Draw`. Every visit starts on the inbox.

## Reading the mailbox

`Read(index)` turns `GetInboxHeaderInfo` into a table: sender, subject, money, COD, days left, item count, read, returned, whether it can be replied to, a GM's, the first item's count. A mail has no ID on this client, and its index moves as mails are emptied. So a mail is known again by its `key` (sender, subject and COD) and `at`, the moment it expires (`time()` plus its days left); `Same` takes two reads as one mail when their keys match and their `at` differ by less than `NEAR` (ten minutes). Two mails with the same sender, subject and COD that expire within ten minutes of each other are one mail to the locks.

`Kind` sorts a mail for the locks and shortens its subject. The auction house's mails are told by the game's own subjects (`AUCTION_SOLD_MAIL_SUBJECT`, `…_WON_…`, `…_EXPIRED_…`, `…_OUTBID_…`, `…_REMOVED_…`) through ChatLoot's `ns.FormatMatch`, so "Auction successful: Linen Cloth" reads "Sold: Linen Cloth" in any language. Then returned mail, then mail from one of your characters: a name in `ns.Inventory`'s realm, whole or by its first name, since a mail may give the first name alone ([forever-client.md](forever-client.md#things-only-this-client-has)).

`Inbox()` reads every mail the client shows. `GetInboxNumItems` gives two counts, those shown and all of them; the game's inbox fetches more as mails go (`InboxMixin:Update` calls `RefreshInbox` while the two differ), and the list says how many more wait.

## Collecting

The header shows "money", "collect" and "all", each only when it would take something: "money" only when collecting would take items too, "all" only when a locked mail holds something. `Collects(mail, mode)` decides: never a COD's mail or a GM's (the game's own "Open All" skips them too, as the player must open them by hand), never a locked mail except for "all", and for "money" only a mail with money. Shift-click on a row collects that mail alone, mode `"one"` with `run.only` naming it: its money and items, a GM's or a locked one too, since it was chosen by hand. A COD's mail is never collected this way; Shift-click unfolds it instead, so its items are paid for one by one after the popup asks.

`Collect` starts `Step` on an `OnUpdate`. Each step reads the mailbox again (`NextTake`) and takes one thing: a mail's money with `TakeInboxMoney`, or one attachment with `TakeInboxItem`. Then it waits for the server's answer, `MAIL_INBOX_UPDATE` or `MAIL_FAILED`, for at most `ANSWER` seconds, and at least `TAKE_DELAY` between takes, and not while `C_Mail.IsCommandPending()`. A take the server refuses (`MAIL_FAILED`), or one it answers `TRIES` times without change, is skipped for the rest of the run. With no free slot in the ordinary bags (`Items.Room`), items wait and money is still taken; a line in the chat says items waited. "stop", or the window closing, ends the run.

## One mail by hand

A click on a row unfolds the mail under it, and a second click folds it again (`Unfold`): its letter (`GetInboxText`, which marks it read), its attachments as cells, and the words "take" (its money), "reply" and "delete" or "return". A cell's click takes that item; a modified click goes to `HandleModifiedItemClick`. A COD is paid only after Serene's popup asks (`SERENE_MAIL_COD`), and refused in the chat when you can't pay it. `Remove` returns a mail that `InboxItemCanDelete` says can't be deleted, and deletes the others, asking first (`SERENE_MAIL_DELETE`) when it still holds money or items. Every popup reads the mail again on accept (`Still`) and does nothing if it moved or changed.

## Locks

`SereneDB.mailLocks` (in `ns.STATE`) holds three lists: `mails`, as `{ key, at }`; `senders`, by name; and `kinds`. `Locked(mail)` says why a mail stays: `"mail"`, `"sender"` or `"kind"`. Since the key leaves out money and items, a mail stays locked after you take its money by hand.

On each row the lock shows gold when the mail is locked (fainter when its sender or kind holds it), and faintly under the mouse when it isn't. A click locks or lets go of that mail. A right click, or a click on a mail held by its sender or kind, opens `ns.BagMenu` with "This mail", "Everything from <sender>" and "Every mail of kind: <kind>". Locked rows are dimmed and their icon greyed.

`Prune` lets go of the locks of mails no longer in the mailbox at each `MAIL_INBOX_UPDATE`, but only when every mail is shown: a mail beyond what the client shows isn't gone.

## The send page

`MailSend.lua` makes the page with `Make(win)` (Mail.lua keeps it as `win.sendPage`) and is driven by Mail.lua: `Show` and `Hide` from `Page`, `Draw` from Mail's `Draw`, `OnEvent` with every event Mail hears, `Reset` at a visit's start and end. Mail.lua shares its helpers and measures with it as `ns.mail`, the way Bags.lua shares `ns.bags` with BagSlots.lua. The page fills the room the list leaves, so the window keeps its size: the name and the subject at the top, the money and "send" at the foot, the twelve cells above them, and the letter in between.

The game's own sending stays underneath: what is attached lives in the client (`ClickSendMailItemButton`, `HasSendMailItem`, `GetSendMailItem`), and so does the postage (`GetSendMailPrice`). `Show` calls `SetSendMailShowing(true)`, which makes a right-click in the bags attach the item, as on the game's send page, and `Hide` gives that back ([forever-client.md](forever-client.md#the-games-frames)). An item dropped or clicked onto the page goes to the first free cell (`ClickSendMailItemButton()` with no cell); one dropped on a cell goes there. A click on an attached item takes it back into the bags (`ClickSendMailItemButton(cell, true)`), a drag puts it on the cursor, and a modified click goes to `HandleModifiedItemClick`. `AttachAll`, as `ns.MailAttachAll`, answers a Shift-right-click on an item in Serene's bags (Bags.lua's `OnItemClick`): it closes the split popup the game's button opened, then picks up every stack of that item from the bags that isn't locked or bound and puts each in the next free cell, stopping when the cells run out or the mail refuses one (the cursor is cleared, so the item goes back).

The name field is made from the game's `AutoCompleteEditBoxTemplate` and gets the scripts the game's own name field has, so the game's names appear as you type (`AUTOCOMPLETE_LIST.MAIL` through `C_AutoComplete.GetAutoCompleteResults`). "names" opens `ns.BagMenu` with your characters on this realm (from `ns.Inventory`, in their class colours, by the name with its surname) and the names last written to: `SereneDB.mailRecent` (in `ns.STATE`), per realm, the newest first, at most `RECENT`. Tab and Shift-Tab go through the fields in order. While the subject is empty, or still the one the first item gave (`auto`), it follows the first attached item: its name, and its count when it is more than one.

"money" and "COD" say what the amount means; COD only with items and when `C_Mail.IsCODEnabled` allows. `Reason` says what keeps the mail from going: one on its way already, no name, no subject, a COD above the game's `MAX_COD_AMOUNT`, or the postage and the money sent more than you have; the word "send" is gold when nothing does, and its tooltip says why otherwise. `Send` sets the money or the COD (`SetSendMailMoney`, `SetSendMailCOD`, both cleared first) and calls `SendMail`, with `sending` holding the name until the server answers. `MAIL_SEND_SUCCESS` clears the page but for the name, which goes into `mailRecent`; the game clears its own page then and puts the keyboard in its name field, out of sight, so the page takes the focus away from it a frame later. `MAIL_FAILED` keeps everything for another try.

## Debugging

`/serene debug` prints whether a mailbox is open, how many mails were read of how many, whether the server has answered, the game's window shown and aside, the locks and a run under way, then the page shown and the send page's state: how many items are attached, the postage, and what keeps the mail from going. `ns.MailInbox`, `ns.MailLocked` and `ns.MailCollect` exist for `tools/test/spec/mail.lua`.
