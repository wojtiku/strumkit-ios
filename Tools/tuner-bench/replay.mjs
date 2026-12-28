// Plays a recording from the app (Settings > Audio diagnostics > Keep the last 15 seconds, in a
// development build) to both tuners, and prints what each showed.
//
//   node replay.mjs <file.wav> [ukulele|guitar]      after ./run.sh has been run once
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url)), [file, given] = process.argv.slice(2);
const instrument = given ?? (/guitar/.test(path.basename(file)) ? "guitar" : "ukulele");
const b = fs.readFileSync(file); let o = 12, format, data;
while (o + 8 <= b.length) {
  const id = b.toString("ascii", o, o + 4), n = b.readUInt32LE(o + 4);
  if (id === "fmt ") format = { kind: b.readUInt16LE(o + 8), channels: b.readUInt16LE(o + 10), rate: b.readUInt32LE(o + 12), bits: b.readUInt16LE(o + 22) };
  if (id === "data") data = b.subarray(o + 8, o + 8 + n);
  o += 8 + n + (n & 1);
}
const step = format.channels * format.bits / 8, x = new Float32Array(Math.floor(data.length / step));
for (let i = 0; i < x.length; i++) x[i] = format.bits === 32 ? data.readFloatLE(i * step) : data.readInt16LE(i * step) / 32768;
const dir = path.join(here, ".work/replay"); fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
fs.writeFileSync(path.join(dir, "a.f32"), Buffer.from(x.buffer));
fs.writeFileSync(path.join(dir, "manifest.json"), JSON.stringify([{ name: "a", group: "replay", file: "a.f32", rate: format.rate, samples: x.length, instrument, notes: [] }]));
execFileSync(path.join(here, ".work/strumkit-bench"), [dir, path.join(dir, "app.json")]);
execFileSync("node", [path.join(here, "reference.mjs"), dir, path.join(here, "WebTuna.wasm"), path.join(dir, "web.json")]);
const [web, app] = ["web", "app"].map((n) => JSON.parse(fs.readFileSync(path.join(dir, n + ".json"))).a);
const NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
const at = (frames, t) => { const f = frames.filter((f) => f.t <= t).at(-1); return f?.midi == null ? "-" : `${NAMES[f.midi % 12]}${Math.floor(f.midi / 12) - 1} ${f.cents > 0 ? "+" : ""}${f.cents.toFixed(1)}${f.inTune ? " ok" : ""}${f.held ? " (held)" : ""}`; };
console.log(`${instrument}, ${(x.length / format.rate).toFixed(1)} s at ${format.rate} Hz\n\n     s     dB   web               app`);
for (let t = 0.2; t < x.length / format.rate; t += 0.2) {
  let e = 0; const from = Math.floor((t - 0.2) * format.rate), to = Math.floor(t * format.rate); for (let i = from; i < to; i++) e += x[i] * x[i];
  console.log(`${t.toFixed(1).padStart(6)} ${(10 * Math.log10(e / (to - from) + 1e-12)).toFixed(0).padStart(6)}   ${at(web, t).padEnd(18)}${at(app, t)}`);
}
