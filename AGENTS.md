# AGENTS.md — Panduan Kontribusi & Agen

Dokumen ini untuk developer dan AI coding agent yang bekerja di repositori **Neon Pong**.

## Ringkasan Proyek

- Game ping pong neon melawan AI, dibuat dengan **Godot 4.8** dan **GDScript** (renderer GL Compatibility).
- Semua visual digambar prosedural lewat `_draw()` dan semua suara disintesis saat runtime. Tidak ada file gambar/audio/font eksternal di repo.
- Lisensi proyek: **MIT** (lihat `LICENSE`). Semua file `.gd` memiliki header `SPDX-License-Identifier: MIT`.

## Cara Menjalankan & Menguji

```bash
# jalankan game
godot --path .

# smoke test headless (tidak boleh ada error/warning)
godot --headless --path . --quit-after 90

# import ulang aset (mis. setelah mengubah icon.svg / project.godot)
godot --headless --path . --import
```

- Engine yang dipakai saat pengembangan: `~/Downloads/Godot_v4.8-stable_linux.x86_64` (sesuaikan dengan `godot` di PATH Anda).
- Untuk verifikasi visual, jalankan dengan display lalu ambil screenshot, atau uji logika lewat script `SceneTree` sementara (`--headless -s res://_tmp.gd`) lalu hapus file sementaranya.
- Saat menguji `main`, state dan skor ada di `scripts/main.gd`; simulasi manual bisa memanggil `_process(1.0 / 60.0)` dan mengarahkan `player.target_y`.

## Struktur & Tanggung Jawab

```
scenes/
  main.tscn                  # root scene: dunia + kamera + CanvasLayer UI
  world/
    background.tscn          # latar neon + grid animasi
    field.tscn               # border lapangan, garis tengah, kilatan gol
    ball.tscn                # bola + trail + ring tunggu serve
    particles.tscn           # sistem partikel ringan
    paddle_player.tscn       # paddle pemain
    paddle_ai.tscn           # paddle AI
  ui/
    hud.tscn                 # skor, label, rally, petunjuk tombol
    menu.tscn                # menu utama
    pause_menu.tscn          # overlay pause
    game_over.tscn           # overlay hasil akhir
scripts/
  main.gd                    # state machine + alur permainan + skor (satu-satunya koordinator)
  config/game_config.gd      # SEMUA konstanta: ukuran, warna, kecepatan, stat kesulitan AI
  autoload/sfx.gd            # singleton "Sfx": sintesis nada + pool AudioStreamPlayer
  world/
    ball.gd                  # fisika bola; emit signal wall_hit / paddle_hit / goal_scored
    paddle.gd                # base class Paddle: gambar, get_rect(), clamp_y(), flash
    player_paddle.gd         # extends Paddle; input mouse & keyboard
    ai_paddle.gd             # extends Paddle; prediksi pantulan + error per kesulitan
    background.gd
    field.gd
    particles.gd
  ui/
    ui_kit.gd                # helper gambar UI statis: teks neon, tombol, pill, dim
    hud.gd
    menu.gd                  # MainMenu; emit start_requested(difficulty)
    pause_menu.gd            # PauseMenu; emit resume_requested / menu_requested
    game_over_menu.gd        # GameOverMenu; emit restart_requested / menu_requested
```

### Alur & Signal

- `Main` (`scripts/main.gd`) memiliki state: `MENU`, `PLAYING`, `PAUSED`, `GAME_OVER`.
- `Ball` tidak tahu soal skor/efek: ia hanya mengurus gerak, pantulan, dan mengirim signal ke `Main`.
- `Main` yang memicu suara (`Sfx.play`), partikel, shake kamera (`Camera2D.offset`), skor, dan perpindahan state.
- `MainMenu`, `PauseMenu`, `GameOverMenu` menangani input layarnya sendiri dan berkomunikasi ke `Main` lewat signal.
- `PlayerPaddle` dan `AIPaddle` sama-sama mewarisi `Paddle`; `Main` memanggil `tick(delta)` mereka hanya saat `PLAYING`.
- Node dunia yang perlu diakses `Main` memakai `unique_name_in_owner` di `main.tscn` dan diambil lewat `%Nama`.

## Konvensi Kode

