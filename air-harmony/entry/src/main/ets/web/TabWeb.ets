// One tab's page. Everything GeckoView's delegates did is answered here with ArkWeb's events (Browser.kt, PromptUi.kt).
import webview from '@ohos.web.webview';
import { nothing } from '../core/Nothing';
import { blockerOffFor, hostOf, isWeb, trimWww } from '../core/Urls';
import { MenuItem, MenuTarget } from '../ext/ExtTypes';
import { Air } from '../model/Air';
import { ExtView } from '../model/Extensions';
import { Suggest } from '../model/Feeds';
import { Tab } from '../model/Tab';
import { Ask, Field, MenuEntry, Ui } from '../model/Ui';
import { Choice, SiteKind } from '../native/Prefs';
import { Sys } from '../native/Sys';
import { intercept, join, runStartScripts, startScripts } from './Bridge';

/** Shows a page's question. `n` guards against pages that keep asking. */
function pageAsk(t: Tab, message: string, field: string | null, cancel: boolean, done: (ok: boolean, text: string) => void): void {
  const a = new Ask(trimWww(t.host) + ' says');
  a.message = message.substring(0, 4000);
  if (field !== null) {
    a.fields = [new Field('', field)];
  }
  a.cancel = cancel ? 'Cancel' : '';
  a.done = (v: number) => done(v === 1, a.fields.length > 0 ? a.fields[0].value : '');
  Ui.ask(a);
}

function popupAllowed(t: Tab, url: string, byPerson: boolean): boolean {
  const v = Air.sites.get(SiteKind.POPUPS, t.host);
  if (v !== Choice.ASK) {
    return v === Choice.ALLOW;
  }
  // Sign-in and "are you human" windows always open.
  const check = (u: string): boolean => hostOf(u).includes('cloudflare') || blockerOffFor(u);
  return byPerson || !Air.prefs.blockPopups || check(url) || check(t.url);
}

/** What a long press offers. */
function contextMenu(t: Tab, p: WebContextMenuParam, r: WebContextMenuResult): boolean {
  const link = p.getUnfilteredLinkUrl();
  const src = p.existsImageContents() || p.getMediaType() === ContextMenuMediaType.Image ? p.getSourceUrl() : '';
  const picked = Sys.api >= 9 ? p.getSelectionText() : '';
  const b = Air.browser;
  const l: MenuEntry[] = [];
  if (link && isWeb(link)) {
    l.push(new MenuEntry('Open in new tab', () => {
      b.newTab('', t.isPrivate, false);
      b.go(b.tabs[b.tabs.length - 1], link);
      Sys.toast('Opened in a new tab');
    }));
    if (!t.isPrivate) {
      l.push(new MenuEntry('Open in private tab', () => {
        b.go(b.newTab('', true), link);
      }));
    }
    l.push(new MenuEntry('Download link', () => {
      Air.downloads.start(link, '', '', '', t.isPrivate);
    }));
    l.push(new MenuEntry('Copy link', () => {
      Sys.copy(link);
      Sys.toast('Copied');
    }));
    l.push(new MenuEntry('Share link', () => {
      Sys.share(link, '');
    }));
  }
  if (src) {
    l.push(new MenuEntry('Open image in new tab', () => {
      b.go(b.newTab('', t.isPrivate), src);
    }));
    l.push(new MenuEntry('Save image', () => {
      Air.downloads.start(src, '', '', '', t.isPrivate);
    }));
    l.push(new MenuEntry('Copy image link', () => {
      Sys.copy(src);
      Sys.toast('Copied');
    }));
  }
  if (!t.isPrivate) {
    const target: MenuTarget = {
      tab: t.id, pageUrl: t.url, frameUrl: '', linkUrl: link, srcUrl: src, mediaType: src ? 'image' : '', selection: picked, editable: p.isEditable()
    };
    Air.ext.host.menuItems(target).forEach((i: MenuItem) => {
      l.push(new MenuEntry(i.title, () => Air.ext.host.clickMenu(i, target), '', '', i.checked));
    });
  }
  // Plain text keeps the system's own copy and paste menu, unless an extension has something to add.
  if (l.length === 0 || (!link && !src && p.isEditable())) {
    return false;
  }
  if (picked) {
    l.unshift(new MenuEntry('Copy', () => r.copy()));
    l.unshift(new MenuEntry('Search for it', () => {
      b.newTab(picked, t.isPrivate);
    }));
  } else {
    r.closeContextMenu();
  }
  Ui.show('', l);
  return true;
}

