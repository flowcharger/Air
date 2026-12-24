// What Air adds to every page. The engine parts GeckoView had built in (saved sign-ins, website notifications,
// Global Privacy Control, fingerprint protection) are done here for ArkWeb. `ask` talks to the browser.
(function () {
  "use strict";
  var top_ = window.top === window;

  if (cfg.gpc) {
    try { Object.defineProperty(Navigator.prototype, "globalPrivacyControl", { configurable: true, enumerable: true, get: function () { return true; } }); } catch (e) {}
  }

  // Fingerprinting protection: common answers in place of this phone's own, and canvas readings that change per visit.
  if (cfg.fp) {
    var same = function (proto, name, value) {
      try { if (name in proto) Object.defineProperty(proto, name, { configurable: true, enumerable: true, get: function () { return value; } }); } catch (e) {}
    };
    same(Navigator.prototype, "hardwareConcurrency", 4);
    same(Navigator.prototype, "deviceMemory", 4);
    same(Navigator.prototype, "plugins", []);
    try { delete Navigator.prototype.getBattery; } catch (e) {}
    var seed = (Math.random() * 4294967296) >>> 0;
    var noise = function (image) {
      var d = image.data, x = seed;
      for (var i = 0; i < d.length; i += 4 * 97) {
        x = (x * 1664525 + 1013904223) >>> 0;
        if (d[i + 3]) d[i + (x % 3)] ^= 1;
      }
      return image;
    };
    try {
      var P = CanvasRenderingContext2D.prototype, read = P.getImageData, put = P.putImageData;
      P.getImageData = function () { return noise(read.apply(this, arguments)); };
      var C = HTMLCanvasElement.prototype;
      ["toDataURL", "toBlob"].forEach(function (n) {
        var real = C[n];
        C[n] = function () {
          var c = this;
          try {
            if (this.width && this.height && this.width * this.height < 4e6) {
              c = document.createElement("canvas");
              c.width = this.width; c.height = this.height;
              var g = c.getContext("2d");
              g.drawImage(this, 0, 0);
              put.call(g, noise(read.call(g, 0, 0, c.width, c.height)), 0, 0);
            }
          } catch (e) { c = this; }
          return real.apply(c, arguments);
        };
      });
      ["WebGLRenderingContext", "WebGL2RenderingContext"].forEach(function (n) {
        if (!window[n]) return;
        var real = window[n].prototype.getParameter;
        window[n].prototype.getParameter = function (k) {
          if (k === 37445) return "Google Inc.";
          if (k === 37446) return "ANGLE (Generic)";
          return real.apply(this, arguments);
        };
      });
    } catch (e) {}
  }

  // Saved sign-ins. The page is only told a password after the person taps it in Air's own bar.
  if (top_ && cfg.logins) {
    var last = "";
    var filled = function (el) { return el && el.value && !el.disabled; };
    var userFor = function (pass) {
      var list = Array.prototype.slice.call((pass.form || document).querySelectorAll("input"));
      var best = null;
      for (var i = 0; i < list.length && list[i] !== pass; i++) {
        if (/^(text|email|tel|)$/.test(list[i].type) && list[i].offsetParent !== null) best = list[i];
      }
      return best;
    };
    var capture = function (root) {
      try {
        var all = Array.prototype.slice.call((root || document).querySelectorAll("input[type=password]")).filter(filled);
        if (!all.length) return;
        // Changing a password: the new one is what counts.
        var p = all.filter(function (e) { return /new/.test(e.autocomplete || ""); })[0] || all[all.length > 2 ? 1 : 0];
        var u = userFor(p), key = (u ? u.value : "") + "\n" + p.value;
        if (key === last) return;
        last = key;
        ask({ m: "login", user: u ? u.value : "", pass: p.value });
      } catch (e) {}
    };
    addEventListener("submit", function (e) { capture(e.target); }, true);
    addEventListener("keydown", function (e) { if (e.key === "Enter" && e.target && e.target.type === "password") capture(e.target.form); }, true);
    addEventListener("click", function (e) {
      var b = e.target && e.target.closest && e.target.closest("button,input[type=submit],[role=button]");
      if (b) capture(b.form);
    }, true);
    addEventListener("focusin", function (e) {
      var t = e.target;
      if (!t || t.tagName !== "INPUT") return;
      var scope = t.form || document;
      if (t.type === "password" || (/^(text|email|tel)$/.test(t.type) && scope.querySelector("input[type=password]"))) ask({ m: "field" });
    }, true);
  }

  // Website notifications: ArkWeb has none, so Air shows them through the system.
  if (window.isSecureContext && typeof window.Notification === "undefined") {
    var state = cfg.notify === 1 ? "granted" : cfg.notify === 2 ? "denied" : "default";
    var waiting = [];
    var Note = function (title, o) {
      if (!(this instanceof Note)) throw new TypeError("Please use the 'new' operator");
      o = o || {};
      this.title = String(title); this.body = String(o.body || ""); this.tag = String(o.tag || ""); this.data = o.data;
      this.onclick = this.onclose = this.onerror = this.onshow = null;
      var self = this;
      if (state === "granted") {
        ask({ m: "notify", title: this.title, body: this.body, tag: this.tag });
        setTimeout(function () { if (self.onshow) self.onshow(new Event("show")); }, 0);
      } else setTimeout(function () { if (self.onerror) self.onerror(new Event("error")); }, 0);
    };
    Note.prototype.close = function () {};
    Note.prototype.addEventListener = function (n, f) { this["on" + n] = f; };
    Note.prototype.removeEventListener = function (n) { this["on" + n] = null; };
    Object.defineProperty(Note, "permission", { get: function () { return state; } });
    Note.maxActions = 0;
    Note.requestPermission = function (cb) {
      return new Promise(function (done) {
        var end = function (v) { if (cb) cb(v); done(v); };
        if (state !== "default" || !top_) return end(state);
        waiting.push(end);
        if (waiting.length === 1) ask({ m: "askNotify" });
      });
    };
    addEventListener("airnotify", function () {
      var v = Number(ask({ m: "notifyState" }));
      state = v === 1 ? "granted" : v === 2 ? "denied" : "default";
      waiting.splice(0).forEach(function (f) { f(state); });
    });
    window.Notification = Note;
  }

  // Installable web apps, and the page's own icon.
  if (top_) {
    addEventListener("DOMContentLoaded", function () {
      var m = document.querySelector("link[rel=manifest]");
      ask({ m: "page", manifest: m ? m.href : "", lang: document.documentElement.lang || "" });
      // Only a site that wants to run as an app gets the install button.
      if (m && /^https?:/.test(m.href)) {
        fetch(m.href, { credentials: m.crossOrigin === "use-credentials" ? "include" : "omit" }).then(function (r) { return r.json(); }).then(function (j) {
          if (/^(standalone|fullscreen|minimal-ui)$/.test(j && j.display)) { ask({ m: "app" }); }
        }).catch(function () {});
      }
    });
  }
})();
