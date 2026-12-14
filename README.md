<img src="docs/logo/serene-icon-square-128.png" width="96" alt="">

# Serene

[![CurseForge downloads](https://img.shields.io/curseforge/dt/1831290?label=CurseForge&color=c9a45c)](https://www.curseforge.com/wow/addons/serene-ui)
[![Latest release](https://img.shields.io/github/v/release/mtunix/serene?color=c9a45c)](https://github.com/mtunix/serene/releases/latest)
[![Check and tests](https://github.com/mtunix/serene/actions/workflows/check.yml/badge.svg?branch=dev)](https://github.com/mtunix/serene/actions/workflows/check.yml)
[![License: GPL-3.0](https://img.shields.io/github/license/mtunix/serene?color=5a6270)](LICENSE)

A calm interface for World of Warcraft's **Forever** client.

Serene keeps the game's own frames and restyles them: dark glass, flat colour, quiet text and a 1px hairline of the
game's gold. Whatever you don't need right now fades away, and comes back when you target something, enter a
fight, cast, or move the mouse over it.

![The same spot with the default interface and with Serene](docs/screenshots/before-after.jpg)

## What it does

- **Fades the interface away** when you don't need it: the action bars, your card, the minimap, buffs, the menu and
  the bags. The Peek key shows everything at once, while you hold it or until you press it again. If you're idle or
  away for long enough, the whole interface rests.
- **Unit frames as cards**: a round portrait and flat bars on one piece of glass, plus a cast bar that shows lag,
  ticks and a flash when the cast lands. Party members get smaller cards with one long health bar and a thin power
  line; raid frames become tiles of glass in a hairline of gold, with round auras: what you can remove, your own heals
  over time, and the buffs of yours a member lacks, greyed out, to cast with a click.
- **Calm action bars**: the bars' art is gone and the keys are small and quiet. A button that can't be pressed
  right now steps back to a faint shade. One global cooldown line sits under the bar instead of a sweep on every
  button. There are three looks to choose from, for all bars at once or one bar at a time.

  ![The action bars' three looks: Classic, Glass and Round](docs/screenshots/bar-looks.jpg)
- **Hints and buffs**: a missing class buff waits greyed out beside your auras, and one click casts it. The button
  that casts it glows gold on your bars, and so does food when you're not Well Fed. Short buffs stay full size with
  their time, while long, steady ones fold into a small row. The keys can learn too, if you switch it on: a key you
  always press fades from its button (the mouse brings it back), and one you still click stays bright.

  ![A missing buff greyed out and its button glowing gold, food glowing, short buffs full size, long ones in a small row, keys you know faded](docs/screenshots/hints.jpg)

- **Bags and bank on glass**: quiet sections and one cell per item. Every character is remembered, so you can look
  at an alt's bags or your bank from anywhere, and item tooltips show counts across characters. "Make room"
  suggests the stack a vendor pays least for. Alt-right-click a clam or a pouch to open every one of them, or every
  container you carry, one after another.

  ![The bags](docs/screenshots/bags.jpg)

  ![Bags, bank, bag slots and "make room"](docs/screenshots/bags-bank.jpg)

- **The merchant** in one list, with search and buyback. Junk is sold and everything repaired at every merchant, Alt-right-click on an item in your bags sells every stack of it, and one click fills your quiver when he sells the ammo you shoot.
- **The mailbox** in one list, the money in your mails summed up. Collect just the money, everything but the mails you locked, or all of it; a lock keeps a mail, everything from a sender, or a kind of mail (auction sold, expired...) in the mailbox. Write mail in the same window: your other characters and the names you wrote to a click away, every stack of an item attached with Shift-right-click.
- **Flights timed**: the time left in a band under the top bar while you fly, sliding down under the menu when it shows (or at the cast bar), and each destination's time in the flight map's tooltips. Learned from your own flights; classic's times until you have flown a route.
- **A top bar**: zone, coordinates, experience, money, bag space, gear, latency and the time in one glass band.

  ![The top bar](docs/screenshots/top-bar.jpg)

- **Chat on glass**: only what's recent, each message on a soft backdrop and nothing else. A message fades after 30
  seconds, and typing or scrolling brings the faded ones back. Under the mouse you see everything: the tabs as words,
  the buttons and a slim scroll bar. A roll becomes one line that ends with the winner, a player's loot is one line,
  and money, experience and reputation add up in one grey line.

  ![The chat normally and under the mouse: tabs, buttons, folded rolls, loot and money](docs/screenshots/chat.jpg)

- **Quieter tooltips**: on glass instead of the game's frame, with softer colours. A player's tooltip becomes a small
  card with their race and class, name, level and guild. How-to lines and item comparison wait for Shift, and in a
  fight, tooltips of the world and of your bars wait too.

  ![Tooltips of a friendly NPC, an enemy and a player](docs/screenshots/tooltips.jpg)

- **The minimap as a compass**, plus restyled toasts, a swing timer and more.

## Install

- **CurseForge**: install [Serene UI](https://www.curseforge.com/wow/addons/serene-ui) with the CurseForge app, which
  keeps it up to date.
- **By hand**: download the zip of the [latest release](https://github.com/mtunix/serene/releases/latest) and unzip it
  into `World of Warcraft/_forever_/Interface/AddOns/`, so that you end up with `AddOns/Serene/Serene.toc`.

Serene is made for the Forever client only.

## Getting started

On your first login a short setup asks three things. First, how much Serene you want: all of it, its look with
nothing fading, or a light touch that only calms the chat, the tooltips and the map. Second, how the screen is
arranged, with the whole interface in view while you choose: the classic corners; the compass at the bottom in the
middle with the action bars either side of it, your frames above it as a band, as a mirror, or around your party for
healing; or everything low and level along the bottom. Each is an Edit Mode layout of its own, and your own layout
is one click away (`/serene layout`). Third, two keys: one hides the names over heads, the other is Peek. Each one
offers the right key for your keyboard. `/serene setup` opens the setup again, and `/serene` opens every setting.

![The setup window](docs/screenshots/setup.jpg)

## Feedback

Found a bug or missing something? [Open an issue](https://github.com/mtunix/serene/issues/new/choose). For a Lua
error, the error text (from BugSack, or `/console scriptErrors 1`) helps most; for something that looks wrong, a
screenshot and the output of `/serene debug`.

## For developers

How Serene works, what this client allows, and how it is checked and tested: [docs/](docs/README.md).

## License

[GPL-3.0](LICENSE)
