# Tooling, Pipeline Aset & Pengujian — TANDUR

Dokumen ini menjelaskan generator aset PyCairo, mode sprite alternatif, generator peta Desa Sekar, alat screenshot off-screen, suite pengujian `pytest`, serta panduan menambah konten baru.

---

## 1. Pipeline Aset Utama (`tools/gen_assets.py` & `tools/art/`)

Seluruh **423 sprite** di `assets/sprites/` dibangkitkan secara deterministik dari kode menggunakan **PyCairo**.

```powershell
python tools/gen_assets.py                       # tulis ulang semua PNG + meta.json
python tools/gen_assets.py --preview sheet.png   # sertakan contact sheet (skala 3x, perlu Pillow)
```

### Arsitektur `tools/art/`
- [`common.py`](../tools/art/common.py):
  - `Canvas`: membungkus `cairo.ImageSurface(FORMAT_ARGB32)` dan `cairo.Context` dengan `ANTIALIAS_NONE` serta `OPERATOR_SOURCE` sehingga tepi pixel art selalu tajam.
  - `SpriteSink`: melakukan auto-crop piksel transparan di tepi, menyesuaikan koordinat `anchor`, menulis PNG via Cairo, dan menyimpan `assets/sprites/meta.json`.
  - Helper: `hexc`, `shade`, `mix`, `with_alpha`, `outline`, `blob_shaded`, `rng_for`.
- [`raster.py`](../tools/art/raster.py): aturan scanline integer (`polygon_spans` & `ellipse_spans`) untuk memastikan bentuk poligon/elips identik piksel demi piksel saat diisi oleh `Canvas`.

### Modul Generator (`tools/gen_assets.py`)
Dijalankan berurutan:
1. `tiles.py` — tile tanah isometrik `32×16` dan tebing pulau (`cliff_l`, `cliff_r`).
2. `objects.py` — pohon dasar, batu, semak, bunga, pagar, rumah, sumur, kincir, dan properti awal.
3. `crops.py` — tanaman (4 tahap tumbuh), ikon item/alat/UI kecil, dan hewan awal.
4. `characters.py` — sprite berjalan (`down`, `up`, `side` × 2 idle + 4 walk) dan portrait VN (`neutral`, `happy`, `worried`, `surprised`).
5. `backgrounds.py` — latar VN `320×180` (`bg_dawn`, `bg_festival`, `bg_sepia`).
6. `ui.py` — panel 9-slice (`NINE`), slot, tombol, sky-dial, ikon musim, kursor tangan, dan indikator UI.
7. `terrain.py` — dinding tebing bukit (`wall_l`/`r`), tangga (`stairs_l`/`r`), air terjun (`fall_l`/`r`), landmark, awan, dan sprite `glow`.
8. `village.py` — properti desa (lumbung, kandang, gubuk, perahu, api unggun, lampu jalan, umbul-umbul, tanaman air, pohon khusus, dan hewan tambahan).

---

## 2. Mode Sprite Alternatif & `tools/cairo_assets.py`

[`main.py`](../main.py) mendukung tiga mode pemuatan sprite melalui flag `--sprites`:

