// Puts Air's page scripts together into one start script, each on the sites it was written for.
import { inSet } from '../core/Urls';

export interface PageFiles {
  page: string;
  cosmetic: string;
  youtube: string;
  keepalive: string;
  h264: string;
}

/** What a page's scripts get to know. */
export interface PageConfig {
  ads: boolean;
  level: number;
  bg: boolean;
  gpc: boolean;
  fp: boolean;
  logins: boolean;
  /** 0 ask, 1 allowed, 2 blocked. */
  notify: number;
}

const KEEPALIVE = 'youtube.com|youtube-nocookie.com|soundcloud.com|open.spotify.com|twitch.tv|dailymotion.com';

export function buildPageScript(f: PageFiles): string {
  return `(function(){
if(!/^https?:$/.test(location.protocol)||/\\.airext\\.local$/.test(location.hostname))return;
var K='__airPage';if(Object.prototype.hasOwnProperty.call(window,K))return;Object.defineProperty(window,K,{value:1});
var host=location.hostname,isTop=window.top===window;
var ask=function(o){try{return airExt.page(JSON.stringify(o));}catch(e){return'';}};
var cfg={};try{cfg=JSON.parse(ask({m:'cfg',host:isTop?host:''})||'{}');}catch(e){}
var exportFunction=function(f){return f;};
var browser={runtime:{sendMessage:function(m){return Promise.resolve(m.t==='bg'?cfg.bg!==false:cfg);}}};
var on=function(list){return new RegExp('(^|\\\\.)('+list.replace(/\\./g,'\\\\.')+')$').test(host);};
${f.h264}
if(cfg.bg!==false&&on('${KEEPALIVE}')){${f.keepalive}
}
var go=function(){
if(isTop&&on('youtube.com')){${f.youtube}
}else if(isTop){${f.cosmetic}
}
};
if(document.documentElement)go();else{var o=new MutationObserver(function(){if(document.documentElement){o.disconnect();go();}});o.observe(document,{childList:true});}
${f.page}
})();`;
}

/** A call into translate.js. */
export function translateCall(script: string, command: string, id: number, texts: string[] | null): string {
  return `${script.replace(/^(\s*\/\/[^\n]*\n)+/, '').trim()}(${JSON.stringify(command)},${id},${JSON.stringify(texts)})`;
}

/** Puts a saved sign-in into the page's form. Runs only after the person picked it. */
export function fillCall(user: string, pass: string): string {
  return `(function(u,p){var set=function(e,v){if(!e)return;var d=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value');d.set.call(e,v);
e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));};
var a=document.activeElement,s=a&&a.form?a.form:document,all=Array.prototype.slice.call(s.querySelectorAll('input')),w=null,n=null;
for(var i=0;i<all.length;i++){var e=all[i];if(e.type==='password'){w=e;break;}if(/^(text|email|tel)$/.test(e.type)&&e.offsetParent!==null)n=e;}
if(!w&&a&&a.tagName==='INPUT')n=a;if(u)set(n,u);set(w,p);return w?'filled':'user';})(${JSON.stringify(user)},${JSON.stringify(pass)})`;
}

/** Reads the answer of the translation service: a list of strings, or of [text, language] pairs. */
export function parseTranslation(json: string, count: number): string[] | null {
  try {
    const v = JSON.parse(json) as unknown;
    if (!Array.isArray(v)) {
      return null;
    }
    const list = count === 1 && v.length === 2 && typeof v[0] === 'string' && typeof v[1] === 'string' ? [v[0]] : v;
    const out = list.map(x => Array.isArray(x) ? String(x[0]) : String(x));
    return out.length === count ? out : null;
  } catch (e) {
    return null;
  }
}

/** Whether a page is already in the person's language, or doesn't say. */
export function sameLanguage(page: string, mine: string): boolean {
  const base = (s: string) => s.toLowerCase().split(/[-_]/)[0];
  return !page || !mine || base(page) === base(mine);
}

const PRIVATE_SITES = new Set<string>(['mail.google.com', 'outlook.live.com', 'outlook.office.com', 'web.whatsapp.com', 'paypal.com']);

/** Text of these is never sent for translation unless asked for. */
export function keepPrivate(host: string): boolean {
  return inSet(PRIVATE_SITES, host) || /(^|\.)(bank|banking|mail|webmail|login|accounts?)\./i.test(host);
}
