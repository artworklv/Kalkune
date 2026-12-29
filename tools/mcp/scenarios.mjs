// Named scenarios: each one makes its situation in a test room, plays it with a bot and gives a verdict with facts.
//   pass        the server did what the rules say
//   fail        it did not: `why` says what
//   not_judged  the question needs the physics, the walls or the picture of a page; the facts are what the server alone showed
import { Problem } from './api.mjs';
import { ACTIONS, kindOf } from './bot.mjs';
import { SECTORS, WORLD, dist, flat, height, metres, place, route, sectorOf } from './world.mjs';

const pause = (s) => new Promise((r) => setTimeout(r, s * 1000));
const secs = () => performance.now() / 1000;
const BTR = 1, KPVT = 100, GUNNER = 2;

/** Waits until `test` or for `s` seconds or until the bot lost its link. */
async function wait(b, test, s) {
  for (const end = secs() + s; secs() < end && !b.closed; await pause(0.2)) { const v = test(); if (v) return v; }
  return null;
}
const near = ([x, y, z], dx, dz) => [x + dx, y, z + dz];
/** The bot stands at `p` now, on both sides of the link. */
async function put(c, p) {
  await wait(c.bot, () => c.bot.alive, 10);
  // the answer is a `spawn`, and the bot takes its place from it
  await c.do('teleport', { player: c.bot.id, p });
  await wait(c.bot, () => flat(c.bot.p, p) < 1, 3);
  await pause(0.3);
}
const act = (c, name, a) => ACTIONS[name](c.bot, a, () => c.stopped());
/** Shoots at all that comes until `stop` is true. */
function guard(c, skill) {
  let on = true;
  const done = (async () => { while (on && !c.bot.closed && !c.stopped()) { if (c.bot.alive) await act(c, 'shoot', { skill, seconds: 2, range: 60 }).catch(() => {}); else await pause(0.5); } })();
  return async () => { on = false; c.bot.fire = null; await done; };
}

