# Brouwster

A macOS "browser" that never shows a web page. Set it as the default browser and it:

1. strips tracking parameters (`utm_*`, `fbclid`, LinkedIn `trk`/`rcm`, X `s`/`t`, YouTube/Spotify `si`, newspaper share ids…) from the link, and
2. opens the cleaned link in the browser — or a Chrome/Edge/Brave/Vivaldi/Firefox **profile** — chosen by your domain rules.

A rule for `linkedin.com` matches `linkedin.com` and every `*.linkedin.com`. The most specific rule wins; other links go to the default target (Safari if none is set).

![Brouwster settings: domain rules routing linkedin.com, docs.google.com, github.com and notion.so to a Chrome work profile and youtube.com to a personal profile](docs/settings.webp)

## Build and install

```sh
swift test                   # run the test suite
scripts/bundle.sh --install  # build, copy to ~/Applications and register with Launch Services
open ~/Applications/Brouwster.app
```

Brouwster is two apps in one bundle:

- **Brouwster.app** — the settings window, an ordinary app that quits when you close it.
- **Brouwster Router.app** (inside `Contents/Helpers`) — a background app with no window or Dock icon that is registered as the default browser and handles links. It re-reads the config for every link, so rule changes apply immediately.

Open Brouwster and click **Make Default Browser** (macOS asks for confirmation); this makes the router the default.

Config lives in `~/Library/Application Support/Brouwster/config.json`.

## Sync between Macs

Turn on **Sync with iCloud** in Brouwster on each Mac. Settings are shared through `Brouwster/settings.json` in iCloud Drive.

- Changes arrive when Brouwster (the settings app) is opened or brought to the front. Links are always routed from the local config, so they never wait for iCloud.
- The first sync on a Mac combines its rules with the shared ones; for the same domain the shared rule wins. After that the newest change wins.
- Before synced settings replace the local ones, those are kept in `config.backup.json` next to the config.
- Profiles are matched by account email, then by name, because directories such as `Profile 1` differ between Macs. A rule whose profile is missing on a Mac opens in that browser's last used profile there.
- The shared file contains the names and account emails of the profiles your rules use.

## Layout

- `Sources/BrouwsterCore` — tested logic: `URLCleaner`, `Router`, `ChromiumProfileScanner`, `FirefoxProfileScanner`, `LaunchPlan`, `ConfigStore`.
- `Sources/Brouwster` — settings app: Launch Services browser discovery and the SwiftUI settings window.
- `Sources/BrouwsterRouter` — background link handler using `LinkOpener` from the core.
- `open Package.swift` opens the project in Xcode.

## License

MIT, see [LICENSE](LICENSE).
