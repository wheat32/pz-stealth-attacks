<p align="center"><img src="art/icon.png" width="128" alt="Configurable Stealth Attacks icon: a zombie's eye with a combat knife slashed across it, over a red critical-hit burst"></p>

# Configurable Stealth Attacks

A Project Zomboid (Build 42) mod that makes every hit on a zombie that hasn't noticed you a critical hit.

- **Sneak attacks:** a hit on a zombie that isn't chasing or attacking you. Zombies that are wandering, following a noise, eating, lying in wait, or going after someone else haven't noticed you.
- **Critical damage:** each sneak attack rolls a random multiplier between a minimum and a maximum, 2× and 3× by default, configurable from 1× to 10×.
- **Instant kills:** an optional checkbox, off by default, that makes every sneak attack kill the zombie outright.
- **Attacks from behind:** an optional checkbox, off by default, that makes every hit from behind a sneak attack, even on a zombie that's chasing you.
- Works with melee weapons, bare hands and stomps, and optionally firearms (off by default). Shoves never count.
- The game makes the kill itself, so kill counts, death animations and drops are all normal.
- "Sneak Attack!" appears above your character when you land one. This can be turned off.

Requires Build 42.22 or later. Works in single-player and multiplayer.

## Sandbox options

You'll find them under **Configurable Stealth Attacks** in the sandbox settings. You pick them when you create a world. In multiplayer, admins can change them later from the Admin Panel, and the mod uses the new values from the next hit.

| Option | Default | What it does |
| --- | --- | --- |
| Minimum Critical Multiplier | 2.0 | The least damage a sneak attack does, as a multiple of a normal hit, from 1.0 to 10.0. |
| Maximum Critical Multiplier | 3.0 | The most damage a sneak attack does. Each sneak attack rolls evenly between the two. Set them equal for the same multiplier every time, or both to 1.0 to turn critical damage off. If the maximum is below the minimum, the two are swapped. |
| Sneak Attacks Are Instant Kills | off | Every sneak attack kills the zombie, however much health it has. Overrides the two multipliers. |
| Attacks From Behind Are Sneak Attacks | off | Every hit from behind a zombie is a sneak attack, even if the zombie is chasing or attacking you: critical damage, or a kill with instant kills on. Behind means within about 53° of straight behind it. |
| Firearms Can Sneak Attack | off | Whether shots from firearms count. Melee weapons, bare hands and stomps always do. |
| Show Sneak Attack Text | on | Shows "Sneak Attack!" above your character when you land one. |

## How it works

- **Who has noticed you:** each zombie has a target, the character it's chasing or attacking. A zombie has noticed you when its target is you. It hasn't when it has no target, or its target is someone else. With **Attacks From Behind Are Sneak Attacks** on, a hit also counts when you're behind the zombie, whatever its target. That uses the game's own test for a hit from behind (`isBehind`): you're within about 53° of straight behind it. The check happens as each hit lands, before the zombie reacts, so the first hit on an unaware zombie is a sneak attack and the zombie notices you from then on. All the pellets of one shotgun blast count as one attack.
- **Damage:** the game tells mods about a hit (Lua's `OnWeaponHitCharacter`) once its damage is worked out but before that damage comes off the zombie's health. Mods can't change the damage at that point, so the mod changes the health instead. It divides the zombie's health by the multiplier just before the hit lands, and multiplies it back straight after (on `OnWeaponHitXp`, which the game fires next). A hit of *D* on health *H* leaves (*H*/*m* − *D*) × *m* = *H* − *m* × *D*: exactly *m* times the damage. The game's own death check runs on the divided health, which reaches zero exactly when the multiplied damage would. So the game itself decides the kill and handles it as usual. Hits the game doesn't follow with `OnWeaponHitXp` (extra shotgun pellets, hits that do no damage) are settled by the next hit on the same zombie or the next tick, whichever comes first.
- **Instant kills** divide the zombie's health by a billion, so any hit that does damage kills it. A hit that does no damage leaves the zombie's health exactly as it was.
- **Bonuses stack:** the game already does 1.5× damage when the zombie isn't facing you, more for ground attacks, and has its own random critical hits. The sneak attack multiplier applies on top of all of them. So at the default 2× to 3×, a sneak attack on a zombie facing away from you does 3× to 4.5× the damage of a head-on hit.
- **XP** comes from the hit's normal damage, as in vanilla.
- **Multiplayer:** clients never kill zombies; they wait for the server. So the server applies sneak attacks just as single-player does, using its own view of each zombie, and its death check makes the kill. Players' computers apply them too, because the computer that runs a zombie sends its health to the server. They add the extra damage one tick after the hit: (*m* − 1) times what the hit took off. If a crit would kill, a client leaves the zombie a sliver of health (0.01) and lets the server make the kill.

### Known quirks

- **Multiplayer rolls:** each computer rolls its own multiplier. A zombie that survives a sneak attack can have slightly different health on the server than on the computer running it, until that computer's next update brings the server in line. With the minimum and maximum equal, or with instant kills, they always agree.
- **Multiplayer lag:** the server judges whether a zombie had noticed you (and, with the behind option, which way it was facing) from the last update it got. If a zombie noticed you a moment before your hit, the server might see it differently from your screen. "Sneak Attack!" shows what your own computer saw.
- **Endurance:** the game makes a swing cost less endurance when the zombie is left with less health than the hit's damage, and it reads that health while it's still divided. So a sneak attack that leaves a zombie nearly dead costs a little less endurance than it would otherwise.
- **Other mods:** a mod that reads a zombie's health inside its own `OnWeaponHitCharacter` handler, after this mod's, sees the divided health for that one hit.

## Ready for Build 42.23

Build 42.23 gives each mod its own storage folder, named after its mod id. The id may only use letters and digits, with a single dash, dot or underscore between them. This mod's id, `ConfigurableStealthAttacks`, already follows that pattern, so 42.23 won't warn about it. The mod doesn't need the new storage: it saves nothing.

## Install for local testing

Link the mod folder into your local mods folder, then enable **Configurable Stealth Attacks** in the Mods menu:

```bash
ln -s "$PWD/Contents/mods/ConfigurableStealthAttacks" ~/Zomboid/mods/ConfigurableStealthAttacks
```

## Development

Unit tests run the mod's Lua against stand-in game objects (Lua 5.1, the same dialect as the game):

```bash
lua5.1 tests/run_tests.lua
```

The engine smoke test boots a throwaway dedicated server with the mod and an in-engine self-test that lands real hits on real zombies, then shuts the server down. It writes only to the work dir you give it:

```bash
PZ_DIR=/path/to/ProjectZomboid/projectzomboid tests/server_smoke.sh /tmp/pz-stealth-attacks-test
```

The icon, poster and Workshop preview are drawn by `art/make_art.py` (needs Python 3 and `rsvg-convert`). Run it again after changing the drawing:

```bash
python3 art/make_art.py
```
