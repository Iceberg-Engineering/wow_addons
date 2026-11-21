# SealBark

For paladins. SealBark shows a **No Seal!** alert and plays the bark of a seal when you fight without a Seal up, so you never swing (or judge) unsealed. It does the same (**No Aura!**) when none of your Auras (Devotion, Retribution, Concentration, ...) is on.

## When it warns

- **In combat without a Seal.** The alert appears and the seal barks. While you stay unsealed it barks again every 8 seconds (change it, or set 0 to bark once).
- **Before the pull.** Out of combat, when you target a living enemy you can attack and have no Seal. It barks once, and stays quiet while you are mounted. Turn this off with `/sealbark pull off`.
- **After Judgement.** Judgement uses up your Seal (the classic rule), so SealBark warns you to seal again. If your server's Judgement keeps the Seal, use `/sealbark judgement off`.
- **No Aura.** At the same moments, it warns when none of your own Auras is on (another paladin's Aura on you doesn't count, unless it is the same Aura as yours and hides it, since two of a kind don't stack). It says **No Seal or Aura!** when both are missing. Turn this off with `/sealbark aura off`.
- Seals run out after their duration (30 seconds in classic, or what SealBark last saw on your buff bar).

It stays quiet when you are dead, on a flight path, targeting a critter, not a paladin, or a paladin with no Seal spells (such as on retail).

The alert is locked by default, so clicks go through it in a fight. Use `/sealbark unlock` (or the switch in the options) to drag it, then lock it again.

## How it knows (and why it never reads your buffs in combat)

The modern client makes auras *secret* in combat, and reading them then gets an addon blocked ("tainted"). SealBark only reads your buffs out of combat. In combat it follows your own casts instead: a Seal cast starts a seal, Judgement ends it, and the seal ends when its time runs out. When you leave combat it checks your buffs again to put things right.

Auras work the same way: casting one turns it on, dying turns it off.

The one gap: a Seal or Aura that disappears in combat *without* a cast (you right-click it off, an enemy dispels it) still counts as up, a Seal until its time runs out and an Aura until the fight ends, because SealBark can't look at your buffs until the fight ends.

If you log in or reload in the middle of a fight, SealBark doesn't know yet whether you have a Seal, so it stays quiet until you cast one or leave combat.

Seals are known by their classic spell IDs and, on English clients, by any spell named "Seal of …". A new seal seen on your buff bar is remembered.

## Sound

The default is a seal's bark (`media/bark.ogg`), made by `tools/make_seal_bark.py` in this repository, so it is free to use under the MIT licence. You can pick:

| Command | Sound |
| --- | --- |
| `/sealbark sound bark` | The seal bark (default) |
| `/sealbark sound raid` | The game's raid warning |
| `/sealbark sound alarm` | The game's alarm |
| `/sealbark sound none` | No sound, only the alert |
| `/sealbark sound file <path>` | Your own `.ogg` or `.mp3`, for example `Interface\AddOns\MySounds\honk.ogg` |

Sounds play on the Master channel, so you hear them even with game sounds turned down.

## Commands

| Command | Effect |
| --- | --- |
| `/sealbark` | Open the options window |
| `/sealbark help` | List the commands |
| `/sealbark test` | Show the alert for 5 seconds and bark |
| `/sealbark status` | Whether a Seal is up, and why the alert is showing or not |
| `/sealbark on` / `off` | Turn SealBark on or off |
| `/sealbark pull on` / `off` | Also warn when you target an enemy out of combat (default on) |
| `/sealbark judgement on` / `off` | Judgement uses up the Seal (default on) |
| `/sealbark aura on` / `off` | Also warn when none of your Auras is on (default on) |
| `/sealbark repeat <seconds>` | Bark again in combat every N seconds while unsealed, 0 = once (default 8, at least 3) |
| `/sealbark lock` / `unlock` | Lock the alert (clicks go through it, default) or let it be dragged |
| `/sealbark size <50-300>` | Alert size in percent |
| `/sealbark reset` | Move the alert back to the top of the screen |

Settings are saved for the whole account.