export const SCENARIOS = {
  capture: {
    about: 'A bot takes a held sector back: guards, holes, flare, counter attack. pass = the sector is free at the end. Needs 5 to 15 minutes.', s: 900,
    async play(c) {
      const b = c.bot, s = sectorOf(c.sector ?? 'sidings'), sp = s.sp.p, stage = () => b.stages.get(s.id), stages = {};
      await c.do('sector', { sector: s.id, state: 'held' });
      await c.do('god', { player: b.id, on: true });
      await put(c, near(s.breach[0].p, 14, 0));
      const t0 = secs(), stop = guard(c, c.skill);
      let was = 0, at = t0, frees = false, busy = t0;
      while (secs() - t0 < c.seconds && !b.closed && !c.stopped()) {
        const n = stage()?.n ?? 0, why = stage()?.why;
        if (n !== was) { if (was) stages[was] = Math.round(secs() - at); was = n; at = secs(); }
        frees = why === 'won' || (b.sectors.get(s.id)?.[1] === 'free' && was > 0);
        if (frees || (why && why !== 'won')) break;
        if (n <= 2) {
          const h = Math.max(0, stage()?.holes?.indexOf(1) ?? 0), hole = s.breach[h].p, close = [...b.zombies.values()].some((z) => !z.asleep && dist(z.p, b.p) < 40);
          if (close) busy = secs();
          // no zombie climbs out within 12 m of a player, and it is no target before: so the bot waits 14 m away until 7 s are calm
          if (n === 2 && secs() - busy > 7) { b.p = [...hole]; b.send({ t: 'dig', sector: s.id, hole: h }); } else if (Math.abs(flat(b.p, hole) - 14) > 1) b.p = near(hole, 14, 0);
        } else {
          if (flat(b.p, sp) > 5) b.p = near(sp, 1.5, 0);
          if (n === 3 && !stage().left) b.send({ t: 'flare', sector: s.id });
          else if (n === 3) b.send({ t: 'ready', sector: s.id });
        }
        await pause(0.4);
      }
      await stop();
      return { verdict: frees ? 'pass' : 'fail', why: frees ? undefined : stage()?.why ?? (b.closed || `not over after ${Math.round(secs() - t0)} s, in stage ${was}`), sector: s.id, s: Math.round(secs() - t0), stage_s: stages, last_stage: stage(), kills: b.stats.kills, bosses: b.log.filter((e) => e.kind === 'boss').map((e) => e.who) };
    },
  },

  assault: {
    about: 'The horde attacks a free sector, and a bot defends its strongpoint. pass = the fight came to its natural end with an answer of the server (won or lost is a fact, not the verdict). 3 to 14 minutes.', s: 900,
    async play(c) {
      const b = c.bot, s = sectorOf(c.sector ?? 'manor');
      await c.do('sector', { sector: s.id, state: 'free' });
      await put(c, near(s.sp.p, 1.5, 0));
      b.ended = null;
      await c.do('assault', { sector: s.id, size: c.size ?? 0, prep: 10 });
      const began = await wait(b, () => b.fights.get(s.id), 20);
      if (!began) return { verdict: 'fail', why: 'no assault began in 20 s', sector: s.id };
      const t0 = secs(), stop = guard(c, c.skill);
      let most = 0;
      await wait(b, () => { most = Math.max(most, b.zombies.size); if (b.alive && flat(b.p, s.sp.p) > 8) b.p = near(s.sp.p, 1.5, 0); return b.ended || c.stopped() || (b.fights.get(s.id)?.st === 'idle' && secs() - t0 > 5); }, c.seconds);
      await stop();
      const e = b.ended, waves = b.log.filter((x) => x.kind === 'fight' && x.st === 'wave').map((x) => x.total);
      return { verdict: e ? 'pass' : 'fail', why: e ? undefined : b.closed || b.fights.get(s.id)?.why || 'no assault_end came', sector: s.id, won: e?.won, end: e?.why, waves, killed: e?.killed, fight_s: e && Math.round(e.time), left: e?.left, damage: e && { turrets: e.dealt[0], players: e.dealt[1], squad: e.dealt[2] }, bot: { kills: b.stats.kills, deaths: b.stats.deaths, shots: b.stats.shots }, most_zombies: most };
    },
  },

  boss_vs_btr: {
    about: 'A boss (kind = brute, siren or glutton) against the 14.5 mm gun of a BTR with a bot as the gunner. It measures time, rounds and damage. pass = the boss dies and the BTR stays whole enough to drive. About 2 minutes.', s: 180,
    async play(c) {
      const b = c.bot, kind = c.kind ?? 'brute';
      await c.do('clear', {});
      let car = [...b.cars.values()].filter((x) => x.kind === BTR && !x.st)[0];
      if (!car) throw new Problem('The room has no BTR that is whole. Make a new room.');
      // away from the yard: near it no Brute touches the vehicle of a new player; and away from the guns of a squad
      const field = place([-172, -154]);
      await c.do('vehicle', { vehicle: car.c, p: field });
      await wait(b, () => flat(b.cars.get(car.c).p, field) < 2, 5);
      car = b.cars.get(car.c);
      await put(c, near(car.p, 3, 0));
      await act(c, 'sit', { vehicle: car.c, seat: GUNNER });
      car = b.cars.get(car.c);
      const hp = car.hp, at = near(car.p, 0, 45);
      await c.do('boss', { kind, p: [at[0], height(at[0], at[2]), at[2]] });
      const boss = await wait(b, () => [...b.zombies.values()].find((z) => kindOf(z.k) === kind), 10);
      if (!boss) return { verdict: 'fail', why: `no ${kind} came in 10 s` };
      const max = boss.max ?? boss.hp, t0 = secs(), first = b.n;
      const shot = await act(c, 'shoot', { target: String(boss.id), weapon: c.weapon ?? KPVT, skill: c.skill, range: 200, seconds: c.seconds });
      const s = secs() - t0, dead = !b.zombies.has(boss.id), left = b.zombies.get(boss.id)?.hp ?? 0, whole = car.st === 0 && b.seat;
      const said = b.log.filter((e) => e.n > first), heaves = said.filter((e) => e.kind === 'heave' && e.st === 'hits').length, broken = said.find((e) => e.kind === 'gun' && e.broken);
      return { verdict: dead && whole ? 'pass' : 'fail', why: dead ? (whole ? undefined : 'the boss died, but the BTR is lost') : whole ? `the boss lives with ${left} hp` : 'the BTR is lost',
        boss: kind, boss_hp: max, boss_left: left, s: Math.round(s), gun: (c.weapon ?? KPVT) === KPVT ? 'KPVT 14.5 mm' : 'PKT 7.62 mm', rounds: shot.shots, hits: shot.hits, damage_per_s: Math.round((max - left) / Math.max(s, 1)), damage_per_hit: shot.hits ? Math.round((max - left) / shot.hits * 10) / 10 : 0,
        btr_hp: [hp, car.hp], blows: heaves, gun_broken_after_s: broken && Math.round(broken.s - b.log.find((e) => e.kind === 'boss')?.s), note: `skill ${c.skill}; the BTR stands still, nobody mends its gun, and the boss walks 45 m to it in a straight line` };
    },
  },

  convoy: {
    about: 'A car with supplies drives to a squad; a bot goes with it. pass = it arrives (done). fail = lost, or it stands still. 3 to 10 minutes.', s: 600,
    async play(c) {
      const b = c.bot, to = sectorOf(c.sector ?? 'manor');
      await c.do('sector', { sector: to.id, state: 'free' });
      await put(c, near(to.sp.p, 3, 3));
      await wait(b, () => [...b.folk.values()].some((f) => f.sec === to.id), 10);
      await c.do('event', { event: 'supply', sector: to.id });
      // a new player gets no message of a local event in his first 5 minutes, so the state comes from the admin API
      const state = async () => (await c.look('events')).convoy, t0 = secs();
      let v = null, last = null, jams = [], over = null;
      while (!v && secs() - t0 < 90 && !c.stopped()) { await pause(1); v = await state(); }
      if (!v) return { verdict: 'fail', why: 'no car with supplies started in 90 s: its cause needs a squad that waits, a free sector with a quiet road, and a player within 300 m of it', to: to.id };
      const first = v, began = secs(), stop = guard(c, c.skill);
      let hp;
      while (secs() - began < c.seconds && !b.closed && !c.stopped()) {
        v = await state();
        if (!v) break;
        const car = b.cars.get(v.vehicle), d = last ? [v.at[0] - last.at[0], v.at[2] - last.at[2]] : [0, 0], l = Math.hypot(...d);
        hp = car?.hp ?? hp;
        // behind the car: it stops before a player
        if (b.alive && l > 0.5) b.p = [v.at[0] - 12 * d[0] / l, v.at[1], v.at[2] - 12 * d[1] / l];
        if (v.jam_since && !last?.jam_since) {
          const other = [...b.cars.values()].filter((x) => x.c !== v.vehicle).map((x) => [flat(x.p, v.at), x]).sort((x, y) => x[0] - y[0])[0];
          jams.push({ at: metres(v.at), after_m: v.metres, nearest_vehicle: other && other[0] < 12 ? { id: other[1].c, kind: other[1].kind === BTR ? 'BTR' : 'car', m: Math.round(other[0] * 10) / 10 } : undefined, zombies_20m: [...b.zombies.values()].filter((z) => flat(z.p, v.at) < 20).length });
        }
        last = v;
        over = v.over ?? over;
        if (over) break;      // it gave up or arrived: the car only drives out of sight
        await pause(1);
      }
      await stop();
      await pause(1);
      const said = (await c.log('is over')).at(-1), end = /is over: (\w+)/.exec(said ?? '')?.[1] ?? (typeof over === 'string' ? over : undefined);
      return { verdict: end === 'done' ? 'pass' : 'fail', why: end === 'done' ? undefined : end ? `it ended with "${end}"${jams.length ? ': it had no free way (see jams)' : ''}` : `on its way after ${Math.round(secs() - began)} s`, from: first.from, to: first.to, s: Math.round(secs() - began), metres: last?.metres, of: first.of, car_hp: hp, jams: jams.slice(0, 5), kills: b.stats.kills };
    },
  },

  road_block: {
    about: 'A pack blocks a road between two sectors; a bot kills it on foot. pass = the block is gone after the last zombie. If a vehicle can drive through it is not judged: that needs the physics of a page. 2 to 4 minutes.', s: 240,
    async play(c) {
      const b = c.bot;
      const [from, to] = [sectorOf(c.from ?? 'home'), sectorOf(c.sector ?? 'manor')];
      for (const s of [from, to]) if (b.sectors.get(s.id)?.[1] !== 'free') await c.do('sector', { sector: s.id, state: 'free' });
      await c.do('event', { event: 'convoy', from: from.id, to: to.id });
      // a page gets the block when its player is within 120 m of it: along the road
      const road = route(from.sp.p, to.sp.p, { vehicle: true }).way;
      let block = null, m = 0, was = from.sp.p;
      for (const p of road) {
        m += flat(was, p);
        was = p;
        if (m < 80 && p !== road.at(-1)) continue;
        m = 0;
        await put(c, p);
        block = await wait(b, () => [...b.blocks.values()].find((x) => x.left > 0), 2.5);
        if (block) break;
      }
      if (!block) return { verdict: 'fail', why: `no roadblock message came on the road from ${from.id} to ${to.id}` };
      await put(c, near(block.p, 35, 0));
      const id = `${block.a}-${block.b}`, pack = await wait(b, () => [...b.zombies.values()].filter((z) => flat(z.p, block.p) < 40).length, 10), t0 = secs(), stop = guard(c, c.skill);
      const gone = await wait(b, () => { if (b.alive && ![...b.zombies.values()].some((z) => dist(z.p, b.p) < 60) && flat(b.p, block.p) > 10) b.p = near(block.p, 8, 0); return b.blocks.get(id)?.left === 0 || c.stopped(); }, c.seconds);
      await stop();
      return { verdict: gone ? 'pass' : 'fail', why: gone ? undefined : 'the block stays', road: [block.a, block.b], at: metres(block.p), pack, s: Math.round(secs() - t0), kills: b.stats.kills, not_judged: 'if a car or a BTR gets through the pack: play it on a page (page_shot shows the place)' };
    },
  },

  corner_shot: {
    about: 'A survivor without a line of sight gets a corner from the page, goes there, leans out and shoots. The bot plays the page and names a free place. not_judged for the picture and the walls; the facts say if the server moved him and if he fired. Up to 6 minutes, because it waits for the first call for help.', s: 60,
    async play(c) {
      const b = c.bot, home = sectorOf('home').sp.p, one = () => [...b.folk.values()].filter((f) => !f.sec && ['stand', 'shoot'].includes(f.st)).sort((x, y) => dist(x.p, b.p) - dist(y.p, b.p))[0];
      await c.do('god', { player: b.id, on: true });
      await put(c, near(home, 3, 3));
      // a clean room has only squads: the first call for help to a new player brings survivors after about 3 minutes
      const stop = guard(c, 'good'), man = await wait(b, one, 270);
      await stop();
      if (!man) return { verdict: 'not_judged', why: 'no survivor without a squad came in 270 s' };
      await put(c, near(man.p, 6, 6));
      const first = b.n, from = [...man.p], fires = () => b.folkShots.get(man.id) ?? 0, shots = fires();
      b.corner = (f) => (f.id === man.id ? [...near(from, 2, 0), 1] : null);
      const foe = near(from, 0, 22);
      try {
        await c.do('spawn', { kind: 'walker', n: 3, p: [foe[0], height(foe[0], foe[2]), foe[2]] });
        await wait(b, () => fires() > shots + 3 && b.log.some((e) => e.n > first && e.kind === 'corner' && e.pose === 'leans out'), c.seconds);
      } finally { b.corner = null; }
      const poses = b.log.filter((e) => e.n > first && e.kind === 'corner' && e.f === man.id);
      const leaned = poses.some((e) => e.pose === 'leans out'), fired = fires() - shots;
      return { verdict: leaned && fired ? 'not_judged' : 'fail', why: leaned && fired ? 'the server part is right; if his body, gun and the bullet are free of the wall needs a page' : `the server part is wrong: leaned out ${leaned}, rounds ${fired}`, person: { id: man.id, name: man.name }, moved_m: Math.round(flat(from, b.folk.get(man.id)?.p ?? from) * 10) / 10, poses: poses.slice(0, 12).map((e) => e.pose), rounds: fired };
    },
  },

  base_cars: {
    about: 'Each free strongpoint has its cars when a player comes near, and a held one has none. The bot visits up to 4 free sectors and 1 held one. pass = all counts are right. 1 minute.', s: 90,
    async play(c) {
      const b = c.bot, st = (id) => b.sectors.get(id)?.[1], frees = SECTORS.filter((s) => st(s.id) === 'free').slice(0, 4), held = SECTORS.find((s) => st(s.id) === 'held' && SECTORS.every((f) => st(f.id) !== 'free' || flat(f.sp.p, s.sp.p) > 420));
      if (!frees.length) return { verdict: 'not_judged', why: 'no sector is free in this room (a room with world=clean has nine)' };
      const visits = [];
      for (const [s, want] of [...frees.map((s) => [s, WORLD.base_cars[s.id]?.length ?? 0]), ...held ? [[held, 0]] : []]) {
        await put(c, s.sp.p);
        const count = () => [...b.cars.values()].filter((x) => x.base && (WORLD.base_cars[s.id] ?? []).some((q) => flat(q, x.p) < 6)).length;
        await (want ? wait(b, () => count() >= want, 8) : pause(4));
        visits.push({ sector: s.id, state: st(s.id), cars: count(), want });
      }
      const bad = visits.filter((v) => v.cars !== v.want);
      return { verdict: bad.length ? 'fail' : 'pass', why: bad.length ? bad.map((v) => `${v.sector}: ${v.cars} of ${v.want}`).join('; ') : undefined, visits };
    },
  },

  vault: {
    about: 'The jump over a fence or a wall. A bot has no collision and the server has no fences, so the verdict is always not_judged; use page_shot or a person at a page. The fact is only that the server takes the poses of such a jump.', s: 15,
    async play(c) {
      const b = c.bot, from = [...b.p], hp = b.hp;
      for (let k = 0; k <= 12; k++) { b.p = [from[0] + 0.25 * k, from[1] + 1.2 * Math.sin(Math.PI * k / 12), from[2]]; await pause(0.07); }
      b.p = [from[0] + 3, from[1], from[2]];
      await pause(0.5);
      return { verdict: 'not_judged', why: 'the jump is physics and picture of the page (game/player/); the server only repeats the poses', link: b.closed ?? 'open', alive: b.alive, hp_lost: hp - b.hp };
    },
  },
};
