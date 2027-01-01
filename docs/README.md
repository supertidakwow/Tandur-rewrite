# Dokumentasi Teknis & Laporan Audit — TANDUR

**TANDUR - Where the Seasons Begin** adalah game farming isometrik 2D bergaya pixel art dengan elemen visual novel dan literasi finansial untuk anak usia 11–14 tahun. Seluruh grafis dirender langsung menggunakan **Python + GLFW + PyOpenGL (OpenGL 3.3 Core Profile) + NumPy + Pillow**, dan seluruh aset sprite dibangkitkan dari kode menggunakan **PyCairo**.

> [!NOTE]
> Dokumentasi ini disusun berdasarkan audit menyeluruh kode sumber, aset, data JSON, skrip `.vn`, generator `tools/`, dan pengujian `tests/` tanpa mengubah kode sumber proyek.

---

## Indeks Dokumentasi

| Dokumen | Deskripsi |
|---|---|
| [AUDIT.md](./AUDIT.md) | Laporan audit menyeluruh: bug fungsional (`High`/`Medium`/`Low`), dead code, risiko persistensi, status tes, drift dokumentasi, dan roadmap perbaikan |
| [ARCHITECTURE.md](./ARCHITECTURE.md) | Arsitektur sistem, game loop, `SceneStack`, `GameState`, `EventBus`, konfigurasi global, dan sistem Save/Load |
| [GRAPHICS_ENGINE.md](./GRAPHICS_ENGINE.md) | Pipeline OpenGL 3.3 Core, shader GLSL, sprite batching (`VAO`/`VBO`), texture atlas, font, proyeksi isometrik, pencahayaan, atmosfer, dan framework UI 9-slice |
| [GAMEPLAY_SYSTEMS.md](./GAMEPLAY_SYSTEMS.md) | Sistem waktu & kalender, mekanika bertani, ekonomi & utang, minigame panen, progresi cerita/babak/ending, dunia chunk prosedural, AI NPC, dan hewan |
| [VN_AND_DATA.md](./VN_AND_DATA.md) | Spesifikasi bahasa skrip `.vn`, arsitektur runtime visual novel, daftar event/variabel, indeks 39 skrip `.vn`, dan skema JSON di `assets/` |
| [TOOLS_AND_TESTING.md](./TOOLS_AND_TESTING.md) | Pipeline generator aset PyCairo (`gen_assets.py` & `cairo_assets.py`), generator peta (`gen_map.py`), alat screenshot (`snap.py`), panduan `pytest`, dan resep menambah konten |
| [GODOT_PORT.md](./GODOT_PORT.md) | Dokumentasi induk port **Godot 4.8**: fondasi, Seed & Variety, Click-to-Move, Manajemen Lahan, serta indeks seluruh modul baru |
| [PLANTING_TECHNIQUES.md](./PLANTING_TECHNIQUES.md) | Laporan implementasi 12 poin **Planting Techniques**: persemaian, tanam pindah, aturan realistis ketat, pola, tumpang sari, rotasi, UI/UX, dan hasil QA |
| [CROP_GROWTH_AND_MAINTENANCE.md](./CROP_GROWTH_AND_MAINTENANCE.md) | Laporan teknis **Crop Growth & Maintenance** (15 poin): 4 fase tumbuh, progres real-time siang, pupuk organik vs anorganik, produktivitas lingkungan, dan kesehatan |
| [WORLD_MAP_AND_COMPASS.md](./WORLD_MAP_AND_COMPASS.md) | Laporan teknis **Peta Wilayah Per Region (`M`)**, Mini-Map `124×124`, kompas 8-arah, Fog of War per region, dan perbaikan hotbar persegi `48×48` |
| [DYNAMIC_MARKET_AND_CITY_CENTER.md](./DYNAMIC_MARKET_AND_CITY_CENTER.md) | Laporan teknis **Dynamic Market (48 poin)**, **Map `Pusat Kota · Kota Lembah` (`32×32`)**, 11 penjual di dalam tenda, 16 pengunjung/Tengkulak berkeliling, & 5 Tier Reputasi |
| [PEST_AND_DISEASE_ECOLOGY.md](./PEST_AND_DISEASE_ECOLOGY.md) | Laporan teknis **Ekologi 4 Hama & Penyakit Unik** (**Wereng**, **Tikus**, **Blas**, **Tungro**), `Perangkap Tikus`, diagnosis interaktif, dan panduan musiman |

