---
feature: bank-bag-slots
phase: done
parts_total: 3
parts_done: 3
checks: check=pass build=pass review=pass tests=pass security=pass
needs_you:
finish: pr
outcome: pr #212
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
4. A locked slot's tooltip shows the price. Under the row are "Cost: ..." and a Purchase button. Press Purchase: the game's own confirmation opens; No buys nothing; Yes buys it, the gold goes down and the row updates. A click on the locked slot itself buys nothing and says to use the Purchase button.
5. With too little gold: the Purchase button is greyed, the cost is red, and its tooltip says so; pressing it does nothing. Away from the banker (window open): greyed with "Talk to a banker to buy it.".
6. In combat: the slots still work, and the row's layout waits until combat ends. The Purchase button is greyed with "Not in combat." and works again after.
7. `/reload` at the banker, and a profile switch: no errors. Open the bank in combat: no error, and the Purchase button appears when combat ends.
8. Taint check: `/console taintLog 1`; press Purchase and say No once, then Yes, buying a slot through to the end; then delete an item and check that its confirmation still works (it asks, and deletes on a yes); abandon a quest too. `Logs/taint.log` must have no Fathom_Bags lines, and no `ADDON_ACTION_FORBIDDEN` for Fathom_Bags.
9. Press Purchase, then start combat with the game's confirmation open: nothing is bought without your Yes. Drag the bank window, then press Purchase: it works.
10. Walk away from the banker with the confirmation open: it goes away, and the Purchase button goes with the window.
11. Show the bag window's row and the bank's row together: both work and neither covers the other.
12. With QoL's dialogue key on, press Space with the game's confirmation open: it presses the game's Yes (the key's normal behaviour; it buys the slot).
13. The bank's Reagents view: no bag icon and no row; back on the bank view: both again (also in combat).
14. The game's bank hidden ("Fathom's alone", Bank shown set to Fathom): press Purchase. The game's confirmation still opens, or the button is greyed with "Buy it in the game's bank window.". Note which, and whether the slot is bought on Yes.
15. A bag in your first bought bank bag slot shows in Fathom's row (icon and tooltip); take it off and put it on again: the right slot is used, in the row and in the bank grid.
16. With both banks shown and the game's bank window on another bank (the warband bank, if there is one), and again with the game's bank hidden, press Purchase and read the game's confirmation, its text and its cost. It must be a character bank slot at Fathom's price. If the game's window shows the warband bank, Fathom's Purchase button should be greyed with "Show the character bank in the game's bank window."; note what it does and what `BankPanel:GetActiveBankType()` answers (`/dump BankPanel:GetActiveBankType()`).
17. With the confirmation open, run `/run for i=1,4 do local f=_G["StaticPopup"..i] if f and f:IsShown() then print(i,f.which) end end`. Record the popup's name (`which`).
18. A character with no bank bought: the window shows the Purchase line with Free; Purchase opens the game's confirmation; after Yes the bank shows. Do it again with Fathom's bank alone (the game's bank hidden). The Purchase button's tooltip reads as opening the bank ("Open your bank"), not as buying a bag slot. (Which of the game's two purchase buttons is shown there, and whether the click works with the bank unbought, are for the game to settle.)
19. Drop a non-bag item, and a bag that holds items, on a full and on an empty bank bag slot. Note what the game does each time (refuses, swaps, takes it, nothing) and whether Fathom's row matches.
20. For n = 2..5, run `/dump C_Container.GetContainerItemID(-2,n), GetInventoryItemID("player",63+n)`. Each pair must match; note where they don't.
21. A character with no bank bought, on an account with a warband bank (if WoW Forever has one): the bank window's first tab is the empty bank, with "Your bank isn't open yet." and the Purchase line; the warband tab is next to it. With the empty view shown, right-click on an item in your bags says the bank can't be used here (the item stays); note whether that is what you want.

## Revision (2026-12-13): WoW Forever's bank

The first build targeted the older bank's API (`GetNumBankSlots`, `GetBankSlotCost`, `PurchaseSlot`). WoW Forever doesn't have it. The maintainer checked in game:

- **What exists.** `Enum.BagIndex.CharacterBankTab_1` is 6, and none of the older bank's functions exist. `C_Bank` has the tab API, plus `BankBagTypeAndIDToInvSlot`.
- **The game's own bank window** shows the bank ("Page 1", 48 slots) and a "Bag Slots" row of 8: one bag on, 7 locked. Under it are "Cost: 1 gold" and a Purchase button.
- **`C_Bank` for `Enum.BankType.Character` (0).**
  - `FetchNumPurchasedBankTabs` gives 2 and `FetchMaxNumBankTabs` gives 9. `CanPurchaseBankTab` is true and `HasMaxBankTabs` is false.
  - `FetchNextPurchasableBankTabData` gives `tabCost` 10000 (1 gold) and `canAfford`.
  - `FetchPurchasedBankTabIDs` gives 6 (48 slots) and 7 (8 slots, the bag that is on).
- **Inventory slots.** `C_Bank.BankBagTypeAndIDToInvSlot(0, 7)` gives 69 and `(0, 8)` gives 70, so it takes `(bankType, bagID)` and answers for unbought slots too.
- **What it means.** On WoW Forever, bank "tab" 1 (bag 6) is the bank itself, and tabs 2 to 9 (bags 7 to 14) are the 8 bank bag slots. Buying a "tab" buys a bag slot, and the bag worn in that slot gives the tab its size. Fathom shows them as tabs today, which is wrong for this bank.

### Decisions (maintainer)

- **One grid.** No tabs for this bank: a "one bag" bank, with the bank and every bank bag in one grid, like the bag window. It may be a setting, but "one bag" is the default on this bank.

### Revised design

- **Telling the banks apart.** A "bag-slot bank": `C_Bank.BankBagTypeAndIDToInvSlot` exists and the client is WoW Forever (interface below 20000). On it, character tab 1 is the bank and the other character tabs are bag slots. Every other client keeps today's behaviour.
- **Layout setting.** `bank.layout`, either "one" (one grid) or "tabs". The default is "one" on a bag-slot bank and "tabs" elsewhere. The setting goes on the Bags settings page. The warband bank, where a client has one, stays as its own view.
- **Bag slots row** (the approved row, reused from `Slots.lua`):
  - It shows character tabs 2 to max as slots; a slot is bought when its tab ID is in `FetchPurchasedBankTabIDs`.
  - Its inventory slot comes from `C_Bank.BankBagTypeAndIDToInvSlot(Enum.BankType.Character, bagID)`, used for `PutItemInBag`, `PickupBagFromSlot`, the icon and the tooltip.
  - The next locked slot's price is `FetchNextPurchasableBankTabData(type).tabCost`.
  - Buying goes through the in-window Yes/No panel. It calls `C_Bank.PurchaseBankTab(type)` only after the same rechecks as before (banker, slot, price, gold, combat, pending). The pending state ends when the purchased count goes up, which `BANK_TABS_CHANGED` and `PLAYERBANKSLOTS_CHANGED` signal.
- **The older-bank API code from the first build** (`GetNumBankSlots` and so on) is replaced, because no supported client has that bank.
- **Not known yet:**
  - whether `C_Bank.PurchaseBankTab` is protected for addons on WoW Forever. If it is blocked, the slot falls back to "Buy it in the game's bank window";
  - which event comes after a bag swap.

### Parts

1. **Algot:** the bag-slot bank: detection, the bag slot row on `C_Bank`, and buying. Tests use a mock of this bank.
2. **Algot, after part 1:** the `bank.layout` setting and the one-grid view, with tests and the settings page.

## Revision 2 (2026-12-13): buying through the game's own button

**What the game did.** In game on WoW Forever, Yes in Fathom's panel gave `ADDON_ACTION_FORBIDDEN` from Fathom_Bags for `C_Bank.PurchaseBankTab`. The call is protected, and the `pcall` didn't stop the game from counting the forbidden call. Nothing was bought, and "No answer" followed. So addon code never calls `C_Bank.PurchaseBankTab`.

**The game's buttons.** These were found in game with the game's bank open, both Buttons, both shown: `BankPanel.PurchaseButton` and `BankPanel.PurchasePrompt.TabCostFrame.PurchaseButton`. `BankFramePurchaseButton` doesn't exist.

**Decision (maintainer): a secure click.**
- **The button.** A click on the next locked slot presses the game's own Purchase button through a `SecureActionButtonTemplate` button with `type = "click"` and `clickbutton` set to that button. This is how QoL's dialogue key presses popups (`Fathom_QoL/DialogKey.lua`).
- **The confirmation is the game's.** The game shows its own confirmation and buys the slot. Fathom's Yes/No panel and its pending and unanswered states go.
- **No StaticPopup code from Fathom.**
- **Where the button sits.** A single secure button is placed over the next locked slot, out of combat only. It is hidden in combat, and when the game's button can't be found, or the slot can't be bought or afforded. A locked slot without it says to buy in the game's bank window.
- **The price.** The tooltip keeps the price from `FetchNextPurchasableBankTabData`.

### Part 3 (Algot): the secure click
Replace the confirm panel in `Fathom_Bags/BankSlots.lua` with the secure button, and update the tests, changelog and DESIGN to match. Every check runs again after it.

## Revision 3 (2026-12-13): the game refuses addon buying

On WoW Forever, Fathom's call to `C_Bank.PurchaseBankTab` from the in-window Yes/No panel was refused: `ADDON_ACTION_FORBIDDEN`, from Fathom_Bags, even inside `pcall`. So addon code never calls it. The game has `BankPanel.PurchaseButton` and `BankPanel.PurchasePrompt.TabCostFrame.PurchaseButton` (both buttons, both shown, with the game's bank open).

- **Decision (maintainer).** A visible Purchase button under the row, with the cost beside it, as in the game's "Bag Slots" area. It is made from `InsecureActionButtonTemplate` (as the QoL dialogue key's proxy: not protected, so it sits in the bank window like any button), `type` "click", `clickbutton` the game's button (the first, else the second). A click is the game's own click, which asks its own confirmation. Clicking a locked slot buys nothing.
- **Removed:** the Yes/No panel, the rechecks, the pending and "No answer" state, and every call to `PurchaseBankTab`.
- **Combat and states.** The attributes are set only while the button can be used; otherwise it is greyed, with `type` and `clickbutton` cleared and the reason in its tooltip ("Not in combat.", the banker, the gold, "Buy it in the game's bank window."). With no slot to buy the line isn't there.
- **Bag icons.** A bank bag is worn at `ContainerIDToInventoryID(bag)` (65 for bag 7), not at the slot `BankBagTypeAndIDToInvSlot` gives (69, nothing worn there).
- **Not known without the game:** that the click through the secure button opens the game's confirmation when the game's bank is hidden (row 14); that `type` "click" through an `InsecureActionButtonTemplate` raises no taint and clicks the game's button on the first press (row 8); the confirmation's popup name.

