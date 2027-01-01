# Dokumentasi Port Godot 4.8 — TANDUR

Dokumen ini mencatat seluruh perubahan, fitur baru, arsitektur, dan perbaikan pada port **TANDUR - Where the Seasons Begin** di folder [`godot/`](../godot/) (**Godot 4.8-stable**, GDScript, `gl_compatibility`). Kode sumber Python di root repositori tidak dimodifikasi oleh perubahan Godot.

> [!NOTE]
> Sesuai standar proyek, setiap perubahan fitur besar memiliki **dokumen teknis terpisah di `docs/`**:
> - [`PLANTING_TECHNIQUES.md`](./PLANTING_TECHNIQUES.md) — 12 poin Teknik Penanaman & Persemaian
> - [`CROP_GROWTH_AND_MAINTENANCE.md`](./CROP_GROWTH_AND_MAINTENANCE.md) — 15 poin Pertumbuhan & Perawatan Tanaman
> - [`WORLD_MAP_AND_COMPASS.md`](./WORLD_MAP_AND_COMPASS.md) — Peta Wilayah Per Region, Mini-Map & Kompas 8-Arah
> - [`DYNAMIC_MARKET_AND_CITY_CENTER.md`](./DYNAMIC_MARKET_AND_CITY_CENTER.md) — Pasar Dinamis (48 poin), Map Pusat Kota (`32×32`), Tenda Penjual & Tengkulak
> - [`PEST_AND_DISEASE_ECOLOGY.md`](./PEST_AND_DISEASE_ECOLOGY.md) — Ekologi 4 Hama & Penyakit Unik (Wereng, Tikus, Blas, Tungro)

---

## 1. Fondasi Port Godot (Tahap 1–3)

Port dibangun ulang dengan pendekatan *Redesign From First Principles* dan *Laziness Protocol*:

- **Autoload tunggal `Game`** ([`game.gd`](../godot/scripts/autoload/game.gd)): sumber kebenaran tunggal untuk `state`, sinyal global, `InputMap`, `SpriteDB`, `ItemSystem`, `VNLibrary`, `GameClock`, `DebtSystem`, `QuestSystem`, `JournalSystem`, `StorySystem`, `StorylineSystem`, dan `SaveSystem`.
- **Dunia Chunk Tanpa Batas (`ChunkWorld`)**: peta anchor Desa Sekar `46×38` + generasi chunk prosedural `16×16` deterministik, 7 biome (`home`, `meadow`, `forest`, `pond`, `rocky`, `fields`, `falls`), elevasi `0–2` (tebing, tangga, air terjun), reveal naik dari bawah, dan cincin kabut (`rings_open`).
- **Rendering Hybrid + Shader**: `WorldView` (`Node2D._draw`) + `world_lighting.gdshader` (ambient + hingga 24 point light elips isometrik 6 pita), shear angin, halo malam, bayangan awan, 26 kunang-kunang, busa air terjun, asap cerobong, percikan api unggun, dan efek cuaca layar.
- **NPC, Hewan, Minigame, & Cerita**: 8 NPC berjadwal harian dengan `AStarGrid2D`, 7 jenis `Critter`, 3 minigame panen (`TurnipPull`, `CarrotRhythm`, `TomatoPick`) dengan `MASTERY_STREAK = 3`, `DebtSystem` (utang 6.000 keping), 18 misi, 6 babak cerita / 4 ending / 5 kenangan Sekar, `TrackerCompass`, `SitOverlay` (waktu 8×), dan 39 skrip `.vn`.
- **Audio/SFX Prosedural & Kursor Kustom**: `SoundFX` (14 klip WAV 16-bit mono di memori + toggle mute di menu Jeda) dan `ui_cursor` 3× nearest.
- **Save/Load Atomik**: `user://slot1.json` + `.bak` + validasi skema dalam di `SaveSystem`.
- **Perbaikan Audit**: seluruh temuan `H-01..H-03`, `M-01..M-06`, dan `L-01..L-11` diterapkan di port Godot (lihat ringkasan di [`godot/README.md`](../godot/README.md)).

---

## 2. Seed & Variety Management (Katalog Bibit & Varietas)

- **Data katalog**: [`godot/assets/data/seeds.json`](../godot/assets/data/seeds.json) mendefinisikan 2 klasifikasi komoditas (`umbi`, `sayuran_buah`) × 3 komoditas (`turnip`, `carrot`, `tomato`) × 4 variasi (`lokal` Grade C, `reguler` Grade B, `unggul` Grade A, `premium` Grade S) = **12 SKU benih**.
- **Kompatibilitas ID lama**: benih variasi `reguler` mempertahankan ID legacy `turnip_seed`, `carrot_seed`, `tomato_seed`.
- **Modul inti**: [`SeedCatalog`](../godot/scripts/core/seed_catalog.gd) menangani metadata klasifikasi, grade, harga beli, tingkat perkecambahan, potensi hasil produksi, serta label agronomi.
- **Antarmuka**: [`SeedCatalogOverlay`](../godot/scripts/ui/seed_catalog_overlay.gd) dibuka lewat tombol **`B`** atau dari Lapak Pak Darto (`darto_talk.vn`). Ganti variasi cepat di hotbar dengan tombol **`V`**.
- **Simulasi `FarmField`**: perkecambahan deterministik dan potensi hasil produksi per varietas diterapkan saat pergantian hari dan panen.

---

## 3. Agronomi Varietas, Penyimpanan Bibit & Pembelian Langsung

- **Parameter agronomi di `seeds.json`**:
  - Ketahanan terhadap hama & penyakit (`pest_resistance`, `disease_resistance`).
  - Kebutuhan air setiap varietas (`water_need`: `1–2` siraman; hujan mengisi penuh).
  - Kebutuhan nutrisi setiap varietas (`nutrient_need`, `min_fertility`).
  - Kesesuaian musim (`ideal_seasons`, `tolerable_seasons`).
  - Kesesuaian kondisi tanah (`ideal_soils`, `tolerable_soils`: `gembur`, `humus`, `berpasir`).
