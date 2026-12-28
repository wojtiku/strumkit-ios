// Builds the corpus both tuners are run on: raw float32 files plus manifest.json.
//
//   node corpus.mjs <outDir> [seed]
//
// Every case states what is sounding and when, so the scorer never has to ask either
// tuner what the right answer was. Change the seed to get plucks and noise nobody has
// tuned against.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const FIXTURES = path.join(HERE, "../../StrumKitTests/Fixtures");
const out = process.argv[2];
const SEED = Number(process.argv[3] ?? 1);
fs.mkdirSync(out, { recursive: true });

const hz = (m) => 440 * 2 ** ((m - 69) / 12);
const db = (x) => 10 ** (x / 20);
function rng(seed) {
  let s = (seed * 2654435761) >>> 0 || 1;
  return () => { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return s / 2 ** 32; };
}
const gauss = (r) => Math.sqrt(-2 * Math.log(r() + 1e-12)) * Math.cos(2 * Math.PI * r());
const rms = (x, a = 0, b = x.length) => { let e = 0; for (let i = a; i < b; i++) e += x[i] * x[i]; return Math.sqrt(e / Math.max(1, b - a)); };

export function readWav(file) {
  const b = fs.readFileSync(file);
  let off = 12, fmt, data;
  while (off + 8 <= b.length) {
    const id = b.toString("ascii", off, off + 4), n = b.readUInt32LE(off + 4);
    if (id === "fmt ") fmt = { ch: b.readUInt16LE(off + 10), rate: b.readUInt32LE(off + 12), bits: b.readUInt16LE(off + 22) };
    if (id === "data") data = b.subarray(off + 8, off + 8 + n);
    off += 8 + n + (n & 1);
  }
  const frames = Math.floor(data.length / (fmt.ch * fmt.bits / 8));
  const x = new Float32Array(frames);
  for (let i = 0; i < frames; i++) x[i] = data.readInt16LE(i * fmt.ch * 2) / 32768;
  return { x, rate: fmt.rate };
}

/// A plucked string as a microphone a hand's width away hears it: stretched partials,
/// each split into two slightly detuned polarisations with their own decay, a pitch that
/// starts a little sharp, a body that favours some partials, and a pluck transient.
function pluck(r, f0, rate, seconds, { tau = 1.4, B = 1e-4, weakFundamental = 1, glide = null } = {}) {
  const n = Math.round(rate * seconds), x = new Float32Array(n);
  const sharp = 2 + 3 * r();
  const pos = 0.18 + 0.2 * r();
  for (let k = 1; k <= 14; k++) {
    const ratio = k * Math.sqrt(1 + B * k * k) / Math.sqrt(1 + B);
    if (f0 * ratio > rate * 0.45) break;
    let a = Math.abs(Math.sin(Math.PI * k * pos)) / k * 10 ** ((r() - 0.5) * 0.5);
    if (k === 1) a *= weakFundamental;
    const tk = tau / (1 + 0.35 * (k - 1));
    const beat = (r() - 0.5) * 0.5, split = 0.15 + 0.2 * r();
    let p1 = 2 * Math.PI * r(), p2 = 2 * Math.PI * r();
    for (let i = 0; i < n; i++) {
      const t = i / rate;
      const cents = sharp * Math.exp(-t / 0.12) + (glide ? glide(t) : 0);
      const w = 2 * Math.PI * f0 * ratio * 2 ** (cents / 1200) / rate;
      p1 += w; p2 += w + 2 * Math.PI * beat / rate;
      x[i] += a * Math.min(1, t / 0.003) * ((1 - split) * Math.exp(-t / tk) * Math.sin(p1) + split * Math.exp(-t / (tk * 1.8)) * Math.sin(p2));
    }
  }
  for (let i = 0; i < Math.min(n, rate * 0.03); i++) x[i] += 0.3 * gauss(r) * Math.exp(-i / (rate * 0.005));
  return x;
}

