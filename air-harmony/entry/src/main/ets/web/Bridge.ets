// What pages and extensions can call, and the answer to every request a web view makes.
import webview from '@ohos.web.webview';
import fs from '@ohos.file.fs';
import { Action } from '../core/AdBlock';
import { extOf, mimeForExt } from '../core/Urls';
import { PageScript } from '../ext/ExtTypes';
import { Air } from '../model/Air';

import { Tab } from '../model/Tab';
import { Ui } from '../model/Ui';
import { Files } from '../native/Files';
import { Net } from '../native/Net';
import { Sys } from '../native/Sys';
import { readDataUrl, resourceKind } from './Kind';

/** The object pages see as `airExt`. It gives away nothing by itself: extensions need their token, pages get only their own settings. */
export class PageBridge {
  private web: number;
  private tab: number;
  private controller: () => webview.WebviewController;

  constructor(web: number, tab: number, controller: () => webview.WebviewController) {
    this.web = web;
    this.tab = tab;
    this.controller = controller;
  }

  private frame(): string {
    try {
      return Sys.api >= 12 ? this.controller().getLastJavascriptProxyCallingFrameUrl() : '';
    } catch (e) {
      return '';
    }
  }

  call = (token: string, ctx: number, json: string): string => {
    return Air.ext.host.call(this.web, this.tab, String(token), Number(ctx), String(json), this.frame());
  };

  page = (json: string): string => {
    const t = this.tab > 0 ? Air.browser.tab(this.tab) : undefined;
    return t ? Air.browser.message(t, String(json), this.frame()) : '';
  };
}

export function join(controller: webview.WebviewController, web: number, tab: number, current: () => webview.WebviewController): void {
  try {
    controller.registerJavaScriptProxy(new PageBridge(web, tab, current), 'airExt', ['call', 'page']);
  } catch (e) {
    console.error(`Air: the page bridge could not be joined: ${JSON.stringify(e)}`);
  }
}

function reply(code: number, reason: string, mime: string, heads: Header[], data: string | number | ArrayBuffer): WebResourceResponse {
  const r = new WebResourceResponse();
  r.setResponseCode(code);
  r.setReasonMessage(reason);
  r.setResponseMimeType(mime);
  r.setResponseEncoding('utf-8');
  r.setResponseHeader(heads);
  if (typeof data === 'number') {
    r.setResponseData(data);
  } else if (typeof data === 'string') {
    r.setResponseData(data);
  } else {
    r.setResponseData(data);
  }
  r.setResponseIsReady(true);
  return r;
}

const OPEN: Header[] = [{ headerKey: 'Access-Control-Allow-Origin', headerValue: '*' }, { headerKey: 'Cache-Control', headerValue: 'no-store' }];

function blocked(): WebResourceResponse {
  return reply(403, 'Blocked', 'text/plain', OPEN, '');
}

/** A file handle: the engine reads it as it goes and closes it. Nothing is loaded into memory, whatever the size. */
function fileReply(path: string, mime: string): WebResourceResponse {
  try {
    if (!path || !Files.exists(path) || fs.statSync(path).isDirectory()) {
      return reply(404, 'Not Found', 'text/plain', OPEN, '');
    }
    return reply(200, 'OK', mime, OPEN, fs.openSync(path, fs.OpenMode.READ_ONLY).fd);
  } catch (e) {
    return reply(404, 'Not Found', 'text/plain', OPEN, '');
  }
}

/** An extension sends a request somewhere else. */
function elsewhere(url: string, kind: string): WebResourceResponse {
  const own = Air.ext.host.resolve(url);
  if (own) {
    return fileReply(Air.ext.filePath(own.ext.id, own.path), mimeForExt(extOf(own.path)));
  }
  const d = readDataUrl(url);
  if (d) {
    return reply(200, 'OK', d.mime, OPEN, d.base64 ? Files.fromBase64(d.data).slice().buffer as ArrayBuffer : d.data);
  }
  const r = new WebResourceResponse();
  r.setResponseIsReady(false);
  Net.send(url).then((x) => {
    const type = x.headers['content-type'];
    r.setResponseCode(x.status);
    r.setReasonMessage('OK');
    r.setResponseMimeType(type ? type.split(';')[0] : kind === 'script' ? 'text/javascript' : 'application/octet-stream');
    r.setResponseEncoding('utf-8');
    r.setResponseHeader(OPEN);
    r.setResponseData(x.body.slice().buffer as ArrayBuffer);
    r.setResponseIsReady(true);
  }).catch(() => {
    r.setResponseCode(502);
    r.setReasonMessage('Failed');
    r.setResponseMimeType('text/plain');
    r.setResponseData('');
    r.setResponseIsReady(true);
  });
  return r;
}

