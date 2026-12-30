# AGENTS.md — Panduan Kontribusi & Agen

Dokumen ini untuk developer dan AI coding agent yang bekerja di repositori **Neon Pong**.

## Ringkasan Proyek

- Game ping pong neon melawan AI atau pemain lain (online 1v1 + penonton), dibuat dengan
  **Godot 4.8** dan **GDScript** (renderer GL Compatibility).
- Semua visual digambar prosedural lewat `_draw()` dan semua suara disintesis saat runtime.
  Tidak ada file gambar/audio/font eksternal di repo.
- Multiplayer memakai dedicated server otoritatif (satu proses, banyak room, room code
  4 karakter): fisika 60 Hz di server, snapshot 30 Hz ke klien. Seluruh gameplay lewat
  **WebRTC DataChannel (UDP)** (channel `control` reliabel + channel `state` unreliable);
  HTTPS/HTTP signaling hanya dipakai saat konek/negosiasi WebRTC.
- Target klien: Web (WebRTC bawaan browser), desktop (Linux/Windows/macOS), Android 64-bit
  (`arm64-v8a`, `x86_64`; 32-bit tidak didukung webrtc-native → dicek saat runtime).
- Lisensi proyek: **MIT** (lihat `LICENSE`). Semua file `.gd` memiliki header
  `SPDX-License-Identifier: MIT`.

## Cara Menjalankan & Menguji

```bash
# sekali saja: pasang GDExtension webrtc-native (tidak di-commit, folder addons/ di-gitignore)
curl -fsSL -o /tmp/webrtc-native.zip \
  https://github.com/godotengine/webrtc-native/releases/download/1.2.2-stable/godot-extension-webrtc_native.zip
unzip -q -o /tmp/webrtc-native.zip -d .
godot --headless --path . --import

# jalankan game (klien)
godot --path .

# smoke test headless klien (tidak boleh ada error/warning)
godot --headless --path . --quit-after 90

# dedicated server lokal (satu proses untuk semua room)
godot --headless --path . -- --server --port=8080
# cek: curl http://127.0.0.1:8080/health
```

- Engine yang dipakai saat pengembangan: `~/Downloads/Godot_v4.8-stable_linux.x86_64`
  (sesuaikan dengan `godot` di PATH Anda).
- Setelah menambah/mengubah `class_name`, jalankan `--headless --path . --import` agar
  global class terdaftar.
- Untuk verifikasi visual, jalankan dengan display lalu ambil screenshot, atau uji logika
  lewat script `SceneTree`/scene sementara (`--headless`) lalu **hapus file sementaranya**.
- Uji online headless: jalankan server di port 8080 lalu buat scene/script sementara yang
  memakai dua `NetClient` (pemain) + satu `NetClient` (penonton) atau dua instance
  `scenes/main.tscn`; uji connect → buat/gabung/tonton → siap → snapshot/event → reconnect
  (tutup `_link` paksa) → keluar/menyerah → rematch. Jangan commit file tes sementara.
- Di browser, WebRTC butuh secure context (HTTPS) kecuali `localhost`. Untuk uji lokal,
  jalankan server signaling di origin yang sama dengan halaman Web; klien native bisa
  diarahkan ke server lokal dengan `-- --server-url=http://localhost:8080`.
- Server default klien adalah `https://ping-pong.rakawik.my.id` (`NetConfig.DEFAULT_SERVER_URL`);
  layar multiplayer otomatis connect lalu menampilkan pilihan host / guest / tonton.

## Struktur & Tanggung Jawab

