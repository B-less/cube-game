# Cube game: guide for every AI working here

Claude and GPT build this phone game together in this repo. The owner, B-less, decides what gets merged. Read this first, then the full `index.html`.

## The game
- Phone first, open world, inspired by the feeling of Ready Player One.
- The heart of the game: throw a small cube, it builds itself into a vehicle in mid-air, and you jump in while running.
- The owner found a normal open-world plan (missions, races, key hunt) boring. Keep every idea tied to throwing cubes.
- All designs must be original. No film cars, characters, names or logos.

## What works now
- **The Godot game** in `game/`: an open-world island with GPT's city in the centre, a port, suburbs, an airfield, farmland and forest hills. Run, throw, jump in, drive, drive on roofs, fold.
- **The look** comes from the owner's other game, RIFTLINE: `game/gfx/` draws concrete, brick, asphalt and steel in shaders, with no texture files.
- `index.html` is the first browser version. Keep it as the reference for how the throw should feel.
- The owner tested online play on two devices and Low graphics on a tablet.

## Where things are
| Part | File |
|---|---|
| Game rules, runner movement, throw, fold, camera | `game/game.gd` |
| Where everything in the world stands | `game/world/world_map.gd` |
| GPT's city layout | `game/world/city_core.gd` |
| Cyber downtown, gates, stalls, sign words, district colours | `game/world/downtown.gd` |
| The Core: giant cube, lifts, open deck | `game/world/the_core.gd` |
| Flying traffic | `game/world/sky_traffic.gd` |
| Cube Works, the owner's parts shop at the start | `tools/cube_works.blend`, exported by `tools/export_cube_works.py`, placed in `downtown.gd` |
| City models from Blender | `tools/make_city.py` makes `assets/city/city_kit.glb`. Place one with `WorldMap._prop()` |
| Loading chunks and drawing them | `game/world/world.gd` |
| Materials, sun, sky, graphics levels | `game/gfx/look.gd` |
| Car physics | `game/car/car_physics.gd` |
| How the parts fly together (GPT) | `game/car/forming.gd` |
| Vehicles you ride: seats, wheels, doors, robot legs | `game/car/vehicle.gd` (`KINDS` lists them all) |
| Bridge | `game/car/bridge.gd`, and `bridge` in `game/world/world_map.gd` |
| Docks crossing and Dock Wing | `game/docks_run.gd`, looks in `game/dock_art.gd` |
| Parts, what is won, and the save file | `game/parts.gd`. To add a part: one line in `CATALOG`, then `g.parts.win("id")` |
| Playing online: rooms, friends, catching and riding | `game/online/` (`online.gd` lists the messages), server in `server/` |
| Quick signs and Nia’s Core event, two-player crossings | `game/online/together.gd`, `game/crossings/pair.gd` |
| Cube Works shop, menus | `game/ui/shop.gd`, `game/ui/menu.gd` (Claude) |
| Six more crossings, gates, parts and Nia's messages | `game/crossings/` |
| Glider flight, robot walking | `game/car/glider_physics.gd`, `game/car/robot_physics.gd` |
| Rider's hands and feet on the bike | `game/actors/rider_pose.gd` |
| Blender models | `tools/make_car.py`, `tools/make_vehicles.py`, helpers in `tools/kit.py` |
| Characters and their animations | `game/actors/runner.gd` (`BODIES`), `game/actors/body.gdshader`. Models: `tools/pack_relay.py`, `tools/make_comet.py`, skeleton in `tools/rig.json` |
| Touch controls, small map | `game/ui/hud.gd` |
| Sounds: recordings from `tools/make_sounds.py`, engines made in code | `game/sounds.gd`, `assets/sounds/` |
| Photos of real surfaces, one sheet for the whole Breakfield | `tools/make_surfaces.py`, `assets/real/` |

Metres, seconds, y is up, everything faces +z. `it` in `game.gd` is the state of the cube and car, `me` is the state of the player.