- **Item tambahan**: `fertilizer` (*Pupuk Kompos*, harga `12`, ikon sintetis 16×16 `icon_fertilizer` di `SpriteDB`) untuk menaikkan kesuburan tanah.
- **Sistem penyimpanan & stok bibit**: [`SeedStorage`](../godot/scripts/core/seed_storage.gd) dengan 3 tingkat upgrade:
  - Lv.1 *Kotak Bibit*: kapasitas `40`, susut kesegaran `-3%/hari`.
  - Lv.2 *Rak Kayu*: kapasitas `80`, susut `-1.5%/hari`, biaya `150` keping.
  - Lv.3 *Lumbung Sejuk*: kapasitas `150`, susut `-0.5%/hari`, biaya `400` keping.
- **Pembelian langsung**: tombol `Beli 1`, `x5`, dan `+ Pupuk` di `SeedCatalogOverlay` selalu aktif baik saat dibuka lewat **`B`** maupun melalui Pak Darto. Tab **`Penyimpanan & Stok`** menampilkan kapasitas, kesegaran stok, dan upgrade gudang.
- **HUD & perbaikan Visual QA**: panel inspeksi petak di HUD, penyesuaian ukuran `SeedCatalogOverlay` (`1160×660`) agar tidak terpotong di resolusi `1280×720`, penonaktifan scrollbar horizontal di daftar kiri, dan `autowrap_mode` pada deskripsi.

---

## 4. Click-to-Move, Klik Dialog VN & Pilihan Scrollable

- **Pathfinding pemain ([`pathfind.gd`](../godot/scripts/world/pathfind.gd))**: menambahkan `find_player_path()` (`AStar2D` 8-arah, mendukung naik/turun tangga bukit via `passable()`, tanpa memotong sudut) dan `find_player_path_near()` untuk mendekati objek/NPC/petak yang diklik.
- **Pergerakan klik ([`player.gd`](../godot/scripts/entities/player.gd))**: properti `path`, metode `set_path()`, `clear_path()`, `has_path()`, `path_goal()`, auto-run jika jarak `path.size() >= 4`, batal instan saat input `WASD` ditekan, dan timer anti-macet.
- **Interaksi dunia ([`play.gd`](../godot/scripts/scenes/play.gd))**: `_pending_action` dan `_handle_world_click()` memungkinkan klik kiri otomatis berjalan mendekat lalu beraksi ke NPC/objek/petak kebun; klik kanan untuk berjalan murni tanpa aksi.
- **Visual jalur ([`world_view.gd`](../godot/scripts/world/world_view.gd))**: titik jalur keemasan dan cincin penanda tujuan.
- **Dialog VN ([`vn_overlay.gd`](../godot/scripts/vn/vn_overlay.gd))**:
  - Elemen non-tombol diset `MOUSE_FILTER_IGNORE`; klik kiri pada `_root.gui_input` memanggil `handle_click()` untuk melanjutkan baris `say`/`wait`.
  - Daftar pilihan (`_choice_box`) dibungkus `ScrollContainer` (`_choice_scroll`, `offset_top = 34`, `offset_bottom = -242`, `follow_focus = true`, scroll horizontal nonaktif, scroll vertikal otomatis) agar pilihan banyak seperti pada `darto_talk.vn` (7 opsi) tidak tertutup kotak dialog bawah.
- **Duduk sejenak ([`sit_overlay.gd`](../godot/scripts/ui/sit_overlay.gd))**: klik kiri untuk berdiri kembali.
- **Tes & QA**: menambahkan `_test_player_pathfind_and_vn_click()` di `run_tests.gd` (hasil: **6025 lulus, 0 gagal**) serta screenshot `14_vn_darto.png` di `visual_qa.gd`.

---

## 5. Land & Soil Management (Manajemen Lahan)

Seluruh 12 mekanika pengelolaan lahan dan tanah diimplementasikan pada petak `farmland` (`x=14..23, y=24..29`, 60 petak):

