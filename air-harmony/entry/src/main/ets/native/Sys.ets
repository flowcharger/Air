// The parts of HarmonyOS that Air uses: sharing, opening other apps, clipboard, fingerprint and face unlock, permissions,
// file pickers, printing, notifications and sound in the background.
import common from '@ohos.app.ability.common';
import Want from '@ohos.app.ability.Want';
import wantConstant from '@ohos.app.ability.wantConstant';
import abilityAccessCtrl, { Permissions } from '@ohos.abilityAccessCtrl';
import bundleManager from '@ohos.bundle.bundleManager';
import promptAction from '@ohos.promptAction';
import pasteboard from '@ohos.pasteboard';
import cryptoFramework from '@ohos.security.cryptoFramework';
import userAuth from '@ohos.userIAM.userAuth';
import picker from '@ohos.file.picker';
import fileUri from '@ohos.file.fileuri';
import fs from '@ohos.file.fs';
import print from '@ohos.print';
import webview from '@ohos.web.webview';
import deviceInfo from '@ohos.deviceInfo';
import window from '@ohos.window';
import notificationManager from '@ohos.notificationManager';
import wantAgent, { WantAgent } from '@ohos.app.ability.wantAgent';
import backgroundTaskManager from '@ohos.resourceschedule.backgroundTaskManager';
import avSession from '@ohos.multimedia.avsession';
import { Files } from './Files';

export class Sys {
  static readonly api: number = deviceInfo.sdkApiVersion;
  static window: window.Window | null = null;

  static get context(): common.UIAbilityContext {
    return Files.context;
  }

  private static toasts: number = 0;

  static toast(text: string): void {
    // Drawn by the screen itself, so it looks like Air's own (toast in MainActivity).
    AppStorage.setOrCreate<string>('toast', text);
    AppStorage.setOrCreate<number>('toastTurn', ++Sys.toasts);
  }

