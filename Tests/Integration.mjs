import assert from "node:assert/strict";
import { spawn, execFileSync } from "node:child_process";
import { once } from "node:events";
import fs from "node:fs";
import path from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { test, after } from "node:test";

const root = fs.mkdtempSync("/private/tmp/subtitler-test-");
after(() => fs.rmSync(root, { recursive: true, force: true }));
const plugin = path.join(root, "Test #1.iinaplugin");
execFileSync("unzip", ["-q", "dist/IINA-Subtitler.iinaplgz", "-d", plugin]);
const helper = path.join(plugin, "bin/subtitler");
const movie = path.join(root, "A film #1.mkv");
const voice = path.join(root, "voice.aiff");
execFileSync("say", ["-v", "Samantha", "-o", voice, "Good morning and welcome to the international workshop on making delicious tea."]);
assert.ok(fs.statSync(voice).size > 40000, "The macOS speech synthesis service is unavailable");
execFileSync("ffmpeg", ["-v", "error", "-f", "lavfi", "-i", "color=s=160x90:r=2:d=50",
  "-f", "lavfi", "-i", "anullsrc=r=16000:cl=mono:d=50", "-i", voice,
  "-filter_complex", "[2:a]aresample=16000,adelay=1200:all=1,apad,atrim=duration=10,aloop=loop=4:size=160000[en]",
  "-map", "0:v", "-map", "1:a", "-map", "[en]", "-c:v", "mpeg4", "-c:a", "pcm_s16le",
  "-metadata:s:a:1", "language=kor", movie]);

// Delay an external engine to make interruption observable even on fast Macs.
const worker = path.join(root, "engine");
fs.writeFileSync(worker, '#!' + process.execPath + '\n' + [
  'const fs = require("node:fs");',
  'const reader = require("node:readline").createInterface({input:process.stdin});',
  'reader.on("line", line => {',
  '  const r = JSON.parse(line);',
  '  if (r.source !== "en") process.exit(2);',
  '  if (r.pcm_f32le_16000) {',
  '    if (Buffer.from(r.pcm_f32le_16000, "base64").length < 16000) process.exit(3);',
  '    console.log(JSON.stringify({text:"Welcome"}));',
  '  } else {',
  '    if (r.target !== "ko" || r.text !== "Welcome") process.exit(4);',
  '    fs.appendFileSync(__filename + ".calls", "1");',
  '    const reply = fs.existsSync(__filename + ".fail") ? {error:"Intentional failure"} : {text:"Test cue"};',
  '    setTimeout(() => console.log(JSON.stringify(reply)), 350);',
  '  }',
  '});'
].join("\n"), { mode: 0o700 });

let next = 0;
function launch(tag, config = {}) {
  const control = path.join(root, "job-" + ++next + ".json");
  const state = path.join(root, tag);
  fs.mkdirSync(state, { recursive: true });
  const request = {
    media: movie, audio: movie, stream: "0:2", duration: 50000, position: 0, sequence: 0,
    outputDirectory: path.join(state, "output"), dataDirectory: state,
    ffmpeg: "", target: "ko", recognizer: "external", translator: "external",
    recognizerPath: worker, translatorPath: worker, ...config
  };
  function write() {
    fs.writeFileSync(control + ".new", JSON.stringify(request));
    fs.renameSync(control + ".new", control);
  }
  write();
  const process = spawn(helper, [control], { timeout: 25000, env: { LC_ALL: "en_US.UTF-8" } });
  let errors = "";
  process.stderr.on("data", data => { errors += data; });
  const exit = once(process, "close");
  const status = () => fs.existsSync(control + ".status") && JSON.parse(fs.readFileSync(control + ".status"));
  return {
    status, stop: () => fs.unlinkSync(control),
    crash: async () => {
      process.kill("SIGKILL");
      const [, signal] = await exit;
      assert.equal(signal, "SIGKILL");
    },
    seek: where => { request.position = where; request.sequence++; write(); },
    async wait(expected = 0) {
      const [code, signal] = await exit;
      assert.equal(code, expected, JSON.stringify({ code, signal, errors, status: status() }));
      return status();
    }
  };
}
async function until(condition) {
  for (let n = 0; n < 800; n++) {
    if (condition()) return;
    await delay(20);
  }
  assert.fail("Timed out waiting for progress");
}
const read = file => fs.readFileSync(file, "utf8");
const calls = () => fs.existsSync(worker + ".calls") ? read(worker + ".calls").length : 0;
const times = srt => Array.from(srt.matchAll(/^(\d\d):(\d\d):(\d\d),(\d{3}) --> /gm),
  ([, h, m, s, ms]) => +h * 3600 + +m * 60 + +s + +ms / 1000);