```
scenes/
  boot.tscn                  # main_scene: pilih server (--server) atau klien
  server/server.tscn         # dedicated server headless
  main.tscn                  # root klien: dunia + kamera + CanvasLayer UI + NetClient
  world/
    background.tscn          # latar neon + grid animasi
    field.tscn               # border lapangan, garis tengah, kilatan gol
    ball.tscn                # bola + trail + ring tunggu serve (visual saja)
    particles.tscn           # sistem partikel ringan
    paddle_player.tscn       # paddle pemain (input mouse/sentuh/keyboard)
    paddle_ai.tscn           # paddle sisi lawan (visual saja)
  ui/
    hud.tscn                 # skor, label nama, rally, status koneksi, petunjuk tombol
    menu.tscn                # menu utama (MULAI lokal + MULTIPLAYER)
    pause_menu.tscn          # overlay pause (lokal)
    game_over.tscn           # overlay hasil akhir lokal
    online_menu.tscn         # layar connect/lobi/room tunggu/bar penonton
    online_over.tscn         # overlay hasil akhir online + vote rematch
scripts/
  boot.gd                    # parse --server dari user args, muat scene server/klien
  main.gd                    # state machine + alur lokal & online + skor + efek (koordinator)
  config/
    game_config.gd           # SEMUA konstanta game: ukuran, warna, kecepatan, AI
    net_config.gd            # SEMUA konstanta jaringan: port, timeout, room, ICE, versi protokol
  sim/
    pong_match.gd            # PongMatch: simulasi murni (fisika, skor, serve, event dict)
  net/
    protocol.gd              # NetProtocol: framing control JSON, input, snapshot biner, event
    net_peer_link.gd         # NetPeerLink: wrapper WebRTCPeerConnection + 2 DataChannel
    net_client.gd            # NetClient (Node): signaling HTTP, lobby, reconnect, sinyal ke Main
    server/
      http_server.gd         # NetHttpServer: HTTP/1.1 minimal (TCPServer) + CORS
      room.gd                # NetRoom: pemain/penonton, tick PongMatch, broadcast, grace
      server_main.gd         # dedicated server: /health, /api/connect, /api/session/{id}/poll
  autoload/sfx.gd            # singleton "Sfx": sintesis nada + pool AudioStreamPlayer
  world/
    ball.gd                  # visual bola; sync(pos, vel, active, delta)
    paddle.gd                # base class Paddle: place(side), get_rect(), clamp_y(), apply_y()
    player_paddle.gd         # extends Paddle; input mouse/touch/keyboard -> target_y
    ai_paddle.gd             # extends Paddle; visual saja untuk sisi lawan
    background.gd
    field.gd
    particles.gd
  ui/
    ui_kit.gd                # helper gambar UI statis: teks neon, tombol, pill, dim
    hud.gd
    menu.gd                  # MainMenu; signal start_requested(difficulty), online_requested
    pause_menu.gd            # PauseMenu; signal resume_requested / menu_requested
    game_over_menu.gd        # GameOverMenu; signal restart_requested / menu_requested
    online_menu.gd           # OnlineMenu; signal aksi lobby/room
    online_over.gd           # OnlineOverMenu; signal rematch_requested / leave_requested
```

### Alur & Signal

- `Main` (`scripts/main.gd`) memiliki state `MENU`, `PLAYING`, `PAUSED`, `GAME_OVER` dan
  mode `LOCAL` atau `ONLINE`.
- Mode lokal: `Main` memanggil `PongMatch.step()` fixed 60 Hz lalu menyinkronkan visual
  lewat `ball.sync()` / `paddle.apply_y()`. `Main` memicu `Sfx`, partikel, shake, skor.
- Mode online: server menjalankan `PongMatch` yang sama di `NetRoom`; klien hanya
  mengirim input (`target_y`), menerima event reliabel (`serve`, `wall_hit`, `paddle_hit`,
  `goal`, `game_over`) dan snapshot biner 30 Hz. `Main` melakukan prediksi paddle lokal,
  interpolasi + ekstrapolasi bola/lawan, dan memproses event ke efek yang sama.
- `Ball` dan `Paddle` adalah visual; tidak tahu soal skor, jaringan, atau aturan main.
- `MainMenu`, `PauseMenu`, `GameOverMenu`, `OnlineMenu`, `OnlineOverMenu` menangani input
  layarnya sendiri dan berkomunikasi ke `Main` lewat signal.
