"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const { preferenceDefaults } = require("../plugin/Info.json");
const { translate, languages, phrases } = require("../plugin/strings.js");
const source = fs.readFileSync("plugin/main.js", "utf8");

function player({ delayedRegistration = false } = {}) {
  const settings = { ...preferenceDefaults };
  const props = {
    path: "/Video #1.mkv", duration: 120, aid: "2", sid: "no", "time-pos": 0,
    "track-list": [{ type: "video" }, { type: "audio", id: 1, "ff-index": 1 },
                   { type: "audio", id: 2, "ff-index": 4, selected: true }]
  };
  const files = new Map(), timers = new Map();
  const jobs = [], commands = [], osd = [], actions = {}, events = {};
  let id = 0, subID = 10;
  function later(fn, repeat) { timers.set(++id, { fn, repeat }); return id; }
  function tick(count = 1) {
    for (let i = 0; i < count; i++) {
      for (const [key, task] of Array.from(timers.entries())) {
        if (!timers.has(key)) continue;
        if (!task.repeat) timers.delete(key);
        task.fn();
      }
    }
  }
  const get = key => props[key];
  const iina = {
    core: { status: {}, osd: text => osd.push(text) }, console: { log() {} },
    event: { on: (name, callback) => { events[name] = callback; } },
    menu: {
      addItem() {}, item: (title, fn) => { actions[title] = fn; },
      removeAllItems() { for (const title of Object.keys(actions)) delete actions[title]; }
    },
    preferences: { get: key => settings[key], set: (key, value) => { settings[key] = value; }, sync() {} },
    file: {
      exists: path => files.has(path), read: path => files.get(path),
      write: (path, text) => files.set(path, text), delete: path => files.delete(path)
    },
    utils: {
      resolvePath: path => path === "@data/" ? "/plugins/.data/local.iina.subtitler/" : path.replace(/^~/, "/home"),
      exec: (bin, [path]) => new Promise(resolve => {
        jobs.push({
          bin, path, resolve, config: () => JSON.parse(files.get(path)),
          send: status => {
            if (status.path) files.set(status.path, "SRT");
            files.set(path + ".status", JSON.stringify(status));
          }
        });
      })
    },
    mpv: {
      getString: get, getNumber: get, getNative: get, set: (key, value) => { props[key] = value; },
      command(name, args) {
        commands.push([name, ...args]);
        if (name === "sub-add") {
          props["track-list"].push({ type: "sub", id: ++subID, "external-filename": args[0] });
          if (args[1] === "select") props.sid = String(subID);
        }
        if (name === "sub-remove") {
          props["track-list"] = props["track-list"].filter(t => t.type !== "sub" || String(t.id) !== args[0]);
        }
      }
    }
  };
  vm.runInNewContext(source, {
    iina, require: require("node:module").createRequire(require.resolve("../plugin/main.js")),
    setTimeout: fn => later(fn, false), setInterval: fn => later(fn, true),
    // IINA schedules timer registration asynchronously. An immediate clear can miss it.
    clearTimeout: id => !delayedRegistration && timers.delete(id), clearInterval: id => timers.delete(id)
  });
  const open = () => { events["mpv.file-loaded"](); tick(); return jobs.at(-1); };
  return { open, events, settings, props, tick, jobs, files, commands, actions, osd };
}

