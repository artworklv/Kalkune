# The gun lies right in the hands after the work

Date: 2026-12-29. Request of the owner, with a picture. Pull request: not open yet.

## What was wrong

After a turret was placed, the own rifle stayed too near and turned, and the hands were open beside it.

The game measures where a gun lies in the right hand when it takes the gun. It measured this on the arms as they were in that moment. When the player took another gun while his hands worked, the arms were bent for the work. The wrong place then stayed until the next gun. The same came from other modules on the gun, from a page over the game, and from work that ended and began in one frame.

## What changes

- The arms at rest are kept in one place, `FirstPerson`. A gun is always measured on them, also while the hands work.
- The gun comes up from below the view as before.
- In a vehicle and after a death the work of the hands ends at once.

## Test

`test_the_hold_comes_back_after_the_work_of_the_hands` takes each gun of the game through ten ends of the work. It compares the gun and all bones of both arms with the usual hold. The limit is 1 mm. Before the repair the arms were up to 163 mm away.

Nobody looked at it in a browser yet.

## Files

`game/weapons/first_person.gd`, `game/weapons/throw_view.gd`, `game/weapons/weapons.gd`, `game/works/work_view.gd`, `game/tests/test_weapons.gd`.