- `NetClient` tidak tahu fisika/tampilan; ia mengurus signaling HTTP (`/api/connect`,
  `/api/session/{id}/poll`), negosiasi `NetPeerLink`, `HELLO` (dengan token untuk resume),
  room, ping/RTT, dan sinyal ke `Main` (`state_changed`, `room_updated`, `left_room`,
  `notice_received`, `error_received`, `match_event`, `snapshot_received`).
- Server: `server_main.gd` menangani routing HTTP & sesi; `NetRoom` menangani keanggotaan
  (2 pemain + maks 8 penonton), state `waiting|playing|game_over`, ready/rematch, grace
  reconnect 15 detik, forfeit saat pemain keluar/putus, dan tick simulasi. Satu-satunya
  pemilik skor/aturan di online adalah server.
- Semua akses WebRTC lewat `ClassDB.instantiate("WebRTCPeerConnection")` di `NetPeerLink`
  agar proyek tetap parse/jalan tanpa addon (mode lokal aman; cek `NetConfig.webrtc_available()`).
- Node dunia yang perlu diakses `Main` memakai `unique_name_in_owner` di `main.tscn` dan
  diambil lewat `%Nama` (termasuk `%Net`, `%OnlineMenu`, `%OnlineOver`).

## Konvensi Kode

- Gunakan GDScript bertipe (`var x: float`, `-> void`) dan `class_name` untuk kelas yang
  dipakai lintas file.
- Jangan menaruh angka ajaib di script world/UI — tambahkan ke `GameConfig` (game) atau
  `NetConfig` (jaringan). Pengecualian: konstanta layout lokal yang hanya dipakai satu
  layar UI.
- Jangan menambah logika permainan ke layar UI, `Ball`, atau `NetClient`; koordinasikan
  lewat `Main`/server dan signal.
- Fisika online wajib memakai `PongMatch` yang sama dengan mode lokal (jangan duplikasi).
- Efek suara baru: tambahkan entri di `_streams` pada `scripts/autoload/sfx.gd`, lalu
  panggil `Sfx.play("nama")`.
- Gambar UI/style yang dipakai lebih dari satu layar taruh di `UiKit` agar tidak duplikat.
- Pertahankan gaya visual: latar gelap, aksen cyan (`COL_PLAYER`) vs magenta (`COL_AI`),
  teks `COL_TEXT`, glow berlapis.
- Komentar dan teks UI memakai Bahasa Indonesia; nama identifier dalam Bahasa Inggris.
- Format indentasi: tab (mengikuti `.editorconfig`).
- Protokol: naikkan `NetConfig.PROTOCOL_VERSION` bila format pesan/snapshot/event berubah;
  server menolak `HELLO` dengan versi berbeda.

## Aturan Lisensi & Aset (PENTING)

Proyek ini open source dengan lisensi **MIT** dan harus tetap bebas masalah legal:

1. **Hanya tambahkan karya orisinal atau yang lisensinya kompatibel** (MIT, CC0, CC-BY
   dengan atribusi, OFL untuk font) — dan catat atribusinya.
2. **Jangan menyalin aset berlisensi ketat** seperti ikon/logo pihak ketiga, sprite
   berbayar, atau audio berhak cipta. Ikon proyek (`icon.svg`) adalah desain orisinal —
   jangan diganti dengan logo Godot default atau logo pihak lain.
3. **GDExtension webrtc-native tidak di-commit**: folder `addons/` ada di `.gitignore`
   dan plugin diunduh saat build/development. Salinan lisensi pihak ketiga disimpan di
   `licenses/webrtc-native/` dan diatribusikan di `THIRD_PARTY_NOTICES.md` serta `README.md`.
   Jangan commit binary plugin, `.godot/`, atau hasil build/export.
4. **Font**: gunakan `ThemeDB.fallback_font` / `UiKit.font()` (font bawaan engine Godot).
   Jangan menambahkan file font tanpa menyertakan lisensinya (OFL) dan mencatatnya.
