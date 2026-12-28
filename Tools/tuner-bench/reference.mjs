// Runs the corpus through the web tuner's own engine, and through a reimplementation of
// what its page does with the result (the one-second hold, nearest-string choice), so
// what is scored is what a visitor sees.
//
//   node reference.mjs <corpusDir> <WebTuna.wasm> <out.json>
import fs from "node:fs";
import path from "node:path";

const [dir, wasm, outFile] = process.argv.slice(2);
const module_ = new WebAssembly.Module(fs.readFileSync(wasm));
const STRINGS = { ukulele: [67, 60, 64, 69], guitar: [40, 45, 50, 55, 59, 64] };

function engine() {
  let mem;
  const a = {};
  for (const l of "aylyjBiecbkdmopzfnCgwhquvxstrA") a[l] = () => 0;
  // The page runs on localhost as far as the module is concerned, which it allows.
  a.f = () => 1;
  a.q = (need) => { const cur = mem.buffer.byteLength; if (need > cur) mem.grow(Math.ceil((need - cur) / 65536)); return 1; };
  const { exports: ex } = new WebAssembly.Instance(module_, { a });
  mem = ex.D; ex.E();
  const analyse = ex.I.get(7);
  return (x, mode, rate) => {
    const p = ex.H(x.length * 4);
    new Float32Array(mem.buffer, p, x.length).set(x);
    const r = analyse(8, p, x.length, mode, rate);
    ex.G(p);
    const n = new Int32Array(mem.buffer)[r >> 2];
    const s = Buffer.from(new Uint8Array(mem.buffer, r + 4, n)).toString();
    ex.G(r);
    return JSON.parse(s);
  };
}

const results = {};
for (const c of JSON.parse(fs.readFileSync(path.join(dir, "manifest.json")))) {
  const b = fs.readFileSync(path.join(dir, c.file));
  const x = new Float32Array(b.buffer, b.byteOffset, b.length / 4);
  const run = engine(), strings = STRINGS[c.instrument], guitar = c.instrument === "guitar";
  const frames = [];
  let holdUntil = 0, shown = null;
  for (let i = 0; i + 4096 <= x.length; i += 4096) {
    const t = (i + 4096) / c.rate, o = run(x.subarray(i, i + 4096), guitar ? -1 : -2, c.rate);
    if (o.CanHearANote) {
      holdUntil = 0;
      let midi, cents = o.TuningErrorCents;
      if (guitar) midi = strings[5 - o.CurrentString];
      else {
        midi = strings.reduce((p, m) => Math.abs(m - o.MeasuredPitchMidi) < Math.abs(p - o.MeasuredPitchMidi) ? m : p);
        cents += 100 * (o.MeasuredPitchMidi - midi);
      }
      shown = midi === undefined ? null : { midi, cents: Math.round(cents), inTune: o.InTuneRatio > 0.9 };
      frames.push({ t, fresh: shown !== null, ...shown });
    } else {
      if (holdUntil === 0) holdUntil = t + 1;
      if (t >= holdUntil) { shown = null; holdUntil = 0; }
      frames.push({ t, fresh: false, ...shown });
    }
  }
  results[c.name] = frames;
}
fs.writeFileSync(outFile, JSON.stringify(results));
