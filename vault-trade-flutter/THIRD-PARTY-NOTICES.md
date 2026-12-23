# Third-party notices

Vault Trade Journal for mobile is licensed under **GPL-3.0-only** (see
[LICENSE](LICENSE)). It is built with the open-source components below. Each
component remains under its own licence; those licences do not change the
GPL-3.0-only terms of Vault Trade Journal's own code.

Version numbers are the resolved versions in `pubspec.lock` for mobile release
3.1.9+13. The complete licence text of every Dart and Flutter package is shown
in the app under **Settings → Licence & notices → Open-source package
licences** and is distributed inside each package in the Flutter pub cache.

## Runtime packages

| Component | Version | Licence | Copyright |
| --- | --- | --- | --- |
| [Flutter](https://flutter.dev/) | 3.50.1 | BSD-3-Clause | Copyright 2014 The Flutter Authors |
| [Dart](https://dart.dev/) | 3.14.0 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| [material_ui](https://pub.dev/packages/material_ui) | 1.14.0 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| [cupertino_icons](https://pub.dev/packages/cupertino_icons) | 1.0.9 | MIT | Copyright (c) 2016 Vladimir Kharlampidi |
| [archive](https://pub.dev/packages/archive) | 4.7.1 | MIT | Copyright (c) 2013-2021 Brendan Duncan |
| [file_picker](https://pub.dev/packages/file_picker) | 13.6.3 | MIT | Copyright (c) 2018 Miguel Ruivo |
| [image_picker](https://pub.dev/packages/image_picker) | 1.2.4 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| [path](https://pub.dev/packages/path) | 1.9.1 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| [path_provider](https://pub.dev/packages/path_provider) | 2.1.6 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| [share_plus](https://pub.dev/packages/share_plus) | 13.3.1 | BSD-3-Clause | Copyright 2017, the Flutter project authors |
| [web](https://pub.dev/packages/web) | 1.1.2 | BSD-3-Clause | Copyright 2023, the Dart project authors |
| [qr_flutter](https://pub.dev/packages/qr_flutter) | 4.1.0 | BSD-3-Clause | Copyright (c) 2020, Luke Freeman |
| [mobile_scanner](https://pub.dev/packages/mobile_scanner) | 7.5.1 | BSD-3-Clause | Copyright (c) 2022, Julian Steenbakker |
| [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications) | 23.2.0 | BSD-3-Clause | Copyright 2018 Michael Bui |
| [timezone](https://pub.dev/packages/timezone) | 0.11.2 | BSD-2-Clause | Copyright (c) 2014, timezone project authors |
| [flutter_timezone](https://pub.dev/packages/flutter_timezone) | 5.1.1 | Apache-2.0 | See package `LICENSE` and `NOTICE` |
| [cryptography](https://pub.dev/packages/cryptography) | 2.9.0 | Apache-2.0 | See package `LICENSE` |
| [crypto](https://pub.dev/packages/crypto) | 3.0.8 | BSD-3-Clause | Copyright 2015, the Dart project authors |
| [http](https://pub.dev/packages/http) | 1.7.0 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| [pdf](https://pub.dev/packages/pdf) | 3.14.0 | Apache-2.0 | See package `LICENSE` |

Transitive Dart and Flutter packages are under their own licences and appear
in the same in-app licence page. Of the 94 transitive packages resolved in
`pubspec.lock`, all are under BSD-2-Clause, BSD-3-Clause, MIT or Apache-2.0,
except `dbus` (MPL-2.0). `dbus` is pulled in only by the Linux implementation
of `flutter_local_notifications` and is not compiled into the Android app.
The Flutter and Dart SDK packages ship under the BSD-3-Clause licence of the
Flutter and Dart projects.

## Build and development tools

| Tool | Version | Licence |
| --- | --- | --- |
| [flutter_lints](https://pub.dev/packages/flutter_lints) | 6.0.0 | BSD-3-Clause |
| [agent-browser](https://www.npmjs.com/package/agent-browser) | installed CLI | See installed package |
| [Node.js](https://nodejs.org/) | 24.x (preview tools only) | MIT and third-party licences |

`tools/serve-web.mjs`, `tools/seed-demo.mjs` and `tools/verify-preview.mjs`
use Node.js built-in modules only. They are not part of the phone app.

## Bundled fonts

The interface bundles three typefaces under the SIL Open Font License 1.1.
Their full licence texts are in [`licenses/`](licenses) and are bundled as app
assets.

| Font | Copyright | Licence file |
| --- | --- | --- |
| [Instrument Serif](https://github.com/Instrument/instrument-serif) | Copyright 2022 The Instrument Serif Project Authors | [`licenses/InstrumentSerif-OFL.txt`](licenses/InstrumentSerif-OFL.txt) |
| [Manrope](https://github.com/googlefonts/manrope) | Copyright 2018 The Manrope Project Authors | [`licenses/Manrope-OFL.txt`](licenses/Manrope-OFL.txt) |
| [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono) | Copyright 2020 The JetBrains Mono Project Authors | [`licenses/JetBrainsMono-OFL.txt`](licenses/JetBrainsMono-OFL.txt) |

## Artwork

The Vault Trade monogram, application icon and favicon are original artwork
made for Vault Trade Journal and are licensed with the project under
GPL-3.0-only. The home-screen icon and the splash logo come from these files.

## Audio

The notification sound (`res/raw/notification.mp3` on Android and the same
clip in the desktop app) was made for Vault Trade Journal and is licensed
with the project under GPL-3.0-only.

## No warranty

The third-party components are provided "as is", without warranty of any kind,
as described in their respective licences.
