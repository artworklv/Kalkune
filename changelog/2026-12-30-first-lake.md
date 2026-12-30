# The first lake does not stop the drive

Date: 2026-12-30.

## The fault

On the first drive to a lake the picture stopped for 0.4 s, one time. The water of a lake shows the banks in it and has a shader program of its own. The game made this program only when the first lake came into view. The graphics card worked on it, and all other calls had to wait.

## What changes

The waters of the town (river, lake and running water) are now in the list of materials that the game prepares behind the loading page (`game/territory/territory.gd`).

## Checks

A drive from the lake road to the east, in Chrome on Linux with an NVIDIA card:

| | Before | Now |
| --- | --- | --- |
| Longest frame of the drive | 421 ms | 58 ms |
| Programs that the drive made | 1 | 0 |

A drive to the lake made no program, by day and by night. The loading has one program more to make.
