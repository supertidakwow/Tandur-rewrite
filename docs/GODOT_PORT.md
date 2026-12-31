# Dokumentasi Port Godot 4.6.3 — TANDUR

Dokumen ini mencatat seluruh perubahan, fitur baru, arsitektur, dan perbaikan pada port **TANDUR - Where the Seasons Begin** di folder [`godot/`](../godot/) (Godot 4.6.3, GDScript, `gl_compatibility`). Kode sumber Python di root repositori tidak dimodifikasi oleh perubahan Godot.

> [!NOTE]
> Sesuai standar proyek, setiap perubahan fitur baru pada port Godot dicatat di dokumen ini agar riwayat teknis dan panduan pengujian selalu sinkron.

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

