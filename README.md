# AoE Farm

A small addon for **WoW Forever** (interface 16001) for shield AoE farming, built for a protection paladin. It takes the chores of the farm off your head: the shield that wears out, the bags that fill up, the dungeon that wants resetting, and the question whether the run is worth it. Free to use.

## Installing

1. On the GitHub page click **Code > Download ZIP** and unpack it.
2. Rename the unpacked folder to exactly `AoEFarm` (GitHub names it `Aoe-Farm-main`; under that name the game does not see the addon).
3. Move it into `World of Warcraft/_forever_/Interface/AddOns/`, so that `AoEFarm.toc` lies at `Interface/AddOns/AoEFarm/AoEFarm.toc`.
4. Start the game. If it was running, log out to the character screen and check that *AoE Farm* is ticked under **AddOns**; if it is not in the list, quit the game and start it again.

With git instead: `git clone https://github.com/TimothyRoth/Aoe-Farm.git AoEFarm` inside the `AddOns` folder, and `git pull` there to update. To update a ZIP install, replace the folder with a fresh download; your settings are kept, they live in the game's `WTF` folder.

## First steps

1. Carry a few spare shields that are already bound to you (put each on once).
2. Type `/aoe`. The window opens on the *Overview*; click *Settings*.
3. Under **In the middle of a fight**, click the swap key box and press the key you want. That key puts on the freshest shield, in a fight as well.
4. If the tiles sit in a bad place, click *Move the tiles*, drag them, click *Done*.

That is all. Everything else works by itself, and every part has its own switch in the settings.

## What you get

**Three tiles** next to your cooldown icons (they only show while a shield is on). A tile that needs you pulses red: the shield tile when the shield is worn out, the bag tile when the bags are full.

| Tile | Shows |
| --- | --- |
| Shield | Durability left in percent, green / yellow / red, with a bar underneath. The small `+2` is the number of fresh shields still in your bags. |
| Bag | Free bag slots. Yellow from 5, red from 2. |
| Coin | What you loot per hour, coins and items together (items at vendor price): `12g` in gold colour, or `45s` in silver while it is under one gold. `-` until the first fight. Hover for the split into raw gold and loot; click for the list of what you looted. |

**Shield swap.** When the worn shield is down to 1%, the freshest shield from your bags is put on by itself, on the spot. If you like, the change can come earlier between fights, so the shield does not run out in the middle of the next pull: switch on *Change earlier between fights* (off by default) and set its percentage (25% to begin with). Both percentages are yours to set; the first is never as late as 0. Only shields that are bound to you are used: one that would bind when equipped, or one that just dropped, is never touched.

**In the middle of a fight** the game may refuse an addon that changes equipment, while it always allows your own key press. AoE Farm finds out by itself which of these works and uses the first that does:

1. It puts the fresh shield on by itself.
2. If the game refuses that: it lays the fresh shield ready in a free bag slot and shows `SWAP SHIELD - <your key>`, with a sound. One press of your **swap key** puts it on.
3. If the game refuses even that: the swap key goes through the shields that were in your bags when the fight began, one per press.

Two extras, both one click in the settings:

- **Swap with an ability.** Type an ability (Consecration is filled in), click *Make macro*, and drop the macro on your bar in place of the ability. It casts as always, and the same press puts on the shield that lies ready. You never press an extra key. You can make one for several abilities, or add the line `/click AoEFarmAuto LeftButton 1` to a macro of your own.
- **Swap button.** *Make macro* gives you a button for the action bar that shows your worn shield and swaps on a click.

Outside a fight the swap key simply puts on the freshest shield.

**Reset dungeon.** When you walk out of a dungeon, a pulsing green `RESET DUNGEON` button pops up beside the tiles for a minute, and a chat line says so. One click resets, without a question. Right-click to dismiss it. It does not show inside a dungeon, to a ghost, or when you are in a group you do not lead. `/aoe reset` does the same at any time. In move mode the button can be dragged to its own place.

**One warning line** in the middle of the screen, only when something needs you:

- `SWAP SHIELD - <key>` - the fresh shield is waiting for your key press (or automatic swap is off)
- `SWAP SHIELD - PICK A KEY: /AOE` - the same, but you have no swap key yet
- `LAST SHIELD - REPAIR` / `SHIELD BROKEN - REPAIR` - nothing fresh left in the bags
- `SHIELDS LOW - REPAIR` - between fights: no shield left that lasts a fight like your last ones
- `WEAPON NEARLY BROKEN` - main hand at 10% or less (a broken weapon means no parry)
- `BAGS FULL`
- `NOT ATTACKING` - three seconds in a fight without auto-attack (your seal only heals you while you swing)

