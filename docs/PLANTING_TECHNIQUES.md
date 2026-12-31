# Laporan Implementasi — 3. Planting Techniques (Teknik Penanaman)

Dokumen ini mencatat spesifikasi teknis, pemetaan 12 poin daftar cek, rumus simulasi agronomi, penyesuaian UI/UX, kompatibilitas simpanan, serta hasil pengujian modul **3. Planting Techniques (Teknik Penanaman)** pada port **Godot 4.6.3** di folder [`godot/`](../godot/). Seluruh kode sumber Python di root repositori tidak diubah.

> [!NOTE]
> Seluruh fitur dapat diakses mulai Tech Level 1 (tanpa kunci progresi cerita), kecuali peningkatan kapasitas **Persemaian** Lv.2 dan Lv.3 yang menggunakan keping emas.

---

## 1. Pemetaan 12 Poin Checklist

| # | Poin Teknik Penanaman | Implementasi Godot | Berkas / Simbol Utama |
|---|---|---|---|
| 1 | Penanaman langsung (*direct seeding*) | Menanam benih (`kind: "seed"`) ke petak tercangkul mulai `stage = 0` dengan pengaturan jarak, kedalaman, jumlah benih, dan pola aktif. | [`farm.gd`](../godot/scripts/world/farm.gd) (`plant()`, `use_tool()`) |
| 2 | Penanaman melalui persemaian | Baki/bedengan terpisah 3 tingkat (**6 → 12 → 18 slot**), penyiraman manual (`-1` air) atau hujan otomatis, matang 1–2 malam dengan bonus daya kecambah **+15%**, dipanen ke **12 SKU `seedling`**. | [`nursery_system.gd`](../godot/scripts/core/nursery_system.gd) (`NurserySystem`), [`farm.json`](../godot/assets/maps/farm.json) (`@nursery` di `(15, 22)`) |
| 3 | Sistem tanam pindah (*transplanting*) | Memasang item `seedling` ke hotbar (slot `3–7` / `Pasang Hotbar` di panel Persemaian) dan menanamnya langsung pada **`stage = 1`, `germinated = true`**. | [`farm.gd`](../godot/scripts/world/farm.gd) (`transplant()`), [`play.gd`](../godot/scripts/scenes/play.gd) |
| 4 | Pengaturan jarak tanam | Pilihan `rapat`, `sedang`, `lebar` yang memengaruhi potensi hasil, pengali konsumsi NPK, risiko hama/penyakit, serta jarak tunas visual. | [`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd) (`SPACING_INFO`), [`farm.gd`](../godot/scripts/world/farm.gd) |
| 5 | Pengaturan kedalaman tanam | Pilihan `dangkal`, `sedang`, `dalam` yang bereaksi terhadap jenis tanah dan kelembapan pra-penguapan (`pre_evap_moist`), termasuk risiko busuk/kering realistis ketat. | [`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd) (`DEPTH_INFO`), [`farm.gd`](../godot/scripts/world/farm.gd) (`end_day()`) |
| 6 | Pengaturan jumlah benih | Pilihan `1`, `2`, atau `3` benih per lubang (pemakaian stok & konsumsi NPK menyesuaikan), memengaruhi bonus kecambah dan risiko layu kepadatan. | [`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd) (`SEED_COUNTS`), [`farm.gd`](../godot/scripts/world/farm.gd) |
| 7 | Pola penanaman | Pilihan `bebas`, `baris`, `zigzag`, `blok` (2×2) dengan evaluasi spasial otomatis, bonus agronomi bila sesuai pola, serta toggle panduan visual di `WorldView`. | [`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd) (`pattern_zone()`, `evaluate_tile_pattern()`), [`world_view.gd`](../godot/scripts/world/world_view.gd) |
| 8 | Sistem monokultur | Terdeteksi baik secara temporal (`repeat_count >= 2`) maupun spasial (`>= 3` tetangga ortogonal sejenis); menaikkan risiko hama/penyakit dan serapan NPK (spasial). | [`farm.gd`](../godot/scripts/world/farm.gd) (`cropping_system_at()`) |
| 9 | Sistem tumpang sari | Terdeteksi dari 4 tetangga ortogonal: beda klasifikasi (*Umbi* ↔ *Sayuran Buah*) = `intercrop_class` (`Tumpang Sari+`); beda komoditas satu kelas = `intercrop_crop` (`Tumpang Sari`). | [`farm.gd`](../godot/scripts/world/farm.gd) (`cropping_system_at()`), [`world_view.gd`](../godot/scripts/world/world_view.gd) |
| 10 | Sistem rotasi tanaman | Menyimpan riwayat 3 siklus terakhir (`crop_history`); rotasi antar klasifikasi memberi **+8 N/P/K** + stabilisasi pH, rotasi satu klasifikasi memberi **+5 N/P/K**. | [`farm.gd`](../godot/scripts/world/farm.gd) (`_apply_rotation()`, `recommended_next_crop()`) |
| 11 | Penyesuaian teknik berdasarkan varietas | Mesin rekomendasi membedakan `lokal`, `reguler`, `unggul`, `premium` (serta kelas *Umbi* vs *Sayuran Buah*) dan tombol **`Sesuaikan Otomatis`** menerapkannya. | [`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd) (`recommend()`, `evaluate_fit()`) |
| 12 | Penyesuaian teknik berdasarkan kondisi lahan | Memperhitungkan jenis tanah (`humus`, `gembur`, `berpasir`), kelembapan, kesuburan, pH, musim, kemarau, dan `till_stage` untuk skor kesesuaian (`0–100`) & peringatan ketat. | [`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd) (`recommend()`, `evaluate_fit()`) |

