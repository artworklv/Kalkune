# The way finder of the zombies does less work for things that did not change

Date: 2026-12-30.

## The fault

While the player moves, the way finder looks at all solid bodies of the loaded town again and again. It looks at the doors near him seven times in a second. In a drive through zombies the look at the bodies took 1.4 ms of each frame at half speed.

The look at the doors calculated the cost of each door again when the zombies worked at one of them. At house 16 this is a list of 885 doors in one frame.

## What changes

- A body that is far away, did not change, and is not in the memory of the worker gets only a short look.
- The game calculates the cost of a door once, while no zombie works at it.

## Checks

Old and new code did the same looks with fixed dice. The bodies had four places in the town, and the doors had two.

- Bodies: 640 steps with up to 13 300 bodies. The same bodies came, left and were near in each step. One look at all of them took 34 to 57 ms before and 16 to 31 ms now. The game divides it into 30 frames.
- Doors: 2400 rounds with doors that turn and doors with damage. The worker got the same news in each round. One look at house 16 took 2.0 ms before and 1.3 ms now.
