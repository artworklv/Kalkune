// The sound behind the first page: quiet wind, and a shot far away now and then. The sound graph of the game (audio.js) begins only with the
// world, so this one is small and its own. A browser lets a page sound only after a click or a key, and nothing is made or read before that.
import GRAPH from '../../game/audio/graph.json';      // the app has the same sound (game/audio/godot_sound.gd)

const { wind: WIND, shot: SHOT, pause: PAUSE, fade: FADE, shots: SHOTS, rate: RATE, pan: PAN } = GRAPH.menu;      // volume, s

/** `read(file)` gives the bytes of a sound file. */
export function createMenuSound({ read, page = globalThis, Context = globalThis.AudioContext, random = Math.random, later = (f, s) => setTimeout(f, s * 1000), stop = clearTimeout }) {
  let volume = 0, touched = false, ctx = null, out = null, timer = null;
  const between = ([a, b]) => a + (b - a) * random();

  async function begin() {
    if (ctx || !touched || !volume) return;
    const own = ctx = new Context();
    out = new GainNode(own, { gain: 0 });
    out.connect(own.destination);
    out.gain.setTargetAtTime(volume, own.currentTime, FADE);
    const sound = async (name) => own.decodeAudioData(await read(`${name}.ogg`));
    try {
      const wind = new AudioBufferSourceNode(own, { buffer: await sound('wind_loop'), loop: true });
      if (ctx !== own) return;      // the game began meanwhile
      wind.connect(new GainNode(own, { gain: WIND })).connect(out);
      wind.start();
      const shots = await Promise.all(SHOTS.map(sound));
      const next = () => { timer = later(shoot, between(PAUSE)); };
      const shoot = () => {
        if (ctx !== own) return;
        const shot = new AudioBufferSourceNode(own, { buffer: shots[Math.floor(random() * shots.length)], playbackRate: between(RATE) });
        shot.connect(new GainNode(own, { gain: between(SHOT) })).connect(new StereoPannerNode(own, { pan: between(PAN) })).connect(out);
        shot.start();
        next();
      };
      if (ctx === own) next();
    } catch (e) { console.warn(`menu sound: ${e?.message ?? e}`); }      // the page is only silent
  }
  function end() {
    if (!ctx) return;
    const own = ctx;
    ctx = null;
    stop(timer);
    out.gain.cancelScheduledValues(own.currentTime);
    out.gain.setTargetAtTime(0, own.currentTime, FADE / 4);
    later(() => own.close(), FADE);
  }

  for (const what of ['pointerdown', 'keydown']) page.addEventListener?.(what, () => { touched = true; begin(); }, true);
  page.document?.addEventListener?.('visibilitychange', () => { if (ctx) page.document.hidden ? ctx.suspend() : ctx.resume(); });
  return {
    /** 0 = no sound: the game runs, or the player wants none. */
    set(to) {
      volume = to;
      if (!to) end();
      else if (ctx) out.gain.setTargetAtTime(to, ctx.currentTime, 0.1);
      else begin();
    },
    /** Of the tests: is there a sound graph? */
    on: () => ctx !== null,
  };
}
