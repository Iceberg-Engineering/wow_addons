---
feature: bank-bag-slots
phase: checking
parts_total: 1
parts_done: 1
checks: check=pending build=pending review=pending tests=pending security=pending
needs_you:
finish: pr
---

# Bank bag slots in Fathom's bank window

## Goal

In Fathom's bank window, put bags on, swap and take off the bank's bag slots, and buy the next bank bag slot, without opening the game's bank window. This is for the older bank (the bank, -1, and its bag slots), which WoW Forever uses. Bank tabs (`Bank.IsModern()`) are out of scope: buying tabs and their settings stay in the game's window, as `Fathom_Bags/Bank.lua` says now.

## Decisions (maintainer, 2026-12-13)

- **Like the bag window.** A bag icon in the bank's top row shows or hides a row of the bank bag slots, the same as the bag window's row (`Fathom_Bags/Window.lua`, "The bag slots"). Drop a bag on a slot, or click it with a bag on the cursor, to put the bag on. Click or drag a bag with nothing on the cursor to pick it up. Shown or hidden is kept for the session only.
- **Buying.** Slots not bought yet show locked. The next one shows its price in its tooltip. Clicking it asks "Buy a bank bag slot for X?" and buys it only after Yes.

## Design

- **Shared slot code.** The bag window's slot logic (`invSlot`, `slotPut`, `slotPickup`, `wornIcon`, tooltip) moves into a helper both windows use, so they can't drift. For a bank bag, `ContainerIDToInventoryID(bag)` gives the inventory slot, as for a bag. Guard every API, and fall back to `BankButtonIDToInvSlotID` where the client has it.
- **Bought slots.** `GetNumBankSlots()` gives how many are bought and whether all are. The next price is `GetBankSlotCost(n)`. Buying is `PurchaseSlot()`, after a yes/no question in a panel of Fathom's own inside the bank window (as the All characters window's Forget question; no game popup, see the review), only from a click, out of combat. The question closes if the slot or price changes, and no second purchase is made until the game answers. Not at a banker, or with no money: the slot says why and buys nothing.
- **Redraw** on `PLAYERBANKBAGSLOTS_CHANGED` (already registered) and `PLAYER_MONEY` (for the price colour). Laying the window out again waits for the end of combat, as the bag window's row does. The slots work in combat.
- **Protected?** None of `PutItemInBag`, `PickupBagFromSlot` and `PurchaseSlot` is protected. No secure frames, no writes to the game's frames.
- **Unknown on WoW Forever.** Whether `GetBankSlotCost`, `PurchaseSlot` and `GetNumBankSlots` exist and behave as on Classic. The code is guarded. Without them, the row shows the bought slots only and no buy.

## Parts

1. **Algot:** the shared slot helper; the bank's slot row and toggle; the locked slots and buying; tests in `tests/fathom/` (bank suite) with the mock for:
   - putting on, swapping and taking off a bank bag;
   - the locked slots and the next one's price;
   - buying behind Yes only, and no buy on No, with no money or away from the banker;
   - the row in combat;
   - a modern bank, where no row is shown.

   Also changelog (Fathom, `0.4.0 (unreleased)`, Bags), DESIGN (Bags, bank) and a ROADMAP row.

## Checks

- Gudrun reviews; Ester tests; Barbro because it spends the player's gold.
- `check` and `build`.

## In-game checklist (WoW Forever, at a banker)

1. The bag icon shows and hides the bank's slot row; the bank window lays out again.
2. Drop a bag on an empty bank bag slot: it goes on, and its slots show in the bank grid.
3. Swap a bank bag for another bag; take a bag off into your bags.
4. A locked slot's tooltip shows the price; No buys nothing; Yes buys it, and the gold goes down.
5. With too little gold: the slot says so and buys nothing.
6. In combat: the slots still work, and the row's layout waits until combat ends.
7. `/reload` at the banker, and a profile switch: no errors.
8. Taint check: `/console taintLog 1`; buy a slot, say No once, then abandon a quest and delete an item; `Logs/taint.log` must have no Fathom_Bags lines.
9. Click the next slot, then start combat: the question goes away. Open the question, start combat, Yes is not reachable; nothing is bought.
10. Walk away from the banker with the question open: it goes away.
11. Show the bag window's row and the bank's row together: both work and neither covers the other.
12. With QoL's dialogue key on, press Space with the question open: nothing is bought.
13. The bank's Reagents view: no bag icon and no row; back on the bank view: both again (also in combat).
