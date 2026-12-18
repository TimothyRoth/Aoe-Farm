<!-- The text for the CurseForge project page. Summary (the one-line field):

Shield AoE farming made easy: shield durability with a swap to the freshest spare shield, free bag slots, gold per hour from what you loot, a Reset dungeon button, dungeon run counter and marks on the cheapest items in your bags.

Everything below this comment goes into the description (switch its editor to Markdown). -->

# AoE Farm

A small addon for **WoW Forever** for shield AoE farming, built for a protection paladin. It takes the chores of the farm off your hands: the shield that wears out, the bags that fill up, the dungeon that wants resetting, and the question whether the run is worth it.

Type `/aoe` for the window. Every part has its own switch, and the whole addon has one.

![The AoE Farm window: session numbers, shields with their durability, the cheapest stacks in the bags](https://raw.githubusercontent.com/TimothyRoth/Aoe-Farm/main/screenshots/overview.png)

## What you get

- **Three tiles** on your screen: shield durability in percent with the number of fresh spare shields, free bag slots, and gold per hour. A tile that needs you pulses red.
- **Shield swap.** When the equipped shield is nearly worn out, the freshest bound shield from your bags is put on. Outside a fight that happens by itself. In the middle of a fight the game does not let an addon change equipment, so `SWAP SHIELD` shows and one press of your swap key or swap macro puts the fresh shield on. An ability macro can do the swap with the same press as your ability.
- **Gold per hour from a loot ledger.** Coins and items you loot (items at vendor price), less your repair bills. Selling, banking and mailing change nothing: what you looted stays looted. The Loot tab lists what the session brought, and chat says what each dungeon run brought.
- **Reset dungeon.** A green button pops up for a minute when you walk out of a dungeon. One click resets, without a question.
- **Dungeon runs.** The five runs an hour are counted, with the time until the next one is free.
- **One warning line**, only when something needs you: `SWAP SHIELD`, `LAST SHIELD - REPAIR`, `WEAPON NEARLY BROKEN`, `NOT ATTACKING`, `BAGS NEARLY FULL`, `BAGS FULL`.
- **Bag marks.** The cheapest stacks carry their vendor value in a frame, so you know what to throw away when the bags are full; everything else that sells carries its price as a plain number; items a vendor pays nothing for carry a `0`. Look and colour are yours to choose. A keep list leaves out what you collect.
- **Destroying from the bags.** Point at an item and a small x shows: click it, it asks and says what a vendor would pay, click again and the stack is gone - no dragging, no typing. The cheapest stacks can go straight from the window. And when the game's own question wants `DELETE` typed, the word is filled in for you.
- **At the merchant.** Selling junk with one click, or by itself if you switch that on - grey items, or up to the quality you choose. Repairing by itself, if you switch that on.
- **Your last sessions** side by side: how long, what they brought, gold per hour.
- **A word when a newer version is out**, heard from guild and group members who already have it.

![The Loot tab after a dungeon run](https://raw.githubusercontent.com/TimothyRoth/Aoe-Farm/main/screenshots/loot.png)

![The Shield swap tab](https://raw.githubusercontent.com/TimothyRoth/Aoe-Farm/main/screenshots/shield-swap.png)

![The Bags tab](https://raw.githubusercontent.com/TimothyRoth/Aoe-Farm/main/screenshots/bags.png)

## First steps

1. Carry a few spare shields that are already bound to you (put each on once).
2. Type `/aoe` and open the *Shield swap* tab.
3. Click the swap key box and press a free key or mouse button. That key puts on the freshest shield, in a fight as well.
4. If the tiles sit in a bad place: *Move the tiles* on the *Settings* tab.

## Good to know

- AoE Farm keeps to itself: it changes no setting of the game or of another addon on its own. Works with EllesmereUI Bags and the standard bags; other bag addons should work but are not tried.
- Items count at vendor price, so cloth or a blue you sell at the auction house is worth more than shown.
- `/aoe help` lists all chat commands; everything a command does can also be clicked in the window.

The full manual, the source and the place for bug reports: [github.com/TimothyRoth/Aoe-Farm](https://github.com/TimothyRoth/Aoe-Farm). Free to use, MIT licence.