1. **Pengelolaan petak sawah**: [`LandManagementOverlay`](../godot/scripts/ui/land_management_overlay.gd) dibuka lewat tombol **`L`**, menampilkan tab **`Ringkasan & Petak`** (dashboard statistik kebun, peta warna interaktif `10×6`, dan inspektor petak dengan rekomendasi tindakan) serta tab **`Toko Sarana Lahan`**.
2. **Pengolahan tanah 2 tahap**: `Cangkul` pertama membuka tanah ke **Tahap 1** (`till_stage = 1`); `Cangkul` kedua pada petak kosong bebas gulma menggemburkan ke **Tahap 2** (`loosen`, bonus `+5%` daya kecambah).
3. **Tingkat kesuburan tanah**: dihitung sebagai rata-rata tersinkron dari nutrisi `N`, `P`, dan `K` (`sync_fertility()`).
4. **Kelembapan tanah**: `moisture` (`0–100%`), default sesuai jenis tanah (`humus 55%`, `gembur 45%`, `berpasir 35%`), naik `+35%` saat disiram, menguap tiap malam (`18%` normal, `28%` panas/kemarau, `0%` hujan, dibagi 2 dengan mulsa).
5. **Ketersediaan air**: `water_supply` (`0–100`) di `Game.state`. Penyiraman manual memakai `2` air (`4` saat kemarau). Isi ulang tersedia di **sumur desa** (`well.vn`, `emit refill_water` `+50`), tombol **`Ambil Air (+40)`** 1×/hari di panel `L`, serta pemulihan harian otomatis (`100` saat hujan, `+10` kemarau, `+25` normal).
6. **Kondisi pH tanah**: `soil_ph` (`4.5–8.5`, ideal `6.0–7.0`). pH ekstrem (`< 5.5` atau `> 7.6`) memperlambat pertumbuhan `+1` hari. Koreksi menggunakan **`Kapur Dolomit`** (`+0.8`, maks `7.2`) atau **`Mulsa Organik`** (menarik pH `0.4` ke arah `6.5`).
7. **Ketersediaan nutrisi tanah (`N/P/K`)**: dipantau terpisah (`nut_n`, `nut_p`, `nut_k`, `0–100`). Tiap komoditas menguras rasio NPK berbeda saat panen (`NPK_CROP_WEIGHTS`). `Pupuk Kompos` menambah `+30` pada ketiga unsur NPK.
8. **Sistem irigasi**: **`Unit Irigasi`** (`45` keping, ikon sintetis `icon_irrigation`) dipasang per petak dan menjangkau diri + 4 tetangga ortogonal (`+`). Tiap pagi otomatis menyiram seluruh petak terjangkau (`-3` air/unit dari `water_supply`).
9. **Sistem drainase**: **`Unit Drainase`** (`40` keping, ikon sintetis `icon_drainage`) dipasang per petak dan melindungi diri + 4 tetangga ortogonal (`+`), menjaga kelembapan maks `75%` dan menghapus hitungan `waterlog_days`.
10. **Pengelolaan gulma**: gulma tumbuh deterministik di petak tanpa mulsa (`weed_level 0..2`, `weed_days 0..3`). `Cangkul` memprioritaskan pembersihan gulma (`clear_weed`). Pada **aturan realistis**, gulma yang dibiarkan `>= 3` hari atau genangan (`moisture > 85%` tanpa drainase) `>= 3` hari **melayukan tanaman**.
11. **Pemulihan kesuburan tanah**: petak bera (istirahat) memulihkan `+6` N/P/K per malam (`+10` bila bermulsa), ditambah bonus rotasi tanaman.
12. **Pengaruh penggunaan lahan berulang**: menanam komoditas yang sama berturut-turut (`repeat_count >= 2`) menaikkan konsumsi NPK `×1.5`, mengurangi hasil panen `-1` (min `1`), menurunkan `soil_ph` `-0.15`, dan menambah `+1` hari tumbuh. Merotasi ke komoditas berbeda mereset `repeat_count = 0` dan memberi bonus `+5` N/P/K.

