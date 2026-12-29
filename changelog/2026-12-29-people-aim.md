# People hold their guns with both hands

Date: 2026-12-29. Pull request: not open yet.

## What changes for the player

- A survivor or another player who aims a rifle or a machine gun has the stock in his shoulder. Before, the gun was before his chin, and the left arm was straight.
- Both hands stay on each gun, also while it fires. Before, the clip of a round took the left hand away, with the PM by 23 cm.
- The left arm is bent, the left shoulder is ahead, and the head goes down to the stock.
- Who stands and aims has his hips over his feet. Before, they were behind him.

![Before (above) and after (below): a survivor with the SVD](img/2026-12-29-people-aim/svd.webp)

## How it works

The clips of the guns are those of a camera in the first person. `Actor._shoulder()` runs after them and after the kick of a round. It turns the chest, puts the end of the stock at the shoulder and bends both arms to the gun. A left hand that is too far away goes back along the handguard by at most 10 cm. A reload and a change of the gun use the clips as before.

## Checks

- `test_players.gd` checks 13 guns, two bodies, standing and kneeling, and three looks up and down. The stock is at most 9 cm from the shoulder joint, and the left elbow has 70 to 145°. The left hand moves less than 2 cm on the gun in a round.
- The barrel stays below 5° beside the shot in each stance, as before.
- We drew the poses without a window and looked at them: the SVD, the AK-74M, the AKS-74U, the MP5 and the PKP.
