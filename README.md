# Unhook

A small macOS menu bar app that removes tracking from links you copy.

Copy `https://www.youtube.com/watch?v=abc&si=Xy12&feature=share` and you paste `https://www.youtube.com/watch?v=abc`. That's all it does. It has no window and no Dock icon, and nothing for you to do.

## Install

```bash
brew install --cask philipsjordan/tap/unhook
```

No Homebrew? The install script needs nothing else, and updates Unhook in place when you run it again:

```bash
curl -fsSL https://raw.githubusercontent.com/philipsjordan/unhook/main/install.sh | bash
```

Or download the DMG from [Releases](https://github.com/philipsjordan/unhook/releases/latest) and drag Unhook to Applications. It isn't notarised yet, so the first time, right-click Unhook.app and choose **Open** (Homebrew and the install script skip this step for you). Requires macOS 14 or later.

## What it removes

- **Tracking parameters on every site**: `utm_*`, `fbclid`, `gclid`, `msclkid`, `mc_cid`, `_hsenc` and similar.
- **Share tokens on the sites that add them**: YouTube `si`, Spotify `si`, X `s`/`t`, Instagram `igsh`, Facebook `mibextid`, TikTok, LinkedIn, Reddit, Pinterest, Threads, Snapchat, Twitch, Tumblr, Quora, Vimeo, SoundCloud, Apple Music, Substack, Medium, Steam, Figma, Amazon (shortened to `/dp/ASIN`).
- **Redirect wrappers**: Outlook SafeLinks, Google, Bing, DuckDuckGo, Facebook, Instagram, Threads, LinkedIn, YouTube, Reddit, TikTok, Tumblr, Medium, Steam and Slack, unwrapped to the real destination.
- **Text fragments** (`#:~:text=…`).

Parameters that do something stay: YouTube `t`, Medium `sk`, Vimeo `h`, Figma `node-id`, Apple Music `i`, and `s`, `t` or `ref` on sites Unhook doesn't know.

It leaves the clipboard alone when it holds anything other than exactly one link: text with a link in it, rich text, images, or anything a password manager marks as concealed.

## Why it matters

Tracking parameters tell the site who shared a link, with whom, from which app and when. Pasting one into a chat or document passes that on to everyone who opens it, and links you share with a friend can connect your accounts to theirs. They also make links long and messy.

## Privacy

- **No network.** Unhook never connects to the internet. It doesn't expand short links (`t.co`, `vm.tiktok.com`, `pin.it`) because that would mean visiting them.
- **Nothing written to disk** except your settings and the tracker counter.
- **The original link stays in memory for 60 seconds**, so you can restore it from the menu, then it's gone.
- **The clipboard is read only when it changes.** Unhook checks the change counter every 0.4 s, which doesn't read the contents.
- No analytics. The "trackers removed" count is local only.

## Use

- **Menu bar icon** (optional): after a clean it opens briefly into a pill like `✓ youtube.com · 3 removed`. Click it (left or right) for the menu: an on/off switch, **Restore Original Link**, the counter, **Notify** (none, a toast or a notification on each clean), Settings and Quit.
- **Settings**: turn cleaning on or off, pick how to be notified of each clean besides the pill (none, a toast or a notification), show the menu bar icon, open at login, reset the counter. With the menu bar icon hidden, open Unhook again to get to Settings.

## Build

Requires macOS 14 or later and Xcode (or its command line tools).

```bash
./build.sh            # build/Unhook.app
./build.sh --install  # and copy it to /Applications
swift test            # every case in cases.json
scripts/release.sh 0.1.0  # universal zip + DMG in dist/ for a GitHub release
```

Toast designs are still an experiment, and only in local builds (`./build.sh`; release builds use `--public`, which leaves them out): hold ⌥ in the menu and pick **Toast Playground…** (or launch with `--playground`) to fire each one with different links, in slow motion or held on screen. `Unhook --toast-demo all` plays them all and quits.

`build/Unhook.app/Contents/MacOS/Unhook --self-test` runs the real clipboard watcher once (clean, counter, restore), puts your clipboard back and quits.

The name is provisional. `APP_NAME` and `BUNDLE_ID` at the top of `build.sh` set it everywhere the app shows it.

## Rules

The rules are data, not code: [`Sources/UnhookCore/Resources/rules.json`](Sources/UnhookCore/Resources/rules.json), with test cases in [`cases.json`](Sources/UnhookCore/Resources/cases.json) next to it. Both are meant to be shared with other clients (a Raycast extension is planned). To add a site, add an entry to `rules.json` and at least one case to `cases.json` (one `expected` case, plus an `unchanged: true` case for any parameter that has to stay), then run `swift test`.

Known gaps: Mailchimp and HubSpot click-tracking links (`list-manage.com/track/click`, `hubspotlinks.com`) don't contain the destination, so they can't be unwrapped without visiting them. Their parameters on the landing page (`mc_cid`, `_hsenc`, `__hstc` …) are removed. Substack and Medium rules only cover their own domains, not publications on custom domains.

## Website

`site/` is the website: a static [Astro](https://astro.build) site where anyone can paste a link and see what it gives away. The home page is a chat in systm's style: paste a link, it posts as your message and the reply shows the clean link and what each tracker was doing. `/glass` is the same chat with its buttons drawn as Liquid Glass components, to compare. `/platforms` lists every platform, and `/platforms/<id>` is a page per platform (what it adds to links, what each tag reveals, a real before-and-after, questions), its words built from the rules and tracker notes in `site/src/lib/platformCopy.ts`. It cleans links in the browser with `site/src/lib/cleaner.ts`, a TypeScript port of the Swift cleaner that reads the same `rules.json` and passes the same `cases.json` (meant for the Raycast extension too). What each tracker does, in plain words, lives in [`trackers.json`](Sources/UnhookCore/Resources/trackers.json) next to the rules. The site loads nothing from other servers: no analytics, no cookies, fonts and logos served from the site itself.

```bash
cd site
npm install
npm run dev     # http://localhost:5190
npm test        # every case in cases.json, through the TypeScript cleaner
npm run build   # static site in site/dist
```

The download link, Homebrew command, GitHub URL and app name are in `site/src/config.ts`. See [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES.md) for the logos and fonts.

## License

MIT. See [LICENSE](LICENSE).