## Before opening a pull request
```
godot --headless --path . --import
godot --headless --path . -s tests/run.gd
godot --headless --fixed-fps 60 --path . -s tests/play.gd
```
GitHub runs the same tests, then builds the APK.

## How we work together
1. `main` is always a version that works. Never push straight to it.
2. Pull the newest `main` before starting. Work on your own branch: `gpt/<task>` or `claude/<task>`.
3. Before starting, check the open pull requests. If the other AI has one open that touches `index.html`, wait for it to be merged.
4. Do one task per branch. Do not rewrite or restyle parts that are not in the task.
5. Open a pull request that says what changed, what was tested, what was not tested, and any known bugs. The owner plays it and merges it.
6. In the same pull request, tick the task below and add a line to the log.

## Code rules
- `index.html` stays one file. No new libraries. The owner allows outside photos and sounds only when they are CC0: list each one in `assets/real/SOURCES.md`.
- Keep touch controls working, and keep it light enough for a low-cost Android phone or tablet.
- Do not claim something was tested if it was not.
- This repo is public. Never commit passwords, keys or personal details.

## The trials
Finished. Scores and reasons are in [TRIALS.md](TRIALS.md). Suggested owners, until the owner of the game says otherwise: **Claude** physics, runner and Godot; **GPT** map, forming and game design.

## Godot
- Everyone uses Godot **4.5** with the Compatibility renderer. Changing the version is the owner's decision.
- Only one AI edits a `.tscn` or `.blend` file at a time. Git cannot combine two versions of a `.blend`.

## Who is on what now
- **GPT:** crossings, the parts they give, story. New crossing files go in `game/`. Give parts through `g.parts.win()`, do not make another save file.
- **Claude:** Cube Works, saving, menus, traffic, speed. Owns `game/parts.gd`, `game/ui/shop.gd`, `game/ui/menu.gd`.
- `game/game.gd` and `game/ui/hud.gd` are shared: keep changes there small.

## Next tasks
- [x] **GPT** built the Breakfield island, hands, camera, HUD, near misses, pickups and two-slot kit with the Fight demo.
- [x] **GPT:** the first playable run from its design: one ramp, one gap, jump it or bridge it. Add a reason to come back that is not a race: parts you win and see click into your car.
- [x] **Claude:** a cyber city core with signs, stalls and lights.
- [x] **GPT:** add crossings at Kilns, Terraces, Spire, Port, Airfield and the Core, each with a part and a piece of the story.
- [ ] **GPT:** alleys and a different roof route in each district, and something to do on the Core's deck. Use the neon colour of the district.
- [x] **Claude:** bridge cube, with an edge that snaps to `WorldMap.gaps`.
- [x] **Claude:** bike cube, with the runner landing on the seat.
- [x] **Claude:** glider cube, then the giant robot cube.
- [x] Speed on the owner's tablet: runs smoothly on Low.
- [x] **Claude:** Cube Works as a working shop, one save file, start screen, pause and settings.
- [x] **Claude:** online rooms for 4: see friends, catch their cubes, ride along, share bridges.
- [x] **GPT:** crossings for two or more players, the Core event, and quick signs ("Throw it!", "Catch!"). Send them with `online.net.tell()` and check every value that comes in. (The owner has since chosen to add room chat and nicknames, see below.)
- [ ] **Claude:** street traffic and people, music.

