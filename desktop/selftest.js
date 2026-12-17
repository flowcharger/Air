"use strict";
// Smoke test, run with:  AIR_TEST=1 xvfb-run -a npx electron . --no-sandbox
// Drives the real window through its own buttons and reports what happened.
const fs = require("fs");
const path = require("path");
module.exports = (getWin, app) => {
  const out = [];
  const log = (s) => { out.push(s); console.log("[selftest] " + s); };
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  (async () => {
    let win = getWin();
    while (!win) { await sleep(50); win = getWin(); }
    const wc = win.webContents;
    wc.on("console-message", (_e, level, msg, line, src) => { if (level >= 0) log(`console error: ${msg} (${path.basename(src)}:${line})`); });
    await sleep(1800);
    const js = (code) => wc.executeJavaScript(code, true);
    const srv = require("http").createServer((q, r) => { r.setHeader("content-type", "text/html"); r.end("<title>Hello Air</title><body style=\"font:30px sans-serif\"><h1>Hello from the test page</h1><a href=\"/x\">a link</a>"); }).listen(0, "127.0.0.1");
    await sleep(100);
    const port = srv.address().port;
    try {
      // first run shows the language picker
      log("picker visible: " + (await js(`!document.getElementById('lang').hidden`)));
      await js(`document.querySelector('.lc[data-l="ar"]').click(); document.getElementById('langgo').click();`);
      await sleep(800);
      log("tabs after start: " + (await js(`document.querySelectorAll('.tab').length`)));
      await js(`document.getElementById('plus').click()`);
      await sleep(300);
      log("tabs after +: " + (await js(`document.querySelectorAll('.tab').length`)));
      // navigate by the address bar
      await js(`(() => { const a = document.getElementById('address'); a.focus(); a.value = 'http://127.0.0.1:${port}/'; a.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true })); })()`);
      await sleep(1500);
      log("title: " + (await js(`document.querySelector('.tab.active .title').textContent`)));
      // groups
      await js(`document.querySelector('.gbox.blank').click()`);
      await sleep(300);
      log("group boxes filled: " + (await js(`document.querySelectorAll('.gbox:not(.blank)').length`)) + ", grouped tabs: " + (await js(`document.querySelectorAll('.tab.grouped').length`)));
      await js(`document.getElementById('star').click()`); await sleep(300);
      log("bookmark saved: " + (await js(`document.getElementById('star').classList.contains('on') && document.querySelectorAll('.bm').length`)));
      log("star usable on http page: " + (await js(`!document.getElementById('star').classList.contains('off')`)));
      // private
      await js(`document.getElementById('eye').click()`);
      await sleep(900);
      log("private mode: " + (await js(`document.body.classList.contains('priv')`)) + ", tabs shown: " + (await js(`document.querySelectorAll('.tab').length`)) + ", mark: " + (await js(`document.querySelector('.tab .mark').textContent.trim()`)));
      await js(`document.getElementById('eye').click()`);
      await sleep(600);
      log("back to normal, tabs shown: " + (await js(`document.querySelectorAll('.tab').length`)));
      fs.writeFileSync((process.env.AIR_SHOT || path.join(__dirname, 'selftest.png')).replace('.png', '-main.png'), (await wc.capturePage()).toPNG());
      const shot = async (n) => fs.writeFileSync((process.env.AIR_SHOT || path.join(__dirname, 'selftest.png')).replace('.png', '-' + n + '.png'), (await wc.capturePage()).toPNG());
      await js(`document.getElementById('menu').click()`); await sleep(300); await shot('menu'); await js(`document.getElementById('menu').click()`);
      await js(`document.getElementById('site').click()`); await sleep(400); await shot('gear'); await js(`document.getElementById('site').click()`);
      await js(`document.getElementById('counter').click()`); await sleep(900); await shot('overview');
      log("overview cards: " + (await js(`document.querySelectorAll('.tcard').length`)));
      await js(`document.getElementById('ovx').click()`); await sleep(200);
      await js(`document.getElementById('plus').click()`); await sleep(700); await shot('home'); await js(`document.getElementById('menu').click()`); await sleep(200); await js(`document.querySelector('#pop [data-act=settings]').click()`); await sleep(300); await js(`document.querySelector('[data-page=general]').click()`); await sleep(300); await shot('settings'); await js(`document.getElementById('shx').click()`);
      log("home tiles: " + (await js(`document.querySelectorAll('.tilecell').length`)));
      // menu, site panel, settings
      await js(`document.getElementById('menu').click()`);
      await sleep(200);
      log("menu items: " + (await js(`document.querySelectorAll('#pop .item, #pop .tile').length`)));
      await js(`document.querySelector('#pop [data-act="settings"]').click()`);
      await sleep(300);
      log("settings rows: " + (await js(`document.querySelectorAll('#sheet .srow').length`)));
      await js(`document.getElementById('shx').click(); document.getElementById('site').click()`);
      await sleep(300);
      log("site panel: " + (await js(`document.querySelector('#pop .host') ? document.querySelector('#pop .host').textContent : 'none'`)));
      // close until empty: a fresh tab must appear
      await js(`document.body.dispatchEvent(new MouseEvent('mousedown', {bubbles:true}))`);
      for (let i = 0; i < 4; i++) { await js(`(document.querySelector('.tab .x')||{click(){}}).click()`); await sleep(150); }
      log("tabs after closing all: " + (await js(`document.querySelectorAll('.tab').length`)));
      await sleep(1500);
      const last = await wc.capturePage();
      const f = process.env.AIR_SHOT || path.join(__dirname, "selftest.png");
      fs.writeFileSync(f, last.toPNG());
      log("screenshot: " + f);
    } catch (e) { log("FAILED: " + e.message); }
    fs.writeFileSync(path.join(__dirname, "selftest.log"), out.join("\n"));
    srv.close(); app.exit(0);
  })();
};
