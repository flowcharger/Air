"use strict";
const { contextBridge, ipcRenderer } = require("electron");

// The only things the browser window's page may ask of the app.
const INVOKE = new Set([
  "store:get", "store:set", "history:add", "history:clear", "downloads:list", "downloads:open", "downloads:show",
  "downloads:clear", "blocked:get", "site:shred", "sites:get", "sites:set", "sites:reset", "news:fetch", "bm:export", "bm:import", "page:pdf", "page:png", "page:thumb", "bg:pick", "app:info", "win:fullscreen",
  "settings:apply", "perm:answer", "private:clear"
]);
const ON = new Set(["shortcut", "open-url", "blocked", "download", "perm:ask", "fullscreen", "theme"]);

contextBridge.exposeInMainWorld("air", {
  invoke: (ch, ...a) => (INVOKE.has(ch) ? ipcRenderer.invoke(ch, ...a) : Promise.reject(new Error("blocked"))),
  on: (ch, cb) => {
    if (ON.has(ch)) ipcRenderer.on(ch, (_e, ...a) => cb(...a));
  },
  newtabUrl: () => ipcRenderer.sendSync("app:newtab-url")
});
