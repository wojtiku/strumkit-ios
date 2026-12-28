// Scores what is on the *screen*: where the needle is on every frame, in points, for the
// real web page (from live.mjs) and for the app (its engine's output put through the dial's
// geometry and the needle's spring, exactly as the view does).
//
//   node screen.mjs <corpusDir> [--cases <regex>] [--dial app|fine] live.json...
//
// A reading can be five times more accurate and still look worse, if the dial shows every
// cent as fifteen times more movement. This is the measurement that notices.
import fs from "node:fs";
import path from "node:path";

const args = process.argv.slice(2), dir = args.shift();
const take = (n) => { const i = args.indexOf(n); return i < 0 ? null : args.splice(i, 2)[1]; };
const filter = new RegExp(take("--cases") ?? "."), dials = (take("--dial") ?? "app").split(","), appFile = take("--app") ?? path.join(dir, "app.json");
const manifest = JSON.parse(fs.readFileSync(path.join(dir, "manifest.json")));
const app = JSON.parse(fs.readFileSync(appFile));
const FPS = 60, TIP = 187;

// The dial's geometry: degrees for a deviation in cents.
export const DIAL = {
  fine: { angle: (c) => Math.max(-20, Math.min(20, c)) * 3.9 },
  app: { angle: (c) => 78 * Math.asinh(Math.max(-200, Math.min(200, c)) / 40) / Math.asinh(5) },
};

/// The app, on a 60 Hz screen: { cents, x (points along the arc), midi, green, words, opacity }.
function appScreen(c, dial) {
  const frames = app[c.name], n = Math.floor(c.samples / c.rate * FPS), out = [];
  const w = 2 * Math.PI / 0.22; // .spring(duration: 0.22, bounce: 0)
  let j = -1, x = 0, v = 0, shown = false;
  for (let i = 0; i < n; i++) {
    const t = i / FPS;
    while (j + 1 < frames.length && frames[j + 1].t <= t) j++;
    const f = j >= 0 && frames[j].midi != null ? frames[j] : null, target = f ? DIAL[dial].angle(f.cents) : 0;
    for (let k = 0; k < 8; k++) { const h = 1 / FPS / 8, a = w * w * (target - x) - 2 * w * v; v += a * h; x += v * h; }
    const words = !f ? "" : f.held ? "Last reading" : f.inTune ? "In tune" : Math.abs(f.cents) <= 5 ? "Hold it" : f.cents < 0 ? "up" : "down";
    out.push({ t, x: x * Math.PI / 180 * TIP, midi: f?.midi ?? null, green: !!f && !f.held && Math.abs(f.cents) <= 5, tick: !!f?.inTune && !f.held, words, live: !!f && !f.held });
    shown = !!f;
  }
  return out;
}

/// The web page as recorded. The clocks are lined up by the chirp at the start.
function webScreens(log) {
  const NAMES = { C: 0, "C♯": 1, "C#": 1, D: 2, "D#": 3, E: 4, F: 5, "F#": 6, G: 7, "G#": 8, A: 9, "A#": 10, B: 11 };
  const rises = log.blocks.findIndex((b, i) => i > 0 && b[1] > 0.05);
  // The chirp starts inside that 85 ms block; how much of it is loud says where.
  const peak = Math.max(...log.blocks.slice(rises, rises + 4).map((b) => b[1]));
  const zero = log.blocks[rises][0] - 85.33 * (log.blocks[rises][1] / peak) ** 2 - log.chirpAt * 1000;
  // If the machine stalled, audio and screen no longer line up from there on.
  const stall = log.frames.findIndex((f, i) => i > 0 && f[0] - log.frames[i - 1][0] > 500 && f[0] > zero);
  const until = stall < 0 ? Infinity : log.frames[stall - 1][0];
  const result = {}, dropped = [];
  let j = 0;
  for (const p of log.layout) {
    if (zero + (p.at + p.seconds) * 1000 > until) { dropped.push(p.name); continue; }
    const out = [], n = Math.floor(p.seconds * FPS);
    for (let i = 0; i < n; i++) {
      const T = zero + (p.at + i / FPS) * 1000;
      while (j + 1 < log.frames.length && log.frames[j + 1][0] <= T) j++;
      const [, x, note, hint, ok, em] = log.frames[j], m = note.match(/^(\D+)(\d)$/);
      out.push({ t: i / FPS, x, cents: x * 16 / em, midi: m ? NAMES[m[1]] + 12 * (+m[2] + 1) : null, green: !!ok && !!m, tick: !!ok && !!m, words: ok ? "ok" : hint, live: !!m });
    }
    result[p.name] = out;
  }
  if (dropped.length) console.error(`${log.instrument}: the browser stalled; ${dropped.length} cases left out (${dropped.join(", ")})`);
  return result;
}