test("the package contains executable, signed universal binaries", () => {
  assert.equal(read(path.join(plugin, "strings.js")), read("plugin/strings.js"));
  assert.deepEqual(fs.readdirSync(path.join(plugin, "bin")), ["subtitler"]);
  execFileSync("codesign", ["--verify", "--all-architectures", "--strict", helper]);
  execFileSync("lipo", [helper, "-verify_arch", "arm64", "x86_64"]);
  assert.doesNotMatch(execFileSync("otool", ["-L", helper], { encoding: "utf8" }), /@executable_path|@loader_path/);
});

test("silence and a matching spoken language do not invoke external engines", async () => {
  const before = calls();
  const silent = await launch("silent", { stream: "0:1" }).wait();
  assert.equal(silent.completed, 50000);
  assert.equal(silent.count, 0);
  assert.equal(silent.path, undefined);
  const same = await launch("same", { target: "en-GB", outputDirectory: "" }).wait();
  assert.equal(same.state, "same");
  assert.equal(same.detected, "en");
  const automatic = await launch("no-model", { detector: "auto", target: "en" }).wait();
  assert.equal(automatic.state, "same");
  assert.ok(!fs.existsSync(path.join(root, "no-model", "TinyASR")));
  assert.equal(calls(), before);
  assert.equal(fs.readdirSync(root).some(f => f.endsWith(".srt")), false);
});

test("a faint introduction uses later speech without consuming it or skipping the opening", async () => {
  const audio = path.join(root, "Intro.mka");
  execFileSync("ffmpeg", ["-v", "error", "-i", voice, "-filter_complex",
    "[0:a]aresample=16000,asplit=2[a][b];[a]atrim=duration=1.8,volume=0.005[intro];" +
    "[b]adelay=14500:all=1[clear];[intro][clear]amix=inputs=2:normalize=0[out]",
    "-map", "[out]", "-c:a", "pcm_s16le", audio]);
  const input = { audio, stream: "0:0", duration: 21000, detector: "auto" };
  const result = await launch("intro", input).wait();
  assert.equal(result.detected, "en");
  const starts = times(read(result.path));
  assert.ok(starts[0] < 2 && starts.some(t => t >= 14), String(starts));
  assert.equal(result.completed, input.duration);
  const same = await launch("intro-match", { ...input, target: "en" }).wait();
  assert.equal(same.state, "same");
  assert.equal(same.path, undefined);
});

test("Apple Speech recovers a faint opening with an isolated click", {
  skip: !process.argv.includes("--apple")
}, async () => {
  const audio = path.join(root, "Click.mka");
  const pcm = execFileSync("ffmpeg", ["-v", "error", "-i", voice, "-ar", "16000", "-ac", "1",
    "-f", "f32le", "pipe:1"]);
  const speech = new Float32Array(pcm.buffer, pcm.byteOffset, pcm.length / 4);
  const samples = new Float32Array(24 * 16000);
  samples.set(speech.map(x => x * 0.00045), 16000);
  samples[200] = 0.9;
  samples.set(speech, 14 * 16000);
  execFileSync("ffmpeg", ["-v", "error", "-f", "f32le", "-ar", "16000", "-ac", "1", "-i", "pipe:0",
    "-c:a", "pcm_s16le", audio], { input: Buffer.from(samples.buffer) });
  const result = await launch("click", { audio, stream: "0:0", duration: 24000, source: "en",
    recognizer: "apple", recognizerPath: "", translator: "apple", translatorPath: "" }).wait();
  const starts = times(read(result.path));
  assert.ok(starts[0] < 2 && starts.some(t => t >= 13), String(starts));
});