- Gunakan GDScript bertipe (`var x: float`, `-> void`) dan `class_name` untuk kelas yang dipakai lintas file.
- Jangan menaruh angka ajaib di script world/UI — tambahkan ke `GameConfig`. Pengecualian: konstanta layout lokal yang hanya dipakai satu layar UI.
- Jangan menambah logika permainan ke layar UI atau ke `Ball`; koordinasikan lewat `Main` dan signal.
- Efek suara baru: tambahkan entri di `_streams` pada `scripts/autoload/sfx.gd` (nama pendek, mis. `"hit"`), lalu panggil `Sfx.play("nama")`.
- Gambar UI/style yang dipakai lebih dari satu layar taruh di `UiKit` agar tidak duplikat.
- Pertahankan gaya visual: latar gelap, aksen cyan (`COL_PLAYER`) vs magenta (`COL_AI`), teks `COL_TEXT`, glow berlapis.
- Komentar dan teks UI memakai Bahasa Indonesia; nama identifier dalam Bahasa Inggris.
- Format indentasi: tab (mengikuti `.editorconfig`).

## Aturan Lisensi & Aset (PENTING)

Proyek ini open source dengan lisensi **MIT** dan harus tetap bebas masalah legal:

1. **Hanya tambahkan karya orisinal atau yang lisensinya kompatibel** (MIT, CC0, CC-BY dengan atribusi, OFL untuk font) — dan catat atribusinya.
2. **Jangan menyalin aset berlisensi ketat** seperti ikon/logo pihak ketiga, sprite berbayar, atau audio berhak cipta. Ikon proyek (`icon.svg`) adalah desain orisinal — jangan diganti dengan logo Godot default atau logo pihak lain.
3. **Tidak ada dependensi pihak ketiga saat ini**: tanpa addon, tanpa library eksternal, tanpa file gambar/audio/font. Grafis digambar via `_draw()`, suara disintesis di `Sfx`.
4. **Font**: gunakan `ThemeDB.fallback_font` / `UiKit.font()` (font bawaan engine Godot). Jangan menambahkan file font tanpa menyertakan lisensinya (OFL) dan mencatatnya.
5. **Engine Godot** (MIT) dan font bawaannya adalah dependensi runtime; jangan commit binary engine, folder `.godot/`, atau hasil build/export ke repo.
6. Jika suatu saat menambah aset/pihak ketiga, wajib: pastikan lisensinya kompatibel MIT, simpan salinan lisensinya, dan tambahkan bagian kredit di `README.md` (atau `THIRD_PARTY_NOTICES.md`).
7. Jangan menghapus `LICENSE` atau header `SPDX-License-Identifier: MIT` di file source.

## Build & Rilis

- Workflow: `.github/workflows/build.yml`; definisi preset ekspor: `export_presets.cfg`.
- Semua target di-build di satu runner `ubuntu-26.04` (x64) memakai cross-export Godot + export template resmi; tanpa QEMU dan tanpa runner Windows/ARM.
- Versi proyek ada di `application/config/version` (`project.godot`) dan ditampilkan di menu utama. Build CI mem-patch `config/version` di working copy sesuai versi build; repo tidak berubah.
- Trigger tes: `push` semua branch, `pull_request`, `workflow_dispatch` → hasil hanya jadi artifact workflow (versi `0.0.0-dev.<run_number>`).
- Trigger rilis: event `release: [published]` dengan tag SemVer `vX.Y.Z` (opsional suffix prerelease/build) → build semua target lalu upload 9 zip `neon-pong-<versi>-<target>.zip` ke release lewat `gh release upload`. Disarankan tag berawalan `v` (mis. `v0.0.1`); prefix `v` dihapus dari versi build.
- Android memakai JDK 17 + Android SDK (cmdline-tools, `platform-tools`, `build-tools;36.1.0`, `platforms;android-36`) dan APK universal untuk 4 ABI. Project setting `rendering/textures/vram_compression/import_etc2_astc=true` wajib aktif untuk ekspor Android.
- Signing Android opsional lewat secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`; tanpa itu CI membuat keystore sementara.
- Versi Godot di workflow: env `GODOT_VERSION` (`4.8-stable`); folder template diturunkan otomatis (`4.8.stable`).
- Saat menambah target/arch baru: tambahkan preset di `export_presets.cfg`, entri di daftar target workflow, dan pastikan nama template ada di file `export_templates.tpz` resmi Godot.

## Checklist Sebelum Commit

- [ ] `godot --headless --path . --quit-after 90` bersih tanpa error/warning.
- [ ] Uji alur: menu → mulai → pause/lanjut → gol → game over → main lagi/menu.
- [ ] Tidak ada file sementara (`_*.gd`, screenshot, dsb.) yang ikut ter-commit.
- [ ] Tidak ada aset pihak ketiga baru tanpa lisensi & atribusi yang jelas.
- [ ] Konstanta baru ditaruh di `GameConfig` bila dipakai lebih dari satu tempat.
- [ ] Jika mengubah `export_presets.cfg` / workflow, cek ekspor lokal atau jalankan workflow lewat `workflow_dispatch`.