| Mode | Sumber | Jumlah Sprite | Keterangan |
|---|---|---|---|
| `--sprites default` | `assets/sprites/` | 423 PNG | **Standar**; seluruh fitur, hewan, portrait, dan landmark lengkap |
| `--sprites cairo` | `assets/sprites_cairo/` | 250 PNG | **Subset edukasi** dari `tools/cairo_assets.py` (contoh vektor Cairo: gradien linear/radial, kurva Bezier, rotasi, transform). 173 sprite belum dibuat (lihat [AUDIT.md](./AUDIT.md#m-07--mode---sprites-cairo-tidak-lengkap-kurang-173-dari-423-sprite)) |
| `--sprites none` | — | 0 PNG | Seluruh sprite tampil sebagai kotak catur magenta/hitam `16×16` (`missing`) |

Untuk membangkitkan ulang subset edukasi Cairo:

```powershell
python tools/cairo_assets.py
```

---

## 3. Generator Peta & Alat Screenshot

### `tools/gen_map.py`
Membangkitkan peta anchor [`assets/maps/farm.json`](../assets/maps/farm.json) (`46×38`, seed tetap `4417`):
- Tata letak zona:
  - **Barat laut**: rumah pemain `(8, 6)`, sumur `(12, 10)`, mata air yang mengalir ke kolam teratai.
  - **Tengah**: alun-alun batu, lapak Pak Darto `(27, 17)`, papan misi `(21, 13)`, bangku, lampu jalan, umbul-umbul.
  - **Timur laut**: kolam besar dengan dermaga kayu, rumah Bu Lastri, kebun buah & kotak lebah.
  - **Barat daya**: rumah Kakek Wira `(3, 17)`, kandang kambing, kandang ayam, api unggun `(6, 33)`.
  - **Selatan**: kebun berpagar `10×6` (`farmland`), lumbung merah `(27, 23)`.
  - **Tenggara**: petak sawah (`paddy`) dengan pematang rumput, gubuk istirahat, kincir angin `(36, 24)`.
- **Validasi otomatis**: setelah menulis `farm.json`, skrip memuat ulang peta lewat `TileMap.load(..., OBJECT_LIMITS)` (memastikan tidak ada tumpang-tindih objek, batas kategori terpenuhi, objek air benar-benar di atas air) serta memverifikasi dengan BFS (`find_path`) bahwa seluruh titik jadwal NPC terjangkau dari spawn `(9, 9)`.

### `tools/snap.py`
Merender beberapa layar secara *headless* (`Game(visible=False)`) dan menyimpannya ke PNG menggunakan `glReadPixels`:

```powershell
python tools/snap.py OUT_DIR
```

Output yang dihasilkan: `1_title.png`, `2_intro.png`, `3_farm.png`, `4_prompt.png`, `5_wira.png`, `6_menu.png`.

> [!NOTE]
> Lihat temuan [L-10](./AUDIT.md#4-temuan-low-severity--polish): baris 45 menempatkan pemain di `(8.0, 8.0)` (dekat `home_door`), bukan di samping Kakek Wira `(7, 19)`.

---

## 4. Suite Pengujian (`tests/`)

Seluruh pengujian dirancang untuk logika murni tanpa membuka jendela OpenGL.

| File Tes | Jumlah Tes | Cakupan |
|---|---|---|
| [`test_core.py`](../tests/test_core.py) | 20 | Proyeksi isometrik roundtrip, validasi `TileMap`/cap/overlap, parser & kondisi `.vn`, `VNRuntime` flow/menu/loop guard, validitas seluruh 39 skrip VN, siklus bertani & regrow, `GameClock`, kesinkronan `NINE == BORDERS`, `Spring`/`Counter`, konstanta energi |
| [`test_minigames.py`](../tests/test_minigames.py) | 7 | `TurnipPull`, `CarrotRhythm`, `TomatoPick`, bonus blok 2×2, `find_block()`, penjualan per kualitas bintang, unlock `Journal`, validitas semua fact ID |
| [`test_progress.py`](../tests/test_progress.py) | 14 | Pembayaran utang, masa tenggang, bunga & denda/cap `MAX_RATE`, rantai misi & filter event, `paid_total`, validitas reward item, save roundtrip, fallback `.bak`, penolakan versi lebih baru/tak lengkap, tanpa file `.tmp` tersisa |
| [`test_story_world.py`](../tests/test_story_world.py) | 9 | Transisi 6 babak cerita, kemarau lambat, 4 ending, deduplikasi kenangan, determinisme cuaca, bukit & tangga `passable()`, landmark `falls`, misi bergerbang `min_act` |
| [`test_village_life.py`](../tests/test_village_life.py) | 10 | Validitas data `story.json`, progresi beat & morning event, kompas kenangan, keterjangkauan BFS seluruh jadwal NPC, pergerakan NPC & `PERSONAL_SPACE`, perilaku hewan (bebek, ayam, burung, ayam lepas, anjing, kupu-kupu), tile jenis baru & objek air |
| [`test_world.py`](../tests/test_world.py) | 7 | Determinisme chunk & seed, `CHUNK_CAPS` & jalur silang bebas hambatan, koordinat negatif, anchor & hidden chunk, reveal & penguncian cincin, save/load dunia, stabilitas `biome_for` |

**Total: 67 tes.**

### Prasyarat Environment Tes
- `pytest==9.2.0` (di [`requirements-dev.txt`](../requirements-dev.txt)).
- `pycairo` dibutuhkan oleh `test_nine_borders_match_art_generator` karena mengimpor `tools/art/ui.py` → `tools/art/common.py`.
- `Pillow` saat ini diimpor (tanpa digunakan) di `test_all_shipped_scripts_are_valid` ([AUDIT.md](./AUDIT.md#5-dead-code--aset-tidak-terpakai)).

---

## 5. Panduan Menambah Konten Baru

| Ingin Menambah... | Langkah |
|---|---|
| **Tanaman baru** | Tambah entri di `assets/data/crops.json` + benih/hasil di `assets/data/items.json` + sprite `crop_<id>_0..3` & `icon_*` di `tools/art/crops.py` → jalankan `gen_assets.py`. |
| **Objek peta baru** | Tambah fungsi gambar di `tools/art/village.py` (atau `objects.py`) → jalankan `gen_assets.py` → daftarkan di `assets/data/objects.json` (`frames`, `fps`, `sway`, `lit`) → opsional tambah di `LIGHT_SOURCES` (`scenes/play.py`). |
| **Misi baru** | Tambah satu entri JSON di `assets/data/quests.json` (pastikan `requires`, `min_act`, dan ID item reward valid). |
| **Beat cerita baru** | Tambah entri di `assets/data/story.json` + skrip `.vn` terkait di `assets/vn/scripts/`. |
| **Warga (NPC) baru** | Tambah palet di `tools/art/characters.py` → jalankan `gen_assets.py` → daftarkan di `assets/vn/characters.json` → buat skrip `assets/vn/scripts/<id>_talk.vn` → tambah entri `npc` + `schedule` di `tools/gen_map.py` → jalankan `gen_map.py`. |
| **Hewan (critter) baru** | Tambah subclass `Critter` dan entri `KINDS` di `entities/critter.py` → sprite di `tools/art/` → spawner `{"type": "critter", "kind": ...}` di peta. |
| **Dialog / landmark VN** | Tambah `assets/vn/scripts/<nama>.vn` lalu referensikan dari `entities` di `farm.json` atau `chunks.py`. Jalankan `pytest` untuk memvalidasi sintaks, pembicara, portrait, dan background. |
