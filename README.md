# Neon Pong

Game ping pong arcade bergaya neon melawan AI, dibuat dengan **Godot 4.8 (GDScript)**.
Semua visual digambar secara prosedural dan semua efek suara disintesis saat runtime — tanpa aset pihak ketiga.

## Fitur

- 3 tingkat kesulitan AI (Mudah, Sedang, Susah) dengan prediksi pantulan bola
- Efek neon, partikel, jejak bola, screen shake, dan skor animasi
- Efek suara prosedural (AudioStreamWAV yang dibuat saat runtime)
- Menu utama, pause, dan layar hasil akhir

## Kontrol

| Aksi | Tombol |
| --- | --- |
| Gerakkan paddle | Mouse / `W`-`S` / panah atas-bawah |
| Mulai / main lagi | `Enter` / `Space` / klik tombol |
| Pilih kesulitan | `A`-`D`, panah kiri-kanan, `1`-`3`, atau klik |
| Pause / lanjut | `P` / `Esc` / `Enter` |
| Kembali ke menu | `Q` / `Esc` |
| Mute suara | `M` |

## Menjalankan

Buka folder proyek di Godot 4.8 lalu tekan Play, atau dari terminal:

```bash
godot --path .
```

## Struktur

```
scenes/          scene utama, objek dunia (bola, paddle, dst.), dan layar UI
scripts/         script per tanggung jawab (main, world, ui, config, autoload)
```

Detail arsitektur dan konvensi ada di [AGENTS.md](AGENTS.md).

## Build & Rilis (GitHub Actions)

Workflow `.github/workflows/build.yml` membangun semua target secara paralel di runner native (tanpa QEMU):

- **Web** — wasm32 (tanpa thread, bisa di-host di static hosting biasa)
- **Android** — satu APK universal berisi `arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`
- **Linux** — `x86_64`, `x86_32`, `arm64`, `arm32`
- **Windows** — `x86_64`, `x86_32`, `arm64`

Setiap build menghasilkan satu arsip zip di artifact workflow. Build tes berjalan otomatis saat push/PR, atau manual lewat tab **Actions → Build → Run workflow**.

Untuk merilis: buat **Release** di GitHub web UI dengan tag SemVer (contoh `v1.2.3`, `1.2.3`, atau `v1.2.3-rc.1`). Begitu release dipublikasikan, workflow otomatis membangun ulang semua target lalu mengunggah 9 file zip (`neon-pong-<versi>-<target>.zip`) ke halaman release tersebut. Tag yang bukan SemVer valid akan menggagalkan job validasi.

Opsional, agar APK bertanda tangan konsisten antar rilis, set secrets berikut di repositori:

- `ANDROID_KEYSTORE_BASE64` — file keystore `.jks`/`.keystore` yang di-encode base64
- `ANDROID_KEYSTORE_USER` — alias key (default saat generate: `neonpong`)
- `ANDROID_KEYSTORE_PASSWORD` — password keystore/key

Tanpa secret tersebut, CI membuat keystore sementara sehingga APK tetap bisa diinstal, tetapi tidak bisa memperbarui instalasi lama secara in-place.

## Lisensi & Aset

- Kode dan aset di repositori ini dilisensikan di bawah **MIT License** — lihat [LICENSE](LICENSE).
- Ikon (`icon.svg`), grafis, dan suara adalah karya orisinal proyek ini.
- Tidak ada library, addon, font, gambar, atau audio pihak ketiga yang disertakan di repositori.
- Engine **Godot** (MIT) dan font default bawaannya merupakan dependensi runtime dan tidak didistribusikan di repositori ini.