async function chooseFiles(p: FileSelectorParam, r: FileSelectorResult): Promise<void> {
  const types = p.getAcceptType();
  const many = p.getMode() === FileSelectorMode.FileOpenMultipleMode;
  const pictures = types.length > 0 && types.every((x: string) => x.startsWith('image/') || /^\.(png|jpe?g|gif|webp|heic|bmp)$/i.test(x));
  const list = pictures ? await Sys.pickPhotos(many ? 50 : 1) :
    await Sys.pickFiles(many ? 50 : 1, types.filter((x: string) => x.startsWith('.')));
  r.handleFileList(list);
}

@Extend(Web)
function page(t: Tab, zoom: number, dark: boolean) {
  .id('web' + t.id)
  .width('100%')
  .height('100%')
  .javaScriptAccess(t.js)
  .domStorageAccess(true)
  .databaseAccess(true)
  .fileAccess(false)
  .imageAccess(true)
  .onlineImageAccess(true)
  .geolocationAccess(true)
  .mixedMode(MixedMode.Compatible)
  .zoomAccess(true)
  .textZoomRatio(zoom)
  .overviewModeAccess(true)
  .multiWindowAccess(true)
  .allowWindowOpenMethod(true)
  .mediaPlayGestureAccess(t.gesture)
  .darkMode(dark ? WebDarkMode.On : WebDarkMode.Off)
  .forceDarkAccess(false)
  .backgroundColor(dark ? '#101012' : '#FFFFFF')
  .onInterceptRequest((e) => {
    const r = intercept(e.request, t.id, t);
    return r ? r : nothing<WebResourceResponse>();
  })
  .onLoadIntercept((e) => {
    const q = e.data;
    if (!q.isMainFrame()) {
      return false;
    }
    const url = q.getRequestUrl();
    const get = q.getRequestMethod().toUpperCase() !== 'POST';
    const wanted = Air.browser.prepare(t, url, false, q.isRequestGesture(), q.isRedirect());
    if (!wanted) {
      return true;
    }
    const js = Air.sites.js(hostOf(wanted));
    if ((wanted !== url || js !== t.js) && get) {
      // Opened again as it should be, once this one has been let go.
      setTimeout(() => Air.browser.go(t, wanted), 0);
      return true;
    }
    t.gesture = Air.sites.get(SiteKind.AUTOPLAY, hostOf(url)) === Choice.BLOCK;
    return false;
  })
  .onPageBegin((e) => {
    Air.browser.started(t, e.url);
    if (Sys.api < 11) {
      runStartScripts(t.controller, t);
    }
  })
  .onPageEnd(() => {
    Air.browser.finished(t);
  })
  .onProgressChange((e) => {
    t.progress = e.newProgress;
    if (e.newProgress >= 100) {
      Air.browser.finished(t);
    }
  })
  .onTitleReceive((e) => {
    Air.browser.titled(t, e.title);
  })
  .onRefreshAccessedHistory((e) => {
    Air.browser.moved(t, e.url);
  })
  .onFaviconReceived((e) => {
    Air.browser.gotIcon(t, e.favicon);
  })
  .onErrorReceive((e) => {
    const code = e.error.getErrorCode();
    // -3: a load Air stopped itself.
    if (e.request.isMainFrame() && code !== -3 && !t.failed) {
      const info = e.error.getErrorInfo();
      Air.browser.fail(t, e.request.getRequestUrl(), /CERT|SSL/i.test(info) || (code <= -200 && code > -300) ? 'certificate' : 'plain');
    }
  })
  .onSslErrorEventReceive((e) => {
    // A certificate that can't be trusted is never waved through.
    e.handler.handleCancel();
  })
  .onRenderExited(() => {
    Air.browser.crashed(t);
  })
  .onWindowNew((e) => {
    const url = e.targetUrl;
    if (!popupAllowed(t, url, e.isUserTrigger)) {
      Sys.toast('Blocked a pop-up from ' + trimWww(t.host));
      e.handler.setWebController(nothing<webview.WebviewController>());
      return;
    }
    if (url && isWeb(url) && Air.browser.adsOn(t.url) && Air.ads.isAdPage(url)) {
      e.handler.setWebController(nothing<webview.WebviewController>());
      return;
    }
    e.handler.setWebController(Air.browser.popup(t, url).controller);
  })
  .onWindowExit(() => {
    Air.browser.close(t);
  })
  .onDownloadStart((e) => {
    // Later versions hand downloads to the delegate (Downloads.ets).
    if (Sys.api < 11) {
      Air.downloads.start(e.url, e.contentDisposition, e.mimetype, '', t.isPrivate);
    }
  })
  .onFullScreenEnter((e) => {
    const h = e.handler;
    Air.browser.enterFull(t, () => h.exitFullScreen(), true);
  })
  .onFullScreenExit(() => {
    Air.browser.leaveFull(false);
  })
  .onContextMenuShow((e) => {
    return contextMenu(t, e.param, e.result);
  })
  .onShowFileSelector((e) => {
    chooseFiles(e.fileSelector, e.result);
    return true;
  })
  .onAlert((e) => {
    pageAsk(t, e.message, null, false, () => e.result.handleConfirm());
    return true;
  })
  .onConfirm((e) => {
    pageAsk(t, e.message, null, true, (ok: boolean) => ok ? e.result.handleConfirm() : e.result.handleCancel());
    return true;
  })
  .onPrompt((e) => {
    pageAsk(t, e.message, e.value, true, (ok: boolean, text: string) => ok ? e.result.handlePromptConfirm(text) : e.result.handleCancel());
    return true;
  })
  .onBeforeUnload((e) => {
    Ui.confirm('Leave site?', 'Changes you made may not be saved.', 'Leave', 'Stay').then((ok: boolean) => ok ? e.result.handleConfirm() :
      e.result.handleCancel());
    return true;
  })
  .onDataResubmitted((e) => {
    Ui.confirm('Send the form again?', 'To show this page, the information you entered earlier has to be sent again. This could repeat things ' +
      'like a payment or a message.', 'Send again')
      .then((ok: boolean) => ok ? e.handler.resend() : e.handler.cancel());
  })
  .onHttpAuthRequest((e) => {
    const a = new Ask('Sign in');
    a.message = `${e.host} asks for a name and password.` + (t.url.startsWith('https:') ? '' : ' This connection isn\'t secure.');
    a.fields = [new Field('Username'), new Field('Password', '', true)];
    a.ok = 'Sign in';
    a.done = (v: number) => {
      if (v === 1) {
        e.handler.confirm(a.fields[0].value, a.fields[1].value);
      } else {
        e.handler.cancel();
      }
    };
    Ui.ask(a);
    return true;
  })
  .onGeolocationShow((e) => {
    Air.browser.askLocation(t, e.origin, (ok: boolean) => e.geolocation.invoke(e.origin, ok, false));
  })
  .onPermissionRequest((e) => {
    const r = e.request;
    const want = r.getAccessibleResource();
    const video = want.indexOf(ProtectedResourceType.VIDEO_CAPTURE) >= 0;
    const audio = want.indexOf(ProtectedResourceType.AUDIO_CAPTURE) >= 0;
    if (video || audio) {
      Air.browser.askMedia(t, r.getOrigin(), video, audio, (ok: boolean) => ok ? r.grant(want) : r.deny());
    } else if (want.length > 0 && want.every((x: string) => x === ProtectedResourceType.MidiSysex)) {
      r.deny();
    } else {
      Air.browser.askDrm(t, r.getOrigin(), (ok: boolean) => ok ? r.grant(want) : r.deny());
    }
  })
  .onAudioStateChanged((e) => {
    t.audible = e.playing;
    if (e.playing) {
      t.held = false;
    }
    Air.ext.host.tabUpdated(t.id, { 'audible': e.playing } as Record<string, Object>);
    Air.browser.sound();
    Ui.bump();
  })
  .onSearchResultReceive((e) => {
    Ui.findCount = e.numberOfMatches > 0 ? `${e.activeMatchOrdinal + 1}/${e.numberOfMatches}` : '0/0';
    Ui.bump();
  })
}