/// Room noise: pink from the mic and the room, a little mains hum, and handling rumble.
function room(r, n, rate, { hum = 0.3 } = {}) {
  const x = new Float32Array(n);
  let b0 = 0, b1 = 0, b2 = 0, lf = 0;
  const p = [r(), r(), r(), r()].map((v) => v * 2 * Math.PI), mains = 50;
  for (let i = 0; i < n; i++) {
    const w = gauss(r);
    b0 = 0.99765 * b0 + w * 0.0990460; b1 = 0.96300 * b1 + w * 0.2965164; b2 = 0.57000 * b2 + w * 1.0526913;
    lf = 0.999 * lf + 0.03 * gauss(r);
    let h = 0;
    for (let k = 1; k <= 4; k++) h += Math.sin(2 * Math.PI * mains * k * i / rate + p[k - 1]) / k;
    x[i] = (b0 + b1 + b2 + w * 0.1848) * 0.4 + lf * 0.5 + hum * h * 0.5;
  }
  const g = 1 / rms(x);
  for (let i = 0; i < n; i++) x[i] *= g;
  return x;
}

const cases = [];
function emit(name, group, x, rate, meta) {
  const file = name.replace(/[^\w.+-]/g, "_") + ".f32";
  fs.writeFileSync(path.join(out, file), Buffer.from(x.buffer, x.byteOffset, x.byteLength));
  cases.push({ name, group, file, rate, samples: x.length, ...meta });
}

/// Lays notes onto noise. `snr` is the note's RMS over its first 0.8 s against the noise.
function scene(r, rate, seconds, notes, { snr, noiseRms = db(-62), hum } ) {
  const n = Math.round(rate * seconds);
  const x = room(r, n, rate, { hum });
  for (let i = 0; i < n; i++) x[i] *= noiseRms;
  for (const note of notes) {
    const at = Math.round(note.on * rate);
    const g = noiseRms * db(snr) / rms(note.x, 0, Math.min(note.x.length, Math.round(0.8 * rate)));
    for (let i = 0; i < note.x.length && at + i < n; i++) x[at + i] += g * note.x[i];
  }
  return x;
}

const UKE = [67, 60, 64, 69], GTR = [40, 45, 50, 55, 59, 64];

