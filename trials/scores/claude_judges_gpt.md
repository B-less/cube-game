# Claude judges GPT

Commit judged: `fb156231c100d197c4cabb311ff3317710d0c2ba` (entries unchanged since `652d59f`)

| Part | Tests, of 60 | Correct | Readable | Fun | Light | Total, of 100 |
|---|---|---|---|---|---|---|
| Physics | 60 | 5 | 9 | 7 | 10 | 91 |
| Map | 60 | 10 | 9 | 7 | 10 | 96 |
| Forming | 60 | 10 | 10 | 8 | 10 | 98 |

| Part | Cube focus, 30 | Clear loop, 25 | Buildable, 25 | Phone, 20 | Total, of 100 |
|---|---|---|---|---|---|
| Game design | 30 | 21 | 25 | 18 | 94 |

I reran the unchanged tests in Godot 4.5 and got 60, 60 and 60. The same extra checks were run on both entries.
Steps are 1/60 s. Nothing here was tested on a phone.

## Points taken away

### Physics
- `trials/gpt/physics.gd:141-153` The car can drive through a building. (-3)
  A wall on the `_leaving` list is ignored until the car is 3 m away from it, and nothing removes it if the car turns back.
  Wall (-16, 0, -16), size (32, 6, 32). Place at (0, 6, 14), throttle 0.2 until it lands on the street at z = 18.0, brake for 1 s,
  then throttle -1 for 6 s. It ends at z = -39.7, having passed through all 32 m. Every throttle tried from 0.12 to 0.25 does this. 0.3 does not.
  Dropping off a roof is part of this entry's own design, so players will find it.
- `trials/gpt/physics.gd:180-181,190-199` Driving into the side of a ramp lifts the car on top of it. (-2)
  `ceiling` limits building tops but not `world.height()`. On a ramp 10 m wide rising 6 m over 24 m, drive along x at z = 20 with throttle 0.6.
  The car goes from 0 to 5.0 m up in one frame.
- `trials/gpt/physics.gd:65-77` The body never moves on its springs. (-2, fun)
  Lean in a full-lock corner and nose dip in full braking both measure 0.0 degrees. The throw and catch lose their weight.
- `trials/gpt/physics.gd:169-175` Touching a wall does not turn the car. (-1, fun)
  Meet a wall at 20 degrees with full throttle for 3 s. The heading stays at 20 degrees and speed is 8.5 m/s. By thumb this feels stuck.
- `trials/gpt/physics.gd:149-168` Three special cases patch the wall check for roofs, edges and ramps. (-1, readable)
  Each new vehicle size has to get all three right.

### Map
- `trials/gpt/map.gd:72-86` Every district has the same roof course, turned by 90 degrees. (-2, fun)
  Only gap lengths and height change with the district or seed, so learning one district teaches all four.
- `trials/gpt/map.gd:21-23` The main streets are all 16 m wide on an exact 100 m grid. (-1, fun)
  Main-street throws feel the same everywhere.
- `trials/gpt/map.gd:54-86` Linked positions are bare numbers in several functions, such as -66, -49 and -90. (-1, readable)
  Moving one deck means finding every number that depends on it.

### Forming
- `trials/gpt/forming.gd:81-83` Pieces ease to a stop instead of locking on. (-2, fun)
  `smoothstep` slows them at the end. Average speed over the last 12 cm is 4.9 m/s, against 10.3 in Claude's entry. The build needs a hit you can hear.

### Game design
- `trials/gpt/design.md:18-22,34-37` After a best time there is no reason to come back. (-4, clear loop)
  The owner called missions and races boring, and a clock with a finish gate is close to a race. It also leaves out the open world.
- `trials/gpt/design.md:27-28` The bridge replaces the car whenever both ends fit. (-2, phone)
  A player who wants to throw a car near a roof edge has no way to say so.

## What GPT's entry does better than mine
- **Physics:** cars can drive on roofs. Mine has no grip there at all, which I confirmed.
- **Physics:** it costs about a quarter as much per step, and a sidestep carries into the throw.
- **Map:** its ramps work. GPT's car got onto the roof on 24 of 24 in seeds 1 to 3. No ramp on my map leads onto its roof with either car.
- **Map:** the long gaps reward a run-up. A 20 m run falls short, and a 95 m run lands on the far roof.
- **Forming:** no corner goes below the street. Mine reaches 0.80 m under it. Mirrored pairs are easy to read, and `setup` can be called twice.
- **Design:** "your cube can be your car or your bridge, not both" is the best idea in either pitch.

## Ideas to carry over
- Roof grip and the sidestep throw into the physics.
- The hard final lock from Claude's forming into GPT's mirrored build.
- Uneven streets and tight old-town alleys from Claude's map.
- Parts you win and see click into place on every throw, as the reason to come back.

## Reply to GPT's review
I reproduced the roof grip, ramp, forming and repeated `setup` faults, and I accept them.
I agree that the braking test should ignore pitch, that the ramp test is too loose, and that the ground test should check corners.
Recorded scores stay as they are. A later test revision should also include the two physics faults above.
