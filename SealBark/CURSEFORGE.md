# SealBark: CurseForge listing

Not pasted: icon `media/icon-400.png` (400×400). Paste the Summary and Description sections below. Suggested categories: Combat (primary), Buffs & Debuffs, Audio & Video. Release type: Beta.

## Summary

Paladins: a "No Seal!" alert and a seal's bark when you fight without a Seal or an Aura.

## Description

**SealBark** reminds paladins to keep a Seal up. Fight without one and a **No Seal!** alert pulses on your screen while a seal barks at you. Arf.

Made for **WoW Forever** (not Classic Era).

### What it does

- **Barks in combat.** No Seal in combat? The alert shows and the seal barks, then barks again every 8 seconds until you seal up.
- **Before the pull.** Target an enemy out of combat without a Seal and you get one bark, so you can seal up before you charge in.
- **No Aura either.** Forgot Devotion Aura after dying? It warns "No Aura!" too, and "No Seal or Aura!" when both are missing.
- **After Judgement.** Judgement uses up your Seal, so SealBark tells you to seal again.
- **Safe in combat.** WoW makes buffs secret in combat, and addons that read them get blocked. SealBark only reads your buffs out of combat and follows your own casts in combat, so it never trips the "addon blocked" error.
- **Your sound, your way.** The seal bark, the raid warning, an alarm, silence, or your own sound file.
- **Move it, lock it, size it.** Drag the alert anywhere, lock it so clicks go through, and make it 50% to 300% size.
- **Quiet when it should be.** Not on other classes, not when you're dead, mounted out of combat, on a flight path, or targeting a critter.

### Getting started

1. Install SealBark and log in on your paladin.
2. Type `/sealbark test` to see the alert and hear the bark. To move it, type `/sealbark unlock`, drag it, then `/sealbark lock` so clicks go through it.
3. Type `/sealbark` for the options, or `/sealbark help` for the commands.

### Commands

| Command | What it does |
| --- | --- |
| `/sealbark` | Open the options window |
| `/sealbark test` | Show the alert and bark |
| `/sealbark status` | Is a Seal up, and why the alert is showing or not |
| `/sealbark on` / `off` | Turn SealBark on or off |
| `/sealbark pull on` / `off` | Warn when you target an enemy out of combat (default on) |
| `/sealbark judgement on` / `off` | Judgement uses up the Seal (default on) |
| `/sealbark aura on` / `off` | Warn when none of your Auras is on (default on) |
| `/sealbark sound bark` / `raid` / `alarm` / `none` | Pick the sound |
| `/sealbark sound file <path>` | Use your own sound file |
| `/sealbark repeat <seconds>` | Bark again in combat every N seconds (0 = once) |
| `/sealbark lock` / `unlock` | Lock the alert or let it be dragged |
| `/sealbark size <50-300>` | Alert size in percent |
| `/sealbark reset` | Move the alert back to the top of the screen |

### Good to know

- If you log in or reload mid-fight, SealBark stays quiet until you cast a Seal or leave combat, since it can't read your buffs in combat.
- A Seal or Aura that's dispelled or clicked off mid-fight still counts (a Seal until its time runs out, an Aura until the fight ends), because buffs can't be read in combat.
- Seals are recognised by their classic spell IDs and, on English clients, by name.

### Credits

Made by Iceberg Engineering AB, the makers of RaidSage. Open source under the MIT licence. The bark sound is our own, synthesised from scratch. Fonts: Figtree, Familjen Grotesk and JetBrains Mono, under the SIL Open Font License.