---

## 2. Spesifikasi Mekanika & Rumus Simulasi

### 2.1 Persemaian (`NurserySystem`) & SKU Bibit Siap Pindah

- **Tingkat Baki/Bedengan** (`Game.state["seed_nursery"]`):
  | Level | Nama | Kapasitas | Biaya Upgrade |
  |---|---|---|---|
  | Lv.1 | *Baki Semai Kayu* | 6 slot | Gratis (awal) |
  | Lv.2 | *Bedengan Bambu* | 12 slot | `120` keping |
  | Lv.3 | *Rumah Semai Mini* | 18 slot | `320` keping |
- **Lama semai & siram**:
  - *Umbi* (`turnip`, `carrot`): **1 malam** (`need_days = 1`).
  - *Sayuran Buah* (`tomato`): **2 malam** (`need_days = 2`).
  - Penyiraman manual memakai **`-1` `water_supply`** per slot; saat cuaca `rain`, [`play.gd`](../godot/scripts/scenes/play.gd) memanggil `water_all_rain()` dan `NurserySystem.end_day()` otomatis menandai slot aktif tersiram.
- **Daya kecambah persemaian**:
  - Dihitung pada malam pertama tumbuh (`days == 0`) dengan basis tanah `"gembur"` ditambah **`GERMINATION_BONUS = +0.15` (`+15%`)**, dibatasi `clampf(..., 0.25, 1.0)`.
- **12 SKU Bibit Siap Pindah (`kind: "seedling"`)**:
  - Ditambahkan di [`items.json`](../godot/assets/data/items.json): `{turnip,carrot,tomato}_seedling{,_lokal,_unggul,_premium}` (id reguler tanpa akhiran, konsisten dengan skema benih legacy).
  - Total item `items.json` naik dari **20 → 32 item** (`bag_defs()` dari **18 → 30 item aktif**, karena `irrigation` & `drainage` tetap `coming_soon`).
  - **Isolasi `SeedStorage`**: `SeedStorage` hanya melacak SKU `seed` di `catalog.entries`, sehingga `seedling` tidak ikut memakan kapasitas gudang benih.
  - Tombol **`V`** di `play.gd` mendukung siklus varietas baik untuk `seed` maupun `seedling`, dan `Game.set_hotbar_slot()` menyinkronkan pilihan varietas untuk kedua jenis tersebut.

### 2.2 Tanam Pindah & Aturan Realistis Ketat

