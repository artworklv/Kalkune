#!/usr/bin/env python3
"""Makes game/fire/wood.json, the numbers of the detailed houses with walls of wood (issue #260); the server has a copy in data/.
python3 tools/wood_houses.py <worktree of kalkune-16>   The rule is that of blender/build_detail.py: the spec of the house, else its style."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(sys.argv[1])
WOOD = ('boards_h', 'boards_v', 'log')
STONE = ('wall_brick', 'wall_silicate', 'wall_plaster', 'wall_panel')


def is_wood(house, style):
    spec = SRC / f'data/detail/spec/{house}.json'
    return json.loads(spec.read_text())['wall']['mat'] in WOOD if spec.exists() else style not in STONE


buildings = json.loads((SRC / 'data/town/town.json').read_text())['buildings']
detailed = sorted(int(i) for i in json.loads((ROOT / 'models/detail.json').read_text())['houses'])
out = [i for i in detailed if is_wood(i, buildings[i]['style'])]
(ROOT / 'game/fire/wood.json').write_text(json.dumps(out, separators=(',', ':')) + '\n')
print(f'{len(out)} of {len(detailed)} detailed houses are of wood')
