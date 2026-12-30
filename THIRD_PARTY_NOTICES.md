# Third-Party Notices

Neon Pong sendiri dilisensikan di bawah MIT (lihat `LICENSE`). Proyek ini tidak
menyimpan binary pihak ketiga di repositori, tetapi build native (desktop dan
Android) serta dedicated server memakai GDExtension WebRTC berikut yang diunduh
saat proses build:

## webrtc-native

- Proyek: <https://github.com/godotengine/webrtc-native>
- Versi yang dipakai: `1.2.2-stable` (`godot-extension-webrtc_native.zip`)
- Lisensi: MIT — salinan di [`licenses/webrtc-native/LICENSE.webrtc-native`](licenses/webrtc-native/LICENSE.webrtc-native)
- Build Web tidak memakai GDExtension ini; build Web memakai implementasi
  `WebRTCPeerConnection` bawaan browser.

Library yang dibundel di dalam binary `webrtc-native`:

- **libdatachannel** — MPL-2.0 — [`LICENSE.libdatachannel`](licenses/webrtc-native/LICENSE.libdatachannel)
- **libjuice** — MPL-2.0 — [`LICENSE.libjuice`](licenses/webrtc-native/LICENSE.libjuice)
- **libsrtp** — BSD-3-Clause — [`LICENSE.libsrtp`](licenses/webrtc-native/LICENSE.libsrtp)
- **mbedTLS** — Apache-2.0 — [`LICENSE.mbedtls`](licenses/webrtc-native/LICENSE.mbedtls)
- **plog** — MIT — [`LICENSE.plog`](licenses/webrtc-native/LICENSE.plog)
- **usrsctp** — BSD-3-Clause — [`LICENSE.usrsctp`](licenses/webrtc-native/LICENSE.usrsctp)

Salinan lisensi tersebut disimpan di folder `licenses/webrtc-native/` agar tetap
ada di repositori walaupun folder `addons/` (tempat GDExtension diekstrak) tidak
di-commit.

## Godot Engine & font bawaan

- **Godot Engine** 4.8 — MIT — <https://godotengine.org/license/>
- Font default bawaan engine dipakai lewat `ThemeDB.fallback_font` / `UiKit.font()`.