Semua evaluasi malam pada [`farm.gd`](../godot/scripts/world/farm.gd) (`end_day()`) memakai kelembapan sebelum penguapan malam (`pre_evap_moist`) agar hasil menanam di tanah terlalu basah/kering deterministik terhadap cuaca malam tersebut.

| Kondisi Realistis Ketat | Dampak di `end_day()` / `harvest()` |
|---|---|
| `transplant_fresh` tidak disiram **dan** `pre_evap_moist < 35%` | Layu seketika pada malam pertama (`transplant_withered`). |
| Umbi (`turnip`/`carrot`) ditanam pindah di `till_stage < 2` | Flag `forked_root = true` (hasil panen **`-1`**, min `1`) + risiko gagal/layu **`25%`** malam pertama (`transplant_withered`). |
| `transplant_fresh` pada pH `< 5.5` / `> 7.6` atau kecocokan tanah `"kurang"` | Flag `transplant_shock = true` (**`+1` hari** pada tahap saat ini, hilang saat naik tahap). |
| Kedalaman `dalam` + `pre_evap_moist > 90%` | Busuk pasti (`eff_rate = 0.0`, `force_rot = true`, tercatat di `depth_failed`). |
| Kedalaman `dalam` + `pre_evap_moist > 80%` | Penalti kecambah **`-40%`** (`depth_failed` jika gagal). |
| Kedalaman `dangkal` + (`pre_evap_moist < 25%` atau `weather == "drought"`) | Penalti kecambah **`-40%`** (`depth_failed` jika gagal). |
| Kedalaman `dalam` di tanah `humus` + `pre_evap_moist > 65%` pada `stage == 0` | Tumbuh awal melambat **`+1` hari**. |
| `3 benih` + jarak `rapat` saat `soil_fertility < 45%` | `stress_days += 1` (`+1` hari tumbuh); pada malam ke-2 (`stress_days >= 2`) tanaman layu (`overcrowded_withered`). |

### 2.3 Jarak, Kedalaman, & Jumlah Benih

- **Jarak Tanam (`spacing`)**:
  - `rapat`: hasil **`+1`** (bila tidak stres/sakit), konsumsi NPK **`×1.25`**, risiko hama/penyakit **`+0.10`**.
  - `sedang`: netral (NPK `×1.00`, risiko `+0.00`).
  - `lebar`: konsumsi NPK **`×0.80`**, risiko hama/penyakit **`-0.10`**.
- **Kedalaman Tanam (`depth`)**:
  - `dangkal`: **`+8%`** kecambah di tanah `humus` atau `pre_evap_moist >= 55%`; penalti `-40%` saat kering (`<25%` / `drought`).
  - `sedang`: netral.
  - `dalam`: **`+10%`** kecambah di tanah `berpasir`, `pre_evap_moist < 40%`, atau musim/cuaca panas/kemarau; penalti `-40%` (`>80%`) atau busuk pasti (`>90%`).
- **Jumlah Benih (`seed_count`)**:
  - Membutuhkan stok benih sebanyak `seed_count` saat tanam langsung (`use_tool()` menolak jika stok `> 0` tapi `< seed_count`).
  - `1 benih`: netral.
  - `2 benih`: **`+12%`** kecambah, peluang **`35%`** hasil **`+1`** (bila tidak stres), konsumsi NPK **`×1.10`**.
  - `3 benih`: **`+20%`** kecambah, konsumsi NPK **`×1.25`**, risiko layu kepadatan jika dipadu `rapat` + kesuburan `< 45%`.

### 2.4 Pola Penanaman (`pattern_zone` & `evaluate_tile_pattern`)

Area kebun utama adalah `x = 14..23, y = 24..29` (`10×6`).

