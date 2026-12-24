// The line between the extension host (plain TypeScript, tested in Node) and the system (ArkTS).
import { Saved } from '../core/Library';

export interface TabInfo {
  id: number;
  url: string;
  title: string;
  index: number;
  active: boolean;
  incognito: boolean;
  loading: boolean;
  favicon: string;
  audible: boolean;
  muted: boolean;
  discarded: boolean;
  width: number;
  height: number;
  zoom: number;
}

export interface NetCall {
  url: string;
  method: string;
  /** [name, value] pairs. */
  headers: string[][];
  /** Base64. */
  body: string;
  credentials: string;
}

export interface NetReply {
  status: number;
  statusText: string;
  headers: string[][];
  /** Base64. */
  body: string;
  url: string;
}

export interface DownloadInfo {
  id: number;
  url: string;
  filename: string;
  mime: string;
  state: string;
  received: number;
  total: number;
  startTime: number;
}

/** Everything the host needs from the browser and the system. */
export interface ExtPlatform {
  tabs(): TabInfo[];
  openTab(url: string, active: boolean): number;
  navigateTab(id: number, url: string): void;
  activateTab(id: number): void;
  muteTab(id: number, muted: boolean): void;
  zoomTab(id: number, percent: number): void;
  closeTab(id: number): void;
  reloadTab(id: number): void;
  historyStep(id: number, step: number): void;
  /** Runs a script in a tab's top frame. False when the tab has no page right now. */
  runInTab(id: number, code: string): boolean;
  /** Tells a web view that something waits for it (fires the "airx" event). */
  poke(web: number): void;
  capture(id: number): Promise<string>;

  /** A text file from an unpacked extension; rejects when it is missing. */
  readText(ext: string, path: string): Promise<string>;
  save(ext: string, area: string, json: string): void;
  startBackground(ext: string): void;
  stopBackground(ext: string): void;
  openPopup(ext: string, path: string): void;
  confirm(ext: string, name: string, abilities: string[]): Promise<boolean>;
  uninstall(ext: string): void;
  changed(): void;

  fetch(call: NetCall): Promise<NetReply>;
  cookies(url: string): string;
  setCookie(url: string, value: string): void;
  notify(ext: string, id: string, title: string, message: string): void;
  clearNotification(ext: string, id: string): void;
  download(url: string, name: string): number;
  downloads(): DownloadInfo[];
  cancelDownload(id: number): void;
  search(text: string): void;

  bookmarks(): Saved[];
  addBookmark(title: string, url: string): void;
  removeBookmark(url: string): void;
  history(): Saved[];
  removeHistory(url: string, from: number, to: number): void;
  closedTabs(): Saved[];

  language(): string;
  version(): string;
}

/** One script to put into pages. */
export interface PageScript {
  ext: string;
  code: string;
}

export interface MenuItem {
  ext: string;
  id: string;
  title: string;
  icon: string;
  checked: boolean;
}

/** Where the person long-pressed, for extension menu items. */
export interface MenuTarget {
  tab: number;
  pageUrl: string;
  frameUrl: string;
  linkUrl: string;
  srcUrl: string;
  mediaType: string;
  selection: string;
  editable: boolean;
}