// The live page's readings in the form score.mjs takes, for accuracy.
const exportTo = take("--export");
const pct = (v, p) => { if (!v.length) return NaN; const s = [...v].sort((a, b) => a - b); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; };
const mean = (v) => { v = v.filter(Number.isFinite); return v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN; };

function score(c, screen) {
  const r = { seen: [], first: [], travel: [], range: [], turns: [], words: [], gaps: [], green: [], settle: [], miss: 0, notes: 0 };
  for (const n of c.notes) {
    const truth = 1200 * Math.log2(n.hz / (440 * 2 ** ((n.midi - 69) / 12)));
    const span = screen.filter((f) => f.t >= n.on && f.t < Math.min(n.off, n.on + 3));
    r.notes++;
    const right = span.filter((f) => f.t > n.on + 0.05 && f.t < n.on + 2);
    r.seen.push(right.filter((f) => f.midi === n.midi).length / right.length);
    const i0 = span.findIndex((f) => f.midi === n.midi);
    if (i0 < 0) { r.miss++; continue; }
    r.first.push(span[i0].t - n.on);
    // Everything the steady-string figures leave out: the note vanishing or changing.
    const after = span.slice(i0); let gaps = 0; for (let i = 1; i < after.length; i++) if (after[i].midi !== after[i - 1].midi) gaps++;
    r.gaps.push(gaps);
    if (n.ramp) continue;
    const steady = span.slice(i0).filter((f) => f.t > span[i0].t + 0.4 && f.midi === n.midi);
    if (steady.length < 30) continue;
    let travel = 0, turns = 0, ref = steady[0].x, way = 0, words = 0;
    for (let i = 1; i < steady.length; i++) {
      travel += Math.abs(steady[i].x - steady[i - 1].x);
      const d = steady[i].x - ref; // a visible change of direction: a point or more back
      if (way === 0 ? Math.abs(d) > 1 : d * way < -1) { if (way) turns++; way = Math.sign(d); ref = steady[i].x; } else if (d * way > 0) ref = steady[i].x;
      if (steady[i].words !== steady[i - 1].words) words++;
    }
    const s = steady.length / FPS, xs = steady.map((f) => f.x);
    r.travel.push(travel / s); r.turns.push(turns / s); r.range.push(pct(xs, 0.98) - pct(xs, 0.02)); r.words.push(words / s);
    if (Math.abs(truth) < 4) { const g = span.find((f) => f.midi === n.midi && f.tick); r.green.push(g ? g.t - n.on : NaN); }
  }
  return r;
}

const engines = [];
for (const file of args) { const log = JSON.parse(fs.readFileSync(file)); engines.push({ label: "site" + (log.raw ? " raw" : ""), instrument: log.instrument, data: webScreens(log) }); }
if (exportTo) fs.writeFileSync(exportTo, JSON.stringify(Object.assign({}, ...engines.map((e) =>
  Object.fromEntries(Object.entries(e.data).map(([k, v]) => [k, v.map((f) => ({ t: f.t, fresh: f.live, midi: f.midi, cents: f.cents, inTune: f.tick }))]))))));
const F = (x, d = 0, w = 7) => (Number.isFinite(x) ? x.toFixed(d) : "–").padStart(w);
console.log("seen%  right note on screen, first 2 s   first  ms to it   miss  never shown   travel  pt/s the needle moves while the string is steady");
console.log("turns  visible reversals per s   range  pt the needle covers   words  changes of wording per s   tick  ms to an in-tune tick, strings within 4 cents\njumps  times per note that the note shown vanished or changed after it first appeared\n");
console.log("group".padEnd(18) + "tuner".padEnd(10) + "  seen%  first   miss travel  turns  range  words   tick  jumps");
for (const g of [...new Set(manifest.map((c) => c.group))]) {
  const cs = manifest.filter((c) => c.group === g && c.notes.length && filter.test(c.name));
  const row = (label, list) => {
    if (!list.length) return;
    const s = list.map(([c, d]) => score(c, d)), all = (k) => s.flatMap((v) => v[k]);
    console.log(g.padEnd(18) + label.padEnd(10) + F(100 * mean(all("seen"))) + F(1000 * pct(all("first"), 0.5)) + `${s.reduce((a, v) => a + v.miss, 0)}/${s.reduce((a, v) => a + v.notes, 0)}`.padStart(7) +
      F(mean(all("travel")), 1) + F(mean(all("turns")), 2) + F(mean(all("range")), 1) + F(mean(all("words")), 2) + F(1000 * mean(all("green"))) + F(mean(all("gaps")), 2));
  };
  for (const label of [...new Set(engines.map((e) => e.label))]) row(label, cs.flatMap((c) => engines.filter((e) => e.label === label && e.data[c.name]).map((e) => [c, e.data[c.name]])));
  const covered = cs.filter((c) => !engines.length || engines.some((e) => e.data[c.name]));
  for (const d of dials) row(d, covered.map((c) => [c, appScreen(c, d)]));
}
