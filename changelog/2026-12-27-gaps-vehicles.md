# Vehicles: smoke, dents, panes and rounds as in the three.js game

Date: 2026-12-27. Pull request: [66](https://github.com/edgarMeinart/Kalkune/pull/66)

## What changes for the player

- A burnt vehicle smokes until it comes back at its home, also for a player who joins later. A vehicle that is almost broken smokes without gaps, also when it is parked.
- A crash bends the dashboard together with the body. The steering wheel keeps its shape.
- The option for the aim (press one time, or hold) operates in the BTR too.
- A passenger shoots through the panes of his own car, and they break. In the view from behind the car, the shot starts at the seat.
- Each round of the BTR has a streak. Before, only each third round was visible.
- The rounds of the BTR have their sounds and sparks on glass, on water and on armour. A heavy round that stops in a fence or in a post damages it.
- A bullet mark on the BTR lies on its plates and not in the air before them.
- The first bullet makes a larger crack in the windshield than the next ones.
- The view turns with the mouse while the player flies out of a car.
- The driver of a car can reload.
- While the eye goes into a vehicle or comes out of it, the gun is not in the picture and does not fire.
- When a person, a dealer or a charge is in reach, the use key operates on it first, and then on the vehicle beside it.
- The marks of wheels go when a crater cuts the ground, and when the map is restored.

## Causes

- The smoke of a wreck had a limit of 60 s from the moment of the explosion. A page that joins later does not get that moment.
- The dashboard has its own material, and the dents did not go to it.
- The seats read the aim button without the option.
- The search for the first hit skipped the car of the shooter.
- `guns.gd` drew only the tracers, and its own ray did not know the water, the panes and the things of the streets.
- The marks used the simple shape of the physics, which is up to 0.4 m larger than the plates.

## How it works

- `game/vehicles/vehicle.gd`: `smokes()` is the rule of `vehicles.js`: less than 40 % of the health, and a wreck has 0.
- `game/vehicles/dash.gd`: the face of a car with dents gets its own two materials. All other cars share theirs.
- `game/vehicles/guns.gd` uses `ShotTrace` of the hand guns, and `Shots.streak` for the lines. It takes the numbers of the guns from `welcome.vguns`.
- `game/vehicles/vehicle_models.gd`: `btr_skins` are the plates of the hull, the turret, the guns, the doors and the hatches.

## Checks

- `test_vehicles.gd`, 192 checks. The new ones: the smoke of a wreck that a page gets at `welcome`, and of a parked car.
- The same file: the panes of the own car, the look in the flight, the aim option, one streak for each round.
- The same file: the splash on the surface of the water, the ring and the sparks on armour, the marks on the plates of the BTR.
- The web build on a Mac (Chrome, Metal) in the yard of house 16. The console has no script error.

## Pictures

Left: main. Right: this change.

A wreck, 6 s after the page got it:

![](img/2026-12-27-gaps-vehicles/wreck.webp)

The dashboard after a deep dent in the front:

![](img/2026-12-27-gaps-vehicles/dash.webp)

A passenger fires 5 rounds through the windshield, and one through the window of his door:

![](img/2026-12-27-gaps-vehicles/pane.webp)

Six rounds of the PKT, at 1 % of the speed of the time. The third and the sixth are tracers. Main draws only these two:

![](img/2026-12-27-gaps-vehicles/rounds.webp)

## Known limits

- A dent reaches the dashboard only when it is deep enough, as in the three.js game: about 1.4 m behind the point of the contact.
