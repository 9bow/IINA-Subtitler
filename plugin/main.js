"use strict";

const { core, event, file, menu, mpv, preferences, utils } = iina;
const { translate } = require("./strings.js");

function text(template, ...args) {
  return translate(preferences.get("uiLanguage"), template, ...args);
}

// IINA evaluates the entry with its file URL, including when installed under a renamed folder.
const entry = new Error().sourceURL;
const helper = entry && entry.startsWith("file://")
  ? decodeURIComponent(entry.slice(7)).replace(/\/main\.js$/, "/bin/subtitler")
  : utils.resolvePath("@data/").replace(/\/\.data\/([^/]+)\/?$/, "/$1.iinaplugin/bin/subtitler");

let loaded = false;
let pending = null;
let completion = null;
let active = null;
let attached = null;
let openedAt = 0;
// Resolve status text when the menu is used, including after a language change.
let summary = () => text("Open a local video to begin.");

function localPath(path) {
  if (!path) return null;
  if (path.startsWith("file://")) return decodeURIComponent(path.slice(7));
  return path.startsWith("/") ? path : null;
}

function selection() {
  const media = localPath(mpv.getString("path")) || localPath(core.status.url);
  const tracks = mpv.getNative("track-list") || [];
  const aid = mpv.getString("aid");
  if (!media || aid === "no" || !tracks.some(t => t.type === "video" && !t.albumart)) return null;
  const audio = tracks.filter(t => t.type === "audio");
  const selected = audio.find(t => String(t.id) === aid) || audio.find(t => t.selected);
  if (!selected) return null;
  const input = selected.external ? localPath(selected["external-filename"]) : media;
  if (!input) return null;

  // mpv's aid is a player ID. FFmpeg needs the stream index or the audio ordinal in this input.
  const index = selected["ff-index"];
  const ordinal = audio.filter(t => selected.external
    ? t["external-filename"] === selected["external-filename"] : !t.external).indexOf(selected);
  const stream = Number.isInteger(index) && index >= 0 ? "0:" + index : "0:a:" + ordinal;
  const duration = Math.round(mpv.getNumber("duration") * 1000);
  if (!Number.isSafeInteger(duration) || duration <= 0) return null;
  return { media, audio: input, stream, duration };
}

function position() {
  return Math.max(0, Math.round((mpv.getNumber("time-pos") || 0) * 1000));
}

function track(path) {
  return path && (mpv.getNative("track-list") || [])
    .find(t => t.type === "sub" && localPath(t["external-filename"]) === path);
}

// IINA can select a sibling SRT for a different audio track after file-loaded.
// Check only the first selection at startup. Leave the file and track available for manual use.
function checkAutoload() {
  if (!openedAt || Date.now() - openedAt > 2000 || !preferences.get("automatic")) return;
  const sid = mpv.getString("sid");
  const selected = (mpv.getNative("track-list") || []).find(t => t.type === "sub" && String(t.id) === sid);
  if (!selected) return;
  const path = localPath(selected["external-filename"]);
  if (path && path === attached) return;
  openedAt = 0;
  const media = selection();
  if (!path || !media) return;
  const prefix = media.media.replace(/\.[^/.]+$/, "") + ".Subtitler-";
  if (!path.startsWith(prefix) || !/^[0-9a-f]{16}\.[a-z]{2,3}(?:-[a-zA-Z0-9]{2,8})*(?:-wip-)?\.srt$/.test(path.slice(prefix.length))) return;
  const confirmed = track(attached);
  mpv.set("sid", confirmed ? String(confirmed.id) : "no");
  if (active && active.initialSID === sid) active.initialSID = "no";
}

function detach() {
  const previous = track(attached);
  if (previous) mpv.command("sub-remove", [String(previous.id)]);
  attached = null;
}

function display(job, status) {
  if (!status.path || !file.exists(status.path)) return;
  if (attached === status.path && job.count === status.count) return;
  const previous = track(attached);
  const existing = track(status.path);
  const sid = mpv.getString("sid");
  const select = previous ? String(previous.id) === sid : job.initialSID === sid;

  if (existing) {
    mpv.command("sub-reload", [String(existing.id)]);
    const reloaded = track(status.path);
    if (select && reloaded && attached !== status.path) mpv.set("sid", String(reloaded.id));
  } else {
    mpv.command("sub-add", [status.path, select ? "select" : "auto", "IINA Subtitler"]);
  }
  if (attached && attached !== status.path) detach();
  attached = status.path;
  job.count = status.count;
}