test("all menu, settings and native messages have complete translations and matching slots", () => {
  const html = fs.readFileSync("plugin/preferences.html", "utf8");
  const manifest = require("../plugin/Info.json");
  assert.deepEqual(languages, ["ko", "ja", "zh-Hans"]);
  assert.equal(preferenceDefaults.uiLanguage, "en");
  for (const lang of languages) assert.ok(manifest.localized[lang].description);
  const used = new Set(["Downloading", "Ready", "Download failed", "No error recorded."]);
  for (const [, label] of html.matchAll(/data-i18n>([^<]+)</g)) used.add(label);
  for (const [, hint] of html.matchAll(/data-pref-key="[^"]+" placeholder="([^"]+)"/g)) used.add(hint);
  for (const [, label] of source.matchAll(/(?:text\(|template: )"([^"]+)"/g)) used.add(label);
  for (const file of fs.readdirSync("Sources").filter(file => file.endsWith(".swift"))) {
    const swift = fs.readFileSync("Sources/" + file, "utf8");
    for (const [, message] of swift.matchAll(/throw Failure\("([^"]+)"/g)) used.add(message);
  }
  assert.deepEqual(used, new Set(Object.keys(phrases)));
  const slots = value => (value.match(/\{\d+\}/g) || []).sort();
  for (const [message, translations] of Object.entries(phrases)) {
    assert.equal(translations.length, languages.length, message);
    for (const value of translations) {
      assert.ok(value.trim(), message);
      assert.deepEqual(slots(value), slots(message), value);
    }
  }
  assert.equal(translate("fr", "Subtitles"), "Subtitles");
  assert.equal(translate("ko", "External engine: {0}", "$& {0}"), "외부 엔진: $& {0}");
});

test("switching UI languages updates the menu and live status without altering an active job", () => {
  const p = player();
  p.settings.target = "zh-Hant";
  const job = p.open(), before = job.config();
  job.send({ state: "running", count: 3, completed: 60000 });
  p.tick();
  for (const [lang, title, count] of [
    ["ko", "자막 진행 상황 보기", "자막 3개"], ["ja", "字幕の進捗を表示", "字幕 3 件"],
    ["zh-Hans", "查看字幕生成进度", "共 3 条字幕"], ["en", "Show subtitle progress", "3 subtitles"]
  ]) {
    p.settings.uiLanguage = lang;
    p.events["iina.menu-update"]();
    p.events["iina.menu-update"]();
    assert.equal(Object.keys(p.actions).length, 4);
    p.actions[title]();
    assert.match(p.osd.at(-1), /50%/);
    assert.ok(p.osd.at(-1).includes(count));
    assert.deepEqual(job.config(), before);
    assert.equal(p.jobs.length, 1);
  }
  p.settings.uiLanguage = "ko";
  p.events["iina.menu-update"]();
  p.actions["중지하고 진행 상황 저장"]();
  assert.match(p.osd.at(-1), /저장했습니다/);
  assert.equal(p.files.size, 0);
});

test("localized errors preserve the language codes and can be redisplayed in another language", () => {
  const p = player();
  p.settings.uiLanguage = "ja";
  const job = p.open();
  job.send({ state: "error", message: "English fallback", failure: {
    template: "Apple Translation does not support {0} to {1}. Select an external engine.",
    arguments: ["en", "zh-TW"]
  } });
  p.tick();
  assert.match(p.osd.at(-1), /enからzh-TW/);
  p.settings.uiLanguage = "ko";
  p.events["iina.menu-update"]();
  p.actions["자막 진행 상황 보기"]();
  assert.match(p.osd.at(-1), /en에서 zh-TW/);
});

test("a new target matching the speech clears the previous translation on the open video", () => {
  const p = player();
  p.settings.target = "ko";
  p.props["track-list"].push({ type: "sub", id: 9, "external-filename": "/manual.srt" });
  p.open().send({ state: "complete", count: 1, path: "/generated.ko.srt" });
  p.tick();
  p.settings.target = "en";
  p.actions["Generate or resume subtitles"]();
  p.tick();
  assert.equal(p.jobs.at(-1).config().target, "en");
  p.jobs.at(-1).send({ state: "same" });
  p.tick();
  assert.deepEqual(p.commands.at(-1), ["sub-remove", "11"]);
  assert.ok(p.props["track-list"].some(track => track.id === 9));
});

test("auto-start selects ff-index instead of aid and defaults to Apple and the system language", () => {
  const p = player();
  const job = p.open();
  assert.equal(job.bin, "/plugins/local.iina.subtitler.iinaplugin/bin/subtitler");
  assert.equal(job.config().stream, "0:4");
  assert.equal(job.config().target, "");
  assert.equal(job.config().outputDirectory, "");
  assert.equal(job.config().recognizer, "apple");
  assert.equal(job.config().translator, "apple");
  assert.equal(job.config().installSpeech, false);
  job.send({ state: "same" });
  p.tick();
  assert.deepEqual(p.commands, []);
  assert.deepEqual(p.osd, ["The spoken language matches the target."]);
  assert.equal(p.files.size, 0);
});

test("only the explicit model download action requests an Apple speech installation", () => {
  const p = player();
  p.actions["Download Apple Speech model and resume"]();
  p.tick();
  assert.equal(p.jobs[0].config().installSpeech, true);
  p.props.aid = "1";
  p.events["mpv.aid.changed"]();
  p.tick();
  assert.equal(p.jobs[1].config().installSpeech, false);
  assert.equal(p.jobs[1].config().stream, "0:1");
});

test("switching tracks only removes the subtitle attached by this plugin", () => {
  const p = player();
  p.props["track-list"].push({ type: "sub", id: 9, "external-filename": "/existing.srt" });
  const first = p.open();
  first.send({ state: "running", count: 1, path: "/ours-wip-.srt" });
  p.tick();
  p.props.aid = "1";
  p.events["mpv.aid.changed"]();
  assert.equal(p.files.has(first.path), false);
  p.tick();
  assert.equal(p.jobs[1].config().stream, "0:1");
  assert.deepEqual(p.commands.at(-1), ["sub-remove", "11"]);
  assert.ok(p.props["track-list"].some(t => t.id === 9));
});

test("a matching language ignores a stale SRT auto-selected by IINA before or after detection", () => {
  for (const when of ["before", "during", "after"]) {
    const p = player();
    const select = () => {
      p.props["track-list"].push({ type: "sub", id: 1,
        "external-filename": "/Video #1.Subtitler-0123456789abcdef.ko.srt" });
      p.props.sid = "1";
    };
    if (when === "before") select();
    const job = p.open();
    if (when === "during") { select(); p.events["mpv.sid.changed"](); }
    job.send({ state: "same" });
    p.tick();
    if (when === "after") { select(); p.events["mpv.sid.changed"](); }
    assert.equal(p.props.sid, "no", when);
    assert.deepEqual(p.commands, []);
    // A later manual choice of the same track must be respected.
    p.props.sid = "1";
    p.events["mpv.sid.changed"]();
    assert.equal(p.props.sid, "1");
  }
});

test("an auto-loaded work file is selected again only when the helper confirms the job", () => {
  const p = player(), job = p.open();
  const path = "/Video #1.Subtitler-0123456789abcdef.zh-Hant-wip-.srt";
  p.props["track-list"].push({ type: "sub", id: 1, "external-filename": path });
  p.props.sid = "1";
  p.events["mpv.sid.changed"]();
  assert.equal(p.props.sid, "no");
  job.send({ state: "running", count: 3, completed: 20000, path });
  p.tick();
  p.events["mpv.sid.changed"]();
  assert.equal(p.props.sid, "1");
  assert.deepEqual(p.commands, [["sub-reload", "1"]]);
});

test("IINA selecting a stale sibling after a cache hit restores the confirmed track", () => {
  const p = player(), job = p.open();
  job.send({ state: "complete", count: 13, path: "/Video #1.Subtitler-1111111111111111.ko.srt" });
  p.tick();
  assert.equal(p.props.sid, "11");
  p.events["mpv.sid.changed"]();
  p.props["track-list"].push({ type: "sub", id: 12,
    "external-filename": "/Video #1.Subtitler-2222222222222222.ko.srt" });
  p.props.sid = "12";
  p.events["mpv.sid.changed"]();
  assert.equal(p.props.sid, "11");
  assert.equal(p.commands.length, 1);
});

test("the autoload check leaves other subtitles and disabled automatic processing alone", () => {
  for (const [automatic, path] of [
    [true, "/Video #1.ko.srt"], [true, "/Video #1.Subtitler-paper.ko.srt"],
    [true, "/Other.Subtitler-0123456789abcdef.ko.srt"],
    [false, "/Video #1.Subtitler-0123456789abcdef.ko.srt"]
  ]) {
    const p = player();
    p.settings.automatic = automatic;
    const job = p.open();
    p.props["track-list"].push({ type: "sub", id: 1, "external-filename": path });
    p.props.sid = "1";
    p.events["mpv.sid.changed"]();
    if (job) { job.send({ state: "same" }); p.tick(); }
    assert.equal(p.props.sid, "1");
  }
});

test("only the latest request starts when IINA registers a cancelled timer late", () => {
  const p = player({ delayedRegistration: true });
  p.events["mpv.file-loaded"]();
  p.props.aid = "1";
  p.events["mpv.aid.changed"]();
  p.tick();
  assert.equal(p.jobs.length, 1);
  assert.equal(p.jobs[0].config().stream, "0:1");
  p.actions["Generate or resume subtitles"]();
  p.actions["Stop and keep progress"]();
  p.tick();
  assert.equal(p.jobs.length, 1);
  assert.equal(p.files.size, 0);
});

test("no remote input, disabled audio, or album cover", () => {
  for (const props of [{ path: "https://host/test.mkv" }, { aid: "no" }, { duration: 0 },
    { "track-list": [{ type: "video", albumart: true }, { type: "audio", id: 2 }] }]) {
    const p = player();
    Object.assign(p.props, props);
    assert.equal(p.open(), undefined);
  }
});

test("support external audio, audio ordinal fallback, and per-engine settings", () => {
  const p = player();
  const audio = p.props["track-list"][2];
  delete audio["ff-index"];
  p.props.path = "file:///Movies/a%20%231.mkv";
  Object.assign(p.settings, { target: "ko", outputDirectory: "~/Subtitles", translator: "external", translatorPath: "/bin/example" });
  const first = p.open().config();
  assert.equal(first.media, "/Movies/a #1.mkv");
  assert.equal(first.stream, "0:a:1");
  assert.equal(first.outputDirectory, "/home/Subtitles");
  assert.equal(first.translatorPath, "/bin/example");
  audio.external = true;
  audio["external-filename"] = "/audio.m4a";
  p.events["mpv.aid.changed"]();
  p.tick();
  assert.equal(p.jobs[1].config().audio, "/audio.m4a");
  assert.equal(p.jobs[1].config().stream, "0:a:0");
});

test("seeking updates priority in place, and stale callbacks never attach to a new file", async () => {
  const p = player(), job = p.open();
  p.events["mpv.seek"]();
  p.events["mpv.seek"]();
  p.props["time-pos"] = 72.5;
  p.events["mpv.seek"]();
  p.tick();
  assert.equal(job.config().position, 72500);
  assert.equal(job.config().sequence, 1);
  assert.equal(p.jobs.length, 1);
  p.events["mpv.end-file"]();
  assert.equal(p.files.has(job.path), false);
  p.props.path = "/next.mkv";
  const next = p.open();
  job.send({ state: "complete", path: "/stale.srt" });
  job.resolve({ status: 0 });
  await Promise.resolve();
  p.tick();
  assert.equal(p.files.has(next.path), true);
  assert.equal(p.commands.length, 0);
  p.events["iina.window-will-close"]();
  assert.equal(p.files.has(next.path), false);
});

test("reloads only new cues, switches WIP to final, and respects manual subtitle selection", () => {
  const p = player(), job = p.open();
  job.send({ state: "running", completed: 12000, count: 1, path: "/x-wip-.srt" });
  p.tick();
  p.tick();
  assert.equal(p.commands.length, 1);
  job.send({ state: "running", completed: 23000, count: 2, path: "/x-wip-.srt" });
  p.tick(4);
  p.props.sid = "no";
  job.send({ state: "complete", count: 3, path: "/x.srt" });
  p.tick(4);
  assert.deepEqual(p.commands.map(a => a[0]), ["sub-add", "sub-reload", "sub-add", "sub-remove"]);
  assert.equal(p.commands[2][2], "auto");
  assert.equal(p.props.sid, "no");
});

test("manual start works with auto-start off, and stop and errors release the job", () => {
  const p = player();
  p.settings.automatic = false;
  assert.equal(p.open(), undefined);
  p.actions["Generate or resume subtitles"]();
  p.tick();
  p.actions["Stop and keep progress"]();
  assert.equal(p.files.size, 0);
  p.actions["Generate or resume subtitles"]();
  p.tick();
  p.jobs.at(-1).send({ state: "error", message: "Engine unavailable" });
  p.tick();
  assert.match(p.osd.at(-1), /Engine unavailable/);
  assert.equal(p.files.size, 0);
});

test("independent language detection and speech settings migrate retired choices to Apple", () => {
  assert.equal(player().open().config().detector, "auto");
  for (const [detector, recognizer] of [["apple", "tiny"], ["tiny", "apple"], ["tiny", "tiny"], ["apple", "retired"]]) {
    const p = player();
    Object.assign(p.settings, { detector, recognizer });
    const job = p.open().config();
    assert.equal(job.detector, detector);
    assert.equal(job.recognizer, recognizer === "retired" ? "apple" : recognizer);
  }
});

test("an early loader exit records a category without recording the private filename", async () => {
  const p = player();
  p.open().resolve({status: 6, stderr: "dyld: Library not loaded: /private/secret.dylib"});
  await new Promise(resolve => setImmediate(resolve));
  assert.match(p.settings.lastFault, /startup .*loader 6/);
  assert.doesNotMatch(p.settings.lastFault, /secret|Video|private/);
});

test("the global model installer only processes explicit, supported requests", async () => {
  const settings = {}, calls = [];
  let poll;
  const entry = require("../plugin/Info.json").globalEntry;
  assert.equal(entry, "models.js");
  vm.runInNewContext(fs.readFileSync("plugin/" + entry, "utf8"), {
    setInterval: fn => { poll = fn; },
    iina: {
      preferences: { get: key => settings[key], set: (key, value) => { settings[key] = value; }, sync() {} },
      utils: { resolvePath: () => "/plugins/.data/id/", exec: async (_, args) => { calls.push(args); return {status: 0}; } }
    }
  });
  await poll();
  settings.modelRequest = "../unexpected";
  await poll();
  assert.equal(calls.length, 0);
  settings.modelRequest = "ja";
  await Promise.all([poll(), poll()]);
  assert.deepEqual(Array.from(calls[0]), ["--install", "ja", "/plugins/.data/id/"]);
  assert.equal(calls.length, 1);
  assert.equal(settings.modelStatus, "ready:ja");
});

test("language and completion notices survive skipped polls without repeating on progress", () => {
  const p = player();
  p.settings.uiLanguage = "ko";
  const job = p.open();
  job.send({ state: "running", detected: "en", completed: 0, count: 0 });
  p.tick(8);
  assert.deepEqual(p.osd, ["영어 감지"]);
  job.send({ state: "complete", detected: "en", count: 2, path: "/generated.srt" });
  p.tick(8);
  assert.deepEqual(p.osd, ["영어 감지", "영어 감지 - 자막 2개 생성 완료"]);
  p.open().send({ state: "complete", stage: "existing", count: 0, path: "/generated.srt" });
  p.tick(2);
  assert.equal(p.osd.at(-1), "기존 자막을 불러왔습니다");
  p.open().send({ state: "same", detected: "ko" });
  p.tick();
  assert.match(p.osd.at(-1), /^한국어 감지 - /);
  p.open().send({ state: "complete", detected: "ja", count: 1, path: "/fast.srt" });
  p.tick(2);
  assert.equal(p.osd.at(-1), "일본어 감지 - 자막 1개 생성 완료");
});

test("track changes precede the completion notice and closing cancels stale notices", () => {
  for (const delayedRegistration of [true, false]) {
    const p = player({ delayedRegistration });
    p.open().send({ state: "complete", count: 2, path: "/old.srt" });
    p.tick();
    assert.equal(p.commands.at(-1)[0], "sub-add");
    assert.deepEqual(p.osd, []);
    p.events["mpv.end-file"]();
    p.tick(4);
    assert.deepEqual(p.osd, []);
  }
});