---

## Metrik Repositori

| Komponen | Jumlah | Keterangan |
|---|---|---|
| File Python total | 85 | 75 file non-`__init__.py` di 8 package + root + `tools/` + `tests/` |
| Package utama | 8 | `core`, `engine`, `entities`, `minigames`, `scenes`, `ui`, `vn`, `world` |
| File data JSON | 6 | `crops.json`, `items.json`, `objects.json`, `quests.json`, `story.json`, `facts.json` |
| Definisi objek peta | 67 | Di [`assets/data/objects.json`](../assets/data/objects.json) |
| Peta anchor desa | 1 | [`assets/maps/farm.json`](../assets/maps/farm.json) (`46×38`, 361 objek, 38 entitas) |
| Skrip visual novel (`.vn`) | 39 | Di `assets/vn/scripts/` + [`characters.json`](../assets/vn/characters.json) (9 karakter) |
| Sprite default (`assets/sprites/`) | 423 PNG | Dibangkitkan oleh `tools/gen_assets.py` + `tools/art/` |
| Sprite Cairo (`assets/sprites_cairo/`) | 250 PNG | Subset edukasi PyCairo dari `tools/cairo_assets.py` |
| Suite pengujian (`tests/`) | 67 tes | Tersebar di 6 file `test_*.py` |

### Metrik Port Godot (`godot/`, Godot 4.8-stable)

| Komponen | Jumlah | Keterangan |
|---|---|---|
| Skrip visual novel (`.vn`) | 39 | Di `godot/assets/vn/scripts/` (negosiasi Tengkulak & pedagang pakai `VNOverlay.start_inline()`) |
| Definisi objek peta | 68 | `+seedbed` di `godot/assets/data/objects.json` |
| Item (`items.json`) | 38 (36 aktif) | Termasuk 12 benih, 12 bibit pindah, `rat_trap`, 4 pupuk, obat, & 2 `coming_soon` |
| Fakta jurnal (`facts.json`) | 18 | Lengkap hingga ekologi `Wereng`/`Tungro` & `Tikus`/`Blas` |
| Region utama di Peta Wilayah | 2 + luar | `Desa Sekar` (`46×38`, terbuka penuh) + `Pusat Kota` (`32×32`, 4 chunk) + region chunk luar |
| Tes headless (`run_tests.gd`) | 6.316 lulus | `0 gagal` pada Godot `4.8.stable` |
| Screenshot Visual QA | 35 PNG | Dirender di `GL Compatibility` (OpenGL 3.3) via `tools/visual_qa.tscn` |

---

## Menjalankan Proyek & Pengujian

Berdasarkan [`requirements.txt`](../requirements.txt) dan [`requirements-dev.txt`](../requirements-dev.txt):

```powershell
# Setup virtual environment (lihat catatan versi Python di AUDIT.md)
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt

# Menjalankan game
python main.py                    # default: assets/sprites (423 sprite lengkap)
python main.py --sprites cairo    # subset edukasi: assets/sprites_cairo (250 sprite)
python main.py --sprites none     # tanpa PNG: semua sprite menjadi kotak magenta placeholder

# Menjalankan pengujian
python -m pytest -v
```

> [!TIP]
> Gunakan environment yang memasang seluruh dependensi di `requirements-dev.txt` (khususnya `pycairo` dan `Pillow`) agar seluruh 67 tes berjalan tanpa error impor.
