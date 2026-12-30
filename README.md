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

## Versi

Versi proyek ada di `application/config/version` pada `project.godot` (saat ini `0.0.1`) dan ditampilkan di bagian bawah menu utama sebagai `v0.0.1`.

## Build & Rilis (GitHub Actions)

Workflow `.github/workflows/build.yml` membangun semua target di satu runner `ubuntu-26.04` (x64). Godot melakukan cross-export memakai export template resmi, jadi tidak perlu runner Windows/ARM maupun QEMU:

- **Web** — wasm32 (tanpa thread, bisa di-host di static hosting biasa)
- **Android** — satu APK universal berisi `arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`
- **Linux** — `x86_64`, `x86_32`, `arm64`, `arm32`
- **Windows** — `x86_64`, `x86_32`, `arm64`

Setiap build menghasilkan 9 arsip zip `neon-pong-<versi>-<target>.zip` di artifact workflow. Build tes berjalan otomatis saat push/PR, atau manual lewat tab **Actions → Build → Run workflow**. Build tes memakai versi `0.0.0-dev.<run_number>` (nilai di `project.godot` hanya dipatch saat build, tidak diubah di repo).

### Membuat rilis & tag

Gunakan tag berawalan `v` (konvensi umum, misalnya `v0.0.1`); workflow otomatis menghapus `v` sehingga versi di dalam game/APK menjadi `0.0.1`.

Cara termudah lewat GitHub web UI:

1. Buka **Releases → Draft a new release**.
2. Isi **Tag**: `v0.0.1`, pilih **Create new tag on publish** dengan target branch utama.
3. Isi judul/catatan rilis, lalu klik **Publish release**.

Begitu release dipublikasikan, event `release: [published]` memicu workflow: job `meta` memvalidasi tag SemVer, semua target dibangun, lalu 9 zip diunggah otomatis ke release tersebut. Halaman release akan menampilkan zip sebagai asset.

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
- Tidak ada library, addon, font, gambar, atau audio pihak ketiga yang disertakan di repositori.
- Engine **Godot** (MIT) dan font default bawaannya merupakan dependensi runtime dan tidak didistribusikan di repositori ini.
