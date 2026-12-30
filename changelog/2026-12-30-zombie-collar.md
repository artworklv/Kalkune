# A clear shot at the face of a heavy zombie

While checking the cuts for [#274](https://github.com/edgarMeinart/Kalkune/issues/274), I could not get a head hit on the Glutton, even in the current game. Its chest capsule ended at the neck. The round cap was large enough to hide the whole head. The Brute and both wide walkers had much the same problem.

In `game/zombies/body.gd`, when the chest radius exceeds the length of the head, the upper end of the hit capsule moves down the spine. The cap reaches one neck radius above the collar. The nearest body part still takes the shot. An arm or a raised shoulder can protect the face. The neck joint, walking clearance, pose files, hit numbers and server are unchanged. This works independently of the models and the local expansion.

## In the web build

On the left is main at 40e6026. On the right is the same shot with this change. A camera ray at standing height hit the chest before and the head after, at 1.5, 2.4 and 9 m, for both bosses. All six lower shots hit the chest both times. These views at 2.4 m use the current models. The local test used the part returned by the shot to simulate the server reply and show the cut.

![Glutton, the same shot before and after the change](img/2026-12-30-zombie-collar/glutton.webp)

![Brute, the same shot before and after the change](img/2026-12-30-zombie-collar/brute.webp)

## Checks

A separate Godot run aimed at the head and the ribs of each of the 17 models. It used the first four quarters of up to ten clips per body, six directions and distances of 1.5, 3.5, 9 and 15 m. The starting height was 1.6 m. All 7,200 shots at the ribs hit a body in each run, including shots intercepted by an arm. The table counts only shots at the head that reached it.

| Target | Current before | Current after | Models from #274 before | Models from #274 after |
|---|---:|---:|---:|---:|
| Glutton | 0/384 | 376/384 | 0/384 | 384/384 |
| Brute | 16/384 | 331/384 | 4/384 | 342/384 |
| Shirt | 63/288 | 288/288 | 94/288 | 288/288 |
| Bare | 54/288 | 288/288 | 80/288 | 288/288 |
| All 17 | 5,315/7,200 | 6,465/7,200 | 5,366/7,200 | 6,490/7,200 |

`game/tests/test_zombies.gd` covers the face, chest, range, loss of a head and a shot at an earlier pose. `tools/check.sh` passed 28,128 assertions in 72 Godot suites, including 5,012 in zombies, 170 web tests and 12 MCP tests with one skipped. `tools/build.sh --debug` passed for both web builds.

On main at `b88c6f9` with this change, the full check passed 28,871 assertions in 76 Godot suites, 198 web tests, 13 MCP tests and 67 Python tests. Both web export modes passed. Repeating the ray test after the update to the Blender poses and again after the web export’s geometry compression produced the same counts for all 17 appearances. [Pull request #296](https://github.com/edgarMeinart/Kalkune/pull/296)