@Component
export struct TabWeb {
  @ObjectLink tab: Tab;
  @StorageProp('dark') dark: boolean = false;
  @StorageProp('zoom') zoom: number = 100;
  @StorageProp('scripts') scripts: number = 0;

  private ready(): void {
    const t = this.tab;
    const c = t.controller;
    join(c, t.id, t.id, () => t.controller);
    Air.downloads.attach(c, t.isPrivate);
    // After this frame, so the start scripts are in place before the first page.
    setTimeout(() => {
      if (t.live && t.controller === c) {
        Air.browser.attachedTo(t);
      }
    }, 0);
  }

  private list(_rev: number): ScriptItem[] {
    return startScripts(this.tab);
  }

  build() {
    Stack() {
      if (Sys.api < 11) {
        Web({ src: '', controller: this.tab.controller })
          .page(this.tab, this.zoom, this.dark)
          .onControllerAttached(() => this.ready())
      } else {
        Web({ src: '', controller: this.tab.controller, incognitoMode: this.tab.isPrivate })
          .page(this.tab, this.zoom, this.dark)
          .javaScriptOnDocumentStart(this.list(this.scripts))
          .onControllerAttached(() => this.ready())
      }
    }.width('100%').height('100%')
  }
}

/** An extension's background page (as good as invisible) or its pop-up. */
@Component
export struct ExtWeb {
  @ObjectLink view: ExtView;
  @StorageProp('dark') dark: boolean = false;
  @StorageProp('scripts') scripts: number = 0;
  popup: boolean = false;