  static copy(text: string, secret: boolean = false): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    if (secret) {
      // Stays on this phone: not offered to the person's other devices.
      const p = data.getProperty();
      p.shareOption = pasteboard.ShareOption.LOCALDEVICE;
      data.setProperty(p);
    }
    pasteboard.getSystemPasteboard().setData(data).catch(() => {});
  }

  static async share(text: string, title: string): Promise<void> {
    try {
      await Sys.context.startAbility({ action: 'ohos.want.action.sendData', type: 'text/plain', parameters: Sys.textParams(text, title) });
    } catch (e) {
      Sys.copy(text);
      Sys.toast('No app to share with. The link was copied.');
    }
  }

  private static textParams(text: string, title: string): Record<string, Object> {
    const p: Record<string, Object> = {};
    p['ohos.extra.param.key.shareUrl'] = text;
    p['contentTitle'] = title;
    p['shareAbstract'] = text;
    return p;
  }

  private static async withFile(action: string, path: string, mime: string): Promise<boolean> {
    const uri = fileUri.getUriFromPath(path);
    const want: Want = {
      action: action, uri: uri, type: mime,
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION
    };
    if (action === 'ohos.want.action.sendData') {
      const p: Record<string, Object> = {};
      p['ability.params.stream'] = [uri];
      want.parameters = p;
    }
    try {
      await Sys.context.startAbility(want);
      return true;
    } catch (e) {
      return false;
    }
  }

  static openFile(path: string, mime: string): Promise<boolean> {
    return Sys.withFile('ohos.want.action.viewData', path, mime);
  }

  static shareFile(path: string, mime: string): Promise<boolean> {
    return Sys.withFile('ohos.want.action.sendData', path, mime);
  }

  /** tel:, mailto:, market links and other apps' own addresses. */
  static async openExternal(url: string): Promise<boolean> {
    try {
      await Sys.context.startAbility({ action: 'ohos.want.action.viewData', entities: ['entity.system.browsable'], uri: url });
      return true;
    } catch (e) {
      return false;
    }
  }

  static async openAppSettings(): Promise<void> {
    try {
      const p: Record<string, Object> = {};
      p['pushParams'] = Sys.context.abilityInfo.bundleName;
      await Sys.context.startAbility({
        bundleName: 'com.huawei.hmos.settings', abilityName: 'com.huawei.hmos.settings.MainAbility',
        uri: 'application_info_entry', parameters: p
      });
    } catch (e) {
      Sys.toast('Open Settings, Apps, Air to change this.');
    }
  }

  /** Asks the system for permissions. True when all are given. */
  static async allow(list: Permissions[]): Promise<boolean> {
    try {
      const r = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(Sys.context, list);
      // Location can be given as approximate only; that is still a yes.
      return list[0] === 'ohos.permission.APPROXIMATELY_LOCATION' ? r.authResults[0] === 0 : r.authResults.every((x: number) => x === 0);
    } catch (e) {
      return false;
    }
  }

  static granted(p: Permissions): boolean {
    try {
      const me = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      return abilityAccessCtrl.createAtManager().checkAccessTokenSync(me.appInfo.accessTokenId, p) === 0;
    } catch (e) {
      return false;
    }
  }

  private static lastAuth: number = 0;

  /** Fingerprint, face or the lock-screen code. A phone without any of them lets you through after a plain question. */
  static async unlock(title: string): Promise<boolean> {
    if (Date.now() - Sys.lastAuth < 60000) {
      return true;
    }
    const types: userAuth.UserAuthType[] = [];
    for (const t of [userAuth.UserAuthType.FINGERPRINT, userAuth.UserAuthType.FACE, userAuth.UserAuthType.PIN]) {
      try {
        userAuth.getAvailableStatus(t, userAuth.AuthTrustLevel.ATL1);
        types.push(t);
      } catch (e) {
        // Not set up on this device.
      }
    }
    if (types.length === 0) {
      const r = await promptAction.showDialog({
        title: title, message: 'This device has no screen lock, so anyone holding it can see your passwords.',
        buttons: [{ text: 'Cancel', color: '#5E606B' }, { text: 'Continue', color: '#4C54D2' }]
      }).catch(() => null);
      return r !== null && r.index === 1;
    }
    return new Promise<boolean>((resolve: (ok: boolean) => void) => {
      try {
        const random = cryptoFramework.createRandom().generateRandomSync(16).data;
        const auth = userAuth.getUserAuthInstance(
          { challenge: random, authType: types, authTrustLevel: userAuth.AuthTrustLevel.ATL1 }, { title: title });
        auth.on('result', {
          onResult: (r: userAuth.UserAuthResult) => {
            const ok = r.result === userAuth.UserAuthResultCode.SUCCESS;
            if (ok) {
              Sys.lastAuth = Date.now();
            }
            auth.off('result');
            resolve(ok);
          }
        });
        auth.start();
      } catch (e) {
        Sys.toast('The screen lock could not be checked.');
        resolve(false);
      }
    });
  }

  // ---- files the person picks

  static async pickFiles(max: number, suffixes: string[] = []): Promise<string[]> {
    try {
      const o = new picker.DocumentSelectOptions();
      o.maxSelectNumber = max;
      if (suffixes.length > 0) {
        o.fileSuffixFilters = [suffixes.join(',')];
      }
      return await new picker.DocumentViewPicker().select(o);
    } catch (e) {
      return [];
    }
  }

  static async pickPhotos(max: number): Promise<string[]> {
    try {
      const o = new picker.PhotoSelectOptions();
      o.MIMEType = picker.PhotoViewMIMETypes.IMAGE_TYPE;
      o.maxSelectNumber = max;
      return (await new picker.PhotoViewPicker().select(o)).photoUris;
    } catch (e) {
      return [];
    }
  }

  /** Copies a picked file into Air's own storage. */
  static bring(uri: string, path: string): boolean {
    let f: fs.File | null = null;
    try {
      f = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      fs.copyFileSync(f.fd, path);
      return true;
    } catch (e) {
      return false;
    } finally {
      if (f) {
        fs.closeSync(f);
      }
    }
  }

  static readPicked(uri: string, max: number = 26214400): string | null {
    let f: fs.File | null = null;
    try {
      f = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const size = fs.statSync(f.fd).size;
      if (size > max) {
        return null;
      }
      const all = new Uint8Array(size);
      let at = 0;
      while (at < size) {
        const buf = new ArrayBuffer(Math.min(1048576, size - at));
        const n = fs.readSync(f.fd, buf, { offset: at });
        if (n <= 0) {
          break;
        }
        all.set(new Uint8Array(buf, 0, n), at);
        at += n;
      }
      return Files.decode(all);
    } catch (e) {
      return null;
    } finally {
      if (f) {
        fs.closeSync(f);
      }
    }
  }

  /** Lets the person choose where a copy goes. Undefined: they backed out. */
  static async saveCopy(path: string, name: string): Promise<boolean | undefined> {
    let from: fs.File | null = null;
    let to: fs.File | null = null;
    try {
      const o = new picker.DocumentSaveOptions();
      o.newFileNames = [name];
      const uris = await new picker.DocumentViewPicker().save(o);
      if (uris.length === 0) {
        return undefined;
      }
      from = fs.openSync(path, fs.OpenMode.READ_ONLY);
      to = fs.openSync(uris[0], fs.OpenMode.READ_WRITE);
      await fs.copyFile(from.fd, to.fd);
      return true;
    } catch (e) {
      return false;
    } finally {
      if (from) {
        fs.closeSync(from);
      }
      if (to) {
        fs.closeSync(to);
      }
    }
  }

  static async saveText(text: string, name: string): Promise<boolean | undefined> {
    const side = `${Files.cache}/${name}`;
    if (!Files.write(side, text)) {
      return false;
    }
    const r = await Sys.saveCopy(side, name);
    Files.remove(side);
    return r;
  }

  /** The system's print page, which also saves as PDF. */
  static async printPage(c: webview.WebviewController, title: string): Promise<boolean> {
    if (Sys.api < 11) {
      return false;
    }
    try {
      const name = title.replace(/[\\/:*?"<>|]/g, ' ').trim().substring(0, 60);
      await print.print(name ? name : 'Page', c.createWebPrintDocumentAdapter(name ? name : 'Page'), {}, Sys.context);
      return true;
    } catch (e) {
      return false;
    }
  }

  // ---- window

  static privacy(on: boolean): void {
    Sys.window?.setWindowPrivacyMode(on).catch(() => {});
  }

  static bars(visible: boolean): void {
    Sys.window?.setWindowSystemBarEnable(visible ? ['status', 'navigation'] : []).catch(() => {});
  }

  static barColors(dark: boolean): void {
    Sys.window?.setWindowSystemBarProperties({
      statusBarColor: '#00000000', navigationBarColor: '#00000000',
      statusBarContentColor: dark ? '#FFFFFF' : '#000000', navigationBarContentColor: dark ? '#FFFFFF' : '#000000'
    }).catch(() => {});
  }

  static rotateFor(video: boolean): void {
    Sys.window?.setPreferredOrientation(video ? window.Orientation.AUTO_ROTATION_LANDSCAPE : window.Orientation.UNSPECIFIED).catch(() => {});
  }

  static keepScreen(on: boolean): void {
    Sys.window?.setWindowKeepScreenOn(on).catch(() => {});
  }

  // ---- notifications

  static async agent(url: string, code: number): Promise<WantAgent> {
    const want: Want = {
      bundleName: Sys.context.abilityInfo.bundleName, abilityName: Sys.context.abilityInfo.name
    };
    if (url) {
      const p: Record<string, Object> = {};
      p['airOpen'] = url;
      want.parameters = p;
    }
    return wantAgent.getWantAgent({
      wants: [want], actionType: wantAgent.OperationType.START_ABILITY, requestCode: code,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
  }

  static async mayNotify(): Promise<boolean> {
    try {
      if (await notificationManager.isNotificationEnabled()) {
        return true;
      }
      if (Sys.api >= 12) {
        await notificationManager.requestEnableNotification(Sys.context);
      } else {
        await notificationManager.requestEnableNotification();
      }
      return await notificationManager.isNotificationEnabled();
    } catch (e) {
      return false;
    }
  }

  static async notify(id: number, title: string, text: string, open: string): Promise<void> {
    try {
      await notificationManager.publish({
        id: id,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: { title: title.substring(0, 200), text: text ? text.substring(0, 500) : ' ' }
        },
        wantAgent: await Sys.agent(open, id), tapDismissed: true
      });
    } catch (e) {
      // Notifications are off for Air.
    }
  }

  static unnotify(id: number): void {
    notificationManager.cancel(id).catch(() => {});
  }
}

/** Keeps a page's sound going with the screen off, with play and pause on the lock screen. */
export class BackgroundPlay {
  private static session: avSession.AVSession | null = null;
  private static running: boolean = false;
  private static busy: Promise<void> = Promise.resolve();

  static update(wanted: boolean, title: string, site: string, playing: boolean, onCommand: (play: boolean) => void): void {
    BackgroundPlay.busy = BackgroundPlay.busy.then(async (): Promise<void> => {
      try {
        if (!wanted) {
          await BackgroundPlay.end();
          return;
        }
        if (!BackgroundPlay.session) {
          const s = await avSession.createAVSession(Sys.context, 'Air', 'audio');
          BackgroundPlay.session = s;
          s.on('play', () => onCommand(true));
          s.on('pause', () => onCommand(false));
          s.on('stop', () => onCommand(false));
          await s.activate();
        }
        await BackgroundPlay.session.setAVMetadata({ assetId: site ? site : 'air', title: title, artist: site });
        await BackgroundPlay.session.setAVPlaybackState({
          state: playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY : avSession.PlaybackState.PLAYBACK_STATE_PAUSE
        });
        if (!BackgroundPlay.running) {
          await backgroundTaskManager.startBackgroundRunning(Sys.context, backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
            await Sys.agent('', 1));
          BackgroundPlay.running = true;
        }
      } catch (e) {
        console.error(`Air: background play: ${JSON.stringify(e)}`);
      }
    });
  }

  private static async end(): Promise<void> {
    if (BackgroundPlay.running) {
      BackgroundPlay.running = false;
      await backgroundTaskManager.stopBackgroundRunning(Sys.context);
    }
    if (BackgroundPlay.session) {
      const s = BackgroundPlay.session;
      BackgroundPlay.session = null;
      await s.destroy();
    }
  }
}