test("quiet speech is detected after normal speech without captioning trailing silence", async () => {
  const pathToAudio = path.join(root, "Quiet.mka");
  const bytes = execFileSync("ffmpeg", ["-v", "error", "-i", voice, "-ar", "16000", "-ac", "1",
    "-t", "6", "-f", "f32le", "pipe:1"]);
  const speech = new Float32Array(bytes.buffer, bytes.byteOffset, bytes.length / 4);
  const audio = new Float32Array(36 * 16000);
  audio.set(speech, 1200 * 16);
  const soft = speech.map(value => value * 0.0005);
  // Check both a loud and quiet speaker in one window and a quiet speaker alone.
  audio.set(soft, 7900 * 16);
  audio.set(soft, 17500 * 16);
  execFileSync("ffmpeg", ["-v", "error", "-f", "f32le", "-ar", "16000", "-ac", "1", "-i", "pipe:0",
    "-t", "36", "-c:a", "pcm_s16le", pathToAudio], { input: Buffer.from(audio.buffer) });
  const result = await launch("quiet", { audio: pathToAudio, stream: "0:0", duration: 36000 }).wait();
  const [normal, quiet, later] = times(read(result.path));
  assert.equal(result.count, 3, read(result.path));
  assert.ok(normal < 6 && quiet > 7 && quiet < 9 && later > 17 && later < 19, read(result.path));
});

test("a seek, player close and reopen preserve completed islands and fill only missing audio", async () => {
  const initial = calls();
  const job = launch("resume");
  await until(() => calls() > initial);
  job.seek(30000);
  await until(() => job.status()?.count === 2);
  const wip = job.status().path;
  assert.match(wip, /-wip-\.srt$/);
  job.stop();
  await job.wait();
  const started = times(read(wip));
  assert.equal(started.length, 2);
  assert.ok(started[0] < 2 && started[1] > 30, started.join(","));
  const before = calls();
  const done = await launch("resume").wait();
  assert.equal(done.state, "complete");
  assert.equal(done.count, 5);
  assert.equal(calls() - before, 3);
  assert.equal(fs.existsSync(wip), false);
  assert.doesNotMatch(done.path, /-wip-/);
  const final = read(done.path);
  const positions = times(final);
  assert.equal(positions.length, 5);
  positions.forEach((t, i) => assert.ok(Math.abs(t - 10 * i - 1.2) < 0.3, String(t)));
  assert.deepEqual([...final.matchAll(/^(\d+)$/gm)].map(m => +m[1]), [1, 2, 3, 4, 5]);
  const cached = await launch("resume", { ffmpeg: "/missing" }).wait();
  assert.equal(cached.path, done.path);
  assert.equal(cached.stage, "existing");
  assert.equal(done.detected, "en");
  assert.equal(calls() - before, 3);
  const continuous = await launch("continuous").wait();
  times(read(continuous.path)).forEach((t, i) => assert.ok(Math.abs(t - positions[i]) < 0.12));
});

test("a seek into speech translates the whole active phrase before backfilling", async () => {
  const initial = calls();
  const job = launch("mid-phrase");
  await until(() => calls() > initial);
  job.seek(33400);
  await until(() => job.status()?.count === 2);
  const wip = job.status().path;
  const starts = times(read(wip));
  job.stop();
  await job.wait();
  assert.equal(starts.length, 2);
  assert.ok(Math.abs(starts[1] - 31.2) < 0.3, starts.join(","));
  const final = await launch("mid-phrase", { position: 33400 }).wait();
  assert.equal(final.count, 5);
  assert.equal(final.completed, 50000);
  assert.equal(fs.existsSync(wip), false);
  assert.deepEqual(times(read(final.path)).map(t => Math.floor(t / 10)), [0, 1, 2, 3, 4]);
});

test("failed decoding or translation never produces a completed subtitle", async () => {
  const invalid = await launch("invalid", { stream: "0:99" }).wait(1);
  assert.equal(invalid.state, "error");
  assert.equal(invalid.failure.template, invalid.message);
  fs.writeFileSync(worker + ".fail", "");
  const failed = await launch("retry").wait(1);
  assert.match(failed.message, /Intentional failure/);
  assert.deepEqual(failed.failure, { template: "External engine: {0}", arguments: ["Intentional failure"] });
  fs.unlinkSync(worker + ".fail");
  assert.equal(fs.existsSync(path.join(root, "retry/output")), false);
  assert.equal((await launch("retry").wait()).count, 5);
});

test("an in-progress movie moved on the same volume resumes with its new name", async () => {
  const original = path.join(root, "move.mkv");
  const moved = path.join(root, "renamed.mkv");
  fs.copyFileSync(movie, original);
  const job = launch("move", { media: original, audio: original, outputDirectory: "" });
  await until(() => job.status()?.count === 1);
  const partial = job.status().path;
  fs.renameSync(original, moved);
  const stopped = await job.wait(1);
  assert.match(stopped.message, /moved|changed/);
  const oldCount = times(read(partial)).length;
  const before = calls();
  const final = await launch("move", { media: moved, audio: moved, outputDirectory: "" }).wait();
  assert.match(path.basename(final.path), /^renamed\./);
  assert.equal(calls() - before, 5 - oldCount);
  assert.equal(times(read(final.path)).length, 5);
});

