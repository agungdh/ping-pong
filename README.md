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

## Lisensi & Aset

- Kode dan aset di repositori ini dilisensikan di bawah **MIT License** — lihat [LICENSE](LICENSE).
- Ikon (`icon.svg`), grafis, dan suara adalah karya orisinal proyek ini.
- Tidak ada library, addon, font, gambar, atau audio pihak ketiga yang disertakan di repositori.
- Engine **Godot** (MIT) dan font default bawaannya merupakan dependensi runtime dan tidak didistribusikan di repositori ini.
