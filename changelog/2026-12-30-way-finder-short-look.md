# The way finder of the zombies does less work for things that did not change

Date: 2026-12-30.

## The fault

While the player moves, the way finder looks at all solid bodies of the loaded town again and again. It looks at the doors near him seven times in a second. In a drive through zombies the look at the bodies took 1.4 ms of each frame at half speed.

The look at the doors calculated the cost of each door again when the zombies worked at one of them. At house 16 this is a list of 885 doors in one frame.

## What changes

- The way finder knows on which squares of 32 m each body stands. When the player moves 10 m, it looks only at the bodies on the squares near him.
- A body that is far away again before its turn does not go to the worker.
- The game calculates the cost of a door once, while no zombie works at it.
- A ray that goes past all that a pose of a zombie reaches does not test its parts. The game keeps the reach of each row of the clips.

## Checks

Old and new code did the same looks with fixed dice. The bodies had four places in the town, and the doors had two.

- Bodies: 640 steps with up to 14 700 bodies. After each step the same bodies came and left as with a look at all of them. One look at all took 24 to 34 ms, divided into 30 frames. The new look takes 0.1 to 0.3 ms of a frame.
- Doors: 2400 rounds with doors that turn and doors with damage. The worker got the same news in each round. One look at house 16 took 2.0 ms before and 1.3 ms now.
- Rays: 3000 random rays at 12 bodies in random poses gave the same hits as the test of all parts.

A fixed scene drives the BTR 160 m along the main street, through 30 zombies, in 600 frames of 1/30 s. The page ran at half speed in Chrome on Linux. The work of a frame was 23.3 to 24.8 ms in five runs before. Now it is 23.3 and 22.9 ms in two runs.