test("a hard exit leaves an independent checkpoint and never replaces the user's SRT", async () => {
  const existing = path.join(root, "A film #1.ko.srt");
  fs.writeFileSync(existing, "User subtitle");
  const job = launch("crash", { outputDirectory: "" });
  await until(() => job.status()?.count === 1);
  const wip = job.status().path;
  await job.crash();
  assert.equal(times(read(wip)).length, 1);
  fs.unlinkSync(wip);
  const before = calls();
  const restored = await launch("crash", { outputDirectory: "" }).wait();
  assert.equal(restored.count, 5);
  assert.equal(calls() - before, 4);
  assert.equal(read(existing), "User subtitle");
});

test("an external audio file shorter than the video only contributes its own speech", async () => {
  const result = await launch("external-audio", { audio: voice, stream: "0:0" }).wait();
  assert.equal(result.count, 1);
  assert.equal(result.completed, 50000);
  assert.ok(times(read(result.path))[0] < 0.3);
});

test("a delayed audio track keeps its timestamps after a silent opening and a seek", async () => {
  const delayed = path.join(root, "delayed.mkv");
  execFileSync("ffmpeg", ["-v", "error", "-i", movie, "-itsoffset", "22", "-i", voice,
    "-map", "0:v", "-map", "1:a", "-c", "copy", delayed]);
  const result = await launch("delayed", { media: delayed, audio: delayed, stream: "0:1", position: 10000 }).wait();
  assert.equal(result.completed, 50000);
  assert.equal(result.count, 1);
  assert.ok(Math.abs(times(read(result.path))[0] - 22) < 0.3);
});

test("a blocked output path can be repaired without losing the first translation", async () => {
  const outputDirectory = path.join(root, "not-a-directory");
  fs.writeFileSync(outputDirectory, "existing file");
  const result = await launch("blocked", { outputDirectory }).wait(1);
  assert.equal(result.state, "error");
  assert.equal(read(outputDirectory), "existing file");
  fs.renameSync(outputDirectory, outputDirectory + ".bak");
  const before = calls();
  const repaired = await launch("blocked", { outputDirectory }).wait();
  assert.equal(repaired.count, 5);
  assert.equal(calls() - before, 4);
});

test("Apple Speech and Apple Translation produce Korean SRT beside the video", {
  skip: !process.argv.includes("--apple")
}, async () => {
  const result = await launch("apple", {
    recognizer: "apple", translator: "apple", target: "ko", outputDirectory: "",
    recognizerPath: "", translatorPath: ""
  }).wait();
  assert.equal(path.dirname(result.path), root);
  assert.equal(result.count, 5);
  assert.match(read(result.path), /[\uac00-\ud7a3]/);
});

test("explicit source supports external recognition and separates saved subtitles", async () => {
  const explicit = await launch("source", { source: "en" }).wait();
  assert.equal(explicit.count, 5);
  assert.equal((await launch("source", { source: "ko" }).wait()).state, "same");
});

test("Apple translation resumes after a seek and process exit without changing saved cues", {
  skip: !process.argv.includes("--apple")
}, async () => {
  const settings = { recognizer: "apple", translator: "apple", recognizerPath: "", translatorPath: "" };
  const job = launch("apple-resume", settings);
  await until(() => job.status()?.count >= 1);
  job.seek(30000);
  await until(() => {
    const s = job.status();
    return s?.path && times(read(s.path)).some(t => t >= 30);
  });
  await job.crash();
  const wip = job.status().path;
  const entries = srt => srt.trim().split("\n\n").map(row => row.slice(row.indexOf("\n") + 1));
  const saved = entries(read(wip));
  assert.ok(saved.length >= 2 && saved.length < 5);
  const complete = await launch("apple-resume", { ...settings, position: 30000 }).wait();
  assert.equal(complete.state, "complete");
  assert.equal(complete.completed, 50000);
  assert.equal(fs.existsSync(wip), false);
  const final = read(complete.path);
  const restored = entries(final);
  assert.equal(restored.length, 5);
  for (const old of saved) assert.ok(restored.includes(old));
  assert.deepEqual(times(final).map(t => Math.floor(t / 10)), [0, 1, 2, 3, 4]);
});
