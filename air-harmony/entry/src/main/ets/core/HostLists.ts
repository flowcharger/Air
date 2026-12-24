// Site lists carried over from Urls.kt.

/** Sites where tracker blocking must stay off (video sites, captchas and checks). */
export const NO_BLOCK_HOSTS: string[] = [
  'youtube.com', 'youtu.be', 'youtube-nocookie.com', 'googlevideo.com', 'ytimg.com', 'cloudflare.com',
  'cloudflareinsights.com', 'hcaptcha.com', 'recaptcha.net', 'arkoselabs.com', 'funcaptcha.com', 'turnstile.com',
  'redd.it', 'redditmedia.com', 'redditstatic.com', 'vimeocdn.com', 'ttvnw.net', 'dmcdn.net'
];

/** Known ad hosts, checked on navigations (a page or a frame opening) while the long list is still loading. */
export const AD_HOSTS: string[] = [
  'doubleclick.net', 'googlesyndication.com', 'googleadservices.com', 'adservice.google.com',
  'googletagservices.com', 'google-analytics.com', 'amazon-adsystem.com', 'adnxs.com', 'adsrvr.org',
  'bidswitch.net', 'casalemedia.com', 'contextweb.com', 'criteo.com', 'criteo.net', 'media.net', 'mgid.com',
  'moatads.com', 'openx.net', 'pubmatic.com', 'revcontent.com', 'rlcdn.com', 'rubiconproject.com',
  'scorecardresearch.com', 'sharethrough.com', 'smartadserver.com', 'taboola.com', 'outbrain.com',
  'triplelift.com', 'yieldmo.com', 'zedo.com', 'popads.net', 'propellerads.com', 'adcolony.com', 'applovin.com',
  'chartboost.com', 'exoclick.com', 'juicyads.com', 'trafficjunky.net', 'adform.net', 'advertising.com',
  'serving-sys.com', 'yahoo.com/serve', 'adtech.de', '2mdn.net', 'adsafeprotected.com', 'ads-twitter.com',
  'quantserve.com', 'bluekai.com', 'demdex.net', 'krxd.net', 'turn.com', 'adroll.com', 'aol.com/dartproxy',
  'connexity.net', 'flashtalking.com', 'spotxchange.com', 'springserve.com', 'popcash.net', 'admaven.com',
  'adk2.com', 'adk2x.com', 'exosrv.com', 'clickadu.com', 'adsterra.com', 'hilltopads.net', 'popmyads.com',
  'adskeeper.co.uk', 'revenuehits.com', 'bidvertiser.com', 'infolinks.com', 'yllix.com', 'adbutler.com',
  'smartyads.com', 'pubnative.net', 'inner-active.mobi', 'mobfox.com', 'mobpartner.com', 'adcash.com',
  'adnium.com', 'clicksor.com', 'onclickmax.com', 'cpalead.com', 'cpmstar.com', 'unityads.unity3d.com',
  'ironsrc.com', 'startapp.com', 'tapjoy.com', 'vungle.com', 'zergnet.com', 'content.ad', 'sovrn.com',
  'indexexchange.com', 'rhythmone.com', 'telaria.com', 'districtm.io', 'sonobi.com', 'undertone.com', 'teads.tv',
  'gumgum.com', 'kargo.com', 'smaato.net', 'fyber.com', 'admixer.net', 'adition.com', 'yieldlab.net', 'emxdgt.com',
  '33across.com', 'lijit.com', 'pulsepoint.com', 'lkqd.net', 'exponential.com', 'tribalfusion.com', 'burstnet.com',
  'chitika.com', 'adblade.com', 'contentad.net', 'mgcash.com', 'adxpansion.com', 'trafficstars.com',
  'exdynsrv.com', 'onclckmn.com', 'adserverplus.com', 'yeahmobi.com', 'adtelligent.com', 'adpone.com',
  'improve-digital.com', 'smartclip.net'
];

/** Sites that break easily (video, sign-in, payments, banking). They only get the mildest blocking. */
export const FRAGILE_HOSTS: string[] = [
  'youtube.com', 'youtu.be', 'youtube-nocookie.com', 'googlevideo.com', 'ytimg.com', 'google.com', 'gstatic.com',
  'googleusercontent.com', 'gmail.com', 'microsoft.com', 'live.com', 'office.com', 'microsoftonline.com',
  'apple.com', 'icloud.com', 'netflix.com', 'primevideo.com', 'disneyplus.com', 'hulu.com', 'max.com',
  'spotify.com', 'twitch.tv', 'soundcloud.com', 'paypal.com', 'stripe.com', 'shopify.com', 'whatsapp.com',
  'github.com', 'gitlab.com', 'zoom.us', 'slack.com', 'discord.com', 'notion.so', 'facebook.com', 'instagram.com',
  'x.com', 'twitter.com', 'linkedin.com', 'reddit.com', 'amazon.com', 'ebay.com', 'wikipedia.org'
];

export const TRACKING_PARAMS: Set<string> = new Set<string>([
  'fbclid', 'gclid', 'gclsrc', 'dclid', 'gbraid', 'wbraid', 'msclkid', 'yclid', 'twclid', 'ttclid', 'li_fat_id',
  'igshid', 'mc_eid', 'mc_cid', '_hsenc', '_hsmi', 'mkt_tok', 'vero_id', 'wickedid', 'oly_enc_id', 'oly_anon_id',
  's_cid', '_ga', '_gl', 'scid'
]);

export const RISKY_EXT: Set<string> = new Set<string>([
  'apk', 'apks', 'xapk', 'exe', 'msi', 'bat', 'cmd', 'com', 'scr', 'pif', 'vbs', 'vbe', 'js', 'jse', 'wsf', 'wsh',
  'ps1', 'sh', 'jar', 'dmg', 'pkg', 'deb', 'rpm', 'lnk', 'reg', 'hta', 'cpl', 'dll', 'appimage'
]);