**Bag marks.** Two kinds, each with its own switch, look (frame, glow, pulsing glow) and colour, so they do not clash with what other addons draw on your bags:

- **The cheapest stacks** carry their vendor value in the corner (`39c`, `2s`) - what it costs you to throw that stack away when the bags are full. By default a frame, red for the cheapest, then orange, then yellow. Counted by the vendor price of the whole stack. Left out on purpose: shields, soulbound gear, consumables, bags, reagents, ammunition, quest items and keys.
- **What a vendor pays nothing for** carries a `0`, by default with a blue glow: it takes a slot and earns nothing. Quest items, keys and the hearthstone are left alone.

Works with EllesmereUI Bags and the standard bags.

## Using it

Everything a chat command does is also a button or switch in the window; the commands are only a shortcut.

- `/aoe` - the window. *Overview*: gold per hour (whole session and last 10 minutes), looted, time, every shield with its durability bar, the cheapest stacks. *Loot*: how much of the gold per hour is raw gold and how much is loot at vendor price, and every item you looted this session with its count and value (a click on the coin tile opens this page). *Settings*: a switch for every feature.
- The whole addon on or off: the switch in the window's header, `/aoe on`, `/aoe off` and `/aoe toggle`, a key (*Options > Keybindings > AddOns > AoE Farm on/off*), or a right-click on the minimap button. Off means off: nothing shown, swapped, marked or counted.
- Minimap button: left-click opens the window, right-click switches the addon on or off. (It needs the button library another addon brings along, Plater for example; it can be switched off in the settings.)
- `/aoe swap` - put on the freshest shield now (*Swap now* on the Overview).
- `/aoe new` - start a new session (*New session* on the Overview and the Loot page).
- `/aoe reset` - reset the dungeon (*Reset dungeon now* in the settings).
- `/aoe macro` - the swap button macro; `/aoe macro Consecration` - an ability macro (the two *Make macro* buttons in the settings).
- `/aoe auto` - automatic swap on/off (the first switch under *Shield swap*).
- `/aoe move` - move mode for the tiles (*Move the tiles* in the settings).
- `/aoe help` - the list of commands in chat.
- `/aoe retry` - forget what the game refused in a fight and find out again (*Test again* in the settings).

To move the tiles: click *Move the tiles* in the settings (or type `/aoe move`). The window steps aside, the tiles get a blue handle to drag, and the reset button shows with a handle of its own. Click *Done* when they sit right. *Reset position* puts them back.

## Good to know about the ready slot

The slot the fresh shield is laid in is the last free slot of your bags, chosen before each fight, and only while at least two slots are free. Your swap key and ability macros "use" what lies there, and only in a fight. AoE Farm keeps it clear: the worn-out shield that comes off, or loot that lands there, is moved to another free slot at once. If your bags are completely full, that cannot be done; the `BAGS FULL` warning is the moment to make room. The whole way can be switched off (*Lay the fresh shield ready for that press*).

## How the gold per hour is counted

AoE Farm keeps a ledger of what you loot: the coins that come in, and how many of each item. Gold per hour is that ledger - raw gold plus the items at vendor price - divided by the time since your first fight. So:

- selling to a vendor changes nothing, and neither does a repair, the bank, the mail, a trade, the auction house or throwing something away: what you looted stays looted;
- items count at vendor price (cloth or a blue you sell at the auction house is worth more than shown);
- anything that comes in while a merchant, mailbox, bank, trade or auction window is open is not loot and is not counted;
- quest rewards count, and so does something you craft (the materials were counted when you looted them).

The ledger belongs to the session. A session starts with your first fight and ends when you click *New session* (or type `/aoe new`), or when you have been logged out for more than 20 minutes. It survives a reload and a short logout.

## Other addons

AoE Farm keeps to itself. It changes no setting of another addon and none of the game on its own, replaces no function, and adds only names starting with `AoEFarm` (a test checks that). On the bags it only draws: the marks are its own frames laid over the bag buttons of EllesmereUI Bags or the standard bags, which it neither moves nor writes to.

What it does to your character and account, and when:

- it puts a shield from your bags on - only a bound shield, only in place of a shield;
- in a fight it may move a shield into the ready slot, and whatever else lies there out of it;
- it binds the swap key **you** press in the settings, and refuses a key that already does something;
- it makes a macro when **you** click *Make macro*;
- it resets your dungeons when **you** click `RESET DUNGEON`.

## Free to use

AoE Farm is free: use it, share it, change it. The terms are the MIT license in `LICENSE`.

## Not in here

How many dungeon runs you have left this hour (5 per hour): NovaInstanceTracker shows that.