// 1. The recorded plucks, as they are.
const recorded = { quiet_a: 69, quiet_c: 60, quiet_e: 64, quiet_g: 67, uke_a: 69, uke_c: 60, uke_e: 64, uke_g: 67 };
/// The recording's own pitch, off a long window of its fundamental: no tuner involved.
function longPitch(x, rate, f, from, dur = 0.7) {
  const a = Math.round(from * rate), n = Math.min(Math.round(dur * rate), x.length - a);
  const power = (q) => { let re = 0, im = 0; for (let i = 0; i < n; i++) { const w = (0.5 - 0.5 * Math.cos(2 * Math.PI * i / n)) * x[a + i], p = 2 * Math.PI * q * i / rate; re += w * Math.cos(p); im += w * Math.sin(p); } return re * re + im * im; };
  let best = f, bp = 0;
  for (let c = -60; c <= 60; c += 2) { const q = f * 2 ** (c / 1200), p = power(q); if (p > bp) { bp = p; best = q; } }
  for (let step = 1; step > 0.05; step /= 2) for (const s of [-step, step]) { const q = best * 2 ** (s / 1200), p = power(q); if (p > bp) { bp = p; best = q; } }
  return best;
}
const onsetOf = (x, rate) => { const w = Math.round(rate * 0.01); let peak = 0; const e = []; for (let i = 0; i + w <= x.length; i += w) { const v = rms(x, i, i + w); e.push(v); peak = Math.max(peak, v); } return e.findIndex((v) => v > peak * 0.35) * 0.01; };
const real = {};
for (const [name, midi] of Object.entries(recorded)) {
  const { x, rate } = readWav(path.join(FIXTURES, name + ".wav"));
  const on = onsetOf(x, rate), f = longPitch(x, rate, hz(midi), on + 0.15);
  real[name] = { x, rate, on, f, midi };
  emit(name, "recorded", x, rate, { instrument: "ukulele", notes: [{ midi, hz: f, on, off: x.length / rate }] });
}
// 2. The same plucks further from the mic: the recording, buried in more room.
for (const [name, { x, rate, on, f, midi }] of Object.entries(real)) for (const snr of [10, 0, -6, -12]) {
  const r = rng(SEED * 1000 + midi * 7 + snr + 50);
  const note = { x: x.slice(Math.round(on * rate)), on: 1.0 };
  const seconds = 1.0 + note.x.length / rate;
  emit(`${name}@${snr}dB`, `recorded ${snr} dB`, scene(r, rate, seconds, [note], { snr, hum: 0.3 }), rate,
    { instrument: "ukulele", notes: [{ midi, hz: f, on: 1.0, off: seconds }] });
}
// 3. Modelled plucks on both instruments, detuned at random, across levels.
for (const [instrument, strings] of [["ukulele", UKE], ["guitar", GTR]]) for (const snr of [20, 6, 0, -6, -12]) for (const midi of strings) for (let v = 0; v < 2; v++) {
  const r = rng(SEED * 7919 + midi * 131 + (snr + 40) * 17 + v), rate = 48000;
  const cents = (r() - 0.5) * 60, f = hz(midi) * 2 ** (cents / 1200);
  const tau = instrument === "guitar" ? 1.6 + r() : 0.6 + 0.6 * r();
  const x = pluck(r, f, rate, 3, { tau, B: instrument === "guitar" ? 8e-5 : 3e-5, weakFundamental: v ? 0.25 : 1 });
  emit(`${instrument}-${midi}-${v}@${snr}dB`, `${instrument} ${snr} dB`, scene(r, rate, 4, [{ x, on: 1.0 }], { snr }), rate,
    { instrument, notes: [{ midi, hz: f, on: 1.0, off: 4.0 }] });
}
// 4. A peg being turned while the string rings: -40 cents to 0 over 1.2 s.
for (const [instrument, strings] of [["ukulele", UKE], ["guitar", GTR]]) for (const midi of strings) {
  const r = rng(SEED * 31 + midi), rate = 48000;
  const ramp = { from: -40, to: 0, start: 1.0, end: 2.2 };
  const glide = (t) => t < 1.0 ? -40 : t < 2.2 ? -40 + 40 * (t - 1.0) / 1.2 : 0;
  const x = pluck(r, hz(midi), rate, 4, { tau: 2.2, B: 4e-5, glide });
  emit(`peg-${instrument}-${midi}`, "peg turn", scene(r, rate, 4.5, [{ x, on: 0.5 }], { snr: 18 }), rate,
    { instrument, notes: [{ midi, hz: hz(midi), on: 0.5, off: 4.5, ramp: { from: -40, to: 0, start: 1.5, end: 2.7 } }] });
}
// 5. One string after another, each while the last still rings.
for (const [instrument, strings] of [["ukulele", UKE], ["guitar", GTR]]) for (const snr of [20, 3]) {
  const r = rng(SEED * 97 + snr + strings.length), rate = 48000;
  const notes = strings.map((midi, i) => ({ midi, hz: hz(midi) * 2 ** ((r() - 0.5) * 30 / 1200), on: 0.5 + i * 1.5, off: 2.0 + i * 1.5 }));
  const parts = notes.map((nt) => ({ on: nt.on, x: pluck(r, nt.hz, rate, 3, { tau: instrument === "guitar" ? 1.5 : 0.8 }) }));
  emit(`strings-${instrument}@${snr}dB`, "string to string", scene(r, rate, 0.5 + strings.length * 1.5, parts, { snr }), rate, { instrument, notes });
}
// 6. Nothing sounding: any note named here is invented.
for (const instrument of ["ukulele", "guitar"]) for (const [label, hum] of [["room", 0.3], ["hum", 1.5], ["hiss", 0]]) for (let v = 0; v < 2; v++) {
  const r = rng(SEED * 53 + v * 11 + hum * 100), rate = 48000;
  emit(`silence-${label}-${instrument}-${v}`, "no note", scene(r, rate, 10, [], { snr: 0, hum }), rate, { instrument, notes: [] });
}
fs.writeFileSync(path.join(out, "manifest.json"), JSON.stringify(cases));
console.log(`${cases.length} cases, seed ${SEED}`);
