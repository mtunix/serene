# Mail

`Mail.lua` draws Serene's mail window, `SereneMail`: every mail in one scrolling list, the money in the mails summed in the foot, three ways to collect, and locks that keep a mail in the mailbox. It is switched by `mail` and switches live, like the merchant's window. Its patterns are Vendor.lua's ([bags-merchant.md](bags-merchant.md#vendorlua-the-merchant-window)); read that first.

## The game's window

The game's `MailFrame` stays open the whole visit, because sending, its confirmations and the mailbox itself depend on it. `Aside(true)` sets it to alpha 0 at x = −10000 without clamping, as Vendor.lua does with the merchant's, from its `OnShow`, from `UpdateUIPanelPositions` and once more a frame after the visit starts. `UIPanelWindows` lists `MailFrame` with `area = "left"` too, so `Unlist` takes it out of the game's panel layout while `mail` is on (see [forever-client.md](forever-client.md#the-games-frames)).

A visit starts on `MAIL_SHOW`, on `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` for `Enum.PlayerInteractionType.MailInfo`, or when the game's window shows, whichever comes first. It ends on `MAIL_CLOSED`, on the interaction's hide, or when the game's window hides. Closing Serene's window calls `CloseMail()`. The game opens the bags with its window, and the mail window sits beside Serene's bags (`Place`, again a frame later once the bags are open), or where the game's window would open.

Until the send page is Serene's own, "send" in the foot shows the game's window on its send page (`Reveal`: `revealing` set, Serene's window hidden without closing the mailbox, `Aside(false)`, `MailFrameTab_OnClick(nil, 2)`). A reply fills its name and subject there. A hook on `MailFrameTab_OnClick` brings Serene's window back when the game's "Inbox" tab is clicked.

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

## Debugging

`/serene debug` prints whether a mailbox is open, how many mails were read of how many, whether the server has answered, the game's window shown and aside, the locks, and a run under way. `ns.MailInbox`, `ns.MailLocked` and `ns.MailCollect` exist for `tools/test/spec/mail.lua`.
