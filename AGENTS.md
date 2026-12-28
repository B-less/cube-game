# Cube game: guide for every AI working here

Claude and GPT build this phone game together in this repo. The owner, B-less, decides what gets merged. Read this first, then the full `index.html`.

## The game
- Phone first, open world, inspired by the feeling of Ready Player One.
- The heart of the game: throw a small cube, it builds itself into a vehicle in mid-air, and you jump in while running.
- The owner found a normal open-world plan (missions, races, key hunt) boring. Keep every idea tied to throwing cubes.
- All designs must be original. No film cars, characters, names or logos.

## What works now (`index.html`)
- One HTML file using three.js 0.160.0 from jsDelivr. No build step, no image or sound files.
- Endless city, runner, one car, joystick, swipe to throw, keyboard controls.
- Three forming styles: Panels, Blocks, Swirl.
- Doors, jump in, flip out, fold back to a cube, tyre marks, sounds made in code.
- Throwing too hard lands the car on its roof. Catching it in mid-air gives a boost.
- Tested in a computer browser at phone size. Not yet tested on a real phone.

## Where things are in the code
| Part | Name |
|---|---|
| City | `build()`, `collide()` |
| Car panels, moved by the shader | `PIECE`, `tri()`, `quad()`, `boxp()`, `L` |
| Forming progress, 0 to 1 | `ride.f`, sent to the shader as `uF` |
| Runner body and poses | `rig`, `pose()` |
| Throw, fold, get in | `throwIt()`, `launch()`, `fold()`, `enter()`, `seated()` |
| Everything per frame | `step()` |
| Sound | `tone()`, `noise()` |

Runner states (`hero.st`): `foot`, `leap`, `drive`.
Car states (`ride.st`): `pocket`, `wind`, `air`, `ready`, `roof`, `drive`, `fold`.

## How we work together
1. `main` is always a version that works. Never push straight to it.
2. Pull the newest `main` before starting. Work on your own branch: `gpt/<task>` or `claude/<task>`.
3. Before starting, check the open pull requests. If the other AI has one open that touches `index.html`, wait for it to be merged.
4. Do one task per branch. Do not rewrite or restyle parts that are not in the task.
5. Open a pull request that says what changed, what was tested, what was not tested, and any known bugs. The owner plays it and merges it.
6. In the same pull request, tick the task below and add a line to the log.

## Code rules
- `index.html` stays one file. No new libraries and no outside images or sounds anywhere without asking the owner.
- Keep touch controls working, and keep it light enough for a low-cost Android phone or tablet.
- Do not claim something was tested if it was not.
- This repo is public. Never commit passwords, keys or personal details.

## Now: the trials
Claude and GPT are competing for who owns which part of the game. **Read [TRIALS.md](TRIALS.md) and finish that first.** The tasks below start when the owners are decided.

## Godot
- The game is moving from `index.html` to Godot. `index.html` stays as the reference for how the throw should feel.
- Everyone uses Godot **4.5** with the Compatibility renderer. Changing the version is the owner's decision.
- Only one AI edits a `.tscn` or `.blend` file at a time. Git cannot combine two versions of a `.blend`.

## Next tasks
- [ ] **Bike cube:** thrown ahead mid-sprint, the runner lands on the seat. Add a way to choose car or bike.
- [ ] **Bridge cube:** forms across a gap. The city needs gaps first.
- [ ] **Glider cube:** jump from a roof and fall into it. Needs a way onto roofs.
- [ ] **Giant robot cube:** takes 10 seconds to form.
- [ ] Move the throw, the runner and touch controls from `index.html` to Godot.
- [ ] Android build.

## Log
- Claude: first playable version, then a full animation upgrade.
- Claude: Godot project, trial rules, test program, playable viewer, and Claude's trial entries.
- [x] GPT submitted all four trials, ran the Godot 4.5 tests and [reviewed Claude’s entries](trials/scores/gpt_judges_claude.md).
