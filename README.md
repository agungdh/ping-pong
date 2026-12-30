# Neon Pong

Game ping pong arcade bergaya neon melawan AI atau pemain lain secara online,
dibuat dengan **Godot 4.8 (GDScript)**. Semua visual digambar secara prosedural
dan semua efek suara disintesis saat runtime.

## Fitur

- 3 tingkat kesulitan AI (Mudah, Sedang, Susah) dengan prediksi pantulan bola
- **Multiplayer online 1v1 + penonton** lewat dedicated server dengan room code
  (maks 8 penonton per room, penonton bisa masuk di tengah pertandingan)
- Server otoritatif: simulasi 60 Hz di server, snapshot 30 Hz ke semua klien
- Gameplay penuh lewat **WebRTC DataChannel (UDP)**: channel reliabel untuk lobby/event
  dan unreliable untuk input/snapshot; HTTP(S) hanya untuk signaling saat konek
- Reconnect otomatis (grace 15 detik), rematch, dan mode tonton
- Efek neon, partikel, jejak bola, screen shake, dan skor animasi
- Efek suara prosedural (AudioStreamWAV yang dibuat saat runtime)
- Menu utama, pause, layar hasil akhir, dan layar multiplayer

## Kontrol

| Aksi | Tombol |
| --- | --- |
| Gerakkan paddle | Mouse / sentuh-drag / `W`-`S` / panah atas-bawah |
| Mulai / main lagi | `Enter` / `Space` / klik tombol |
| Buka multiplayer | `O` / klik **MULTIPLAYER** |
| Pilih kesulitan | `A`-`D`, panah kiri-kanan, `1`-`3`, atau klik |
| Pause / lanjut (lokal) | `P` / `Esc` / `Enter` |
| Menyerah / keluar (online) | `Esc` |
| Rematch (online) | `Enter` / `R` / klik **REMATCH** |
| Kembali ke menu | `Q` / `Esc` |
| Mute suara | `M` |

## Menjalankan

Buka folder proyek di Godot 4.8 lalu tekan Play, atau dari terminal:

```bash
godot --path .
```

Mode lokal/AI tidak membutuhkan addon atau koneksi internet.

### Menjalankan multiplayer online secara lokal

Dibutuhkan GDExtension resmi **webrtc-native** (lihat [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md))
di folder `addons/webrtc_native/` (folder `addons/` tidak di-commit):

```bash
curl -fsSL -o /tmp/webrtc-native.zip \
  https://github.com/godotengine/webrtc-native/releases/download/1.2.2-stable/godot-extension-webrtc_native.zip
unzip -q -o /tmp/webrtc-native.zip -d .
godot --headless --path . --import
```

Jalankan dedicated server (satu proses melayani banyak room):

```bash
godot --headless --path . -- --server --port=8080
```

Lalu jalankan dua klien (atau lebih): buka game → **MULTIPLAYER**. Klien otomatis
tersambung ke server produksi `https://ping-pong.rakawik.my.id` (tanpa perlu
mengetik alamat server). Di lobi:

- **JADI HOST (BUAT ROOM)** — server membuat kode room unik 4 karakter untuk
  dibagikan ke guest.
- Isi kode room lalu **GABUNG** (guest/pemain kedua) atau **TONTON** (penonton,
  bisa masuk saat pertandingan sudah berjalan).
- Nama pemain bisa diubah di lobi sebelum membuat/masuk room.
- Kedua pemain menekan **SIAP** untuk mulai.

Untuk development lokal, arahkan klien native ke server lokal dengan user arg
`--server-url`:

```bash
godot --path . -- --server-url=http://localhost:8080
```

Build Web yang dibuka di `http://localhost` / `http://127.0.0.1` otomatis memakai
origin halaman tersebut; selain itu memakai server produksi.

Opsi server: `--port=8080`, `--bind=0.0.0.0`, `--stun=stun:host:port`, `--no-stun`.
Endpoint pemeriksaan: `GET /health`.

### Hosting dedicated server (produksi)

- Build server ada di arsip rilis `neon-pong-<versi>-server.zip`; jalankan
  `./neon-pong-server --headless -- --server --port=8080 --bind=127.0.0.1`.
- Browser mewajibkan HTTPS (secure context) untuk WebRTC. Terminasi TLS di reverse
  proxy (Caddy/nginx), lalu teruskan `/health` dan `/api/*` ke port lokal server
  (CORS `*` dan preflight `OPTIONS` sudah ditangani server):

  ```caddyfile
  ping-pong.rakawik.my.id {
      reverse_proxy 127.0.0.1:8080
  }
  ```

- Gameplay berjalan lewat **UDP** (ICE/STUN + DTLS/SCTP) langsung antar klien dan
  server; pastikan firewall mengizinkan UDP keluar/masuk. Server memakai STUN
  publik `stun.l.google.com:19302` secara default (bisa diganti/dimatikan dengan
  `--stun` / `--no-stun`). Tidak perlu TURN jika server memiliki IP publik.
- Contoh unit systemd:

  ```ini
  [Unit]
  Description=Neon Pong dedicated server
  After=network-online.target

  [Service]
  WorkingDirectory=/opt/neon-pong-server
  ExecStart=/opt/neon-pong-server/neon-pong-server --headless -- --server --port=8080 --bind=127.0.0.1
  Restart=always

  [Install]
  WantedBy=multi-user.target
  ```

