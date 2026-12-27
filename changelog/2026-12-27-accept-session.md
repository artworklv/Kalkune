# Acceptance of the play, part 4: a long game of two, the clock, sounds, fences, corners

Date: 2026-12-27. Pull request: [#24](https://github.com/edgarMeinart/Kalkune/pull/24)

## How it was played

Web build in Chromium without a window, 1280 × 720, a private local server of protocol 17 (ef0a6fe). Keys, clicks and the mouse are real input events; commands of the page bring the player and his car over long ways and turn his view. More money at the start, short waits, weak zombies (× 0.1), the missing entry `reactions.folk`. Commit 0129345 (the clock is repaired).

## Two pages for 21 minutes, then a late join

`SuperEdgar` and `Boris` were in one game for 21 minutes without a reload; then Boris left and `Cilla` joined. Played: the hour and the weather from the page of the menu, a siege of two waves, two rockets, two charges, a grenade, a tree, a sign, a car together, the dealer, the map, 30 rounds on foot with shots, 3 km of new tiles and back by commands, "Restore the map" by its button.

| What both pages have | Minute 6 | Minute 21 | Late join against A | After "Restore the map" |
| --- | --- | --- | --- | --- |
| Holes, craters | 3, 2 the same | 3, 2 the same | 3, 2 the same | 0, 0 |
| Doors, felled things, trees that lean or lie | the same | 65, 1, 134 the same | 61, 1, 134 the same | the same |
| Broken lamps | 6 the same | 2 the same | 2 are broken on A only | 0 |
| Broken panes | 23 the same | one differs on each page | one is broken on A only | 0 |
| Cars | 0.00 m apart | 0.00 m | 0.00 m | 0.00 m |
| Clock (game seconds apart) | 0 | 7 | 10 | 13 |

While the car drives, it is up to 1.15 m apart on the two pages, because poses show 0.1 s late. A page that joined was 156 to 175 game seconds apart before the repair.

- The two lamps: a C4 charge breaks lamps on each page by itself and the server does not hear of it, in the old game too.
- The pane: the page of the shooter breaks it at once; the server did not take that shot. Which rule refused it was not found. It mends with "Restore the map".

### Memory and frames, minute 5 to 21, two pages (20 samples)

| | Start | End | Slope for each minute |
| --- | --- | --- | --- |
| Video memory of a page | 1.70 GB | 1.79 GB | 1.6 and 1.4 MB |
| JS heap of a page | 186 and 137 MB | 393 and 336 MB | 8.4 and 4.4 MB, without a forced cleaning |
| Nodes | 42,000 | 46,000 | 1 |
| Free memory of the computer | 7.7 GB | 6.2 GB | -81 MB, with all other programs |
| Median frame | 18 ms | 21 ms | between 9 and 28 ms by the place |

The memory of the processes was not recorded in this run (a fault of the script). A second run measured it with one page for 10 minutes: the graphics process stayed at 2.45 to 2.57 GB, the page moved between 1.95 and 2.93 GB, 2.45 GB after one minute and 2.30 GB after ten, then 2.93 GB in the siege after it. **No steady growth in 10 minutes with one page; for 21 minutes this is not proven**: the free memory fell, and the page of A had 3.0 GB at the end against 2.1 GB of the page that came late.

A first try with three pages at once ended at minute 10, with 1.8 GB of free memory left of 16.7 GB.

## Clock

For 60 s on two pages: 12.03 game minutes in 60.2 s (5 s for a minute), at most 0.2 game seconds apart. The hour (16:31) and the rain that Anna chose with the mouse came to Boris, with the line "Anna 16:30" in his list.

## Sounds

18 sounds, one or two of each group, played in the web build. Each one starts and raises the peak of its bus; at rest `World` shows -16.3 dB (wind and birds of the place).

| Sound | Peak of `World`, dB | Sound | Peak of `World`, dB |
| --- | --- | --- | --- |
| nade_blast | 0.3 | shop_buy | -8.8 |
| nade_pin | -5.1 | ak_mag_out | -9.2 |
| kpvt | -5.2 | pistol | -9.6 |
| ear_ring | -5.8 | shot_far | -10.4 |
| armor_hit | -6.1 | c4_blast | -12.0 |
| hatch_open | -6.3 | ak | -12.5 |
| collapse | -7.3 | supp_rifle | -13.1 |
| explosion | -8.2 | btr_start, dry_fire | -13.5 |
| | | shell | -14.0 |

Only `ear_ring` goes to `Clear`, past the dull hearing (-97.5 at rest, -26.5 with it). The nine sounds of the open air go to `Outside` in both games. The mix table is the old one (part 1). **Nobody listened**: these runs have no ears. The peak of `nade_blast` is 0.3 dB over full scale on its bus, -0.5 dB at the output.

## Single proofs

- Fences: a picket panel falls after 16 clicks, a mesh panel after 34 and 36 (with the sights). Their classes stand 240 and 320 of damage. A sign falls on both pages.
- A spectator at door 73 with F: the door stays (0.0), no hint. This was repaired in part 1 and is now seen.
- A corner: free at the edge of house 16, Q and E move the head 0.45 m; with a wall on the side of Q only 0.3 m.
- With the sights the world around them is blurred.
- The map has the marks of the cars, the BTRs, the dealers, the calls and the tasks.
- The loadout page opens from the pause page.
- A rocket beside the rails digs a crater in the road; the rails stay whole.

![The session and the single proofs](img/2026-12-27-accept-session/session.webp)

## Limits

- The rockets at a placeholder house and at a concrete fence flew past them: that both keep their walls is not seen in the web build (`test_territory.gd` proves it for the houses).
- The reload of an empty magazine of six guns (Desert Eagle and five bought ones) is not seen: the command did not change the gun, the pictures show the AK-74M.
- In shadow and at noon the own gun has a bright blue edge at its rear. The shader has the rule of the old game; no picture of the old game was taken beside it.
