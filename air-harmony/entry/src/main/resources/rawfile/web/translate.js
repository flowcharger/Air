// Air's page translator (GeckoView's own is not in ArkWeb). Text goes out in small batches, visible part first, and is put
// back into the same text nodes, so the page keeps its layout, links and buttons. Called as (command, id, texts).
(function (cmd, id, texts) {
  "use strict";
  var W = window, S = W.__airTr;
  var ask = function (o) { try { return airExt.page(JSON.stringify(o)); } catch (e) { return ""; } };
  if (cmd === "result") { if (S) S.got(id, texts); return "ok"; }
  if (cmd === "undo") {
    if (!S) return "ok";
    S.stop = true; S.see.disconnect();
    S.done.forEach(function (old, n) { if (n.nodeValue === old[1]) n.nodeValue = old[0]; });
    delete W.__airTr;
    return "ok";
  }
  if (S || !document.body) return "ok";
  var SKIP = /^(SCRIPT|STYLE|NOSCRIPT|TEXTAREA|CODE|PRE|KBD|SVG|MATH|INPUT|SELECT)$/i;
  S = { stop: false, done: new Map(), sent: new Map(), next: 1 };
  Object.defineProperty(W, "__airTr", { value: S, configurable: true });
  var queue = [], timer = 0, busy = 0;
  var add = function (root) {
    if (root.nodeType === 3) return one(root);
    if (root.nodeType !== 1) return;
    var w = document.createTreeWalker(root, 4, null), n;
    while ((n = w.nextNode())) one(n);
  };
  var one = function (n) {
    var had = S.done.get(n);
    if (had && had[1] === n.nodeValue) return;
    if (!/\p{L}{2}/u.test(n.nodeValue)) return;
    for (var e = n.parentElement; e; e = e.parentElement) {
      if (SKIP.test(e.tagName) || e.translate === false || e.isContentEditable) return;
    }
    if (queue.indexOf(n) < 0) queue.push(n);
  };
  var near = function (n) {
    var r = n.parentElement ? n.parentElement.getBoundingClientRect() : { top: 1e9 };
    return r.top < -50 ? 1e6 - r.top : r.top;
  };
  var pump = function () {
    timer = 0;
    if (S.stop) return;
    if (queue.length > 1) {
      var place = new Map(queue.map(function (n) { return [n, near(n)]; }));
      queue.sort(function (a, b) { return place.get(a) - place.get(b); });
    }
    while (queue.length && busy < 3) {
      var nodes = [], size = 0;
      while (queue.length && nodes.length < 40 && size < 2500) {
        var n = queue.shift();
        if (!n.isConnected) continue;
        nodes.push([n, n.nodeValue]); size += n.nodeValue.length;
      }
      if (!nodes.length) break;
      busy++;
      S.sent.set(S.next, nodes);
      ask({ m: "translate", id: S.next++, texts: nodes.map(function (x) { return x[1].trim().slice(0, 3000); }) });
    }
  };
  var soon = function () { if (!timer && !S.stop) timer = setTimeout(pump, 60); };
  S.got = function (i, out) {
    var nodes = S.sent.get(i);
    S.sent.delete(i);
    if (nodes) busy--;
    if (nodes && out && !S.stop) nodes.forEach(function (x, k) {
      if (typeof out[k] !== "string" || x[0].nodeValue !== x[1]) return;
      var v = /^\s*/.exec(x[1])[0] + out[k] + /\s*$/.exec(x[1])[0];
      S.done.set(x[0], [x[1], v]);
      x[0].nodeValue = v;
    });
    if (out) soon(); else { S.stop = true; }
  };
  S.see = new MutationObserver(function (list) {
    list.forEach(function (m) {
      if (m.type === "characterData") one(m.target);
      else m.addedNodes.forEach(add);
    });
    if (queue.length) soon();
  });
  S.see.observe(document.body, { childList: true, characterData: true, subtree: true });
  add(document.body);
  pump();
  return "ok";
})
