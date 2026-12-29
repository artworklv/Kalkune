import { expect, test } from 'bun:test';
import { creditsOf } from '../../tools/credits.mjs';

test('each author of the licence files is there', () => {
  const all = creditsOf({
    'LICENSE_car.txt': 'Moskvich model: based on "AZLH-2140" by zhe_kan (https://sketchfab.com/a), CC BY 4.0. Changes: split into parts.',
    'LICENSE_weapons.txt': 'These models have CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).\n\nMP5: "MP5 | PBR | High Poly" by Stein Games\n  https://sketchfab.com/b\nArms (hands of Ch08): "AK74U | FREE." by\n  Alexander_Ovelar, https://sketchfab.com/c\n  (fitted)\nTT clips: the clips above, moved',
    'sfx/LICENSE.txt': 'All sounds are cut.\n\na.ogg   CC0 1.0       Ben, "Shot, far.wav", https://freesound.org/s/1/\nlong_name.oggCC BY-NC 3.0  ermine, "061101_7-30.wav", https://freesound.org/s/2/\nb.ogg CC BY-NC 3.0  ermine, "061101_7-30.wav", https://freesound.org/s/2/\nc.ogg CC0 1.0 Kenney, https://kenney.nl/x (click.ogg)',
    'new/LICENSE_tank.txt': 'A tank in a form that nobody knows, by Somebody.',
  });
  expect(all.works.map((w) => [w.what, w.title, w.by, w.url, w.licence])).toEqual([
    ['Moskvich model', 'AZLH-2140', 'zhe_kan', 'https://sketchfab.com/a', 'CC BY 4.0'],
    ['MP5', 'MP5 | PBR | High Poly', 'Stein Games', 'https://sketchfab.com/b', 'CC BY 4.0'],
    ['Arms (hands of Ch08)', 'AK74U | FREE.', 'Alexander_Ovelar', 'https://sketchfab.com/c', 'CC BY 4.0'],
  ]);
  expect(all.sounds).toEqual([{ title: '061101_7-30.wav', by: 'ermine', url: 'https://freesound.org/s/2/', licence: 'CC BY-NC 3.0' }]);
  expect(all.thanks).toEqual(['Ben', 'Kenney']);
  expect(all.notes.join('\n')).toContain('by Somebody');      // no form: the text itself shows
  expect(all.notes.join('\n')).toContain('TT clips: the clips above, moved');
});