- Room yang kosong/tidak aktif selama 15 menit otomatis dibersihkan. Token klien
  disimpan di server untuk melanjutkan slot saat reconnect (grace 15 detik).

## Struktur

```
scenes/          scene boot (pemilih server/klien), server, dunia, dan UI
scripts/
  boot.gd        memilih dedicated server (--server) atau game klien
  sim/           PongMatch: simulasi fisika otoritatif (dipakai lokal & server)
  net/           protocol, NetPeerLink (WebRTC), NetClient, server/ (HTTP + room)
  config/        GameConfig dan NetConfig
scripts/main.gd  orkestrator lokal + online (prediksi/interpolasi/event)
```

Detail arsitektur dan konvensi ada di [AGENTS.md](AGENTS.md).

## Struktur

```
scenes/          scene utama, objek dunia (bola, paddle, dst.), dan layar UI
scripts/         script per tanggung jawab (main, world, ui, config, autoload)
```

Detail arsitektur dan konvensi ada di [AGENTS.md](AGENTS.md).

## Versi

Versi proyek ada di `application/config/version` pada `project.godot` (saat ini `0.0.2`) dan ditampilkan di bagian bawah menu utama sebagai `v0.0.2`.

## Build & Rilis (GitHub Actions)

Workflow `.github/workflows/build.yml` membangun semua target di satu runner `ubuntu-26.04` (x64). Godot melakukan cross-export memakai export template resmi, jadi tidak perlu runner Windows/ARM maupun QEMU:

- **Web** — wasm32 (tanpa thread, bisa di-host di static hosting biasa; WebRTC memakai browser)
- **Android** — satu APK universal berisi `arm64-v8a` dan `x86_64` (32-bit tidak didukung webrtc-native; game menampilkan pesan jika WebRTC tidak tersedia)
- **Linux** — `x86_64`, `x86_32`, `arm64`, `arm32`
- **Windows** — `x86_64`, `x86_32`, `arm64`
- **Server** — Linux `x86_64` dedicated server (`neon-pong-server`, jalankan dengan `--headless -- --server`)

CI mengunduh `godot-extension-webrtc_native.zip` (`1.2.2-stable`) ke `addons/webrtc_native/`
sebelum import/export (tidak di-commit). Setiap build menghasilkan 10 arsip zip
`neon-pong-<versi>-<target>.zip` di artifact workflow. Build tes berjalan otomatis saat push/PR, atau manual lewat tab **Actions → Build → Run workflow**. Build tes memakai versi `0.0.0-dev.<run_number>` (nilai di `project.godot` hanya dipatch saat build, tidak diubah di repo).

### Membuat rilis & tag

Gunakan tag berawalan `v` (konvensi umum, misalnya `v0.0.1`); workflow otomatis menghapus `v` sehingga versi di dalam game/APK menjadi `0.0.1`.

Cara termudah lewat GitHub web UI:

1. Buka **Releases → Draft a new release**.
2. Isi **Tag**: `v0.0.1`, pilih **Create new tag on publish** dengan target branch utama.
3. Isi judul/catatan rilis, lalu klik **Publish release**.

Begitu release dipublikasikan, event `release: [published]` memicu workflow: job `meta` memvalidasi tag SemVer, semua target dibangun, lalu 10 zip diunggah otomatis ke release tersebut. Halaman release akan menampilkan zip sebagai asset.

Alternatif lewat CLI (butuh remote & `gh` login):

```bash
git push origin master
gh release create v0.0.1 --title "v0.0.1" --notes "Rilis awal"
```

Push tag biasa (`git tag v0.0.1 && git push origin v0.0.1`) tidak memicu build; workflow hanya jalan setelah Release dipublikasikan. Tag yang bukan SemVer valid (mis. `v1.0`) akan menggagalkan job validasi.

Opsional, agar APK bertanda tangan konsisten antar rilis, set secrets berikut di repositori:

- `ANDROID_KEYSTORE_BASE64` — file keystore `.jks`/`.keystore` yang di-encode base64
- `ANDROID_KEYSTORE_USER` — alias key (default saat generate: `neonpong`)
- `ANDROID_KEYSTORE_PASSWORD` — password keystore/key

Tanpa secret tersebut, CI membuat keystore sementara sehingga APK tetap bisa diinstal, tetapi tidak bisa memperbarui instalasi lama secara in-place.

## Lisensi & Aset

- Kode dan aset di repositori ini dilisensikan di bawah **MIT License** — lihat [LICENSE](LICENSE).
- Ikon (`icon.svg`), grafis, dan suara adalah karya orisinal proyek ini.
- Engine **Godot** (MIT) dan font default bawaannya merupakan dependensi runtime dan tidak didistribusikan di repositori ini.
- Build native/server memakai GDExtension **webrtc-native** (MIT) beserta dependensinya
  (libdatachannel, libjuice, libsrtp, mbedTLS, plog, usrsctp). Binary-nya diunduh saat
  build dan tidak disimpan di repo; atribusi serta salinan lisensi ada di
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) dan `licenses/webrtc-native/`.
