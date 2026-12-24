# Air for HarmonyOS

Air, rebuilt on **ArkWeb** (the system's web engine) and **ArkTS**. One project for HarmonyOS 4.x and HarmonyOS NEXT.
There is no Kotlin, no GeckoView and no Android layer in it, so it is a real NEXT app.

## Air Island

A black pill around the camera, after the iPhone's Dynamic Island: **Settings > Themes > Air Island**. The guide is in **Settings > Help**.
It belongs to Air and shows what Air does: every tab that plays, with its song and website, every download, timers, and charging. It isn't shown in
other apps or on the home screen. It is called "Air Island" because Dynamic Island is Apple's name.

## Status

Built for API 10 and API 12, and its screens were run in the SDK's own previewer. The extension system and page scripts
are tested in Chromium, the engine family ArkWeb belongs to. **It has not run on a phone yet.** Anything that needs one
(ArkWeb itself, fingerprint, printing, background sound, moving to another device) is written against the SDK but untried.
Keep your Android version of Air until this one has proved itself. Air for Android and this app don't share data: move
bookmarks and passwords with **Settings > Import and export**.

## Put it on your phone

You need [DevEco Studio](https://developer.huawei.com/consumer/en/deveco-studio/) 5.0 or newer and a Huawei account. HarmonyOS only installs
signed apps, and the signature has to be yours.

1. On the phone, tap **Settings > About phone > Software version** seven times, then turn on **USB debugging** in Developer options.
2. Check the phone's API level (`hdc` comes with DevEco Studio):

   ```bash
   hdc shell param get const.ohos.apiversion
   ```

   It has to say 10 or more. If it is lower, or `hdc` can't see the phone, stay on the Android version until NEXT arrives.
3. Open this folder in DevEco Studio. In **File > Project Structure > Signing Configs**, tick **Automatically generate signature**.
4. Pick a product next to the Run button: `default` for HarmonyOS 4.x, `next` for NEXT 5.0 and later. Press **Run**.

The bundle name is `com.liquidair.browser`. If Huawei says it is taken, change it in `AppScope/app.json5`.

## Where the Kotlin went

An ArkTS project can't compile Kotlin, so every file was carried over by hand, with the same settings, names and defaults.

| Kotlin | Now |
|---|---|
| MainActivity | `pages/Index`, `views/Chrome`, `Menu`, `Home`, `TabGrid`, `Library`, `Actions`, `entryability/EntryAbility` |
| Browser, Tab, MemoryManager, Permissions | `model/Browser`, `model/Tab` |
| Engine | `web/TabWeb`, `web/Bridge` |
| Prefs, SiteSettings | `native/Prefs` |
| Urls, Engines, Languages | `core/Urls`, `core/HostLists`, `core/Engines` |
| AdBlock (and its background.js) | `core/AdBlock` |
| Antivirus | `core/Antivirus` |
| Vault | `core/Logins`, `native/Vault` |
| BookmarkIo, BrowserImport | `core/Library` |
| News, Suggestions, HomeOverview, Sponsors | `core/Feed`, `model/Feeds`, `views/Home` |
| Downloads, DownloadsPage | `model/Downloads`, `views/DownloadsView` |
| ExtensionHost, ExtensionsPage, ExtensionPrompt | `ext/*`, `model/Extensions`, `views/ExtensionsView`, `views/Layers` |
| SettingsPage, SitePanel | `views/Settings`, `views/Menu` |
| PromptUi, SitePrompt | `views/Layers` |
| UiKit, CappedScroll, HomeIcons | `views/Kit` |
| PlaybackService, WebNotifier | `native/Sys` |
| Translate | `rawfile/web/translate.js`, `web/PageScripts` |
| HomeStats | Not carried over: nothing in the Android app shows it |

## What replaced GeckoView's own features

| GeckoView | Here |
|---|---|
| Built-in WebExtensions | Air's own extension system (`ext/`), for Chrome and Firefox extensions |
| Tracking and ad blocking | Every request passes Air Block before it leaves; ArkWeb's cookie switches do the rest |
| Fingerprinting protection | Common answers for hardware questions, and canvas readings that change per visit |
| Global Privacy Control | The page signal is added by `page.js` |
| Autofill and login saving | `page.js`, plus passwords sealed with a key in HUKS, the system key store |
| Offline translation | Google Translate. The page's text leaves the phone, so Air asks first |
| Website notifications | A replacement `Notification` that uses the system's notifications |
| Safe Browsing | ArkWeb's own check where the phone has it, and Air Sentinel |

## Extensions

From **Extensions > Explore** (addons.mozilla.org), or with **+** on that page: the Chrome Web Store, a link, or a `.crx`, `.xpi` or `.zip` file. There is
no size limit; large files are unpacked straight to storage. uBlock Origin Lite and Dark Reader ran on this system in Chromium.

What it can't do, because ArkWeb has no way in:

- Content scripts share the page's own JavaScript world. A hostile page could notice or disturb an extension.
- Blocking `webRequest` listeners decide on an address from the second request on. Block lists (declarativeNetRequest) work from the first.
- Rules that rewrite headers are skipped. There is no `identity`, no native messaging, and `cookies` gives names and values only.
- On API 10, content scripts don't run inside frames.

## HarmonyOS integration

Home-screen widget, app shortcuts, web links from other apps, moving the open page to another device, fingerprint and
face unlock, the media controls, notifications, system print, share, file and photo pickers, and light and dark mode.

## Different from Android

- Third-party apps can't put icons on the home screen. "Add to home screen" puts the page first in Air's widget instead.
- Downloads stay in Air's own folder. **Save to Files** copies one out.
- On HarmonyOS 4.x below API 11, private tabs share cookies with normal tabs. The private start page says so.
- The memory figure covers Air itself, not the web engine's processes.
- The "software video" switch is gone; asking sites for H.264 is always on.

## How the screens differ

The screens follow the Android version's sizes, colours, order and wording. The main ones were compared with it side by side in the previewer. What still differs:

- Letters use the phone's own font, HarmonyOS Sans, which is a little wider than Roboto. A few lines wrap or shorten earlier.
- The Extensions page has a **+** for the Chrome Web Store, links and files, and tapping an added extension opens its options.
- The Translate box says that Google Translate is used, where Android offers it as a second choice.
- Prompts the system draws itself (permissions, files, sharing, printing, fingerprint) look the way HarmonyOS draws them.
- The memory page explains what HarmonyOS can measure, and private tabs have a note below API 11.

Two faults of the Android version are fixed here: the fourth choice for ad blocking, cookies and wallpaper fit was never saved, and
"Clear browsing data" opened the import page.

## Build and test without DevEco Studio

`OHOS_SDK` is the SDK's folder for API 12 (the one that holds `ets`, `js` and `toolchains`). This gives an unsigned HAP.

```bash
OHOS_SDK=/path/to/sdk/12 scripts/build-cli.sh 10
```

```bash
OHOS_SDK=/path/to/sdk/12 node scripts/check-api.cjs 10
```

```bash
OHOS_SDK=/path/to/sdk/12 node --test tests/*.test.mjs
```

`tests/ext.e2e.mjs` and `tests/page.e2e.mjs` need Playwright with Chromium.

Licences: [LICENSE](LICENSE), [LOGO-LICENSE.md](LOGO-LICENSE.md), [NOTICE.md](NOTICE.md).