  private ready(): void {
    const v = this.view;
    const c = v.controller;
    join(c, v.web, -1, () => v.controller);
    setTimeout(() => {
      v.attached = true;
      try {
        c.setCustomUserAgent(Air.browser.agent ? Air.browser.agent : c.getUserAgent());
        c.loadUrl(v.url);
      } catch (e) {
        // Switched off again already.
      }
    }, 0);
  }

  private list(_rev: number): ScriptItem[] {
    return startScripts(null);
  }

  /** Links in a pop-up open in a tab; the pop-up itself stays on its own pages. */
  private leave(q: WebResourceRequest): boolean {
    const url = q.getRequestUrl();
    const f = Air.ext.host.resolve(url);
    if (!q.isMainFrame() || (f && f.ext.id === this.view.ext)) {
      return false;
    }
    if (this.popup && isWeb(url)) {
      Air.ext.openTab(url, true);
    }
    return true;
  }

  private open(url: string): void {
    if (isWeb(url)) {
      Suggest.clear();
      Air.ext.openTab(url, true);
    }
  }

  build() {
    Stack() {
      if (Sys.api < 11) {
        Web({ src: '', controller: this.view.controller })
          .extPage(this.view, this.dark, (q: WebResourceRequest) => this.leave(q), (u: string) => this.open(u))
          .onControllerAttached(() => this.ready())
      } else {
        Web({ src: '', controller: this.view.controller })
          .extPage(this.view, this.dark, (q: WebResourceRequest) => this.leave(q), (u: string) => this.open(u))
          .javaScriptOnDocumentStart(this.list(this.scripts))
          .onControllerAttached(() => this.ready())
      }
    }.width('100%').height('100%')
  }
}

@Extend(Web)
function extPage(v: ExtView, dark: boolean, leave: (q: WebResourceRequest) => boolean, open: (url: string) => void) {
  .width('100%')
  .height('100%')
  .javaScriptAccess(true)
  .domStorageAccess(true)
  .databaseAccess(true)
  .fileAccess(false)
  .multiWindowAccess(true)
  .allowWindowOpenMethod(true)
  .darkMode(dark ? WebDarkMode.On : WebDarkMode.Off)
  .onInterceptRequest((e) => {
    const r = intercept(e.request, v.web, null);
    return r ? r : nothing<WebResourceResponse>();
  })
  .onLoadIntercept((e) => leave(e.data))
  .onPageBegin(() => {
    if (Sys.api < 11) {
      runStartScripts(v.controller, null);
    }
  })
  .onWindowNew((e) => {
    e.handler.setWebController(nothing<webview.WebviewController>());
    open(e.targetUrl);
  })
  .onWindowExit(() => {
    Air.ext.closePopup();
  })
  .onShowFileSelector((e) => {
    chooseFiles(e.fileSelector, e.result);
    return true;
  })
  .onRenderExited(() => {
    // Starts again fresh; everything it keeps is in its storage.
    if (v.web !== Air.ext.popup?.web) {
      Air.ext.setEnabled(v.ext, false).then(() => Air.ext.setEnabled(v.ext, true));
    } else {
      Air.ext.closePopup();
    }
  })
}