/** Looks at one request. Null lets it through to the network. `t` is null for an extension's own pages. */
export function intercept(q: WebResourceRequest, web: number, t: Tab | null): WebResourceResponse | null {
  const url = q.getRequestUrl();
  const main = q.isMainFrame();
  const host = Air.ext.host;
  if (!/^https?:/i.test(url)) {
    return null;
  }
  const heads = new Map<string, string>();
  q.getRequestHeader().forEach((h: Header) => {
    heads.set(h.headerKey.toLowerCase(), h.headerValue);
  });
  const from = heads.get('referer') ?? '';
  const own = host.resolve(url);
  if (own) {
    if (!host.mayRead(own, from, main, t !== null)) {
      return reply(403, 'Refused', 'text/plain', [], '');
    }
    const x = own.ext;
    if (own.path === '_generated_background_page.html') {
      return reply(200, 'OK', 'text/html', OPEN, host.preparePage(x, host.backgroundPage(x)));
    }
    const path = Air.ext.filePath(x.id, own.path);
    const mime = mimeForExt(extOf(own.path));
    if ((mime === 'text/html' || mime === 'text/css') && Files.exists(path)) {
      const text = host.localizeText(x, Files.read(path));
      return reply(200, 'OK', mime, OPEN, mime === 'text/html' ? host.preparePage(x, text) : text);
    }
    return fileReply(path, mime);
  }
  if (/\.airext\.local$/i.test(url.split('/')[2] ?? '')) {
    return reply(404, 'Not Found', 'text/plain', [], '');
  }
  if (!t || main) {
    // A page's own address was looked at before it opened; background pages may go where their permissions let them.
    return null;
  }
  const kind = resourceKind(url, false, heads);
  if (!t.isPrivate) {
    const o = host.request({ url: url, initiator: t.url, type: kind, method: q.getRequestMethod() }, t.id);
    if (o.kind === 'block') {
      return blocked();
    }
    if ((o.kind === 'redirect' || o.kind === 'upgrade') && o.url) {
      return elsewhere(o.url, kind);
    }
  }
  if (Air.browser.adsOn(t.url)) {
    const d = Air.ads.check(url, t.url, Air.browser.adLevel(t.url));
    if (d.action !== Action.ALLOW) {
      t.blocked++;
      Air.prefs.totalBlocked = Air.prefs.totalBlocked + 1;
      Ui.bump();
      return d.action === Action.SWAP ? reply(200, 'OK', 'text/javascript', OPEN, Air.swap(d.file)) : blocked();
    }
  }
  return null;
}

/** The scripts that go into every page of a tab before its own. Private tabs are out of extensions' reach. */
export function startScripts(t: Tab | null): ScriptItem[] {
  const all: PageScript[] = t && t.isPrivate ? [] : Air.ext.host.frameShims().concat(t ? Air.ext.host.contentScripts() : []);
  const l: ScriptItem[] = all.map((s: PageScript): ScriptItem => {
    return { script: s.code, scriptRules: ['*'] };
  });
  return t ? [{ script: Air.pageScript, scriptRules: ['*'] } as ScriptItem].concat(l) : l;
}

/** HarmonyOS 4.0 has no start scripts: the same ones run as soon as the page begins. */
export function runStartScripts(c: webview.WebviewController, t: Tab | null): void {
  startScripts(t).forEach((s: ScriptItem) => {
    try {
      c.runJavaScript(s.script).catch(() => {});
    } catch (e) {
      // Closed in the meantime.
    }
  });
}