| Pola | Rumus Zona Panduan | Syarat `matched` | Bonus Saat Sesuai |
|---|---|---|---|
| `bebas` | `0` (tanpa panduan) | — | — |
| `baris` | `posmod(y, 2)` | Ada tetangga kiri/kanan sejenis **dan** tidak ada tetangga atas/bawah sejenis. | Penguapan **`-10%`**, kecambah **`+5%`**. |
| `zigzag` | `posmod(x + y, 2)` | Tidak ada tetangga ortogonal sejenis **dan** (ada ortogonal berbeda **atau** diagonal sejenis). | Risiko hama/penyakit **`-5%`**, kecambah **`+5%`**. |
| `blok` | `posmod(floor((x-14)/2) + floor((y-24)/2), 2)` | Berada dalam kelompok persegi `2×2` komoditas sejenis. | Kecambah **`+5%`**, mendukung panen blok 2×2. |

### 2.5 Tumpang Sari, Monokultur, & Rotasi Tanaman

- **Evaluasi Tetangga Ortogonal (`cropping_system_at()`)**:
  | Status | Syarat | `pest_mod` | `npk_mult` | Bonus Bintang |
  |---|---|---|---|---|
  | `intercrop_class` (*Tumpang Sari+*) | `>= 1` tetangga beda klasifikasi | **`-0.15`** | **`×0.80`** | **`+1★`** |
  | `intercrop_crop` (*Tumpang Sari*) | `>= 1` tetangga beda komoditas (satu kelas) | **`-0.06`** | **`×0.92`** | `0` |
  | `monoculture` (*Monokultur*) | `>= 3` tetangga sejenis (spasial) **atau** `repeat_count >= 2` (temporal) | **`+0.12`** | **`×1.15`** (bila spasial) | `0` |
  | `single` (*Tunggal*) | Lainnya | `0.00` | `×1.00` | `0` |
- **Penalti Monokultur Temporal (`repeat_count >= 2`)**: selain risiko hama/penyakit, tetap mewarisi penalti Manajemen Lahan (`NPK ×1.5`, hasil `-1` min `1`, `pH -0.15`, `+1` hari tumbuh).
- **Rotasi (`_apply_rotation()`)**:
  - `crop_history` menyimpan hingga **3 siklus** terakhir per petak.
  - Rotasi antar klasifikasi (*Umbi* ↔ *Sayuran Buah*): **`+8` N/P/K** + pH ditarik **`0.1`** ke arah `6.5`.
  - Rotasi beda komoditas satu klasifikasi (`turnip` ↔ `carrot`): **`+5` N/P/K** (menjaga kompatibilitas tes legacy Manajemen Lahan).
- **Penyesuaian Risiko Hama/Penyakit**: `SeedCatalog.roll_outbreak_adjusted()` menerapkan `scale_m = maxf(0.15, 1.0 + risk_delta)` dan membatasi peluang per jenis ke `0.0..0.65`.

### 2.6 Mesin Rekomendasi & Lokalisasi

[`PlantingTechniques.recommend()`](../godot/scripts/core/planting_techniques.gd) dan `evaluate_fit()` menghasilkan:
- Pilihan ideal `method`, `spacing`, `depth`, `seed_count` beserta alasan agronomis berbahasa Indonesia (nama komoditas dilokalkan via `crop_name_id()`: *Lobak*, *Wortel*, *Tomat*).
- Skor kecocokan `0–100` (`Optimal >= 80`, `Cukup >= 55`, `Kurang < 55`), estimasi daya kecambah (`germ_preview_pct`), daftar bonus, serta peringatan risiko ketat.

---

## 3. Antarmuka, Dunia, & Perbaikan UI/UX

