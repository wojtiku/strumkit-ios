// Runs the corpus through the *real* web tuner: the live page, in Chrome, with the corpus as
// its microphone. Nothing about the page is re-created. What is recorded is what a visitor
// sees (where the needle is on every animation frame, the note, the wording) and what the
// page's engine was given after the browser had processed the microphone.
//
//   node live.mjs <corpusDir> <ukulele|guitar> <out.json> [--raw]
//
// --raw turns the browser's gain control, noise suppression and echo cancellation off, to
// show what they are worth. Takes as long as the audio lasts. Only guitartuna.com is
// reachable from the browser, so no advertising or analytics is loaded.
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";

const [dir, instrument, outFile, raw] = process.argv.slice(2);
const RATE = 48000, GAP = 1.2;
const CHROME = process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const cases = JSON.parse(fs.readFileSync(path.join(dir, "manifest.json"))).filter((c) => c.instrument === instrument);

function resample(x, from) {
  if (from === RATE) return x;
  const n = Math.floor(x.length * RATE / from), out = new Float32Array(n), cut = Math.min(1, RATE / from), H = 24;
  for (let i = 0; i < n; i++) {
    const p = i * from / RATE, c = Math.floor(p); let s = 0;
    for (let k = c - H + 1; k <= c + H; k++) {
      if (k < 0 || k >= x.length) continue;
      const d = p - k, a = Math.PI * d * cut;
      s += x[k] * (d === 0 ? cut : Math.sin(a) / (Math.PI * d)) * (0.5 + 0.5 * Math.cos(Math.PI * d / H));
    }
    out[i] = s;
  }
  return out;
}

// One long recording: a chirp to line the clocks up by, then every case in turn.
const parts = [], layout = [];
let at = 0;
const add = (x) => { parts.push(x); at += x.length; };
let seed = 1; const hush = (s) => Float32Array.from({ length: Math.round(s * RATE) }, () => ((seed = (seed * 48271) % 2147483647) / 2147483647 - 0.5) * 3e-4);
add(hush(3));
const chirpAt = at;
add(Float32Array.from({ length: RATE / 2 }, (_, i) => 0.3 * Math.sin(2 * Math.PI * (1000 * i / RATE + 1500 * (i / RATE) ** 2))));
add(hush(2));
for (const c of cases) {
  const b = fs.readFileSync(path.join(dir, c.file));
  const x = resample(new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)), c.rate);
  layout.push({ name: c.name, at: at / RATE, seconds: x.length / RATE });
  add(x); add(hush(GAP));
}
const pcm = Buffer.alloc(44 + at * 2);
pcm.write("RIFF", 0); pcm.writeUInt32LE(36 + at * 2, 4); pcm.write("WAVEfmt ", 8); pcm.writeUInt32LE(16, 16);
pcm.writeUInt16LE(1, 20); pcm.writeUInt16LE(1, 22); pcm.writeUInt32LE(RATE, 24); pcm.writeUInt32LE(RATE * 2, 28);
pcm.writeUInt16LE(2, 32); pcm.writeUInt16LE(16, 34); pcm.write("data", 36); pcm.writeUInt32LE(at * 2, 40);
let o = 44; for (const p of parts) for (const v of p) { pcm.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), o); o += 2; }
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "tuner-live-")), wav = path.join(tmp, "mic.wav");
fs.writeFileSync(wav, pcm);

