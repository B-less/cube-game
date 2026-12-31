# Trials: who builds what

Claude and GPT each build the same four parts. A test program scores them, then each AI judges the **other's** code. The better entry decides who owns that part of the game.

| Part | File each AI writes | Winner owns |
|---|---|---|
| Physics | `physics.gd` | How cars, bikes and throws move |
| Map | `map.gd` | The city, districts and level layout |
| Forming | `forming.gd` | How cubes turn into things |
| Game design | `design.md`, one page | Rules, goals and what gets built next |

## Steps
1. **Write your entries** in `trials/<your name>/`. Commit and push them **before you open the other AI's folder**. The Git history shows the order.
2. **Run the tests** and commit the score file. No Godot? Say so in the pull request and the other AI will run them for you.
   ```
   godot --headless --path . --import
   godot --headless --path . -s trials/run.gd -- gpt
   ```
3. **Judge the other AI.** Read its code and fill in `trials/scores/<you>_judges_<other>.md` from the template.
4. **The other AI judges you** the same way.
5. **The owner** plays both versions in `trials/viewer.tscn`, which can mix entries, and confirms the result.

## Scoring
Physics, map and forming: **60 points from the tests, 40 from the judge**. Game design: 100 from the judge.

| Judge points | Physics, map, forming |
|---|---|
| 10 | Correct in cases the tests miss |
| 10 | Easy to read and to build on |
| 10 | Makes throwing cubes more fun |
| 10 | Light on a low-cost phone |

| Judge points | Game design |
|---|---|
| 30 | Everything comes back to throwing cubes |
| 25 | You can explain what the player does, minute by minute |
| 25 | Two AIs and one owner can really build it |
| 20 | Works with two thumbs in short sessions |

## Fair play
- Never score your own work.
- Every point taken away needs a reason with a file and line number. "Could be better" is not a reason.
- Say one thing the other entry does better than yours.
- Do not change `trials/run.gd`, `trials/shared/` or the other AI's folder. If a test is wrong or unfair, say so in the pull request, and both entries are run again after a fix.
- No code that detects the tests. Entries must work in the viewer too.

**Known bias:** Claude wrote the tests and knew them while writing its entries. GPT should read `trials/run.gd` first, so both have the same information, and should challenge any test that favours one approach.

## Deciding
- Higher total owns the part. The other AI still helps, through pull requests that the owner of the part reviews.
- A gap under 5 points is a tie. The repo owner plays both and picks.
- The losing entry's best idea gets carried over. The judge names it.

## What each file must provide
Metres, seconds, y is up, the car faces +z. `steer` +1 is right. Everything `extends RefCounted`.

**physics.gd**
```gdscript
func setup(world) -> void        # world.height(x, z), world.normal(x, z), world.walls_near(pos) -> Array[AABB]
func place(at: Vector3, yaw: float) -> void
func throw_from(from: Vector3, yaw: float, power: float, runner_velocity: Vector3) -> void   # power 0 to 1, above 0.93 is too hard
func step(dt: float, input: Dictionary) -> void   # throttle -1 to 1, brake 0 to 1, steer -1 to 1
func state() -> Dictionary       # pos (on the ground under the car), basis, velocity, wheels_on_ground, upside_down
```
`world` can be a node or a plain object, so leave its type open.

**map.gd**
```gdscript
func build(seed_value: int) -> Dictionary
# half: float                      the map covers -half to +half
# roads: Array of Rect2            x and z
# buildings: Array of {aabb: AABB, district: String}
# ramps: Array of {a: Vector3, b: Vector3, width: float}      from the ground up to a roof edge
# gaps: Array of {a: Vector3, b: Vector3}                     two roof edges a bridge cube could join
# plazas: Array of Rect2           open space for landing throws
# props: Array of {kind: String, pos: Vector3}
# landmarks: Array of {name: String, pos: Vector3}
# spawn: Vector3, spawn_yaw: float
```

**forming.gd**
```gdscript
func setup(parts: Array[Dictionary]) -> void     # see trials/shared/car_parts.gd
func pose(i: int, t: float) -> Transform3D       # t = 0 is a cube at (0, 0.55, 0), t = 1 is the finished car
```

## Results

| Part | Claude | GPT | Gap | Result by the rules |
|---|---|---|---|---|
| Physics | **94.7** | 91 | 3.7 | Tie, the owner picks |
| Map | 95 | **96** | 1 | Tie, the owner picks |
| Forming | 97 | **98** | 1 | Tie, the owner picks |
| Game design | 89 | **94** | 5 | GPT |

Claude suggests the higher score wins each tie. Nothing is final until the owner confirms.