### Perubahan Pendukung UI, Save, & Verifikasi
- **Item & Ikon**: `godot/assets/data/items.json` berisi **20 item** (`+lime`, `+mulch`, `+irrigation`, `+drainage`) dengan tekstur sintetis 16×16 di `SpriteDB`. Item `irrigation` dan `drainage` ditandai `"coming_soon": true, "tech_level": 2` sehingga `ItemSystem.bag_defs()` menampilkan **18 item aktif** dan `Inventory.buy()` menolak pembelian keduanya.
- **Mekanisme Inventory → Hotbar 7 slot (`1–7`) + Quick Menu HUD**:
  - Slot **1–2 tetap** (`Cangkul`, `Penyiram`), sedangkan Slot **3–7** bersifat kustom (`Game.state["hotbar_slots"]`, tersimpan otomatis di save).
  - Default awal: `turnip_seed`, `carrot_seed`, `tomato_seed`, `fertilizer`, `""` (kosong).
  - **Quick Menu Bar HUD** tepat di kanan hotbar menampilkan 3 ikon klik-langsung sintetis 16×16 (`icon_bag`, `icon_seed_catalog`, `icon_land`): **`Tas [G]`**, **`Bibit [B]`**, dan **`Lahan [L]`**. Slot hotbar kosong bertanda **`+`** (dan klik kanan pada slot kustom `3–7`) juga langsung membuka `Tas & Atur Hotbar`.
  - Routing input tombol **`G`/`I`/`Tab`**, **`B`**, **`L`**, **`Q`**, dan **`C`** ditangani lewat `PlayScene._input()` agar tidak ditelan `ui_focus_next` (`Tab`) maupun fokus tombol sisa.
  - **`Tas & Atur Hotbar` (`G`)** ([`pause_inventory.gd`](../godot/scripts/ui/pause_inventory.gd)) menampilkan grid `6×3` (18 item aktif) + dock **Hotbar 1–7**. Pemain bisa klik kiri untuk memilih & memasang/menukar slot (atau tekan tombol `3–7`), klik kanan untuk *quick-equip*/*unequip*, serta memakai tombol `Pasang Cepat` & `Lepas Slot`. Tidak boleh ada duplikat item di hotbar; memasang item yang sudah ada otomatis menukar posisinya.
  - Badge `H3`–`H7` menandai item di Tas yang sedang terpasang di Hotbar.
  - Saat pemain mengganti varietas lewat `SeedCatalogOverlay` (`B`) atau tombol **`V`**, slot benih terkait ikut diperbarui dengan SKU exact yang dipilih.
- **Visual lahan (`WorldView`)**: tint tanah gembur Lv.2, strip jerami mulsa, shimmer biru genangan, indikator gulma, serta renderer siap-pakai untuk sprite mini irigasi/drainase (Tech Lv.2).
- **Save/Load v1 kompatibel mundur**: `FarmField.to_dict()` kini menulis **12 elemen** (elemen ke-12 `Dictionary` atribut lahan), dan `SaveSystem` / `FarmField.load_dict()` tetap menerima format lama **6, 8, dan 11 elemen**.
- **Tes & Visual QA**: menambahkan `_test_land_and_soil_management()` dan `_test_inventory_hotbar_system()` di `run_tests.gd` serta screenshot `15_land_management.png` dan `16_land_shop.png` di `visual_qa.gd`.

---

## 6. Inventory → Hotbar & Gate Tech Level 2

- **Irigasi & Drainase (Tech Lv.2 — Coming Soon)**:
  - Backend simulasi `FarmField` (`has_irrigation`, `has_drainage`, `install_irrigation()`, `install_drainage()`) tetap dipertahankan agar siap aktif saat sistem Tech Level 2 dibuka.
  - Di sisi data (`items.json`), `ItemSystem`, `InventoryOverlay`, dan `LandManagementOverlay`, keduanya dikunci sebagai **Tech Level 2 (Coming Soon)** — tidak bisa dibeli, tidak muncul di `Tas`, tidak bisa dipasang ke hotbar, dan tampil dengan kartu terkunci `Segera Hadir (Tech Lv.2)` di tab `Toko Sarana Lahan`.
  - Sarana lahan aktif di Tech Level 1: **`Pupuk Kompos`**, **`Kapur Dolomit`**, dan **`Mulsa Organik`**.

---

## 7. Planting Techniques (Teknik Penanaman)

Seluruh 12 poin daftar cek **3. Planting Techniques** diimplementasikan pada port Godot (tersedia mulai Tech Lv.1, kecuali upgrade kapasitas persemaian Lv.2/Lv.3). Laporan teknis lengkap tersedia di [`PLANTING_TECHNIQUES.md`](./PLANTING_TECHNIQUES.md).

- **Persemaian & Tanam Pindah ([`nursery_system.gd`](../godot/scripts/core/nursery_system.gd))**: 3 tingkat baki/bedengan (*Baki Semai Kayu* 6 slot gratis → *Bedengan Bambu* 12 slot `120` keping → *Rumah Semai Mini* 18 slot `320` keping), `-1` air/slot atau hujan otomatis, matang 1 malam (Umbi) / 2 malam (Tomat) dengan bonus kecambah **`+15%`**, menghasilkan **12 SKU `seedling`** (terisolasi dari `SeedStorage`). Tanam pindah dimulai pada `stage = 1`, `germinated = true`.
- **Pengaturan Teknik & Rekomendasi ([`planting_techniques.gd`](../godot/scripts/core/planting_techniques.gd))**: jarak (`rapat`/`sedang`/`lebar`), kedalaman (`dangkal`/`sedang`/`dalam`), jumlah benih (`1–3`), pola (`bebas`/`baris`/`zigzag`/`blok`), mesin rekomendasi berbasis varietas & kondisi lahan (`recommend()` / `evaluate_fit()`), serta lokalisasi nama komoditas (`crop_name_id()`).
- **Aturan Realistis Ketat & Sistem Pertanaman ([`farm.gd`](../godot/scripts/world/farm.gd))**: evaluasi `pre_evap_moist` untuk busuk/kering (`dalam > 90%` gagal total, `> 80%` `-40%`, `dangkal < 25%`/kemarau `-40%`), layu kepadatan (`3 benih + rapat` di kesuburan `< 45%`), layu pindah tanam kering (`< 35%` tanpa siram), risiko umbi bercabang (`till_stage < 2`: 25% gagal & `-1` hasil), evaluasi tetangga ortogonal (`intercrop_class` `-15%` hama, `×0.80` NPK, `+1★`; `intercrop_crop` `-6%`, `×0.92`; `monoculture` `+12%`, `×1.15` spasial), serta rotasi 3 siklus (`crop_history`: beda klasifikasi `+8 N/P/K` & pH `0.1`, satu klasifikasi `+5 N/P/K`).
- **UI/UX & Dunia**:
  - Overlay **`Teknik Penanaman` (`T`)** ([`planting_techniques_overlay.gd`](../godot/scripts/ui/planting_techniques_overlay.gd), `1160×660`, 3 tab: *Persemaian*, *Atur Teknik*, *Pola & Rotasi*) dengan split scrollbox di Tab 0 dan kolom kiri ringkas tanpa scroll di Tab 1.
  - **Quick Menu HUD** 4 tombol (`G`/`B`/`L`/`T`), `_tech_bar` klik-langsung di atas hotbar (`-152..-112`), `_tool_tag` dinaikkan (`-200..-156`), dan `_plot_panel` tinggi dinamis (`reset_size()`).
  - **`Tas & Atur Hotbar` (`G`)** diperlebar (`760×600`) dengan 4 tab kategori (`Semua`, `Benih`, `Bibit Pindah`, `Hasil & Sarana`), `ScrollContainer`, dan `CenterContainer` grid 6 kolom.
  - Objek fisik `seedbed` + entitas `@nursery` di `(15, 22)` ([`objects.json`](../godot/assets/data/objects.json): **68** objek), **32** item total (**30** aktif), **11** fakta jurnal ([`facts.json`](../godot/assets/data/facts.json): `+nursery_first`, `+transplant_first`, `+intercrop_first`, `+rotation_class_first`), dan overlay agronomi baru di [`world_view.gd`](../godot/scripts/world/world_view.gd).
- **Verifikasi**: suite headless `run_tests.gd` lulus **`6148 lulus, 0 gagal`**; `visual_qa.tscn` menghasilkan **20 screenshot (`1280×720`)** dengan tangkapan kunci `09`, `17`–`20` terverifikasi visual.

---

## 8. Polish Tipografi, Microcopy & Responsif (Fullscreen / Half-Screen)

- **Tipografi & Microcopy ([`ui_theme.gd`](../godot/scripts/ui/ui_theme.gd))**:
  - Ukuran `SMALL` dinaikkan `16 → 17` agar nyaman dibaca pada skala pecahan.
  - Font `PixelifySans` menggunakan `FONT_ANTIALIASING_GRAY` dan `SUBPIXEL_POSITIONING_AUTO` agar huruf/angka tidak bergerigi atau menyatu saat jendela diperbesar/diperkecil.
  - Menambahkan `line_spacing = 3`, menipiskan outline label (`3` untuk judul besar, `2` untuk ukuran kecil/UI) dan tombol (`2`), bayangan halus `(1, 1)`, serta warna disabled yang jelas.
  - Seluruh microcopy utama (`HUD`, `Info Petak`, `Tas`, `Manajemen Lahan`, `Katalog Bibit`, `VN`, `Jeda`, `Title`) dirapikan menjadi Bahasa Indonesia yang hangat, singkat, dan tanpa simbol teknis berlebihan.
- **Responsif Lintas Ukuran Jendela (Fullscreen, Maximized, Standard, Half-Screen)**:
  - **Helper terpusat**: `UITheme.fit_centered_panel(panel, vp, pref_w, pref_h, margin)` dipakai oleh `PauseOverlay`, `InventoryOverlay`, `LandManagementOverlay`, `SeedCatalogOverlay`, `PlantingTechniquesOverlay`, `QuestOverlay`, dan `JournalOverlay` dan dipanggil ulang saat `viewport.size_changed`.
  - **Fullscreen Toggle**: `Game.toggle_fullscreen()` lewat **`F11`**, **`Alt+Enter`**, atau tombol **`Layar: Jendela / Penuh (F11)`** di menu Jeda.
  - **Kamera & Layar Judul**: `_apply_camera_zoom()` di `play.gd` memakai `minf(vp.x / 640.0, vp.y / WORLD_VIEW_HEIGHT)` agar layar *half-screen* vertikal tidak terlalu *zoom-in*; `title.gd` memakai satu `VBoxContainer` tengah agar papan judul & menu selalu proporsional.
  - **HUD Bottom Dock & Tracker**: `_hotbar_panel` + `_quick_panel` (`G/B/L/T`) digabung dalam satu `_bottom_dock` tengah-bawah simetris; pengingat kontrol dibungkus pill gelap halus dan otomatis naik di atas dock saat lebar jendela sempit (`< ~1420 px`); `toasts` selalu menempel di atas pill hint; `tracker_compass.gd` membatasi lebar agar tak menabrak jam kanan-atas; `vn_overlay.gd` menyesuaikan lebar kotak dialog, nameplate, hint, dan pilihan agar tidak mengambang jauh di layar *half-screen*.
- **Visual QA Responsif**: menambahkan `21_half_screen_hud.png` dan `22_half_screen_land.png` (`960×1008`) di `visual_qa.gd`.

---

## 9. Crop Growth & Maintenance (Pertumbuhan dan Perawatan)

Seluruh 15 mekanika pertumbuhan dan perawatan tanaman diimplementasikan di port Godot ([`crop_care.gd`](../godot/scripts/core/crop_care.gd), [`farm.gd`](../godot/scripts/world/farm.gd), [`crop_care_overlay.gd`](../godot/scripts/ui/crop_care_overlay.gd)). Laporan teknis lengkap: [`CROP_GROWTH_AND_MAINTENANCE.md`](./CROP_GROWTH_AND_MAINTENANCE.md) & [`PEST_AND_DISEASE_ECOLOGY.md`](./PEST_AND_DISEASE_ECOLOGY.md).

1. **Sistem & 4 Fase Pertumbuhan (`stage 0..3`)**:
   - **Perkecambahan** (`stage 0`), **Vegetatif** (`stage 1`, fokus Nitrogen `N`), **Generatif** (`stage 2`, fokus Fosfor `P` & Kalium `K`), dan **Pematangan** (`stage 3`, siap panen).
2. **Pertumbuhan Berbasis Waktu**: `FarmField.tick_growth()` menambah `day_growth_pct` (`0–100%`) secara *real-time* selama jam siang (`06:00–18:00`) proporsional terhadap kondisi cuaca & skor lingkungan; progres malam tetap ditentukan `end_day()`.
3. **Pengaruh Cuaca, Musim, Air & Nutrisi**: `CropCare.evaluate_environment()` menghitung skor produktivitas lingkungan (`0–100%`, tier `Prima`/`Baik`/`Menurun`/`Kritis`) dari cuaca (`clear`, `rain`, `fog`, `wind`, `snow`, `drought`), kesesuaian musim & tanah, kelembapan/air, nutrisi spesifik fase (`N` di Vegetatif, `P/K` di Generatif), pH, kesehatan, gulma, serangan, beban kimia, dan sistem pertanaman.
4. **Sistem Pemupukan — Organik vs Anorganik**:
   - **Organik** (`fertilizer` *Pupuk Kompos* `12`, `liquid_compost` *Pupuk Organik Cair* `18`): aman bagi pH, menurunkan `chem_load`, memberi `organic_boost_days`, dan memulihkan kesehatan tanaman (`+5` / `+20`).
   - **Anorganik** (`urea` *Pupuk Urea* `20`, `npk_chemical` *Pupuk NPK Mutiara* `26`): cepat mendongkrak fase (`Urea` mempercepat **Vegetatif** +55 N; `NPK Mutiara` mendorong **Generatif** +35 N/+45 P/K), namun menurunkan pH (`-0.25` / `-0.20`) dan menaikkan `chem_load` (≥ 3 memicu penalti pH & kesehatan).
5. **Pengendalian Hama & Penyakit Spesifik — 4 Ancaman Unik (`Wereng`, `Tikus`, `Blas`, `Tungro`)**:
   - **Wereng** (`pest`, *Hama Serangga*): dominan **Panas/Semi**, dipicu `nut_n >= 80`, jarak rapat, & monokultur. Meloncat ke 4 tetangga ortogonal (`+`), menimbulkan *hopperburn* (titik serangga melompat + tint cokelat-oranye), dan setelah ≥ 1 malam menjadi **vektor virus Tungro**. Ditangani **`Pestisida Nabati`** (`pesticide_bio`, `+18` sehat, perisai 3 hari).
   - **Tikus** (`pest`, *Hama Pengerat*): dominan **Gugur** & fase pematangan, muncul dari **petak tepi kebun** (`x=14/23`, `y=24/29`) atau bergulma. Menyusuri tepi ke 1 tetangga `+`, tanaman tampak terpotong pendek + goresan tanah gelap, dan mengurangi hasil panen (`rodent_damage += 1`/malam; tanaman matang habis setelah 2 malam). Ditangani **`Perangkap Tikus`** (`rat_trap`, `16` keping, melindungi radius `+` 5 petak selama 5 hari) + bersihkan gulma dengan Cangkul.
   - **Blas** (`disease`, *Penyakit Jamur*): dominan saat **hujan, berkabut, & Dingin**, dipicu kelembapan tinggi (`≥ 75%`) & jarak rapat. Spora terbawa angin radius ≤ 2 (`50%` hujan/angin/kabut, `20%` cerah), bercak belah ketupat abu-cokelat & daun pucat-kelabu. Ditangani **`Fungisida Tembaga`** (`fungicide`, `+18` sehat, perisai 3 hari).
   - **Tungro** (`disease`, *Penyakit Virus*): **HANYA** muncul/menular bila ada vektor **Wereng** aktif radius ≤ 2. Daun kuning-jingga mencolok & kerdil (`scale_y = 0.76`). **Obat kimia apa pun gagal** — wajib **Cabut & Sanitasi dengan Cangkul** (`eradicate_tungro`, pulihkan `+10 N/P/K`) lalu basmi Wereng sekitar.
   - **Observasi & Diagnosis**: salah memilih alat/obat ditolak dengan petunjuk edukatif (`wrong_tool_hint`). Overlay `Perawatan Tanaman` (`K`) memiliki **3 tab**: *Pantau & Diagnosis* (badge `?` → `W/T/B/V` + 4 tombol diagnosis interaktif), *Toko Obat & Pupuk* (`7` item termasuk `Perangkap Tikus`), dan *Panduan Hama* (peringatan risiko musim + 4 kartu ekologi lengkap).
6. **Produktivitas Lingkungan & Indikator Kesehatan**:
   - `health` (`0–100%`, tier `Prima`/`Cukup Sehat`/`Lemah`/`Kritis`) turun akibat kekeringan, genangan, gulma, hama/penyakit, atau kekurangan nutrisi fase; pulih `+10/malam` saat sehat & terawat; tanaman layu jika `health <= 0`.
   - Saat panen, rata-rata `env_score` ≥ 85 & kesehatan ≥ 80 memberi bonus `+1` hasil dan `+1★`; `< 35` atau kesehatan `< 30` menurunkan hasil & bintang.
- **UI, Visual & Data**:
  - Overlay **`Perawatan Tanaman` (`K`)** (`CropCareOverlay`, responsif `1140×650`, tab **`Pantau & Kesehatan`** + **`Toko Pupuk & Obat`**).
  - **Quick Menu HUD** diperluas ke **5 tombol (`G/B/L/T/K`)** yang tetap muat simetris di *half-screen* `960×1008` (`SLOT_SIZE = 54.0`, `QUICK_SLOT_SIZE = 50.0`).
  - `WorldView` menggambar bar kesehatan mini di atas tanaman (`health < 85`/terserang), titik perisai biru-hijau, dan kilau emas pada fase Pematangan.
  - `items.json`: **38** item total (**36** aktif, termasuk `rat_trap` *Perangkap Tikus* + ikon sintetis `icon_rat_trap`). `facts.json`: **18** fakta (+`threat_wereng_tungro`, `+threat_tikus_blas`).
  - Atribut baru tersimpan mundur-kompatibel di dictionary elemen ke-12 `FarmField.to_dict()`.

---

## 10. Peta Wilayah Per Region (Ilustrasi Pixel-Art) & Petunjuk Arah (`M`)

Laporan teknis lengkap: [`WORLD_MAP_AND_COMPASS.md`](./WORLD_MAP_AND_COMPASS.md).

- **Eksplorasi Per Region ([`map_exploration.gd`](../godot/scripts/world/map_exploration.gd))**:
  - **Desa Sekar (`"home"`)** terbuka **100% sejak awal** — seluruh jaringan jalan, sungai, bangunan, kebun, landmark, dan warga Desa Sekar langsung terlihat di peta maupun mini-map.
  - **Desa/wilayah lain di luar Desa Sekar disembunyikan total** di bawah kabut peta dan **tidak muncul** di bar pemilih region maupun daftar samping sampai pemain mengeksplorasinya (disimpan di `Game.state["map_regions"]`, kompatibel dengan `SaveSystem` v1).
  - Saat pemain menjelajahi chunk baru (`ChunkWorld`), region tersebut otomatis terbuka dan memunculkan toast `"Peta wilayah terbuka: <Nama> (<Arah>)"`.
  - Arah mata angin 8 arah (`Utara`, `Timur Laut`, `Timur`, `Tenggara`, `Selatan`, `Barat Daya`, `Barat`, `Barat Laut`) konsisten dengan `signpost.vn` (`-y = Utara`, `+x = Timur`).
- **Peta Penuh Bergaya Ilustrasi Pixel-Art (`WorldMapOverlay`, tombol `M` / klik Mini-Map) ([`world_map_overlay.gd`](../godot/scripts/ui/world_map_overlay.gd))**:
  - Bar pemilih region di atas (`Desa Sekar`, region luar yang sudah terbuka, dan tombol terkunci **`? Wilayah Lain (Eksplorasi dulu)`**).
  - Render medan kaya detail (jalan bertelinga tepi gelap, tepi sungai berpasir, riak air, tebing elevasi/air terjun, petak kebun `till_stage`/panen) serta **sprite pixel-art asli** (`TEXTURE_FILTER_NEAREST`: bangunan, pohon, semak, batu, pagar, sumur, kincir, bedengan semai, dll.).
  - Label nama lokasi mengambang (anti-tumpang tindih), badge pindah region di tepi kanvas **khusus untuk tetangga yang sudah dieksplorasi**, **Pin tetesan merah-putih** + garis putus-putus, serta kontrol sudut mengambang (**`?`** legenda, **`◎`** pusat, **`+`/`-`** zoom, kompas **`U/T/S/B`**).
- **Mini-Map HUD & Kompas 8-Arah ([`tracker_compass.gd`](../godot/scripts/ui/tracker_compass.gd))**:
  - Mini-Map `124×124` interaktif di bawah plakat tracker kiri-atas menampilkan Desa Sekar terbuka penuh + atap bangunan + area luar yang belum dieksplorasi tetap berkabut gelap.
  - Penanda/panah tepi layar memprioritaskan **Pin aktif (merah-oranye)** di atas **Tujuan Cerita (emas)**, lengkap dengan arah mata angin dan jarak langkah; Pin otomatis hilang saat tiba dalam radius `2.2` ubin.
- **HUD & Aset**: ikon sintetis `icon_map` (`16×16`) di [`sprite_db.gd`](../godot/scripts/core/sprite_db.gd), aksi `world_map` (`M`) di [`game.gd`](../godot/scripts/autoload/game.gd), Quick Menu **7 tombol (`G/B/L/T/K/M/P`)** di [`hud.gd`](../godot/scripts/ui/hud.gd) dengan seluruh slot hotbar & Quick Menu diselaraskan persegi simetris `48×48` (ikon `30×30` terpusat, tinggi dock `68 px`, `SIZE_SHRINK_CENTER`), serta proteksi klik Mini-Map agar tidak tembus ke *click-to-move* di [`play.gd`](../godot/scripts/scenes/play.gd).

---

## 11. Dynamic Market & Supply-Demand System (`P`)

Laporan teknis lengkap: [`DYNAMIC_MARKET_AND_CITY_CENTER.md`](./DYNAMIC_MARKET_AND_CITY_CENTER.md).

Seluruh mekanika ekonomi inti Bagian A–E (**48 poin**) diimplementasikan di [`market_system.gd`](../godot/scripts/core/market_system.gd) & [`market_overlay.gd`](../godot/scripts/ui/market_overlay.gd), tersimpan di `Game.state["market"]` (kompatibel dengan `SaveSystem` v1):

- **A. Market Supply System**: total stok gabungan 3 wilayah (`total_supply`), stok per kualitas (`"1"`, `"2"`, `"3"`), kontribusi produksi pemain (`record_player_harvest`) & 5 produsen NPC (`Bu Sari`, `Bu Lastri`, `Kakek Wira`, `Petani Lembah`, `Koperasi Pelabuhan`), status ketersediaan (`Langka`/`Terbatas`/`Tersedia`/`Melimpah`), perubahan stok real-time saat jual/beli, serta akumulasi stok harian (susut `6%` & batas kapasitas per wilayah).
- **B. Market Demand System**: permintaan per komoditas, kualitas, musim (`Semi`/`Panas`/`Gugur`/`Dingin`), **3 tier wilayah** (**Lokal** *Desa Sekar* ongkir `0%`, **Regional** *Kota Lembah* ongkir `8–15%`, **Internasional** *Pelabuhan Ekspor Nusantara* ongkir `18–25%`), indeks ekonomi (`0.80–1.25×`), dan **Kontrak Pembelian** (3 tawaran aktif, maks 2 kontrak aktif, harga kunci `+20%–35%`, tenggat `3–5` hari, denda keterlambatan `5%`).
- **C. Dynamic Pricing System**: harga dasar (`items.json`), elastisitas supply/demand (surplus menekan harga, defisit & kelangkaan menaikkan harga), pengali kualitas `1★/2★/3★` & preferensi mutu wilayah, pengali musim, fluktuasi harian deterministik, riwayat harga **14 hari**, prediksi tren (`predict_trend`), spread harga beli (`1.18×` harga kotor, bebas eksploit), serta simulasi kondisi *Defisit Berat* hingga *Surplus Berat*.
- **D. 10 Market Events**: `mass_crop_failure`, `drought_crisis` (sinkron otomatis dengan kemarau cerita), `flood_disruption` (peluang saat hujan), `pest_outbreak`, `overproduction` (surplus ekstrem), `commodity_shortage` (kelangkaan ekstrem), `demand_surge`, `distribution_cost_shift`, `export_demand_shift`, dan `macro_economy_shift` — lengkap dengan headline laporan pagi & buletin berita pasar.
- **E. Market Analytics & UI (`MarketOverlay`, `P` / Pak Darto)**: 4 tab (*Bursa & Transaksi*, *Grafik & Analitik* dengan grafik garis harga 3 wilayah + grafik batang *Supply vs Demand*, *Tengkulak & Tier*, *Berita & Event*), statistik produksi pemain vs NPC, analisis potensi laba, dan rekomendasi waktu penjualan.
- **F. Map `Pusat Kota · Kota Lembah` (`Pasar Besar`), Pasar Kecil Pak Darto, Tengkulak Tatap Muka & 5 Tier Reputasi Pertanian**:
  - **Desa Sekar (`farm.json`) Kembali Tenang**: alun-alun Desa Sekar direstorasi menjadi desa yang damai dengan **Pak Darto sebagai pasar kecil desa** (`1` lapak asli di `(27, 17)`), ditambah jalan tanah lurus ke timur (`ground[15] x=32..45` → jembatan batas `(46..47, 15..23)`) menuju Gerbang Barat Pusat Kota. `signpost.vn` & `darto_talk.vn` diperbarui mengarahkan pemain ke Pusat Kota untuk transaksi besar. Landmark peta kembali menjadi **`Alun-alun Desa`** + **`Jalan ke Pusat Kota`**.
  - **Map Baru `Pusat Kota · Kota Lembah` (`32×32` tile, [`chunk_world.gd`](../godot/scripts/world/chunk_world.gd))**: 4 chunk hand-crafted deterministik menyatu (`(3,1)`, `(4,1)`, `(3,2)`, `(4,2)` → `x: 48..79, y: 16..47`), terbuka utuh bersamaan sejak `rings_open = 1` dan muncul di Peta Wilayah sebagai **1 region tunggal `Pusat Kota (T)`** dengan **10 landmark kurasi** ([`map_exploration.gd`](../godot/scripts/world/map_exploration.gd), [`world_map_overlay.gd`](../godot/scripts/ui/world_map_overlay.gd)). Terdiri atas alun-alun & boulevard batu lebar, **11 lapak/toko (8 pedagang spesialis aktif)**, **3 gudang (`barn`)**, rumah kota, lampu jalan, bendera, gerobak, peti, tong, bangku duduk (`@sit`), papan berita pasar (`@city_board`), papan kota (`@city_sign`), dan sumur kota (`@city_well`).
  - **11 Penjual Di Dalam Tenda & Keramaian 27+ NPC Aktif Keliling (`play.gd`, [`npc.gd`](../godot/scripts/entities/npc.gd))**: seluruh 11 tenda lapak Pusat Kota memiliki pedagang tetap di jendela terbuka balik meja di bawah atap loreng (`sx + 0.94, sy - 0.56`, `interact_offset = [-0.30, 1.56]` agar tombol `E` tepat di depan meja): *Bu Rina* (Sayur), *Pak Hendra* (Buah & Analitik), *Bu Dewi* (Bibit Unggul → `SeedCatalogOverlay`), *Kang Rudi* (Rempah), *Pak Bambang* (Pupuk & Obat → `CropCareOverlay` Toko), *Mbak Santi* (Sarana Lahan → `LandManagementOverlay` Toko), *Pak Surya* (Pos Borongan & Tier), *Nyonya Mei* (Ekspor & Grosir), *Pak Tarno* (Hasil Bumi), *Bu Yati* (Pangan), dan *Ko Hendri* (Grosir). **16 pengunjung/warga kota** & **Tengkulak** aktif berkeliling kontinu memakai `roam_points` di seluruh 4 kuadran boulevard (`shopper` tidak membeku di depan pemain, `tengkulak` jeda `0.90` ubin). **NPC tidak memblokir jalan pemain** (`dynamic_blockers` dikosongkan) sehingga pemain tidak pernah terjebak di keramaian.
  - **Tengkulak Datang Langsung (Bukan Papan Kontrak Statis)**: `BROKER_ROSTER` berisi 7 karakter (Lokal: *Bang Karman*, *Ibu Marni*, *Pak Udin*; Regional: *Koh Anton*, *Bu Ratna*; Ekspor: *Tuan Wijaya*, *Nona Laras*). Setiap hari 2–3 Tengkulak hadir fisik: 1 Tengkulak Lokal mampir pagi di tepi kebun `(19,23)` lalu menuju Pusat Kota (`(62,24)`, fallback `(25,17)` jika kota belum dibuka), sedangkan Tengkulak Regional/Ekspor bertugas di alun-alun **Pusat Kota** (`(68,28)` & `(60,28)`) dengan ikon koin emas di atas kepala (`WorldView`) dan berlian emas di peta (`WorldMapOverlay`). Interaksi membuka dialog negosiasi dinamis via `VNOverlay.start_inline()`: **Terima Kesepakatan**, **Tawar Harga +10% (1×/hari)**, **Serahkan Hasil Panen**, atau **Jual Borongan Tunai (+8%)**.
  - **5 Tier Reputasi Pertanian (`FARMING_TIERS`)**: *Petani Pemula* (`0–99`) → *Petani Andal* (`100–249`, buka Regional) → *Petani Terpercaya* (`250–499`, `3` janji) → *Pemasok Unggulan* (`500–849`, buka Ekspor) → *Maestro Agraris* (`850+`, `+10%` harga, `90%` peluang tawar, `4` janji).
- **Integrasi & Data**: ikon sintetis `icon_market` di `sprite_db.gd`, opsi `Buka Bursa & Analitik Pasar` + jual cepat harga dinamis Pasar Lokal di `darto_talk.vn`, **`18` fakta jurnal** di `facts.json` (`+market_supply_demand`, `+market_contracts_events`, `+threat_wereng_tungro`, `+threat_tikus_blas`), Quick Menu **7 tombol (`G/B/L/T/K/M/P`)**, **6.316 tes lulus / 0 gagal** (`run_tests.gd`, Godot 4.8), dan **35 screenshot Visual QA** (`visual_qa.tscn`).

---

## 12. Upgrade Engine ke Godot 4.8-stable

- **Versi aktif**: `4.8.stable.official.6b1d9928d` (`D:\Program Files (x86)\Godot_v4.8-stable_win64_console.exe`).
- **Efek migrasi**: [`godot/project.godot`](../godot/project.godot#L15) otomatis diperbarui dari `config/features=PackedStringArray("4.6", "GL Compatibility")` menjadi `"4.8"`.
- **Verifikasi penuh**:
  - Suite headless [`run_tests.gd`](../godot/tests/run_tests.gd): **`6.316 lulus, 0 gagal`**, tanpa error atau warning GDScript.
  - Seluruh **35 layar Visual QA** (`visual_qa.tscn`, `GL Compatibility` OpenGL 3.3) dirender bersih termasuk `world_lighting.gdshader`, `Pusat Kota`, `Peta Wilayah`, dan tab `Panduan Hama`.