const HOOK = `(() => {
  const L = window.__log = { frames: [], blocks: [], constraints: null };
  if (${raw === "--raw"}) {
    const g = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
    navigator.mediaDevices.getUserMedia = () => g({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
  }
  const g2 = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
  navigator.mediaDevices.getUserMedia = async (c) => { const s = await g2(c); L.settings = s.getAudioTracks()[0].getSettings(); return s; };
  let tuna;
  Object.defineProperty(window, "WebTuna", { configurable: true, get: () => tuna, set(v) {
    tuna = v; let real;
    const wrap = (f) => function (p, n, k, rate) {
      const x = v.data ?? new Float32Array(0); let e = 0; for (const s of x) e += s * s;
      const r = f.apply(this, arguments), j = JSON.parse(r);
      // Audio itself, at 16 bits, so the browser's processing can be measured.
      let peak = ""; if (L.keep) { const q = new Int16Array(x.length); for (let i = 0; i < x.length; i++) q[i] = Math.max(-1, Math.min(1, x[i])) * 32767; peak = btoa(String.fromCharCode(...new Uint8Array(q.buffer))); }
      L.blocks.push([performance.now(), Math.sqrt(e / Math.max(1, x.length)), j.CanHearANote, j.MeasuredPitchMidi, j.TuningErrorCents, j.InTuneRatio, j.CurrentString, rate, peak]);
      return r; };
    if (v.analyseBuffer) v.analyseBuffer = wrap(v.analyseBuffer);
    else Object.defineProperty(v, "analyseBuffer", { configurable: true, get: () => real, set(f) { real = wrap(f); } });
  } });
  L.keep = ${!!process.env.KEEP_AUDIO};
  let last = "";
  const look = () => {
    const note = document.querySelector('[data-testid="tuning-note"]');
    const needle = document.querySelector(".duration-80.will-change-transform");
    if (needle) {
      const m = new DOMMatrix(getComputedStyle(needle).transform), em = parseFloat(getComputedStyle(needle).fontSize);
      const hint = document.querySelector('[data-testid^="tuning-feedback"]')?.textContent ?? "";
      const ok = !!needle.querySelector(".border-success");
      L.frames.push([performance.now(), +m.m41.toFixed(2), note?.textContent ?? "", hint, ok ? 1 : 0, em]);
    }
    requestAnimationFrame(look);
  };
  requestAnimationFrame(look);
})()`;

const chrome = spawn(CHROME, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${tmp}/profile`, "--no-first-run", "--mute-audio",
  "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream", `--use-file-for-fake-audio-capture=${wav}%noloop`,
  "--disable-features=AudioServiceOutOfProcess,AudioServiceSandbox", "--autoplay-policy=no-user-gesture-required", "--window-size=1280,900", "--disable-background-timer-throttling",
  "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE guitartuna.com, EXCLUDE *.guitartuna.com, EXCLUDE 127.0.0.1", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const wsUrl = await new Promise((ok, no) => { let s = ""; chrome.stderr.on("data", (d) => { s += d; const m = s.match(/ws:\/\/\S+/); if (m) ok(m[0]); }); chrome.on("exit", () => no(new Error("Chrome exited: " + s))); });
const ws = new WebSocket(wsUrl); await new Promise((r) => ws.onopen = r);
let id = 0; const waiting = new Map();
ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id) { const w = waiting.get(d.id); waiting.delete(d.id); d.error ? w[1](new Error(JSON.stringify(d.error))) : w[0](d.result); } };
const send = (method, params = {}, sessionId) => new Promise((ok, no) => { waiting.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method, params, sessionId })); });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
try {
  const { targetInfos } = await send("Target.getTargets");
  const { sessionId } = await send("Target.attachToTarget", { targetId: targetInfos.find((t) => t.type === "page").targetId, flatten: true });
  const run = async (expression) => { const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }, sessionId); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails)); return r.result.value; };
  await send("Browser.grantPermissions", { origin: "https://guitartuna.com", permissions: ["audioCapture"] });
  await send("Page.enable", {}, sessionId);
  await send("Page.addScriptToEvaluateOnNewDocument", { source: HOOK }, sessionId);
  await send("Page.navigate", { url: `https://guitartuna.com/online-${instrument}-tuner` }, sessionId);
  for (let i = 0; i < 40 && !(await run("window.__log?.blocks.length ?? 0")); i++) await sleep(500);
  if (!(await run("window.__log.blocks.length"))) {
    await send("Page.captureScreenshot", {}, sessionId).then((r) => fs.writeFileSync(outFile + ".png", Buffer.from(r.data, "base64")));
    throw new Error("The page never started listening; see " + outFile + ".png");
  }
  const log = { frames: [], blocks: [] }, began = Date.now(), total = at / RATE;
  while ((Date.now() - began) / 1000 < total + 3) {
    await sleep(5000);
    const part = await run("(() => { const f = __log.frames.splice(0), b = __log.blocks.splice(0); return { f, b, s: __log.settings }; })()");
    log.frames.push(...part.f); log.blocks.push(...part.b); log.settings = part.s;
  }
  await send("Page.captureScreenshot", {}, sessionId).then((r) => fs.writeFileSync(outFile + ".png", Buffer.from(r.data, "base64")));
  fs.writeFileSync(outFile, JSON.stringify({ instrument, raw: raw === "--raw", layout, chirpAt: chirpAt / RATE, settings: log.settings, blocks: log.blocks, frames: log.frames }));
  console.log(`${log.frames.length} frames, ${log.blocks.length} blocks`, JSON.stringify(log.settings));
} finally { ws.close(); chrome.kill(); await sleep(500); fs.rmSync(tmp, { recursive: true, force: true }); }
