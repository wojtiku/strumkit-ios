// Scores timelines against what was actually sounding, and prints them side by side.
//   node score.mjs <corpusDir> label=timeline.json ...  [--cases <regex>]
import fs from "node:fs";
import path from "node:path";

const args = process.argv.slice(2), dir = args.shift();
const filterAt = args.indexOf("--cases");
const filter = filterAt >= 0 ? new RegExp(args.splice(filterAt, 2)[1]) : null;
const manifest = JSON.parse(fs.readFileSync(path.join(dir, "manifest.json")));
const engines = args.map((a) => { const [label, file] = a.split("="); return { label, data: JSON.parse(fs.readFileSync(file)) }; });
const pct = (v, p) => { if (!v.length) return NaN; const s = [...v].sort((a, b) => a - b); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; };
const mean = (v) => v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN;

function score(c, frames) {
  const r = { heard: [], live: [], first: [], error: [], jitter: [], step: [], wrong: 0, invented: 0, lag: [] };
  // On a 20 ms clock, so a tuner that updates less often is not judged on fewer looks.
  const seconds = c.samples / c.rate;
  let j = -1;
  const at = [];
  for (let t = 0; t < seconds; t += 0.02) { while (j + 1 < frames.length && frames[j + 1].t <= t) j++; at.push({ t, f: j >= 0 ? frames[j] : null }); }
  if (!c.notes.length) { r.invented = at.filter((a) => a.f?.midi != null).length * 0.02 / seconds; return r; }
  let wrong = 0, looks = 0;
  for (const n of c.notes) {
    const target = 440 * 2 ** ((n.midi - 69) / 12), truth = (t) => {
      let c0 = 1200 * Math.log2(n.hz / target);
      if (n.ramp) c0 += t < n.ramp.start ? n.ramp.from : t < n.ramp.end ? n.ramp.from + (n.ramp.to - n.ramp.from) * (t - n.ramp.start) / (n.ramp.end - n.ramp.start) : n.ramp.to;
      return c0;
    };
    const span = at.filter((a) => a.t >= n.on + 0.05 && a.t < n.off);
    // Someone reading a tuner looks for the first second and a half or so.
    const window_ = span.filter((a) => a.t < n.on + 2);
    const right = (a) => a.f?.midi === n.midi && Math.abs(a.f.cents - truth(a.t)) < 40;
    const ok = window_.filter(right);
    r.heard.push(ok.length / window_.length);
    r.live.push(span.filter((a) => right(a) && a.f.fresh).length * 0.02);
    const first = span.find((a) => right(a) && a.f.fresh);
    r.first.push(first ? first.t - n.on : Infinity);
    const judged = span.filter((a) => a.t > n.on + 0.35);
    wrong += judged.filter((a) => a.f?.midi != null && !right(a)).length; looks += judged.length;
    if (first) {
      const settled = span.filter((a) => a.t > first.t + 0.3 && right(a) && a.f.fresh);
      const e = settled.map((a) => a.f.cents - truth(a.t));
      if (n.ramp) { const moving = settled.filter((a) => a.t > n.ramp.start + 0.3 && a.t < n.ramp.end); r.lag.push(...moving.map((a) => Math.abs(a.f.cents - truth(a.t)))); }
      else {
        r.error.push(...e.map(Math.abs));
        if (e.length > 5) r.jitter.push(pct(e, 0.95) - pct(e, 0.05));
        for (let i = 1; i < settled.length; i++) if (settled[i].t - settled[i - 1].t < 0.03) r.step.push(Math.abs(settled[i].f.cents - settled[i - 1].f.cents));
      }
    }
  }
  r.wrong = wrong / Math.max(1, looks);
  return r;
}

const groups = [...new Set(manifest.map((c) => c.group))];
const f = (x, d = 0, w = 6) => (Number.isFinite(x) ? x.toFixed(d) : "–").padStart(w);
console.log("shown%  share of the first 2 s with the right string on screen     live s  seconds of fresh measurement");
console.log("first   median ms from pluck to a right reading ('–' = missed)     miss  notes never read");
console.log("wrong%  time showing a wrong string or >40c off, or invented        err/p95/wander  cents, once settled\n        (from 0.35 s after the pluck: until then both may still show the last string)    of readings that were measured and right\n");
console.log("group".padEnd(18) + "tuner".padEnd(11) + " shown%  live s   first   miss  wrong%    err    p95  wander    lag");
for (const g of groups) {
  const cs = manifest.filter((c) => c.group === g && (!filter || filter.test(c.name)));
  if (!cs.length) continue;
  for (const { label, data } of engines) {
    const s = cs.filter((c) => data[c.name]).map((c) => score(c, data[c.name]));
    if (!s.length) continue;
    const all = (k) => s.flatMap((v) => v[k]);
    const first = all("first");
    console.log(g.padEnd(18) + label.padEnd(11) + f(100 * mean(all("heard")), 0) + f(mean(all("live")), 2, 8) + f(1000 * pct(first, 0.5), 0, 8) +
      `${first.filter((x) => x === Infinity).length}/${first.length}`.padStart(7) +
      f(100 * mean(s.map((v) => g === "no note" ? v.invented : v.wrong)), 1, 8) +
      f(mean(all("error")), 1, 7) + f(pct(all("error"), 0.95), 1, 7) + f(mean(all("jitter")), 1, 8) + f(mean(all("lag")), 1, 7));
  }
}
if (filter) for (const { label, data } of engines) for (const c of manifest.filter((c) => filter.test(c.name))) {
  const s = score(c, data[c.name]);
  console.log(label.padEnd(10), c.name.padEnd(30), "shown", f(100 * mean(s.heard)), "live", f(mean(s.live), 2), "first", f(1000 * (s.first[0] ?? NaN)), "wrong", f(100 * s.wrong, 1), "err", f(mean(s.error), 1), "wander", f(mean(s.jitter), 1));
}
