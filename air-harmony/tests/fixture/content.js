const top_ = window.top === window;
document.documentElement.setAttribute("data-shared", shared());
chrome.runtime.sendMessage({ hello: top_ ? "top" : "frame" }, r => document.documentElement.setAttribute("data-reply", JSON.stringify(r)));
chrome.runtime.onMessage.addListener((m, s, reply) => { if (m.ping) { reply({ pong: m.ping, top: top_, from: s.id === chrome.runtime.id }); } });
const port = chrome.runtime.connect({ name: "p" });
port.onMessage.addListener(m => { document.documentElement.setAttribute("data-port", m.echo); });
port.postMessage({ n: top_ ? 1 : 2 });
chrome.storage.onChanged.addListener((c, a) => document.documentElement.setAttribute("data-changed", a + ":" + JSON.stringify(c)));
