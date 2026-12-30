"use strict";

// The settings web view can only exchange preferences. One global instance
// handles explicit requests across player windows. Playback never downloads.
const { preferences, utils } = iina;
const entry = new Error().sourceURL;
const helper = entry && entry.startsWith("file://")
  ? decodeURIComponent(entry.slice(7)).replace(/\/models\.js$/, "/bin/subtitler")
  : utils.resolvePath("@data/").replace(/\/\.data\/([^/]+)\/?$/, "/$1.iinaplugin/bin/subtitler");
let busy = false;
if (!preferences.get("modelRequest") && (preferences.get("modelStatus") || "").startsWith("loading:")) {
  preferences.set("modelStatus", preferences.get("modelStatus").replace("loading:", "failed:"));
}
setInterval(async () => {
  if (busy) return;
  const key = preferences.get("modelRequest");
  if (!["lid", "en", "ko", "ja", "zh"].includes(key)) return;
  busy = true;
  preferences.set("modelStatus", "loading:" + key);
  preferences.set("modelRequest", "");
  try {
    const result = await utils.exec(helper, ["--install", key, utils.resolvePath("@data/")]);
    preferences.set("modelStatus", (result.status === 0 ? "ready:" : "failed:") + key);
    if (result.status !== 0) {
      const code = (result.stdout || "").trim();
      const category = /^[A-Za-z.]+ -?[0-9]+$/.test(code) ? code : "exit " + result.status;
      preferences.set("lastFault", new Date().toISOString() + " | download | " + key + " | " + category);
    }
  } catch (_) {
    preferences.set("lastFault", new Date().toISOString() + " | download | launch");
    preferences.set("modelStatus", "failed:" + key);
  } finally {
    busy = false;
    preferences.sync();
  }
}, 1000);