function removeTemporary(path) {
  if (file.exists(path)) file.delete(path);
}

function stop() {
  if (completion !== null) clearTimeout(completion);
  completion = null;
  if (pending !== null) clearTimeout(pending);
  pending = null;
  const job = active;
  active = null;
  if (!job) return;
  if (job.timer) clearInterval(job.timer);
  if (job.seekTimer) clearTimeout(job.seekTimer);
  // The helper watches the control file even while waiting for a speech or translation service.
  removeTemporary(job.control);
  removeTemporary(job.status);
}

function fail(job, message, failure, reason = "runtime") {
  if (job !== active) return;
  stop();
  summary = () => "Subtitler: " + (failure ? text(failure.template, ...failure.arguments) : message);
  // Keep only a fixed diagnostic category, never paths, media, text or raw stderr.
  const r = job.request;
  const diagnostic = [new Date().toISOString(), r.detector, r.recognizer, r.translator,
    job.stage || "startup", reason, failure ? failure.template : ""].join(" | ");
  preferences.set("lastFault", diagnostic);
  preferences.sync();
  const detail = summary();
  iina.console.log(detail);
  core.osd(detail);
}

function refresh(job) {
  if (job !== active || !file.exists(job.status)) return;
  const status = JSON.parse(file.read(job.status, {}));
  if (status.stage) job.stage = status.stage;
  if (status.state === "error") {
    fail(job, status.message, status.failure);
    return;
  }
  if (status.state === "same") {
    summary = () => text("The spoken language matches the target.");
  } else if (status.state === "complete") {
    summary = () => status.path ? text("Subtitles ready: {0}", status.path) : text("No speech found.");
  } else {
    const percent = Math.floor(status.completed / job.request.duration * 100);
    summary = () => text("Subtitler: {0}% processed, {1} subtitles", percent, status.count);
  }
  // A short job may finish between polls. Keep the language in the final message too.
  const code = status.detected;
  const language = code && ({ en: text("English"), ko: text("Korean"),
    ja: text("Japanese"), zh: text("Chinese") }[code] || code);
  const detected = language && text("Detected {0}", language);
  let notice;
  if (status.state === "complete") {
    notice = status.stage === "existing" ? text("Loaded existing subtitles") :
      status.path ? text("Generated {0} subtitles", status.count) : text("No speech found.");
  } else if (status.state === "same") {
    notice = summary();
  }
  // A new target can match the audio even while an older translation is attached.
  if (status.state !== "running" && !status.path) detach();
  else display(job, status);
  if (status.state === "running") {
    if (detected && !job.announced) {
      core.osd(detected);
      job.announced = true;
    }
    return;
  }
  stop();
  if (!notice) return;
  const message = detected ? detected + " - " + notice : notice;
  if (!status.path) return core.osd(message);
  // IINA posts its own track OSD asynchronously after sub-add and sub-remove.
  const timer = setTimeout(() => {
    if (completion !== timer) return;
    completion = null;
    core.osd(message);
  }, 500);
  completion = timer;
}