**Review fixes (Algot).** The Purchase button greys while `BankPanel:GetActiveBankType()` gives a bank other than the character bank (nil or a missing function: left as it is; rows 16 and 17 of the checklist decide). `PLAYER_REGEN_DISABLED` counts as combat at once. A greyed click says why on one edge only. The button is `Kit.Button` with a `template` option. The bank call `BankBagTypeAndIDToInvSlot` is not used, not even as a fallback. Checklist row 8 is explicit about the taint check, and rows 16 and 17 are new.

## Revision 4 (2026-12-13): swapping a bank bag goes through container -2

Read in game by the maintainer: on WoW Forever `PutItemInBag(65)` works on an empty bank bag slot and so does taking a bag off, but a drop on an occupied slot calls `PutItemInBag(65)` once and the game silently refuses it (the dragged bag goes back to the bags). The game's own bank window swaps with `C_Container.PickupContainerItem(1, 4)` then `PickupContainerItem(-2, 2)`.

- **Container -2** is `Enum.BagIndex.Characterbanktab`. `GetContainerNumSlots(-2)` is 0, but `GetContainerItemID(-2, n)` is character bank tab n: n = bag - `CharacterBankTab_1` + 1 (bag 7 is slot 2, holding the bag worn at inventory slot 65). A slot 4 with an item that is not a bought tab was seen; only bought tabs are used.
- **Decision.** On a bag-slot bank, put, swap and pick-up on a bank bag slot call `PickupContainerItem(Enum.BagIndex.Characterbanktab, n)` (with an item on the cursor it drops or swaps, without one it picks up). `CharacterBankTab` is tried as a fallback name; without either the old `PutItemInBag` and `PickupBagFromSlot` stay, as they do for the bag window's own slots. Icons and tooltips stay on the inventory slot, which works.
- **The once-per-frame guard stays** (cheap, and a double drop-plus-click would still swap back); it was not the cause of the failed swap.
- **Mock.** `T.bagSlotBank` models container -2; `PutItemInBag` on an occupied bank bag slot does nothing, as in game.

## In-game pass (2026-12-14)

The maintainer passed the rows on WoW Forever. The combat rows were skipped at the maintainer's choice. Row 21 doesn't apply, as WoW Forever has no warband bank. For row 20 the game gave matching pairs: container -2 slots 2, 3 and 4 hold the same items as inventory slots 65, 66 and 67. The no-bank character's `BankPanel:GetActiveBankType()` gave 0.
