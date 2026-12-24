// The chrome.* / browser.* objects extensions use, built on Air's bridge (window.airExt).
// ArkWeb has no extension support of its own, so this file and ext/ExtHost.ts are Air's.
//
// The text below is one function expression: (token, kind, boot) => context or null.
// kind is "content" (inside a web page) or "page" (background, pop-up, options). The token proves to
// the app which extension is calling; it never leaves this closure, so a web page cannot use the bridge.
(function (token, kind, boot) {
  "use strict";
  var W = window;
  var bridge = W.airExt;
  if (!bridge || typeof bridge.call !== "function") return null;
  var J = JSON, stringify = J.stringify, parse = J.parse;
  var send = bridge.call.bind(bridge);
  var P = Promise, later = W.setTimeout.bind(W), every = W.setInterval.bind(W);
  var isTop = W.top === W, ctx = 0, seq = 0, pending = new Map(), subs = {}, ports = new Map(), alive = true;

  function call(o) {
    if (!alive) throw new Error("Extension context invalidated.");
    var r = send(token, ctx, stringify(o));
    return r ? parse(r) : {};
  }
  var hello = call({ m: "hello", kind: kind, url: String(location.href), top: isTop, po: String(performance.timeOrigin) });
  if (!hello.ctx) return null;
  ctx = hello.ctx;

  var lastError = null;
  function fail(e) { return new Error(e || "Unknown error"); }
  function quiet(p) { p.catch(function () {}); return p; }

  function request(name, args) {
    return new P(function (ok, no) {
      var id = ++seq;
      pending.set(id, [ok, no]);
      var r;
      try { r = call({ m: "api", id: id, name: name, args: args }); } catch (e) { pending.delete(id); no(e); return; }
      settle(id, r);
      wake();
    });
  }
  function settle(id, r) {
    if (r.w) return;
    var p = pending.get(id);
    if (!p) return;
    pending.delete(id);
    if (r.e !== undefined) p[1](fail(r.e)); else p[0](r.v === null ? undefined : r.v);
  }
  /** Both styles at once: a promise, or a callback in the last argument with runtime.lastError. */
  function withCallback(p, cb) {
    if (typeof cb !== "function") return p;
    p.then(function (v) { cb(v); }, function (e) {
      lastError = { message: e.message };
      try { cb(); } finally { lastError = null; }
    }).catch(function (e) { later(function () { throw e; }, 0); });
    return undefined;
  }
  function split(args) {
    var a = Array.prototype.slice.call(args), cb = null;
    while (a.length && a[a.length - 1] === undefined) a.pop();
    if (typeof a[a.length - 1] === "function") cb = a.pop();
    return { a: a, cb: cb };
  }
  function api(name, fix) {
    return function () {
      var s = split(arguments);
      if (fix) s.a = fix(s.a);
      return withCallback(request(name, s.a), s.cb);
    };
  }

  // ---- events ----
  function Event_(name) {
    var list = [];
    subs[name] = { fire: function (args) {
      var out = [];
      list.slice().forEach(function (l) {
        try { out.push(l[0].apply(null, args)); } catch (e) { later(function () { throw e; }, 0); }
      });
      return out;
    }, list: list };
    return {
      addListener: function (f, filter, extra) {
        if (typeof f !== "function" || list.some(function (l) { return l[0] === f; })) return;
        list.push([f, filter]);
        call({ m: "sub", name: name, filter: filter && typeof filter === "object" ? filter : null, extra: Array.isArray(extra) ? extra : [] });
        wake();
      },
      removeListener: function (f) {
        for (var i = 0; i < list.length; i++) if (list[i][0] === f) { list.splice(i, 1); break; }
        if (!list.length && alive) call({ m: "unsub", name: name });
      },
      hasListener: function (f) { return list.some(function (l) { return l[0] === f; }); },
      hasListeners: function () { return list.length > 0; },
      addRules: function () {}, removeRules: function () {}, getRules: function () {}
    };
  }

  // ---- messages ----
  function onMessage(m) {
    var ev = subs["runtime.onMessage"], answered = false, waiting = false;
    function reply(state, v) {
      if (answered) return;
      answered = true;
      try { call({ m: "reply", mid: m.mid, state: state, v: v === undefined ? null : v }); } catch (e) {}
    }
    ev.list.slice().forEach(function (l) {
      try {
        var r = l[0](m.msg, m.sender, function (v) { reply("value", v); });
        if (r === true) waiting = true;
        else if (r && typeof r.then === "function") {
          waiting = true;
          r.then(function (v) { reply("value", v); }, function (e) { reply("error", String(e && e.message || e)); });
        }
      } catch (e) { later(function () { throw e; }, 0); }
    });
    if (!waiting) reply("none");
  }
  function Port(pid, name, sender) {
    var msg = [], dis = [], open = true;
    function ev(list) {
      return {
        addListener: function (f) { if (list.indexOf(f) < 0) list.push(f); },
        removeListener: function (f) { var i = list.indexOf(f); if (i >= 0) list.splice(i, 1); },
        hasListener: function (f) { return list.indexOf(f) >= 0; },
        hasListeners: function () { return list.length > 0; }
      };
    }
    var port = {
      name: name, sender: sender, onMessage: ev(msg), onDisconnect: ev(dis),
      postMessage: function (v) {
        if (!open) throw new Error("Attempting to use a disconnected port object");
        call({ m: "post", pid: pid, v: v === undefined ? null : v });
      },
      disconnect: function () {
        if (!open) return;
        open = false;
        ports.delete(pid);
        call({ m: "disc", pid: pid });
      }
    };
    function run(list, args) {
      list.slice().forEach(function (f) { try { f.apply(null, args); } catch (e) { later(function () { throw e; }, 0); } });
    }
    ports.set(pid, {
      message: function (v) { run(msg, [v, port]); },
      gone: function (err) {
        open = false;
        ports.delete(pid);
        if (err) { lastError = { message: err }; port.error = lastError; }
        try { run(dis, [port]); } finally { lastError = null; }
      }
    });
    wake();
    return port;
  }

  function deliver(e) {
    switch (e.t) {
      case "r": settle(e.id, e); break;
      case "ev": if (subs[e.name]) subs[e.name].fire(e.args); break;
      case "req":
        var out = subs[e.name] ? subs[e.name].fire(e.args) : [];
        P.all(out).then(function (l) {
          l = l.filter(function (x) { return x && typeof x === "object"; });
          call({ m: "verdict", rid: e.rid, cancel: l.some(function (x) { return x.cancel === true; }),
            redirect: (l.find(function (x) { return x.redirectUrl; }) || {}).redirectUrl || "" });
        }).catch(function () {});
        break;
      case "msg": onMessage(e); break;
      case "conn": subs["runtime.onConnect"].fire([Port(e.pid, e.name, e.sender)]); break;
      case "port": if (ports.has(e.pid)) ports.get(e.pid).message(e.v); break;
      case "gone": if (ports.has(e.pid)) ports.get(e.pid).gone(e.e); break;
      case "dead": alive = false; break;
    }
  }
  function drain() {
    if (!alive) return;
    var r;
    try { r = call({ m: "poll" }); } catch (e) { return; }
    (r.q || []).forEach(function (e) {
      try { deliver(e); } catch (x) { later(function () { throw x; }, 0); }
    });
    if (r.more) later(drain, 0);
  }
  // The app nudges the top frame when something is waiting. Frames inside a page can't be reached that way, so
  // they look for themselves: often while they wait for an answer, now and then otherwise.
  W.addEventListener("airx", function (e) { e.stopImmediatePropagation(); drain(); }, true);
  var timer = 0;
  function wake() {
    if (isTop || timer) return;
    timer = later(function () {
      timer = 0;
      drain();
      if (alive && (pending.size || ports.size || Object.keys(subs).some(function (k) { return subs[k].list.length; }))) wake();
    }, pending.size ? 40 : 350);
  }
  W.addEventListener("pagehide", function (e) {
    if (e.persisted) return;
    // Only for frames: when a whole page goes, the next one's "hello" clears everything it left behind.
    if (!isTop) { try { call({ m: "bye" }); } catch (x) {} }
    alive = false;
  });
  W.addEventListener("pageshow", function (e) { if (e.persisted && alive) drain(); });

  // ---- chrome.* ----
  var isPage = kind === "page";
  var c = {}, manifest = boot.manifest, base = boot.base;
  function group(ns, methods, events, consts) {
    var o = consts || {};
    methods.forEach(function (n) { o[n] = api(ns + "." + n); });
    (events || []).forEach(function (n) { o[n] = Event_(ns + "." + n); });
    return o;
  }
  function getURL(p) { return base + String(p || "").replace(/^\//, ""); }
  function targetArgs(args) {
    // sendMessage([extensionId], message, [options])
    var a = args.slice();
    if (a.length > 1 && (a[0] === null || a[0] === undefined || (typeof a[0] === "string" && a.length > 2) ||
      (typeof a[0] === "string" && a[0].length === 32 && /^[a-p]+$/.test(a[0])))) return { id: a[0], msg: a[1] };
    return { id: "", msg: a[0] };
  }
  var runtime = c.runtime = group("runtime", isPage ? ["getPlatformInfo", "getBrowserInfo", "openOptionsPage", "setUninstallURL", "requestUpdateCheck",
    "sendNativeMessage", "getContexts", "getBackgroundPage"] : ["getPlatformInfo"], ["onMessage", "onConnect"].concat(isPage ? ["onInstalled", "onStartup", "onSuspend",
    "onSuspendCanceled", "onUpdateAvailable", "onMessageExternal", "onConnectExternal"] : []), {
    id: boot.id, getURL: getURL, getManifest: function () { return parse(stringify(manifest)); },
    OnInstalledReason: { INSTALL: "install", UPDATE: "update", CHROME_UPDATE: "chrome_update", SHARED_MODULE_UPDATE: "shared_module_update" },
    PlatformOs: { MAC: "mac", WIN: "win", ANDROID: "android", CROS: "cros", LINUX: "linux", OPENBSD: "openbsd" },
    ContextType: { BACKGROUND: "BACKGROUND", OFFSCREEN_DOCUMENT: "OFFSCREEN_DOCUMENT", POPUP: "POPUP", TAB: "TAB", SIDE_PANEL: "SIDE_PANEL" }
  });
  Object.defineProperty(runtime, "lastError", { get: function () { return lastError || undefined; }, enumerable: true });
  runtime.sendMessage = function () {
    var s = split(arguments), t = targetArgs(s.a);
    var p = request("runtime.sendMessage", [t.id || "", t.msg === undefined ? null : t.msg]);
    return s.cb ? withCallback(p, s.cb) : quiet(p);
  };
  runtime.connect = function (a, b) {
    var info = (typeof a === "object" ? a : b) || {};
    var r = call({ m: "connect", name: info.name || "", tab: -1, frame: -1 });
    return Port(r.pid, info.name || "", undefined);
  };
  if (isPage) {
    runtime.connectNative = function () {
      var r = call({ m: "connect", name: "", tab: -2, frame: -1 });
      return Port(r.pid, "", undefined);
    };
    runtime.reload = function () { request("runtime.reload", []); };
    runtime.getBackgroundPage = function (cb) { return withCallback(P.resolve(boot.background ? W : null), cb); };
  }

  function area(name) {
    var o = group("storage." + name, ["get", "set", "remove", "clear", "getBytesInUse", "getKeys", "setAccessLevel"], [],
      { QUOTA_BYTES: 1e12, QUOTA_BYTES_PER_ITEM: 1e12, MAX_ITEMS: 1e6, MAX_WRITE_OPERATIONS_PER_MINUTE: 1e6, MAX_WRITE_OPERATIONS_PER_HOUR: 1e6 });
    // get() with defaults: the defaults may hold values JSON drops, so they are filled in on this side.
    o.get = function () {
      var s = split(arguments), k = s.a[0];
      var keys = k === undefined || k === null ? null : typeof k === "string" ? [k] : Array.isArray(k) ? k : Object.keys(k);
      return withCallback(request("storage." + name + ".get", [keys]).then(function (v) {
        v = v || {};
        if (k && typeof k === "object" && !Array.isArray(k)) {
          for (var n in k) if (!(n in v) && k[n] !== undefined) v[n] = k[n];
        }
        return v;
      }), s.cb);
    };
    o.onChanged = Event_("storage." + name + ".onChanged");
    return o;
  }
  c.storage = { local: area("local"), sync: area("sync"), session: area("session"), managed: area("managed"), onChanged: Event_("storage.onChanged"),
    AccessLevel: { TRUSTED_CONTEXTS: "TRUSTED_CONTEXTS", TRUSTED_AND_UNTRUSTED_CONTEXTS: "TRUSTED_AND_UNTRUSTED_CONTEXTS" } };

  function message(key, sub) {
    if (key === "@@extension_id") return boot.id;
    if (key === "@@ui_locale") return boot.lang.replace("-", "_");
    if (key === "@@bidi_dir") return /^(ar|fa|he|ur)/.test(boot.lang) ? "rtl" : "ltr";
    if (key === "@@bidi_reversed_dir") return /^(ar|fa|he|ur)/.test(boot.lang) ? "ltr" : "rtl";
    if (key === "@@bidi_start_edge") return /^(ar|fa|he|ur)/.test(boot.lang) ? "right" : "left";
    if (key === "@@bidi_end_edge") return /^(ar|fa|he|ur)/.test(boot.lang) ? "left" : "right";
    var m = boot.messages[String(key).toLowerCase()];
    if (!m) return "";
    var subs_ = sub === undefined || sub === null ? [] : Array.isArray(sub) ? sub : [sub];
    var put = function (t) { return t.replace(/\$\$|\$(\d)/g, function (a, n) { return a === "$$" ? "$" : subs_[n - 1] === undefined ? "" : String(subs_[n - 1]); }); };
    return put(String(m.message || "").replace(/\$([a-z0-9_@]+)\$/gi, function (a, n) {
      for (var k in m.placeholders || {}) if (k.toLowerCase() === n.toLowerCase()) return m.placeholders[k].content || "";
      return a;
    }));
  }
  c.i18n = { getMessage: message, getUILanguage: function () { return boot.lang; },
    getAcceptLanguages: function (cb) { return withCallback(P.resolve([boot.lang, "en"]), cb); },
    detectLanguage: function (t, cb) { return withCallback(P.resolve({ isReliable: false, languages: [] }), cb); } };
  c.extension = { getURL: getURL, inIncognitoContext: !!hello.incognito, onMessage: runtime.onMessage, onRequest: Event_("extension.onRequest"),
    getBackgroundPage: function () { return boot.background ? W : null; }, getViews: function () { return [W]; }, sendMessage: runtime.sendMessage,
    isAllowedIncognitoAccess: function (cb) { return withCallback(P.resolve(false), cb); },
    isAllowedFileSchemeAccess: function (cb) { return withCallback(P.resolve(false), cb); } };
  if (!isPage) c.dom = { openOrClosedShadowRoot: function (e) { return e.shadowRoot; } };

  if (isPage) pageApis();
  function pageApis() {
    var code = function (a) {
      // executeScript/insertCSS: functions travel as text.
      var o = Object.assign({}, a[a.length - 1]);
      if (typeof o.func === "function" || typeof o.function === "function") {
        o.func = String(o.func || o.function);
        // A method written as "name() {}" is not an expression on its own.
        if (!/^(async\s+)?(function\b|\(|[\w$]+\s*=>)/.test(o.func)) o.func = o.func.replace(/^(async\s+)?/, "$1function ");
        delete o.function;
      }
      return a.length > 1 ? [a[0], o] : [o];
    };
    c.tabs = group("tabs", ["query", "get", "getCurrent", "create", "update", "remove", "reload", "duplicate", "goBack", "goForward",
      "captureVisibleTab", "removeCSS", "detectLanguage", "getZoom", "setZoom", "getZoomSettings", "setZoomSettings", "move", "group", "ungroup",
      "highlight", "discard", "toggleReaderMode"],
      ["onUpdated", "onActivated", "onCreated", "onRemoved", "onReplaced", "onMoved", "onAttached", "onDetached", "onHighlighted", "onZoomChange"],
      { TAB_ID_NONE: -1, TabStatus: { LOADING: "loading", COMPLETE: "complete", UNLOADED: "unloaded" } });
    c.tabs.executeScript = api("tabs.executeScript", code);
    c.tabs.insertCSS = api("tabs.insertCSS", code);
    c.tabs.sendMessage = function (tab, msg, opt) {
      var s = split(arguments), p = request("tabs.sendMessage", [tab, msg === undefined ? null : msg, s.a[2] || {}]);
      return s.cb ? withCallback(p, s.cb) : quiet(p);
    };
    c.tabs.connect = function (tab, info) {
      info = info || {};
      var r = call({ m: "connect", name: info.name || "", tab: tab, frame: typeof info.frameId === "number" ? info.frameId : -1 });
      return Port(r.pid, info.name || "", undefined);
    };
    c.scripting = group("scripting", ["removeCSS", "registerContentScripts", "unregisterContentScripts", "updateContentScripts",
      "getRegisteredContentScripts"], [], { ExecutionWorld: { ISOLATED: "ISOLATED", MAIN: "MAIN" } });
    c.scripting.executeScript = api("scripting.executeScript", code);
    c.scripting.insertCSS = api("scripting.insertCSS", code);
    c.windows = group("windows", ["get", "getCurrent", "getLastFocused", "getAll", "create", "update", "remove"],
      ["onFocusChanged", "onCreated", "onRemoved", "onBoundsChanged"], { WINDOW_ID_NONE: -1, WINDOW_ID_CURRENT: -2 });
    var act = function (ns) {
      return group(ns, ["setTitle", "getTitle", "setBadgeText", "getBadgeText", "setBadgeBackgroundColor", "getBadgeBackgroundColor",
        "setBadgeTextColor", "getBadgeTextColor", "setPopup", "getPopup", "enable", "disable", "isEnabled", "openPopup", "getUserSettings", "show", "hide"],
        ["onClicked", "onUserSettingsChanged"], { setIcon: function () { return withCallback(P.resolve(), split(arguments).cb); } });
    };
    c.action = act("action");
    c.browserAction = c.action;
    c.pageAction = c.action;
    c.sidePanel = group("sidePanel", ["open", "setOptions", "getOptions", "setPanelBehavior", "getPanelBehavior"]);
    c.alarms = group("alarms", ["get", "getAll", "clear", "clearAll"], ["onAlarm"]);
    c.alarms.create = function (n, i) {
      var s = split(arguments);
      return withCallback(request("alarms.create", typeof n === "string" ? [n, i || {}] : ["", n || {}]), s.cb);
    };
    var clicks = {};
    var menus = c.contextMenus = group("contextMenus", ["removeAll", "remove", "refresh"], ["onClicked", "onShown", "onHidden"], { ACTION_MENU_TOP_LEVEL_LIMIT: 6 });
    var made = 0;
    menus.create = function (o, cb) {
      o = Object.assign({}, o);
      if (o.id === undefined) o.id = "air-menu-" + (++made);
      if (typeof o.onclick === "function") { clicks[o.id] = o.onclick; delete o.onclick; }
      withCallback(request("contextMenus.create", [o]), typeof cb === "function" ? cb : function () {});
      return o.id;
    };
    menus.update = api("contextMenus.update", function (a) {
      var o = Object.assign({}, a[1]);
      if (typeof o.onclick === "function") { clicks[a[0]] = o.onclick; delete o.onclick; }
      return [a[0], o];
    });
    menus.onClicked.addListener(function (info, tab) { if (clicks[info.menuItemId]) clicks[info.menuItemId](info, tab); });
    c.menus = menus;
    c.cookies = group("cookies", ["get", "getAll", "set", "remove", "getAllCookieStores", "getPartitionKey"], ["onChanged"]);
    c.notifications = group("notifications", ["clear", "getAll", "getPermissionLevel"], ["onClicked", "onButtonClicked", "onClosed", "onPermissionLevelChanged", "onShowSettings"],
      { TemplateType: { BASIC: "basic", IMAGE: "image", LIST: "list", PROGRESS: "progress" } });
    c.notifications.create = api("notifications.create", function (a) { return typeof a[0] === "string" ? a : ["", a[a.length - 1]]; });
    c.notifications.update = api("notifications.update");
    c.permissions = group("permissions", ["contains", "getAll", "request", "remove"], ["onAdded", "onRemoved"]);
    c.webNavigation = group("webNavigation", ["getAllFrames", "getFrame"], ["onBeforeNavigate", "onCommitted", "onDOMContentLoaded", "onCompleted",
      "onErrorOccurred", "onHistoryStateUpdated", "onReferenceFragmentUpdated", "onCreatedNavigationTarget", "onTabReplaced"]);
    c.webRequest = group("webRequest", ["handlerBehaviorChanged"], ["onBeforeRequest", "onBeforeSendHeaders", "onSendHeaders", "onHeadersReceived",
      "onAuthRequired", "onResponseStarted", "onBeforeRedirect", "onCompleted", "onErrorOccurred"],
      { MAX_HANDLER_BEHAVIOR_CHANGED_CALLS_PER_10_MINUTES: 20, OnBeforeSendHeadersOptions: { REQUEST_HEADERS: "requestHeaders", BLOCKING: "blocking", EXTRA_HEADERS: "extraHeaders" },
        OnHeadersReceivedOptions: { BLOCKING: "blocking", EXTRA_HEADERS: "extraHeaders", RESPONSE_HEADERS: "responseHeaders" },
        ResourceType: { MAIN_FRAME: "main_frame", SUB_FRAME: "sub_frame", STYLESHEET: "stylesheet", SCRIPT: "script", IMAGE: "image", FONT: "font", OBJECT: "object",
          XMLHTTPREQUEST: "xmlhttprequest", PING: "ping", CSP_REPORT: "csp_report", MEDIA: "media", WEBSOCKET: "websocket", OTHER: "other" } });
    c.declarativeNetRequest = group("declarativeNetRequest", ["updateDynamicRules", "getDynamicRules", "updateSessionRules", "getSessionRules",
      "updateEnabledRulesets", "getEnabledRulesets", "updateStaticRules", "getDisabledRuleIds", "getAvailableStaticRuleCount", "isRegexSupported",
      "getMatchedRules", "setExtensionActionOptions", "testMatchOutcome"], ["onRuleMatchedDebug"], {
      DYNAMIC_RULESET_ID: "_dynamic", SESSION_RULESET_ID: "_session", GUARANTEED_MINIMUM_STATIC_RULES: 1e6, MAX_NUMBER_OF_DYNAMIC_RULES: 1e6,
      MAX_NUMBER_OF_DYNAMIC_AND_SESSION_RULES: 1e6, MAX_NUMBER_OF_UNSAFE_DYNAMIC_RULES: 1e6, MAX_NUMBER_OF_SESSION_RULES: 1e6, MAX_NUMBER_OF_REGEX_RULES: 1e6,
      MAX_NUMBER_OF_STATIC_RULESETS: 1000, MAX_NUMBER_OF_ENABLED_STATIC_RULESETS: 1000,
      RuleActionType: { BLOCK: "block", REDIRECT: "redirect", ALLOW: "allow", UPGRADE_SCHEME: "upgradeScheme", MODIFY_HEADERS: "modifyHeaders", ALLOW_ALL_REQUESTS: "allowAllRequests" },
      ResourceType: c.webRequest.ResourceType, HeaderOperation: { APPEND: "append", SET: "set", REMOVE: "remove" }, DomainType: { FIRST_PARTY: "firstParty", THIRD_PARTY: "thirdParty" } });
    c.downloads = group("downloads", ["download", "search", "cancel", "pause", "resume", "erase", "open", "show", "showDefaultFolder", "removeFile", "setShelfEnabled", "setUiOptions"],
      ["onCreated", "onChanged", "onErased", "onDeterminingFilename"]);
    c.bookmarks = group("bookmarks", ["get", "getChildren", "getRecent", "getTree", "getSubTree", "search", "create", "update", "remove", "removeTree", "move"],
      ["onCreated", "onRemoved", "onChanged", "onMoved", "onChildrenReordered", "onImportBegan", "onImportEnded"]);
    c.history = group("history", ["search", "getVisits", "addUrl", "deleteUrl", "deleteRange", "deleteAll"], ["onVisited", "onVisitRemoved"]);
    c.topSites = group("topSites", ["get"]);
    c.sessions = group("sessions", ["getRecentlyClosed", "restore", "getDevices"], ["onChanged"], { MAX_SESSION_RESULTS: 25 });
    c.search = group("search", ["query"]);
    c.management = group("management", ["getSelf", "getAll", "get", "getPermissionWarningsById", "uninstallSelf", "setEnabled"], ["onEnabled", "onDisabled", "onInstalled", "onUninstalled"]);
    c.idle = group("idle", ["queryState", "setDetectionInterval", "getAutoLockDelay"], ["onStateChanged"], { IdleState: { ACTIVE: "active", IDLE: "idle", LOCKED: "locked" } });
    c.commands = group("commands", ["getAll", "update", "reset"], ["onCommand", "onChanged"]);
    c.omnibox = group("omnibox", ["setDefaultSuggestion"], ["onInputStarted", "onInputChanged", "onInputEntered", "onInputCancelled", "onDeleteSuggestion"]);
    c.identity = group("identity", ["getAuthToken", "launchWebAuthFlow", "getProfileUserInfo", "removeCachedAuthToken", "clearAllCachedAuthTokens"], ["onSignInChanged"],
      { getRedirectURL: function (p) { return "https://" + boot.id + ".chromiumapp.org/" + String(p || "").replace(/^\//, ""); } });
    // Settings only a real browser engine can change: they read as "not controllable", which extensions handle.
    var setting = function (v) {
      return { get: function () { return withCallback(P.resolve({ value: v, levelOfControl: "not_controllable" }), split(arguments).cb); },
        set: function () { return withCallback(P.resolve(false), split(arguments).cb); },
        clear: function () { return withCallback(P.resolve(false), split(arguments).cb); }, onChange: Event_("setting." + (++made)) };
    };
    c.privacy = { network: { networkPredictionEnabled: setting(false), webRTCIPHandlingPolicy: setting("default"), peerConnectionEnabled: setting(true) },
      services: { passwordSavingEnabled: setting(true), safeBrowsingEnabled: setting(true), autofillEnabled: setting(true), searchSuggestEnabled: setting(true) },
      websites: { hyperlinkAuditingEnabled: setting(false), referrersEnabled: setting(true), thirdPartyCookiesAllowed: setting(true), doNotTrackEnabled: setting(false),
        cookieConfig: setting({}), firstPartyIsolate: setting(false), resistFingerprinting: setting(false), trackingProtectionMode: setting("private_browsing") } };
    c.proxy = { settings: setting({ mode: "system" }), onProxyError: Event_("proxy.onProxyError"), onRequest: Event_("proxy.onRequest") };
    c.browserSettings = { allowPopupsForUserEvents: setting(true), cacheEnabled: setting(true), homepageOverride: setting(""), newTabPageOverride: setting("") };
    var docs = null;
    c.offscreen = {
      Reason: { DOM_PARSER: "DOM_PARSER", DOM_SCRAPING: "DOM_SCRAPING", AUDIO_PLAYBACK: "AUDIO_PLAYBACK", CLIPBOARD: "CLIPBOARD", BLOBS: "BLOBS", WORKERS: "WORKERS",
        IFRAME_SCRIPTING: "IFRAME_SCRIPTING", USER_MEDIA: "USER_MEDIA", LOCAL_STORAGE: "LOCAL_STORAGE", MATCH_MEDIA: "MATCH_MEDIA", TESTING: "TESTING" },
      hasDocument: function () { return withCallback(P.resolve(!!docs), split(arguments).cb); },
      createDocument: function (o) {
        return withCallback(new P(function (ok, no) {
          if (docs) { no(new Error("Only a single offscreen document may be created.")); return; }
          docs = document.createElement("iframe");
          docs.onload = function () { ok(); };
          docs.src = new URL(o.url, base).href;
          (document.body || document.documentElement).appendChild(docs);
        }), split(arguments).cb);
      },
      closeDocument: function () { if (docs) docs.remove(); docs = null; return withCallback(P.resolve(), split(arguments).cb); }
    };
    network();
  }

  // Extension pages may fetch from any site they were given access to. The web engine would refuse that
  // (cross-origin rules), so those requests go through the app, which checks the permission first.
  function network() {
    var realFetch = W.fetch.bind(W), RealXHR = W.XMLHttpRequest;
    function outside(u) { return /^https?:/i.test(u) && u.indexOf(base) !== 0; }
    function toB64(buf) {
      var b = new Uint8Array(buf), s = "";
      for (var i = 0; i < b.length; i += 32768) s += String.fromCharCode.apply(null, b.subarray(i, i + 32768));
      return btoa(s);
    }
    function fromB64(t) {
      var s = atob(t), b = new Uint8Array(s.length);
      for (var i = 0; i < s.length; i++) b[i] = s.charCodeAt(i);
      return b;
    }
    W.fetch = function (input, init) {
      var req;
      try { req = new Request(input, init); } catch (e) { return P.reject(e); }
      if (!outside(req.url)) return realFetch(input, init);
      var headers = [];
      new Headers(init && init.headers || req.headers).forEach(function (v, k) { headers.push([k, v]); });
      if (!headers.some(function (h) { return h[0] === "content-type"; }) && req.headers.get("content-type")) headers.push(["content-type", req.headers.get("content-type")]);
      var bare = req.method === "GET" || req.method === "HEAD";
      return (bare ? P.resolve("") : req.arrayBuffer().then(toB64)).then(function (body) {
        if (req.signal && req.signal.aborted) throw new DOMException("The operation was aborted.", "AbortError");
        var work = request("net.fetch", [{ url: req.url, method: req.method, headers: headers, body: body, credentials: (init && init.credentials) || req.credentials }]);
        if (!req.signal) return work;
        return P.race([work, new P(function (_, no) {
          req.signal.addEventListener("abort", function () { no(new DOMException("The operation was aborted.", "AbortError")); });
        })]);
      }).then(function (r) {
        var none = r.status === 204 || r.status === 205 || r.status === 304;
        var res = new Response(none ? null : fromB64(r.body), { status: r.status < 200 ? 200 : r.status, statusText: r.statusText, headers: r.headers });
        Object.defineProperty(res, "url", { value: r.url || req.url });
        return res;
      }, function (e) { throw e.name === "AbortError" ? e : new TypeError("Failed to fetch: " + e.message); });
    };
    function XHR() {
      var real = new RealXHR(), self = this, far = null, listeners = {};
      var state = { readyState: 0, status: 0, statusText: "", response: null, responseText: "", responseURL: "" };
      var FIELDS = Object.keys(state);
      function emit(t, extra) {
        var e = Object.assign(new Event(t), extra || {});
        if (typeof self["on" + t] === "function") self["on" + t](e);
        (listeners[t] || []).slice().forEach(function (f) { typeof f === "function" ? f.call(self, e) : f.handleEvent(e); });
      }
      ["readystatechange", "load", "loadend", "loadstart", "progress", "error", "abort", "timeout"].forEach(function (t) {
        self["on" + t] = null;
        real.addEventListener(t, function (e) { emit(t, { loaded: e.loaded, total: e.total, lengthComputable: e.lengthComputable }); });
      });
      FIELDS.forEach(function (k) {
        Object.defineProperty(self, k, { configurable: true, get: function () { return far ? state[k] : real[k]; } });
      });
      Object.defineProperty(self, "responseXML", { get: function () { return far ? null : real.responseXML; } });
      Object.defineProperty(self, "upload", { get: function () { return real.upload; } });
      self.responseType = ""; self.timeout = 0; self.withCredentials = false;
      self.addEventListener = function (t, f) { (listeners[t] = listeners[t] || []).push(f); };
      self.removeEventListener = function (t, f) { listeners[t] = (listeners[t] || []).filter(function (x) { return x !== f; }); };
      self.open = function (m, u, async, user, pw) {
        var url = new URL(u, location.href).href;
        if (async !== false && outside(url)) {
          far = { method: m, url: url, headers: [], abort: new AbortController(), res: null };
          state.readyState = 1;
          emit("readystatechange");
        } else { far = null; real.open(m, u, async !== false, user, pw); }
      };
      self.setRequestHeader = function (k, v) { if (far) far.headers.push([k, v]); else real.setRequestHeader(k, v); };
      self.overrideMimeType = function (t) { if (!far) real.overrideMimeType(t); };
      self.getResponseHeader = function (k) { return far ? far.res && far.res.headers.get(k) : real.getResponseHeader(k); };
      self.getAllResponseHeaders = function () {
        if (!far) return real.getAllResponseHeaders();
        var s = "";
        if (far.res) far.res.headers.forEach(function (v, k) { s += k + ": " + v + "\r\n"; });
        return s;
      };
      self.abort = function () { if (far) far.abort.abort(); else real.abort(); };
      self.send = function (body) {
        if (!far) {
          if (self.responseType) real.responseType = self.responseType;
          if (self.timeout) real.timeout = self.timeout;
          real.withCredentials = self.withCredentials;
          real.send(body);
          return;
        }
        var f = far, over = self.timeout ? later(function () { f.late = true; f.abort.abort(); }, self.timeout) : 0;
        W.fetch(f.url, { method: f.method, headers: f.headers, body: /^(GET|HEAD)$/i.test(f.method) || body === null ? undefined : body,
          signal: f.abort.signal, credentials: self.withCredentials ? "include" : "same-origin" }).then(function (res) {
          f.res = res;
          return self.responseType === "arraybuffer" ? res.arrayBuffer() : self.responseType === "blob" ? res.blob() : res.text();
        }).then(function (v) {
          clearTimeout(over);
          state.status = f.res.status; state.statusText = f.res.statusText; state.responseURL = f.res.url;
          state.responseText = typeof v === "string" ? v : "";
          state.response = v;
          if (self.responseType === "json") { try { state.response = parse(v); } catch (e) { state.response = null; } }
          if (self.responseType === "document") state.response = new DOMParser().parseFromString(v, "text/html");
          state.readyState = 4;
          emit("readystatechange"); emit("load"); emit("loadend");
        }).catch(function () {
          clearTimeout(over);
          state.readyState = 4; state.status = 0;
          emit("readystatechange"); emit(f.late ? "timeout" : f.abort.signal.aborted ? "abort" : "error"); emit("loadend");
        });
      };
    }
    XHR.UNSENT = 0; XHR.OPENED = 1; XHR.HEADERS_RECEIVED = 2; XHR.LOADING = 3; XHR.DONE = 4;
    XHR.prototype = { UNSENT: 0, OPENED: 1, HEADERS_RECEIVED: 2, LOADING: 3, DONE: 4 };
    W.XMLHttpRequest = XHR;
  }

  // ---- what the wrappers use ----
  var ready = function (stage, f) {
    if (stage === "document_start") { f(); return; }
    var go = stage === "document_end" ? f : function () { later(f, 1); };
    if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", go, { once: true });
    else go();
  };
  return {
    chrome: c, ready: ready,
    matches: function (list) { var u = location.href.split("#")[0]; return list.some(function (s) { return new RegExp(s, "i").test(u); }); },
    css: function (text) {
      var s = document.createElement("style");
      s.textContent = text;
      (document.head || document.documentElement).appendChild(s);
    },
    result: function (rid, p) {
      P.resolve(p).then(function (v) { call({ m: "result", rid: rid, v: v === undefined ? null : v }); },
        function (e) { call({ m: "result", rid: rid, e: String(e && e.message || e) }); });
    },
    loaded: function () { call({ m: "loaded" }); }
  };
})