function start(manual, installSpeech) {
  if (!manual && (!loaded || !preferences.get("automatic"))) return;
  const media = selection();
  if (!media) {
    summary = () => text("Select an audio track in a local video.");
    if (manual) core.osd(summary());
    return;
  }
  loaded = true;
  const value = key => (preferences.get(key) || "").trim();
  const path = key => value(key).startsWith("~/") ? utils.resolvePath(value(key)) : value(key);
  const request = {
    ...media, position: Math.max(0, position() - 1000), sequence: 0, installSpeech,
    dataDirectory: utils.resolvePath("@data/"),
    outputDirectory: path("outputDirectory"),
    target: value("target"),
    source: value("source"),
    detector: ["auto", "tiny"].includes(value("detector")) ? value("detector") : "apple",
    recognizer: ["tiny", "external"].includes(value("recognizer")) ? value("recognizer") : "apple",
    translator: value("translator"),
    recognizerPath: value("recognizer") === "external" ? path("recognizerPath") : "",
    translatorPath: value("translator") === "external" ? path("translatorPath") : "",
    ffmpeg: path("ffmpeg")
  };
  const control = "@tmp/subtitler-" + Date.now() + "-" + Math.random().toString(36).slice(2) + ".json";
  const job = { request, control, status: control + ".status", initialSID: mpv.getString("sid"), count: -1 };
  active = job;
  summary = () => text("Detecting spoken language...");
  let ticks = 0;
  try {
    file.write(control, JSON.stringify(request));
    job.timer = setInterval(() => {
      if (active !== job) return clearInterval(job.timer);
      try {
        ticks++;
        if (job.count < 0 || ticks % 4 === 0) refresh(job);
        if (active === job && ticks % 30 === 0) file.write(control, JSON.stringify(request));
      } catch (error) { fail(job, String(error)); }
    }, 150);

    utils.exec(helper, [utils.resolvePath(control)]).then(result => {
      if (active !== job) {
        removeTemporary(job.status);
        return;
      }
      refresh(job);
      if (active !== job) return;
      const stderr = result.stderr || "";
      const reason = /dyld|Library not loaded|code signature/i.test(stderr) ? "loader" :
        /Fatal error|assertion failed/i.test(stderr) ? "runtime trap" :
        result.status === 75 ? "heartbeat" : "exit";
      fail(job, null, { template: "Helper exited unexpectedly ({0}).", arguments: [reason + " " + result.status] },
        reason + " " + result.status);
    }).catch(error => fail(job, String(error)));
  } catch (error) { fail(job, String(error)); }
}

function schedule(manual, installSpeech = false) {
  stop();
  // IINA registers timers asynchronously, so clearTimeout alone can miss a pending callback.
  const timer = setTimeout(() => {
    clearTimeout(timer);
    if (pending !== timer) return;
    pending = null;
    start(manual, installSpeech);
  }, 80);
  pending = timer;
}

function closeFile() {
  loaded = false;
  openedAt = 0;
  stop();
  attached = null;
  summary = () => text("Open a local video to begin.");
}

event.on("mpv.file-loaded", () => {
  loaded = true;
  openedAt = Date.now();
  checkAutoload();
  schedule(false);
});
event.on("mpv.sid.changed", checkAutoload);
event.on("mpv.aid.changed", () => {
  if (!loaded) return;
  detach();
  schedule(false);
});
event.on("mpv.seek", () => {
  const job = active;
  if (!job) return;
  if (job.seekTimer) clearTimeout(job.seekTimer);
  const timer = setTimeout(() => {
    clearTimeout(timer);
    if (active !== job || job.seekTimer !== timer) return;
    job.seekTimer = null;
    job.request.position = position();
    job.request.sequence++;
    try { file.write(job.control, JSON.stringify(job.request)); }
    catch (error) { fail(job, String(error)); }
  }, 150);
  job.seekTimer = timer;
});
for (const name of ["mpv.start-file", "mpv.end-file", "mpv.shutdown", "iina.window-will-close"]) {
  event.on(name, closeFile);
}

let menuLanguage;
function updateMenu() {
  const language = preferences.get("uiLanguage") || "en";
  if (menuLanguage === language) return;
  if (menuLanguage) menu.removeAllItems();
  menuLanguage = language;
  menu.addItem(menu.item(text("Generate or resume subtitles"), () => schedule(true)));
  menu.addItem(menu.item(text("Download Apple Speech model and resume"), () => {
    if (!["tiny", "external"].includes(preferences.get("recognizer"))) schedule(true, true);
    else core.osd(text("Select Apple Speech in Subtitler preferences first."));
  }));
  menu.addItem(menu.item(text("Show subtitle progress"), () => core.osd(summary())));
  menu.addItem(menu.item(text("Stop and keep progress"), () => {
    if (active || pending !== null) {
      stop();
      summary = () => text("Stopped. Completed sections are saved.");
      core.osd(summary());
    }
  }));
}
updateMenu();
event.on("iina.menu-update", updateMenu);