5. Jika suatu saat menambah aset/pihak ketiga lain, wajib: pastikan lisensinya kompatibel
   MIT, simpan salinan lisensinya, dan perbarui `THIRD_PARTY_NOTICES.md` (atau bagian
   kredit di `README.md`).
6. Jangan menghapus `LICENSE`, `THIRD_PARTY_NOTICES.md`, `licenses/`, atau header
   `SPDX-License-Identifier: MIT` di file source.

## Build & Rilis

- Workflow: `.github/workflows/build.yml`; definisi preset ekspor: `export_presets.cfg`.
- Semua target di-build di satu runner `ubuntu-26.04` (x64) memakai cross-export Godot +
  export template resmi; tanpa QEMU dan tanpa runner Windows/ARM.
- Sebelum import/export, workflow mengunduh `godot-extension-webrtc_native.zip` dari
  rilis webrtc-native `WEBRTC_NATIVE_VERSION` (`1.2.2-stable`) ke `addons/webrtc_native/`.
- Target build: Web, Android (hanya `arm64-v8a` + `x86_64`), Linux (`x86_64`, `x86_32`,
  `arm64`, `arm32`), Windows (`x86_64`, `x86_32`, `arm64`), dan Server Linux `x86_64`.
- Versi proyek ada di `application/config/version` (`project.godot`) dan ditampilkan di
  menu utama. Build CI mem-patch `config/version` di working copy sesuai versi build;
  repo tidak berubah.
- Trigger tes: `push` semua branch, `pull_request`, `workflow_dispatch` → hasil hanya jadi
  artifact workflow (versi `0.0.0-dev.<run_number>`).
- Trigger rilis: event `release: [published]` dengan tag SemVer `vX.Y.Z` (opsional suffix
  prerelease/build) → build semua target lalu upload 10 zip
  `neon-pong-<versi>-<target>.zip` ke release lewat `gh release upload`. Disarankan tag
  berawalan `v` (mis. `v0.0.1`); prefix `v` dihapus dari versi build.
- Android memakai JDK 17 + Android SDK (cmdline-tools, `platform-tools`,
  `build-tools;36.1.0`, `platforms;android-36`) dan APK universal untuk 2 ABI. Project
  setting `rendering/textures/vram_compression/import_etc2_astc=true` wajib aktif untuk
  ekspor Android; preset Android juga mengaktifkan permission internet.
- Build server (`server|Server Linux x86_64`) menghasilkan `neon-pong-server` + `.pck` +
  `libwebrtc_native.*.so`; jalankan `./neon-pong-server --headless -- --server` (lihat
  README untuk contoh systemd + reverse proxy HTTPS Caddy).
- Signing Android opsional lewat secrets `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`; tanpa itu CI membuat keystore
  sementara.
- Versi Godot di workflow: env `GODOT_VERSION` (`4.8-stable`); folder template diturunkan
  otomatis (`4.8.stable`).
- Saat menambah target/arch baru: tambahkan preset di `export_presets.cfg`, entri di daftar
  target workflow, dan pastikan nama template ada di file `export_templates.tpz` resmi
  Godot.

## Checklist Sebelum Commit

- [ ] `godot --headless --path . --quit-after 90` bersih tanpa error/warning.
- [ ] Uji alur lokal: menu → mulai → pause/lanjut → gol → game over → main lagi/menu.
- [ ] Uji alur online: server → hubungkan → buat/gabung/tonton → siap → main → gol/game
      over → rematch/keluar, serta reconnect singkat dan penonton keluar/masuk.
- [ ] Tidak ada file sementara (`_*.gd`, `_*.tscn`, screenshot, dsb.) yang ikut ter-commit.
- [ ] Tidak ada `addons/`, binary, atau aset pihak ketiga baru tanpa lisensi & atribusi.
- [ ] Konstanta baru ditaruh di `GameConfig`/`NetConfig` bila dipakai lebih dari satu tempat.
- [ ] Jika mengubah `export_presets.cfg` / workflow, cek ekspor lokal atau jalankan workflow
      lewat `workflow_dispatch`.
