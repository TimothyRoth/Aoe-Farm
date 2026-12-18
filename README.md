# AoE Farm

A small addon for **WoW Forever** (interface 16001) for shield AoE farming, built for a protection paladin. It takes the chores of the farm off your hands: the shield that wears out, the bags that fill up, the dungeon that wants resetting, and the question whether the run is worth it. Free to use.

<p align="center"><img src="screenshots/overview.png" width="396" alt="The AoE Farm window on its Overview tab: the session numbers, four shields with their durability bars, and the three cheapest stacks in the bags"></p>

## Installing

1. Download **[AoEFarm.zip](https://github.com/TimothyRoth/Aoe-Farm/releases/latest/download/AoEFarm.zip)** (always the newest release).
2. Unpack it into `World of Warcraft/_forever_/Interface/AddOns/`. The zip holds one folder, `AoEFarm`, with everything in it; nothing to rename. `AoEFarm.toc` then lies at `Interface/AddOns/AoEFarm/AoEFarm.toc`.
3. Start the game. If it was running, log out to the character screen and check that *AoE Farm* is ticked under **AddOns**; if it is not in the list, quit the game and start it again.

AoE Farm is also on [CurseForge](https://www.curseforge.com/wow/addons/aoe-farm); installed with the CurseForge app, it is kept up to date by the app.

To update, download the zip again and unpack it over the old folder; your settings are kept, they live in the game's `WTF` folder. When a newer version is out and someone in your guild or group already has it, AoE Farm says so in chat every time you log in or reload (see *A newer version* below). All versions are on the [releases page](https://github.com/TimothyRoth/Aoe-Farm/releases).

With git instead: `git clone https://github.com/TimothyRoth/Aoe-Farm.git AoEFarm` inside the `AddOns` folder, and `git pull` there to update. (GitHub's own **Code > Download ZIP** works too, but its folder is named `Aoe-Farm-main` and must be renamed to exactly `AoEFarm`.)

## First steps

1. Carry a few spare shields that are already bound to you (put each on once).
2. Type `/aoe` (or click one of the tiles). The window opens on the *Overview*; click the *Shield swap* tab.
3. Under **In the middle of a fight**, click the swap key box and press the key or mouse button you want. It must be a free one; the box says so when it is taken. That key puts on the freshest shield, in a fight as well. (Right-click the box to remove the key again.)
4. If the tiles or the warning line sit in a bad place, click *Move the tiles* on the *Settings* tab, drag them, click *Done*.

That is all. Everything else works by itself, and every part has its own switch.

## What you get

**Three tiles** a little below the middle of the screen (move them where you like; they only show while a shield is equipped). A tile that needs you pulses red: the shield tile when the shield is worn out, the bag tile when the bags are full. Hover a tile for what its numbers mean; a click opens the window.

<img src="screenshots/tiles.png" width="108" alt="The three tiles: a coin for gold per hour, a bag with 42 free slots, a shield at 100 percent with 3 fresh spares">

| Tile | Shows |
| --- | --- |
| Shield | Durability left in percent, green / yellow / red, with a bar underneath. The small `+2` is the number of fresh shields still in your bags (a spare that is itself nearly worn out does not count). |
| Bag | Free bag slots. Yellow from 5, red from 2. |
| Coin | What you loot per hour, coins and items together (items at vendor price), less what you paid for repairs: `12g` in gold colour, `1.2k` from a thousand gold, or `45s` in silver while it is under one gold. `-` until the first fight. Hover for the split into raw gold, loot and repairs; click for the list of what you looted. |

**Shield swap.** When the equipped shield is down to 1%, the freshest shield from your bags is put on by itself - outside a fight at once. In the middle of a fight the game does not let an addon do that (seen on WoW Forever in December 2026): there `SWAP SHIELD` shows and one press of your swap key puts the fresh shield on, so pick a swap key. If you like, the swap can come earlier between fights, so the shield does not run out in the middle of the next pull: switch on *Swap earlier between fights* (off by default) and set its percentage (25% to begin with; it then needs a spare that is at least 10 durability fresher). Both percentages are yours to set; the first is never as late as 0. With the automatic swap switched off nothing is swapped by itself: the `SWAP SHIELD` line shows at the same moments and your swap key does it. Only shields that are bound to you are used: one that would bind when equipped, or one that just dropped, is never touched.

**In the middle of a fight** the game may refuse an addon that changes equipment, while it always allows your own key press. So pick a swap key once; if `SWAP SHIELD - <your key>` ever shows, press it. Two extras make that even easier, both one click on the *Shield swap* tab:

- **Macro: ability + swap.** Type an ability (Consecration is filled in), click *Make macro*, and drop the macro on your bar in place of the ability. It casts as always, and the same press puts on the shield that lies ready, so there is no extra key to press. (Should the game put your abilities on cooldown for the swap, press once more.) You can make one for several abilities, or add the line `/click AoEFarmAuto LeftButton 1` to a macro of your own.
- **Macro: swap button.** *Make macro* gives you a button for the action bar that shows your equipped shield and swaps on a click.

Outside a fight the swap key simply puts on the freshest shield.

**Reset dungeon.** When you walk out of a dungeon, a pulsing green `RESET DUNGEON` button pops up in the middle of the screen for a minute, and a chat line says so. One click resets, without a question. Right-click to dismiss it. It does not show inside a dungeon, to a ghost, or when you are in a group you do not lead. `/aoe reset` does the same at any time. The button has a place and a size of its own: in move mode it is dragged by itself, and *... its size* in the settings makes it larger or smaller (50% to 400%, 200% to begin with; a picture of it shows for a few seconds when you change the size).

<img src="screenshots/reset-dungeon.png" width="248" alt="The green Reset dungeon button, with the dungeon runs of the hour under its label">

**Dungeon runs.** The game lets you start five dungeon runs an hour. AoE Farm counts them: a chat line when you walk in (`3 of 5 dungeon runs this hour`), a line on the Overview, and the same under the label of the `RESET DUNGEON` button. At five it turns red and says when the next run is free. A run is counted when you enter a dungeon that is not the one you just left: another dungeon or another wing, the same one after a reset, or the same one after half an hour outside. Raids do not count. Walking back in without a reset (a corpse run) is the same run. A run stops counting one hour after you left it. The count is kept for the character and is as good as what AoE Farm saw: runs on another character, or before it was installed, are not in it. (Runs are noted even while the addon is switched off, so the number is right when you switch it back on.)

**Gold per run.** When you walk out, chat says what the run brought and how long it took (`that run: 14g 20s in 0:11:20`), from the second run on with the average. The *Loot* page shows the same for the session. A run in which nothing was looted is left out.

**One warning line** in the middle of the screen (it can be dragged elsewhere in move mode), only when something needs you:

- `SWAP SHIELD - <key>` - press your swap key: the fresh shield is waiting for it (or automatic swap is off)
- `SWAP SHIELD - PRESS YOUR SWAP MACRO` - the same, when you have no swap key but the swap button macro
- `SWAP SHIELD - PRESS YOUR MACRO` - the same, when you have an ability macro and no swap key; also when the shield is broken and the macro takes the next one
- `SWAP SHIELD - RIGHT-CLICK IT IN YOUR BAGS` - in a fight without a swap key: right-click the fresh shield in your bags, and pick a key after the fight
- `SWAP SHIELD - PICK A KEY: /AOE` - outside a fight without a swap key
- `SWAP SHIELD - CLOSE THE MERCHANT WINDOW` - in a fight with a merchant window open: there a key press would sell the shield, so nothing is placed ready until the window is closed
- `LAST SHIELD - REPAIR` / `SHIELD BROKEN - REPAIR` - nothing fresh left in the bags
- `SHIELDS LOW - REPAIR` - between fights: all your shields together no longer last a fight like your last ones
- `WEAPON NEARLY BROKEN` - main hand at 10% or less (a broken weapon means no parry)
- `NOT ATTACKING` - three seconds in a fight without auto-attack (your seal only heals you while you swing)
- `BAGS NEARLY FULL` - two free bag slots or fewer (the number is yours to set, 1 to 10; it has its own switch)
- `BAGS FULL`

The shield warnings come with a sound (it has its own switch).

**Bag marks.** Three kinds, each with its own switch and colour, the first two also with a look (frame, glow, pulsing glow), so they do not clash with what other addons draw on your bags. The *Look* and *Colour* buttons step through the choices: click for the next, right-click for the one before.

- **The cheapest stacks** carry their vendor value in the corner (`39c`, `2s`) - what it costs you to throw that stack away when the bags are full. By default a frame, red for the cheapest, then orange, then yellow. Counted by the vendor price of the whole stack. How many are marked (1 to 8, 3 by default) is yours to set; the same number is listed on the Overview. Left out on purpose: shields, soulbound gear, consumables, bags, reagents, ammunition, quest items and keys.
- **Everything else that sells** carries its vendor value too, as a plain number without frame or glow (*Price on all that sells*): you see at a glance what the bags are worth, stack by stack. By default in the colour of its coin - gold, silver or copper -, or in one colour of your choice. On every stack a vendor pays for, also potions, reagents and soulbound gear; not on your spare shields and not on what is on the keep list. The cheapest stacks keep their own mark.
- **What has no vendor price** carries a `0`, by default with a blue glow: a vendor pays nothing for it. That does not make it worthless - a lockbox or a token has no vendor price either - it only tells you that selling is not what it is for. Quest items, keys, the hearthstone and soulbound gear are left alone.

**Keep list.** What you put on it is never marked, never sold as junk and gets no x to destroy it - cloth you keep for bandages, an item you collect. Three ways to put an item on it: click its row under *Cheapest in the bags* on the Overview, drop it from your bags on the box on the *Bags* tab, or type `/aoe keep` and shift-click the item. The *Bags* tab lists what is kept, four entries at a time (the mouse wheel scrolls); a click on an entry takes it off again. The list is shared by your characters.

**Selling junk.** *Sell junk now* on the *Bags* tab (or `/aoe sell`) sells every grey item a merchant pays for, while a merchant window is open; chat says how many stacks and for how much. With *Sell junk when a merchant window opens* switched on (it is off to begin with) that happens by itself. Nothing is sold in a fight.

What counts as junk is yours to choose with *Junk is* on the *Bags* tab: *Grey only* to begin with, or *Up to white*, *Up to green*, *Up to blue*. Above grey that means weapons, armour, cloth and other trade goods, recipes, gems and odds and ends of that quality or below - so put on the keep list what you want to keep before you raise it. Never sold, whatever you choose: anything bound to you, anything on the keep list, anything above blue, and above grey no food, potions or other things you use, no bags, reagents, quest items or keys.

**Repairing.** With *Repair everything when a merchant window opens* switched on (*Bags* tab, off to begin with) AoE Farm repairs all your gear at a merchant who can, from your own gold, and chat says for how much. If your gold does not reach while junk is being sold, it tries once more when the junk is sold; if it still does not reach, chat says what the repair would cost and nothing is repaired. The bill comes off the gold per hour like any repair.

**Destroying from the bags.** Two helpers for throwing things away, each with its own switch on the *Bags* tab, both on to begin with:

- **An x on the item you point at.** Move the mouse onto an item in your bags and a small red x shows in its top right corner (*Its corner* on the *Bags* tab moves it to another corner, if something else is drawn there). Click the x and it asks (`Destroy [item] x20?`, with what a vendor would pay for the stack, and a red line if it is a quest item); click it again and the stack is gone - nothing to drag out of the bag, nothing to type, also for the rare items the game wants `DELETE` typed for. Moving the mouse to another item or away, or waiting a few seconds, withdraws the question, and a double click is not taken as an answer. Chat says what was destroyed. A destroyed stack cannot be brought back.
  - No x shows on what is on the keep list, on the hearthstone, on a spare shield (a shield that is bound to you), on a locked stack, while your cursor holds something, or in a fight - there the game lets no addon pick an item up, so drag the item out of the bag yourself.
  - The same x sits on the rows under *Cheapest in the bags* on the Overview, so the cheapest stack can go without opening the bags: one click asks in the row, a second click destroys.
  - *No question for grey items and worthless ones* (off to begin with): with it, a grey item and a common item a vendor pays nothing for are gone with the first click. Everything else is still asked about, quest items included.
  - What you destroy with the x comes off what the session looted, so the gold per hour does not count loot you threw away.
- **DELETE filled in.** When you destroy a rare or better item the game's own way, its question wants the word `DELETE` typed. AoE Farm types it for you; you still click *Yes* or press Enter.

The marks and the x work with EllesmereUI Bags and the standard bags. Other bag addons (Bagnon, Baganator, AdiBags, ArkInventory, BetterBags and the like) are recognised when they build their item buttons on the game's own bag button, as nearly all do - but that is written from how these addons are made, not tried with them: tell me if the marks or the x are missing or sit on the wrong item. A button that shows another picture than the slot it stands for holds is left alone, and the question always names the item that will go.

## Using it

Everything a chat command does is also a button or switch in the window; the commands are only a shortcut. `/aoefarm` works in place of `/aoe`.

- `/aoe` - the window, with five tabs:
  - *Overview*: gold per hour (whole session and last 10 minutes), looted, time, the dungeon runs of the hour, every shield with its durability bar, the cheapest stacks.
  - *Loot*: how much of the gold per hour is raw gold and how much is loot at vendor price, what repairs took, what the dungeon runs brought, and what you looted this session with count and value, most valuable first (the mouse wheel scrolls the list; a click on the coin tile opens this page). Below it, *Earlier sessions*: a line for each of your last five sessions - when, how long, what it brought and per hour.
  - *Shield swap*: when to swap, the swap key, the macros.
  - *Bags*: the bag marks, destroying from the bags, the keep list, selling junk and repairing at a merchant.
  - *Settings*: tiles, session and dungeon runs, warnings and the rest.

<table>
  <tr>
    <td valign="top"><img src="screenshots/shield-swap.png" width="396" alt="The Shield swap tab: when to swap, the swap key, the two macros"></td>
    <td valign="top"><img src="screenshots/bags.png" width="396" alt="The Bags tab: bag marks with look and colour, destroying items, the keep list, selling junk and repairing at the merchant"></td>
  </tr>
  <tr>
    <td valign="top"><img src="screenshots/settings.png" width="396" alt="The Settings tab: tiles, session and dungeon runs, warnings, general"></td>
    <td valign="top"><img src="screenshots/loot.png" width="396" alt="The Loot tab after a dungeon run: raw gold, loot at vendor price, total, and the looted items by value"></td>
  </tr>
</table>

- The whole addon on or off: the switch in the window's header, `/aoe on`, `/aoe off` and `/aoe toggle`, a key (*Options > Keybindings > AddOns > AoE Farm on/off*), or a right-click on the minimap button. Off means off: nothing shown, swapped, marked or counted.
- Minimap button: left-click opens the window, right-click switches the addon on or off. (It needs the button library another addon brings along, Plater for example; it can be switched off in the settings.)
- `/aoe swap` - put on the freshest shield now (*Swap now* on the Overview).
- `/aoe auto` - automatic swap on/off (the first switch on the *Shield swap* tab).
- `/aoe macro` - the swap button macro; `/aoe macro Consecration` - an ability macro (the two *Make macro* buttons on the *Shield swap* tab).
- `/aoe new` - end the session; chat says what it brought, and the next fight starts a new one (*New session* on the Overview and the Loot page).
- `/aoe reset` - reset the dungeon (*Reset dungeon now* in the settings).
- `/aoe sell` - at a merchant: sell the junk - the grey items, or up to the quality you chose (*Sell junk now* on the *Bags* tab).
- `/aoe keep` - the *Bags* tab with the keep list; `/aoe keep [item]` (shift-click the item) puts it on the list or takes it off (the box and the entries on the *Bags* tab).
- `/aoe move` - move mode (*Move the tiles* in the settings).
- `/aoe help` - the list of commands in chat.
- A newer version: AoE Farm says in chat when one is out and where to get it, with every login and reload until you have installed it, and the window's header shows it next to your version. *Say in chat when a newer version is out* in the settings switches that off.
- `/aoe update` - where to get the newest version: a small box with the links to CurseForge and GitHub, marked so that Ctrl+C copies one (*Get the newest version* in the settings, or a click on the version number in the window's header).

To move things: click *Move the tiles* in the settings (or type `/aoe move`). The window steps aside; the tiles, the warning line and the reset button each get a blue handle to drag. Click *Done* when they sit right (or type `/aoe move` again). *Reset position* puts all three back. The window itself can be dragged by any empty spot and stays where you leave it.

## What happens in the middle of a fight

AoE Farm finds out by itself what the game allows and uses the first way that works:

1. It puts the fresh shield on by itself.
2. If the game refuses that: it places the fresh shield ready in a bag slot and shows `SWAP SHIELD - <your key>`, with a sound. One press of your swap key, or of an ability macro, puts it on.
3. If the game refuses even that: from the next fight on the swap key goes through the shields that were in your bags when the fight began, one per press. Under the hood the key is one of the game's own item buttons for the shield's bag slot (the way that works on WoW Forever, seen in December 2026); should the game do nothing with that in a fight, it goes on to `/use` and then `/equip` from the next fight on, and chat says so each time - and also when none of them puts a shield on. An ability macro goes through the same shields, but it cannot see durability: it takes the next one only once the shield on your arm is broken, and only if the game then no longer counts that shield as worn (the *Shield swap* tab says so once it has been seen).

Without a swap key and without an ability macro nothing can put a shield on in a fight the game has locked: then the warning asks you to right-click the fresh shield in your bags. So pick a swap key - it is one click on the *Shield swap* tab.

The *Shield swap* tab says in a sentence which of these the game currently allows, and its first switch then reads *Swap automatically outside a fight, warn in one*. What the game refused is tried again by itself after a game patch.

**The ready slot.** The slot the fresh shield is placed in is the last free slot of your bags, chosen as each fight starts, and only while at least two slots are free. Your swap key and ability macros "use" what lies there, and only in a fight. AoE Farm keeps it safe: the worn-out shield that comes off, or loot that lands there, is moved to another free slot at once; with full bags it changes places with a stack a key press can do nothing with (cloth, junk). Only if your bags are completely full of things that can be used or equipped can that not be done - the `BAGS FULL` warning is the moment to make room. The whole way can be switched off (*Place the fresh shield ready for your key press*).

**At a merchant under attack.** With a merchant window open, "using" an item sells it. So while one is open in a fight, nothing is placed ready, a shield that already lies ready is taken out of the slot again, and the warning reads `SWAP SHIELD - CLOSE THE MERCHANT WINDOW`; close it and the shield is placed ready as usual. Should a key press still point at an item (full bags, or the swap key going through its own list), AoE Farm closes the merchant window itself before the press acts, and says so in chat.

## How the gold per hour is counted

AoE Farm keeps a ledger of what you loot: the coins that come in, and how many of each item. Gold per hour is that ledger - raw gold plus the items at vendor price, less the repair bills - divided by the time since the session's first fight. So:

- selling to a vendor changes nothing, and neither does the bank, the mail, a trade or the auction house: what you looted stays looted;
- what you destroy with AoE Farm's x comes off again, up to what the session looted of that item - loot you throw away is no income (a stack you drag out of the bag the game's own way is not noticed and stays counted);
- a repair bill you pay at a merchant is taken off, because it is what the farm costs: the tile, the Overview (`AFTER REPAIRS`) and the Loot page show what is left. Everything the merchant repairs counts, the spare shields in your bags included, and so does damage from before the session. *Take repair bills off the gold per hour* in the settings switches that off; then the bill is ignored as before;
- the clock runs from the first fight on, waiting included: the half hour you stand around until the next dungeon run is free is part of what the farm brings in an hour. *Stop the session clock while you are AFK or logged out* in the settings (off to begin with) leaves out the time you are flagged AFK and the time you were logged out; a fight is never AFK, and the game flags you after about five minutes without input, so those minutes still count;
- items count at vendor price (cloth or a blue you sell at the auction house is worth more than shown);
- anything that comes in while a merchant, mailbox, bank, trade or auction window is open is not loot and is not counted; once the window is closed, loot counts again after two seconds;
- quest rewards count, and so does something you craft (the materials were counted when you looted them).

The ledger belongs to the session. A session starts with your first fight and ends when you click *New session* (or type `/aoe new`), or when you have been logged out for more than 20 minutes; the next fight then starts a new one. It survives a reload and a short logout.

A session that ends leaves one line behind, if it lasted a minute and brought anything: the *Loot* tab lists the last five under *Earlier sessions*, per character, and *Forget them* empties the list. *Keep a line on each of the last 5 sessions* in the settings switches that off.

## A newer version

An addon cannot look at the internet, so AoE Farm cannot ask GitHub for the newest release. Instead it tells the AoE Farm of the players in your guild and your group which version it is - an addon message nobody sees in chat, a few characters when you log in and when someone joins your group. Whoever hears a higher version than their own gets a line in chat with every login and reload until the newer one is installed - which version is out, and where to get it: the CurseForge page and the GitHub releases page (`/aoe update` opens a box to copy the addresses from); whoever hears an older one answers with their own.

So the word spreads from player to player: you hear of a new version once someone in your guild or group has it. Playing alone and without a guild you hear nothing - the CurseForge app, or the [releases page](https://github.com/TimothyRoth/Aoe-Farm/releases), always has the newest. A version nobody has confirmed for two weeks is forgotten. With *Say in chat when a newer version is out* switched off, nothing is sent, read or said.

## Other addons

AoE Farm keeps to itself. It changes no setting of another addon and none of the game on its own, replaces no function, and adds only names of its own (a test checks that). On the bags it only draws: the marks and the x are its own frames laid over the bag buttons of EllesmereUI Bags, the standard bags or another bag addon, which it neither moves nor writes to.

What it does to your character and account, and when:

- it puts a shield from your bags on - only a bound shield, only in place of a shield;
- in a fight it may move a shield into the ready slot, and whatever else lies there out of it;
- it binds the swap key **you** press in the window, and refuses a key that already does something;
- it makes a macro when **you** click *Make macro*;
- it resets your dungeons when **you** click `RESET DUNGEON`;
- it sells junk at a merchant - grey items, or up to the quality **you** chose - when **you** click *Sell junk now*, or by itself once you switched that on;
- it repairs your gear at a merchant from your own gold, once you switched that on;
- it destroys a stack in your bags when **you** click its x and then click it again (with the first click for grey and worthless items, once you switched that on) - never by itself, never in a fight;
- it types `DELETE` into the game's question when you destroy a rare item (a switch; the *Yes* stays yours);
- it sends its version number to the AoE Farm of your guild and group, unseen (see *A newer version*; it has its own switch);
- an item you drop on the keep list's box goes straight back to its place in your bags;
- in a fight, your swap key or ability macro closes an open merchant window if the press would otherwise sell an item.

## Free to use

AoE Farm is free: use it, share it, change it. The terms are the MIT license in `LICENSE`.
