importScripts("lib.js");
self.log = [];
chrome.runtime.onInstalled.addListener(d => log.push("installed:" + d.reason));
chrome.runtime.onMessage.addListener((m, s, reply) => {
  if (m.hello) { setTimeout(() => reply({ got: m.hello, tab: s.tab && s.tab.id, frame: s.frameId === 0 ? 0 : "sub" }), 5); return true; }
});
chrome.runtime.onConnect.addListener(p => { p.onMessage.addListener(m => p.postMessage({ echo: "e" + m.n })); p.onDisconnect.addListener(() => log.push("disc")); });
chrome.tabs.onUpdated.addListener((id, c) => { if (c.status) log.push("tab:" + c.status); });
chrome.contextMenus.create({ id: "m", title: "Look up %s", contexts: ["selection"] });
chrome.contextMenus.onClicked.addListener(i => log.push("menu:" + i.selectionText));
chrome.alarms.onAlarm.addListener(a => log.push("alarm:" + a.name));
chrome.webRequest.onBeforeRequest.addListener(d => ({ cancel: d.url.includes("learn") }), { urls: ["https://site.test/*"] }, ["blocking"]);