- **Overlay `Teknik Penanaman` (`T`)** — [`planting_techniques_overlay.gd`](../godot/scripts/ui/planting_techniques_overlay.gd) (`1160×660`):
  - **Tab 0 — Persemaian**: kisi baki/bedengan di kiri (`640px`), panel kanan terbagi menjadi 2 `ScrollContainer` terpisah: *Semai Benih Baru* (mengembang) dan *Bibit Siap Pindah di Tas* (`min_height = 165px` dengan tombol **`Pasang Hotbar`**) agar tidak ada kartu terpotong di resolusi `1280×720`.
  - **Tab 1 — Atur Teknik**: kolom kiri (`540px`) dipadatkan agar seluruh 4 grup pilihan (*Jarak*, *Kedalaman*, *Jumlah Benih*, *Pola*) serta tombol **`Panduan Pola di Kebun: NYALA/MATI`** tampil penuh tanpa scrollbar; kolom kanan menampilkan evaluasi skor, perkiraan kecambah, alasan, peringatan, dan tombol **`Sesuaikan Otomatis`**.
  - **Tab 2 — Pola & Rotasi**: 4 kartu KPI, filter `Sistem`/`Pola`/`Rotasi`, peta warna `10×6` interaktif (`52×44` per sel, label `TS+`/`L1`/dll.), serta inspektor petak dengan `Saran Rotasi` berbahasa Indonesia dan pintasan `Atur Teknik untuk Petak Ini`.
- **HUD & Quick Menu** — [`hud.gd`](../godot/scripts/ui/hud.gd):
  - **Quick Menu Bar** bertambah menjadi **4 tombol** (`Tas [G]`, `Bibit [B]`, `Lahan [L]`, `Teknik [T]`), dengan posisi hotbar digeser `-26px` ke kiri agar bersih dari Quick Menu dan bilah energi di `1280×720`.
  - **Pill Teknik Aktif (`_tech_bar`)** klik-langsung di atas hotbar (`offset_top = -152`, `offset_bottom = -112`); label nama alat (`_tool_tag`) dinaikkan ke `-200..-156`.
  - **Panel Inspeksi Petak (`_plot_panel`)** menggunakan tinggi dinamis (`custom_minimum_size = (316, 0)` + `reset_size()`) agar membungkus teks teknik dan status *Tumpang Sari+* tanpa ruang kosong berlebih.
- **Tas & Atur Hotbar (`G`)** — [`pause_inventory.gd`](../godot/scripts/ui/pause_inventory.gd):
  - Panel diperlebar ke `760×600`, dilengkapi **4 tab kategori** (`Semua`, `Benih`, `Bibit Pindah`, `Hasil & Sarana`), `ScrollContainer`, dan `CenterContainer` yang memusatkan grid **6 kolom**.
  - Kartu bibit siap pindah menampilkan badge grade `PC`/`PB`/`PA`/`PS`, tint, dan tooltip.
- **Objek Dunia & Visual Agronomi** — [`objects.json`](../godot/assets/data/objects.json), [`farm.json`](../godot/assets/maps/farm.json), [`sprite_db.gd`](../godot/scripts/core/sprite_db.gd), [`world_view.gd`](../godot/scripts/world/world_view.gd):
  - Menambahkan 5 sprite sintetis di `SpriteDB` (`icon_planting`, `icon_turnip_seedling`, `icon_carrot_seedling`, `icon_tomato_seedling`, `seedbed` 32×24 dengan anchor `(16, 18)` hardcoded di `get_anchor()` agar tidak tertimpa `_load_meta()`).
  - Objek `seedbed` (`objects.json`: **67 → 68**) dan entitas interaksi `@nursery` ditempatkan di `(15, 22)` tepat di utara pagar kebun.
  - `WorldView` menggambar panduan zona pola (`baris`/`zigzag`/`blok`), aura hijau berdenyut untuk `intercrop_class`, penanda pot/tanah `transplant_fresh`, tunas ekstra untuk `seed_count`/`spacing`, serta indikator titik (`pest` merah, `disease` kuning, `stress` oranye, `mono` cokelat).

---

## 4. Persistensi, Jurnal Edukasi, & Kompatibilitas

- **State & Save/Load v1** ([`game.gd`](../godot/scripts/autoload/game.gd), [`farm.gd`](../godot/scripts/world/farm.gd)):
  - `Game.state["seed_nursery"]`: `{"level": 1, "slots": [...]}`.
  - `Game.state["planting_config"]`: `{"spacing", "depth", "seed_count", "pattern", "show_guide"}` disanitasi via `PlantingTechniques.sanitize_config()`.
  - `ENERGY_COST["seedling"] = 1` dan aksi `InputMap` `planting_panel` pada `KEY_T`.
  - Elemen ke-12 (`ext`) pada `FarmField.to_dict()` diperluas dengan `method`, `spacing`, `depth`, `seed_count`, `pattern`, `stress_days`, `transplant_fresh`, `transplant_shock`, `forked_root`, dan `crop_history`; `load_dict()` tetap kompatibel mundur dengan format lama **6, 8, 11, dan 12 elemen**.
