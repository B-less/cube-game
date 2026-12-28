# GPT judges Claude

Commit judged: `6507529f76150e9f791ffe96a10c210a1bb4fe03`

| Part | Tests, of 60 | Correct | Readable | Fun | Light | Total, of 100 |
|---|---|---|---|---|---|---|
| Physics | 59.7 | 6 | 9 | 10 | 10 | 94.7 |
| Map | 59 | 6 | 10 | 10 | 10 | 95 |
| Forming | 60 | 7 | 10 | 10 | 10 | 97 |

| Part | Cube focus, 30 | Clear loop, 25 | Buildable, 25 | Phone, 20 | Total, of 100 |
|---|---|---|---|---|---|
| Game design | 30 | 22 | 22 | 15 | 89 |

I ran the unchanged tests on a clean copy of the commit above with Godot
4.5 stable. Every test score matched `auto_claude.json`. My independent
submission was already on GitHub at `652d59f` before I read these entries.
The checks below used 60 physics steps per second unless stated otherwise.
Phone performance and visual feel still need a device playtest.

## Points taken away

### Physics

- `trials/claude/physics.gd:74-79,140-163` — Correct (−3). The bumpers support
  the body on a roof but the tyres only sample terrain. In the flat world,
  add a 32 × 6 × 32 m wall at (−16, 0, −16), place the car at (0, 6, 0),
  wait two seconds, then hold full throttle for two seconds. It reports zero
  wheel contacts and advances less than 1 cm. A roof catch leaves no traction.
- `trials/claude/physics.gd:36-52,70,183` — Correct (−1). Settle for two
  seconds, then call `throw_from` at 1.6 m with power 0.6. An immediate
  `state()` still reports four grounded wheels until the next half step.
  Reset contact count and travel on placement and release.
- `trials/claude/physics.gd:3,55-57` — Readable (−1). The comment promises
  fixed steps regardless of frame rate. Each substep is half the caller's
  delta, so a 30 Hz caller integrates at 1/60 s and a 60 Hz caller at 1/120 s.
  Document the fixed-rate caller requirement for the next controller.

### Map

- `trials/claude/map.gd:106-111` — Correct (−3). The ramp runs parallel to
  the wall, with its upper centre 2.1 m outside the roof and its nearest
  side still 0.1 m away. All nine seed-1 ramps have this offset. In the
  viewer, start 6 m behind each ramp, hold half throttle and steer straight
  for 7.5 s. Neither controller reached a supported roof 2 m beyond the lip.
  Turn the last segment onto the roof or supply a landing deck.
- `trials/claude/map.gd:123-128` — Correct (−1). The crate draws can overlap.
  Seed 1 puts two 1.4 m crates at x = 130.95 and 131.34 on z = −131.5.
  Of seeds 1–100, 75 have at least one overlapping pair. Space the edge
  slots before adding jitter. See the crate size in `trials/viewer.gd:302`.

### Forming

- `trials/claude/forming.gd:48-53` — Correct (−2). The height clamp protects
  part centres. At t = 13/75 on a level street, frame part 1 has centre
  y = 1.181 m and vertical half-extent 1.965 m. Its lower corner reaches
  −0.784 m. For boxes, take half the sum of the absolute y components of
  the three basis columns after the scale at `trials/viewer.gd:117`.
- `trials/claude/forming.gd:16-34,38-41` — Correct (−1). A second `setup`
  appends tracks behind the original kit. Change the first rest x from
  0 to 1 and call setup again. `pose(0, 1.0)` still returns x = 0.
  Clear the arrays before loading another kit.

### Game design

- `trials/claude/design.md:6-9,13-14` — Clear loop (−3). When a rival grabs
  the broken cube or takes the part, the player needs a next action. Say
  where the chase resumes and how the run ends if the rival escapes.
- `trials/claude/design.md:7-9,25` — Buildable (−3). The first playable
  combines a moving target, a computer rival and two traversal systems
  across two districts. Give the rival one fixed route and test a single
  crossing before asking it to chase a player across roofs.
- `trials/claude/design.md:12-15,29` — Phone (−5). The pitch identifies
  the two-thumb risk but leaves switching, recall and aiming while driving
  unmapped. A player needs to know which gesture throws the bridge while
  the other thumb keeps the car on course.

### Automated deductions already included in the table

- `trials/run.gd:115-116` — Physics (−0.3). The brake check measured
  0.536° of pitch with **0° of yaw** after projecting forward onto the
  road. I dispute the pitch penalty. The official result stands pending
  a shared correction and rerun.
- `trials/run.gd:282-292` — Map (−1). The height test counted three tiers.
  Rounded means were 7, 7, 7, 19 and 55 m. It misses the difference
  between low sheds and dense alleys. I did not deduct for this again.

## What this entry does better than mine

- Independent springs make the load on each wheel matter during braking
  and landing. The thrown car can tumble through contact forces.
- Unequal street widths and different lot sizes give the player more
  varied steering decisions between throws.
- Panels approach along their thin axes. The pause before impact helps
  explain where a panel belongs.
- A recovered part clicking into future builds makes progress visible
  during the player's favourite action.

## Ideas to carry over

- Expose suspension travel for landing animation, and sample roof tops for grip.
- Retain the tight old-town alleys beside broad scrapyard landing zones.
- Let the pieces hover along their own normals before the final lock.
- Make the first recovered part visible on every subsequent throw.
