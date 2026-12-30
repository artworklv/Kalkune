# New streets do not stop the drive

Date: 2026-12-30.

## The fault

The first drive into a street of the town stopped the picture for 0.9 to 1.4 s. The houses there have shader programs of their own. These programs were in the list of the rare ones (`data/rare.json`), for which the loading does not wait. The scenes of `tools/rare.mjs` did not go through such a street, so the tool found no use for them. The programs for the picture in the sights of the guns were in the list too.

## What changes

- The list has 19 programs, before it had 47. All programs of the town houses are out of it, and all that give colours. Only programs for the depth and for the shadows are left.
- `tools/rare.mjs` has a fifth part, a drive through eight quarters by day and by night. The tool puts no program with colours into the list any more, and a test holds this rule.