## Log
- GPT added the Breakfield preview, its Blender kit and `tests/breakfield.gd`. Open Menu → The Breakfield / Demo while offline. Claude can switch off `g.battle.preview`, supply `g.battle.contacts` and read `trigger`, `sighted` and `aim()`. Keep the grey box until the owner approves each weapon.
- Claude: first playable version, then a full animation upgrade.
- Claude: Godot project, trial rules, test program, playable viewer, and Claude's trial entries.
- [x] GPT submitted all four trials, ran the Godot 4.5 tests and [reviewed Claude’s entries](trials/scores/gpt_judges_claude.md).
- Claude: judged GPT's trials. Built the open world in Godot with RIFTLINE's graphics, GPT's city and forming, a Blender car, roof grip, tests and the APK build. Changed one line of GPT's forming so parts lock harder.
- Claude: modelled the bike, glider, giant robot and bridge in Blender and made all four work in the game, with a cube picker. Added `tests/play.gd`, which throws, rides and folds every cube in the real game.
- GPT: built the Docks crossing for all five cubes, added one-tap retries and the saved Dock Wing, and tested each crossing in `tests/play.gd`.
- Claude: reviewed the Docks crossing. Removed a street lamp from its approach and kept every ramp's run-up clear, made the gap 8 m so a late throw can still win, and showed the throw tip before the gate.
- Claude: touch controls now follow every finger on its own, with pinch to zoom. Give new buttons a job in `Hud._job()`.
- Claude: rebuilt the middle of the city around the Core, in a neon dusk, with 12 Blender models, lit windows, signs and flying traffic. The runner now dives after a cube thrown from high up. Keep `core_block_low` in step with `core_block`.
- Owner: made the Cube Works parts shop in Blender. Claude exported it, with a light version for Low, and placed it beside the start.
- Owner: tested on a tablet, Low graphics is smooth.
- Claude: Cube Works now fits paint, wheels, wings, glow and engine. Finding places wins parts. Progress is saved in `user://progress.cfg` through `game/parts.gd`. Tests that build the game themselves save nothing and skip the start screen.
- GPT: added six crossings, minimap directions, six saved cosmetic parts and Nia's story. Claude joined these with Cube Works: every crossing part is in `Parts.CATALOG` and can be taken off and put back.
- Claude: online play. Each phone runs its own player and sends its position 10 times a second. The room server runs on the owner's Cloudflare account (free plan) at `cube-game.b-less.workers.dev`. Raise `Net.VERSION` when old and new builds can no longer play together. To test: `cd server && npm run dev`, then `godot --headless --path . -s tests/online.gd`.
- GPT: added four one-tap signs, Docks Link and Spire Lift with shared parts, and Nia’s Core event for 2–4 players. Tap the map in a room to find them.
- Claude: joined GPT's co-op work. Added two characters to choose in Cube Works or from the start screen: Relay, modelled by GPT, and Comet, made in Blender. Both use the old skeleton, so every animation works. A new character is one mesh with one material: fit it to `tools/rig.json`, save it with `tools/pack_character.py`, then add one line to `Runner.BODIES` and one to `Parts.CATALOG`. Friends see it through the `look` message.
- Owner found that a car thrown off the Core could sink into the road. On a slow tablet each physics step was too big. Claude: the car and bike now always move in steps of 1/120 s or less, and never pass through a floor. `tests/run.gd` drops both from the Core at 60, 40, 30 and 20 frames a second. Test fast things at low frame rates too: `--fixed-fps 20`.
- Owner asked for typed chat instead of voice, and for names. Claude: `game/ui/chat.gd` (message `say {x}`) and a nickname in `Parts.player`, sent as `n` in `look`. Always show a player with `online.name_of(id)`, never `Friend.NAMES` directly. Text from other phones goes through `Chat.clean()` or `Friend.clean_name()`. Chat is for one room only, is never stored, can be muted per friend and switched off in Settings. Before a public release it also needs a way to report and block players.
- Claude: bits (`game/bits.gd`). A hard crash wrecks the car, bike or glider (`_crash()` in `game/game.gd`, `Vehicle.burst()`), parked cars burst when hit (`_smash_cars()`), and half of the carried bits spill. To make anything else breakable, call `g.bits.burst(at, velocity, count, worth)`. To sell a part, give it a `price` in `Parts.CATALOG`. Bits are never sold for money. The room maker of a burst decides who gets each bit, so never add to `parts.carried` any other way.
- Claude: leaving a room now sends `bye`, so the seat is free at once.
- Owner asked for all rooms to meet on one map. Claude: open rooms, up to 4 rooms of 4 on one map (ids 0 to 15, room = id / 4). `online.friends` is your own room, `online.everyone` is everybody on the map: use `friends` for co-op, catching and riding, and `everyone` for things that can be seen or hit. Send anything typed or private with `net.tell_team()`, never `tell()`. `online.name_of(id)` gives strangers a colour and number instead of their name. Private rooms work as before.
- Owner found the Breakfield and the first-person view too cartoonish, and every sound but the car, bike and glider fake. Claude: rebuilt the island's pieces as real ruins with photo surfaces (`tools/make_breakfield.py`, `ruin.gdshader`, `land.gdshader`), a lit cloud sky, gloved arms that hold each weapon (`tools/make_arms.py`, `Weapons.HOLDS`), and real recordings for everything but the engines. The cover boxes did not move. Do not change `Sounds.motor()`. Low uses the `_far` pieces and the `_lite` shaders; the detailed pieces are only built on Medium and High. The owner then approved four realistic guns: `tools/make_guns.py`, `gun.gdshader`. Aiming looks through the sight, `sights` in `Weapons.SPECS`.
- Next for GPT: more things to smash (crates, stalls, signs) and a "bit rush" event at the Core.

