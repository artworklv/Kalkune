# People hold their guns with both hands and lean round corners

Date: 2026-12-29. Pull request: not open yet.

## What changes for the player

- A survivor or another player who aims a rifle or a machine gun has the stock in his shoulder. Before, the gun was before his chin, and the left arm was straight.
- Both hands stay on each gun, also while it fires. Before, the clip of a round took the left hand away, with the PM by 23 cm.
- The left arm is bent, the left shoulder is ahead, and the head goes down to the stock.
- Who stands and aims has his hips over his feet. Before, they were behind him.

![Before (above) and after (below): a survivor with the SVD](img/2026-12-29-people-aim/svd.webp)

- Nobody fires through a wall, a shed or a car any more. A survivor who has something before his gun goes to a corner at most 5 m away. He stands beside it with the barrel down, leans out for a burst and goes back.
- Without a corner he goes to a near place with a free line, or he holds his fire. When the fight is over, he goes back to his place.
- Who kneels behind something low stands up for the shot. A person of a squad leans aside at his post.

![A survivor leans out of the corner of a shed](img/2026-12-29-people-aim/corner.webp)

## How it works

The clips of the guns are those of a camera in the first person. `Actor._shoulder()` runs after them and after the kick of a round. It turns the chest, puts the end of the stock at the shoulder and bends both arms to the gun. A left hand that is too far away goes back along the handguard by at most 10 cm. A reload and a change of the gun use the clips as before.

The server has no houses, so it let the survivors of the calls and the quests shoot by the distance only. Now the page of the nearest player tells it two times a second what each of them has before his gun. This is `FolkLines` and the message `fsee` with an empty sector. The page looks along the line of the barrel, not from the eye, and 7 cm to each side of it. When there is no line, it tries 85 places round him. It needs a new server for this. With an old server the page only ends the light of a round at the wall.

## Checks

- `test_players.gd` checks 13 guns, two bodies, standing and kneeling, and three looks up and down. The stock is at most 9 cm from the shoulder joint, and the left elbow has 70 to 145°. The left hand moves less than 2 cm on the gun in a round.
- The barrel stays below 5° beside the shot in each stance, as before.
- `test_folk_lines.gd`: a shed between them gives no line, and the page offers the nearer corner with the right side, for both sides. The body leans there, and nothing is before the muzzle. A long wall gives nothing. A late round ends at the wall.
- The server has tests too: no round without a line, out of the corner and back, and home after the fight.
- `Not measured`: a play in the browser with a real server.
- We drew the poses without a window and looked at them: the SVD, the AK-74M, the AKS-74U, the MP5 and the PKP.
