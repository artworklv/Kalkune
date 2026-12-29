# Zombies climb on vehicles

Date: 2026-12-29. Issue: [#224](https://github.com/edgarMeinart/Kalkune/issues/224). It needs a server with the message `mount`: with an older one the zombies stay on the ground. The protocol number does not change.

## What changes for the player

- **The car.** Zombies climb on a car that stands: one on the hood, one on the trunk, two on the roof. They beat on it, and each blow costs the car 4 health. At 30 health the engine is dead, and the car does not drive. Fists do not blow it up.
- **The BTR.** Up to six climb on it. They do no damage. One of them hangs on the turret before the sight of the gun, and the gunner sees its body and not his target.
- **Off again.** Brakes, turns and speed throw them off: a car needs a hard turn or more than about 45 km/h, a BTR less. A shot throws one off too. The barrels of the BTR push away who stands beside the turret, and a long turn of the turret slides off who hangs on it.
- They climb only on a vehicle with people in it. At a car three stay on the ground, so the doors stay in danger as before.
- All players see the same zombie at the same place of the vehicle.

![A walker climbs on the hood of a car](img/2026-12-29-on-vehicles/hood.webp)

![A walker crawls over the deck of the BTR and lies down before the sight of the gun](img/2026-12-29-on-vehicles/turret.webp)

![A walker slides off the trunk and falls on his back](img/2026-12-29-on-vehicles/fall.webp)

## How it moves

- There are twelve climbs. On the car they go to the hood, the trunk and the roof. On the BTR they go over the nose, the sides and the rear, and to the turret. One climb takes 2.4 to 4 s.
- Up there it kneels on its hands and beats with both arms or with one fist after the other. While the vehicle is faster than 2 m/s it only holds on.
- A fall goes over the edge of the plate with the vehicle. Then the body flies to the place that the server gives, and it lands on its back.
- A script checks each clip against the real shape of the car and the BTR for the three bodies. A hand that holds a plate is at most 4 cm from it, at uneven places up to 7 cm. For a moment a foot or a knee can go up to 16 cm into the plate.

## Checks

We played it in the web build with two pages and a private server. On both pages a zombie stood at the same place, with a difference of at most 0.03 m. Four zombies broke a car in about 45 s, and then the gas did nothing. The largest view had 86 render pipelines. A Mac keeps 96.

## Known limits

- Only zombies with a normal body climb. The fat ones, the bosses and those who crawl stay on the ground.
- A slow link and a real Mac: `Not measured`.