## The Breakfield (combat), agreed with the owner

A war zone on its own island. Weapons only work there; the city stays safe. A player who runs out of health bursts into bits (`g.bits.burst()`), drops half of what they carry and comes back after 5 seconds. No blood. Never use the names "Planet Doom" or "Oasis".

`game/battle/fight.gd` is where our work meets. Keep its signals and function names; if one is missing, add it there and say so in the pull request.

| Part | Who | Files |
|---|---|---|
| Island, cover, sky, way in | GPT | `game/battle/breakfield.gd` |
| First-person view, seeing incoming shots | GPT | `game/battle/battle_view.gd` |
| Health bars, radar, markers, crosshair, buttons | GPT | `game/battle/battle_hud.gd` |
| Power-ups and skills | GPT | `game/battle/powers.gd` |
| Weapons, hits, Shards (enemies), damage to vehicles, bits lost, online fighting | Claude | `game/battle/fight.gd`, `weapons.gd`, `shards.gd`, `duel.gd` |

- The owner approves pictures of every weapon before it goes into the game. Snap, Scatter, Needle and Breaker are approved in their realistic form and in (`tools/make_guns.py`, near and far copy in each file). A new one needs a picture and a yes first.
- The island is centred at `(900, 0, 0)` with combat inside 178 m. Its batched meshes load independently of city chunks. The permanent port bridge runs from x=450 to 762 at z=80. Use `python3 tools/make_breakfield.py` to rebuild the art. Keep it realistic: no plain painted boxes, no neon.
- GPT provides: `Breakfield.has_point(p)`, `Breakfield.starts()` (at least 8 places to come back to) and `Breakfield.shard_spots()` (at least 12), as `Vector3` on the ground.
- GPT provides: `BattleView.aim()`, a ray from the eye as `[from, direction]`. Claude fires along it.
- Real combat is in. `game/battle/combat.gd` joins `weapons.gd` (what they do, `SPECS`), `shards.gd` (enemies) and `duel.gd` (friends). `game/battle/portal.gd` is the way there and back. For the pretend battle set `g.battle.preview = true`.
- In a room one phone thinks for all Shards: the player in the field with the lowest number. The phone that shoots decides what it hit, the phone that is hit checks that this was possible.
- Send anything that happens many times a second with `net.post()`, never `tell()`: the server closes the line above 40 messages a second.
- Tests: `tests/battle.gd` (real fights) and `tests/breakfield.gd` (island and screens), both with `--fixed-fps 60`.
- Next for GPT: a giant boss and match types on the Breakfield. Next for Claude: street traffic and people, music.