- **Fakta Jurnal Baru** ([`facts.json`](../godot/assets/data/facts.json): **7 → 11 fakta**):
  - `nursery_first` (dibuka di `planting_techniques_overlay.gd` saat interaksi persemaian).
  - `transplant_first` (dibuka di `play.gd` saat tanam pindah).
  - `intercrop_first` (dibuka di `play.gd` saat panen petak tumpang sari).
  - `rotation_class_first` (dibuka di `play.gd` saat tanam/pindah dengan rotasi antar klasifikasi).
  - 18 misi dan 21 beat cerita tidak diubah.
- **Laporan Tidur Pagi (`play.gd`)**: diperluas untuk merangkum `nursery.end_day()`, `transplant_withered`, `overcrowded_withered`, dan `depth_failed`.

---

## 5. Verifikasi Pengujian & Visual QA

Pengujian dijalankan pada **Godot 4.6.3** (Linux headless & `xvfb-run` untuk Visual QA):

- **Validasi JSON**: seluruh 8 berkas data JSON (`crops`, `facts`, `items`, `objects`, `quests`, `seeds`, `story`, `maps/farm`) valid — `items = 32` (`30` aktif), `objects = 68`, `facts = 11`.
- **Suite Tes Headless (`godot/tests/run_tests.gd`)**: mencakup `_test_planting_techniques()` dan pembaruan `_test_inventory_hotbar_system()` (isolasi `SeedStorage`, ikon & filter `seedling`, semua aturan realistis ketat, evaluasi pola, tumpang sari/monokultur, rotasi 3 siklus, dan persistensi save/load).
  - Hasil eksekusi: **`HASIL TES: 6148 lulus, 0 gagal`** (exit code `0`).
- **Visual QA (`godot/tools/visual_qa.tscn`, resolusi `1280×720`)**: seluruh **20 screenshot** berhasil dirender (exit code `0`), dan tangkapan kunci telah diperiksa secara visual:
  - `09_inventory_overlay.png`: grid 6 kolom terpusat, 4 tab kategori, scrollbar aktif, badge `PC/PB/PA/PS` bibit pindah terlihat jelas.
  - `17_planting_nursery.png`: baki 6 slot di kiri; panel kanan terbelah rapi antara *Semai Benih Baru* dan *Bibit Siap Pindah di Tas* (`Pasang Hotbar`) tanpa terpotong.
  - `18_planting_config.png`: kolom kiri memuat 4 grup teknik + toggle `Panduan Pola di Kebun: NYALA` tanpa scroll; kolom kanan menampilkan skor, estimasi kecambah, dan alasan berbahasa Indonesia.
  - `19_planting_analysis.png`: 4 kartu KPI, filter `Sistem/Pola/Rotasi`, grid `10×6` (`TS+`, `L1`), dan `Saran Rotasi` berbahasa Indonesia.
  - `20_farm_planting_world.png`: `seedbed` di utara pagar, panduan zig-zag, aura hijau tumpang sari, `_plot_panel` dinamis pas isi, `_tech_bar` rapi di atas hotbar, dan 4 tombol Quick Menu (`G`/`B`/`L`/`T`) bebas tumpang tindih.
- **Catatan lingkungan non-fatal**: peringatan Mesa `llvmpipe` V-Sync, ALSA fallback dummy driver di `xvfb`, serta `WARNING: ObjectDB instances leaked at exit` di akhir skrip SceneTree `run_tests.gd` (bawaan lingkungan headless).
- **Integritas repositori**: kode sumber Python di root (`core/`, `entities/`, `world/`, `scenes/`, `ui/`, `minigames/`, `vn/`, `engine/`, `tests/`) bersih tanpa perubahan.
