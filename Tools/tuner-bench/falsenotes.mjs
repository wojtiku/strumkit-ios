// Sounds that are not a string: how often does each tuner put a note on the screen?
//
//   node falsenotes.mjs make <dir> [seed]          writes the audio (speech needs macOS `say`)
//   node falsenotes.mjs score <dir> label=out.json ...
//
// Run both tuners on <dir> in between, as falsenotes.sh does.
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const [command, dir, ...rest] = process.argv.slice(2);
const RATE = 48000;

function make(seed) {
  let s = (seed * 2654435761) >>> 0 || 1;
  const u = () => { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return s / 2 ** 32; };
  const g = () => Math.sqrt(-2 * Math.log(u() + 1e-12)) * Math.cos(2 * Math.PI * u());
  const room = (x, level) => {
    let a = 0, b = 0, c = 0;
    for (let i = 0; i < x.length; i++) {
      const w = g(); a = 0.99765 * a + w * 0.099046; b = 0.963 * b + w * 0.2965164; c = 0.57 * c + w * 1.0526913;
      x[i] += (a + b + c + w * 0.1848) * level;
    }
    return x;
  };
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const cases = [];
  const emit = (name, group, x) => {
    fs.writeFileSync(path.join(dir, name + ".f32"), Buffer.from(x.buffer, x.byteOffset, x.byteLength));
    for (const instrument of ["ukulele", "guitar"]) cases.push({ name: `${name}-${instrument}`, group, file: name + ".f32", rate: RATE, samples: x.length, instrument, notes: [] });
  };

  // Things that are struck. Each is a few modes: frequency, decay in seconds, strength.
  const struck = {
    knock: () => [[80 + u() * 500, 0.01 + u() * 0.04, 1]],
    "resonant knock": () => [[150 + u() * 400, 0.05 + u() * 0.15, 1]],
    box: () => { const f = 90 + u() * 200; return [[f, 0.03 + u() * 0.08, 1], [f * (1.6 + u() * 0.3), 0.03 + u() * 0.06, 0.7], [f * (2.3 + u() * 0.5), 0.02 + u() * 0.05, 0.5]]; },
    glass: () => { const f = 250 + u() * 300; return [[f, 0.2 + u() * 0.4, 1], [f * 2.32, 0.2 + u() * 0.2, 0.6], [f * 4.25, 0.1 + u() * 0.2, 0.4]]; },
  };
  for (const [kind, modes] of Object.entries(struck)) for (let v = 0; v < 2; v++) {
    const x = room(new Float32Array(RATE * 120), 0.00025);
    for (let e = 0; e < 90; e++) {
      const at = Math.floor(u() * (x.length - RATE)), amp = 0.01 * 10 ** (u() * 1.3 - 0.7);
      for (const [f, tau, a] of modes()) { const p = 6.28 * u(); for (let i = 0; i < RATE; i++) x[at + i] += amp * a * Math.sin(2 * Math.PI * f * i / RATE + p) * Math.exp(-i / RATE / tau); }
      for (let i = 0; i < 300; i++) x[at + i] += amp * 0.5 * g() * Math.exp(-i / 50);
    }
    emit(`${kind.replace(" ", "-")}-${v}`, kind, x);
  }
  // Hums that start after listening began.
  for (let v = 0; v < 2; v++) {
    const x = room(new Float32Array(RATE * 120), 0.00025);
    for (let e = 0; e < 12; e++) { const f = 90 + u() * 350, at = Math.floor((e * 10 + 3) * RATE); for (let i = 0; i < 5 * RATE; i++) x[at + i] += 0.002 * Math.min(1, i / RATE / 0.5, (5 - i / RATE) / 0.5) * Math.sin(2 * Math.PI * f * i / RATE); }
    emit(`hum-${v}`, "late hum", x);
  }
  emit("room", "room", room(new Float32Array(RATE * 240), 0.0005));

  // Voices, each saying something else in its own language.
  const TEXT = {
    en: "So I tuned the ukulele this morning, and then we walked home along the river. Hmm, really? Oh no, I don't think so. One, two, three, four. Well, maybe we could sing something tonight!",
    pl: "Dzisiaj rano nastroiłem ukulele, a potem wróciliśmy do domu wzdłuż rzeki. Naprawdę? Nie, nie wydaje mi się. Raz, dwa, trzy, cztery. No dobrze, może zagramy coś wieczorem!",
    de: "Heute morgen habe ich die Ukulele gestimmt, und dann sind wir am Fluss entlang nach Hause gegangen. Wirklich? Nein, das glaube ich nicht. Eins, zwei, drei, vier.",
    fr: "Ce matin j'ai accordé le ukulélé, puis nous sommes rentrés le long de la rivière. Vraiment ? Oh non, je ne crois pas. Un, deux, trois, quatre.",
    it: "Stamattina ho accordato l'ukulele e poi siamo tornati a casa lungo il fiume. Davvero? Oh no, non credo proprio. Uno, due, tre, quattro.",
    es: "Esta mañana afiné el ukelele y luego volvimos a casa junto al río. ¿De verdad? Oh no, no lo creo. Uno, dos, tres, cuatro.",
  };
  const NOVELTY = /Albert|Bad News|Bahh|Bells|Boing|Bubbles|Cellos|Good News|Jester|Organ|Superstar|Trinoids|Whisper|Wobble|Zarvox/;
  let voices = [];
  try { voices = execFileSync("say", ["-v", "?"], { encoding: "utf8" }).split("\n").map((l) => l.match(/^(.*?)\s+([a-z]{2})_[A-Z0-9]+\s+#/)).filter((m) => m && TEXT[m[2]] && !NOVELTY.test(m[1])); } catch { console.error("no `say` here: speech left out"); }
  const seen = new Set();
  for (const [, voice, language] of voices) {
    const file = path.join(dir, "say.wav");
    try { execFileSync("say", ["-v", voice, "-o", file, "--file-format=WAVE", "--data-format=LEF32@48000", TEXT[language]], { stdio: "ignore" }); } catch { continue; }
    const b = fs.readFileSync(file); let o = 12;
    while (o + 8 < b.length && b.toString("ascii", o, o + 4) !== "data") o += 8 + b.readUInt32LE(o + 4);
    const x = new Float32Array(b.buffer.slice(b.byteOffset + o + 8, b.byteOffset + o + 8 + Math.floor((b.length - o - 8) / 4) * 4));
    // A voice that is not installed is spoken by the default one.
    let e = 0, print = 0; for (let i = 0; i < x.length; i++) { e += x[i] * x[i]; print = (print * 31 + Math.round(x[i] * 1000)) | 0; }
    if (x.length < RATE || seen.has(print)) continue; seen.add(print);
    const k = 0.02 / Math.sqrt(e / x.length); for (let i = 0; i < x.length; i++) x[i] *= k;
    emit(`speech-${seen.size}`, "speech", room(x, 0.0003));
  }
  fs.rmSync(path.join(dir, "say.wav"), { force: true });
  fs.writeFileSync(path.join(dir, "manifest.json"), JSON.stringify(cases));
  console.log(`${cases.length} cases, ${seen.size} voices`);
}

function score() {
  const cases = JSON.parse(fs.readFileSync(path.join(dir, "manifest.json")));
  const engines = rest.map((a) => { const [label, file] = a.split("="); return { label, data: JSON.parse(fs.readFileSync(file)) }; });
  console.log("per minute of sound:  s on screen   notes appearing   confirmed in tune\n");
  for (const group of [...new Set(cases.map((c) => c.group))]) for (const instrument of ["ukulele", "guitar"]) {
    let line = `${group.padEnd(16)}${instrument.padEnd(9)}`;
    for (const { label, data } of engines) {
      let on = 0, starts = 0, ticks = 0, seconds = 0;
      for (const c of cases.filter((c) => c.group === group && c.instrument === instrument)) {
        const f = data[c.name]; let last = null, tick = false; seconds += c.samples / c.rate;
        for (let i = 0; i < f.length; i++) {
          const midi = f[i].midi ?? null, inTune = !!f[i].inTune && !f[i].held;
          if (midi !== null) { on += (i + 1 < f.length ? f[i + 1].t : c.samples / c.rate) - f[i].t; if (midi !== last) starts++; }
          if (inTune && !tick) ticks++;
          last = midi; tick = inTune;
        }
      }
      const m = seconds / 60;
      line += `  ${label.padEnd(5)}${(on / m).toFixed(1).padStart(6)}${(starts / m).toFixed(1).padStart(7)}${(ticks / m).toFixed(2).padStart(7)}`;
    }
    console.log(line);
  }
}

if (command === "make") make(Number(rest[0] ?? 1)); else score();
