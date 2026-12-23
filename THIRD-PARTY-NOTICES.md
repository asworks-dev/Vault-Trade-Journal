# Third-party notices

Vault Trade Journal is licensed under **GPL-3.0-only** (see [LICENSE](LICENSE)).
It is built with the open-source components below. Each component remains under
its own license; the licenses do not change the GPL-3.0-only terms of Vault Trade
Journal's own code.

The full license texts are in [`licenses/`](licenses) and in every packaged
Windows build under `resources/licenses/`.

## Bundled at runtime

| Component | Version | License | Copyright |
| --- | --- | --- | --- |
| [Electron](https://www.electronjs.org/) | 45.8.2 | MIT | Copyright (c) Electron contributors; Copyright (c) 2013-2020 GitHub Inc. |
| [React](https://react.dev/) | 18.3.1 | MIT | Copyright (c) Facebook, Inc. and its affiliates. |
| [React DOM](https://react.dev/) | 18.3.1 | MIT | Copyright (c) Facebook, Inc. and its affiliates. |
| [scheduler](https://www.npmjs.com/package/scheduler) | 0.23.2 | MIT | Copyright (c) Facebook, Inc. and its affiliates. |
| [lucide-react](https://lucide.dev/) | 0.468.0 | ISC | Copyright (c) for portions of Lucide are held by Cole Bemis 2013-2022 as part of Feather (MIT). All other copyright (c) for Lucide are held by Lucide Contributors 2022. |
| [jsQR](https://github.com/cozmo/jsQR) | 1.4.0 | Apache-2.0 | Copyright (c) Cosmo Wolfe and contributors. |
| [qrcode-generator](https://github.com/kazuhikoarase/qrcode-generator) | 2.0.4 | MIT | Copyright (c) 2009 Kazuhiko Arase. |
| [Roboto](https://fonts.google.com/specimen/Roboto) (embedded in exported PDFs) | Regular, Bold | Apache-2.0 | Copyright 2011 The Roboto Project Authors. |
| [Roboto Mono](https://fonts.google.com/specimen/Roboto+Mono) (embedded in exported PDFs) | Regular, Bold | OFL-1.1 | Copyright 2015 The Roboto Mono Project Authors. |

License texts:

- [`licenses/Roboto-Apache-2.0.txt`](licenses/Roboto-Apache-2.0.txt)
- [`licenses/Roboto-Mono-OFL-1.1.txt`](licenses/Roboto-Mono-OFL-1.1.txt)
- [`licenses/Electron-MIT.txt`](licenses/Electron-MIT.txt)
- [`licenses/React-MIT.txt`](licenses/React-MIT.txt)
- [`licenses/React-DOM-MIT.txt`](licenses/React-DOM-MIT.txt)
- [`licenses/Scheduler-MIT.txt`](licenses/Scheduler-MIT.txt)
- [`licenses/Lucide-ISC.txt`](licenses/Lucide-ISC.txt)
- [`licenses/jsqr-Apache-2.0.txt`](licenses/jsqr-Apache-2.0.txt)
- [`licenses/qrcode-generator-MIT.txt`](licenses/qrcode-generator-MIT.txt)

Electron bundles Chromium and Node.js. Their license files are included in every
packaged build as `resources/LICENSE.electron.txt` and
`resources/LICENSES.chromium.html`.

## Build and development tools

These packages are used only to build, typecheck or package the app. They are
not part of the application interface; their license texts are distributed in
their respective npm packages.

| Tool | Version | License |
| --- | --- | --- |
| [Vite](https://vite.dev/) | 6.4.6 | MIT |
| [TypeScript](https://www.typescriptlang.org/) | 5.9.3 | Apache-2.0 |
| [electron-builder](https://www.electron.build/) | 26.18.0 | MIT |
| [@vitejs/plugin-react](https://www.npmjs.com/package/@vitejs/plugin-react) | 4.7.0 | MIT |
| [concurrently](https://www.npmjs.com/package/concurrently) | 9.2.5 | MIT |
| [cross-env](https://www.npmjs.com/package/cross-env) | 7.0.3 | MIT |
| [wait-on](https://www.npmjs.com/package/wait-on) | 8.0.5 | MIT |
| [@types/node](https://www.npmjs.com/package/@types/node) | 22.20.5 | MIT |
| [@types/react](https://www.npmjs.com/package/@types/react) | 18.3.31 | MIT |
| [@types/react-dom](https://www.npmjs.com/package/@types/react-dom) | 18.3.7 | MIT |

The TypeScript license text is included at
[`licenses/TypeScript-Apache-2.0.txt`](licenses/TypeScript-Apache-2.0.txt).

Versions match `package-lock.json` for release 2.3.7. electron-builder's transitive build tools are held at patched versions through npm `overrides` in `package.json` (tar 8.1.12, minimatch 11.0.22, plist 6.0.2, @electron/asar 4.3.4, @electron/universal 3.0.6, semver 7.8.6).

## Images, icons and fonts

The Vault Trade monogram, application icon and favicon are original artwork made
for Vault Trade Journal and are licensed with the project under GPL-3.0-only.
The interface uses the operating system's system font stack and bundles no web
fonts for the UI. Exported PDFs embed unmodified copies of Roboto and Roboto
Mono (stored as base64 in `src/services/pdf/fontData.ts`) under the Apache-2.0
and SIL OFL 1.1 licenses listed above. Icons rendered through `lucide-react`
are covered by Lucide's license above.

## Audio

The notification sound (`public/sounds/notification.mp3`, and the matching
`res/raw/notification.mp3` resource in the Android app) was made for Vault
Trade Journal and is licensed with the project under GPL-3.0-only.

## No warranty

The third-party components are provided "as is", without warranty of any kind,
as described in their respective licenses.
