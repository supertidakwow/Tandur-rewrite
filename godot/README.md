# TANDUR — Port Godot 4.6.3 (Full Feature Parity)

Port lengkap proyek **TANDUR - Where the Seasons Begin** dari Python/PyOpenGL ke **Godot 4.6.3 (GDScript, `gl_compatibility`)** dengan pendekatan *Redesign From First Principles* dan *Laziness Protocol*. Kode sumber Python di root repositori dan folder `docs/` tidak diubah.

## Fitur Lengkap (Tahap 1 + Tahap 2)
- **Autoload tunggal `Game`**: single source of truth untuk `state`, `signals`, `InputMap`, `SpriteDB`, `ItemSystem`, `VNLibrary`, `GameClock`, `DebtSystem`, `QuestSystem`, `JournalSystem`, `StorySystem`, `StorylineSystem`, dan `SaveSystem`.
- **Dunia Chunk Tanpa Batas (`ChunkWorld`)**: anchor Desa Sekar `46×38` + generasi prosedural deterministik chunk `16×16` (termasuk koordinat negatif), 7 biome (`home`, `meadow`, `forest`, `pond`, `rocky`, `fields`, `falls`), elevasi 0–2 dengan dinding tebing/tangga/air terjun, animasi reveal naik dari bawah, dan sistem cincin kabut (`rings_open`).
- **Rendering Hybrid + Shader**: `WorldView` (`Node2D._draw`) + `world_lighting.gdshader` (ambient + hingga 24 point light elips isometrik terkuantisasi 6 pita), shear angin gelombang berjalan, halo cahaya malam, bayangan awan, 26 kunang-kunang, busa air terjun, asap cerobong, percikan api unggun, dan efek cuaca layar (hujan, salju, kabut, debu kemarau, kelopak, daun, serbuk sari, konfeti).
- **Warga & Hewan Hidup + Click-to-Move**: 8 NPC berjadwal harian menggunakan **`AStarGrid2D`** native Godot (berhenti dalam `PERSONAL_SPACE`, Bayu berkeliling bebas), pemain mendukung **Click-to-Move jalur tercepat (`AStar2D` 8-arah + naik/turun tangga bukit)** termasuk klik objek/NPC/petak kebun otomatis mendekat lalu beraksi & klik kanan murni jalan, klik kiri langsung saat dialog VN & duduk sejenak, serta 7 jenis `Critter` (`chicken` + ayam lepas, `butterfly`, `bird`, `duck`, `goat`, `cat` *Jahe*, `dog` *Si Belang*).
- **Bertani, Manajemen Bibit & Varietas (Agronomi Lengkap), 3 Minigame & Mastery**: siklus cangkul/siram/tanam/panen (+ regrow Tomat), katalog **Seed & Variety Management** (`assets/data/seeds.json`, tombol **`B`**) dengan 2 klasifikasi komoditas (*Umbi-umbian*, *Sayuran Buah*) × 4 variasi (*Lokal* `C`, *Reguler* `B`, *Unggul* `A`, *Premium* `S`), **pembelian langsung (`Beli 1` / `x5` / `+ Pupuk`)** baik dari tombol **`B`** maupun dari Lapak Pak Darto, ganti variasi cepat (**`V`**), kualitas/grade bintang, **tingkat perkecambahan deterministik** (dipengaruhi musim, jenis tanah, dan kesegaran stok; benih gagal tidak tumbuh & tercatat di laporan pagi), **potensi hasil produksi** (`1` hingga `2-3` hasil/petak), **ketahanan hama & penyakit** (berhenti tumbuh bila terserang, obati via Cangkul/Penyiram 2 energi, penalti `-1*` jika dipanen sakit), **kebutuhan air per varietas** (`1–2` siraman; hujan mengisi penuh), **kebutuhan nutrisi & `Pupuk Kompos`** (Slot 6 hotbar, `+35` kesuburan tanah), **kesesuaian musim & kondisi tanah** (`Lempung Gembur`, `Humus Subur`, `Tanah Berpasir`), serta **sistem penyimpanan & stok bibit (`SeedStorage`)** 3 tingkat (*Kotak Bibit* 40 → *Rak Kayu* 80 → *Lumbung Sejuk* 150) dengan susut kesegaran harian, panen blok 2×2 (tahan `Shift` tunggal), 3 minigame (`TurnipPull`, `CarrotRhythm`, `TomatoPick`), `MASTERY_STREAK = 3` (panen otomatis; tahan `Ctrl` tetap main), toggle `mini_mode` di menu Jeda, *Catatan Tani* (`C`), dan floater `+N`.
- **Ekonomi, Utang, Misi & Cerita**: `DebtSystem` (6.000 keping, masa tenggang, bunga 5%–9%, denda 10%, kunjungan `penagih.vn`), `QuestSystem` (18 misi), `StorySystem` (6 babak, kemarau, 4 ending, 5 kenangan Sekar), `StorylineSystem` (21 beat & kompas cerita `TrackerCompass`), dan `SitOverlay` (waktu 8× dengan NPC & hewan tetap hidup).
- **Visual Novel**: parser `.vn`, `VNLibrary`, `VNRuntime`, dan `VNOverlay` native Godot (auto-offset pilihan dialog agar wajah karakter tidak tertutup); seluruh **39 skrip `.vn`** tervalidasi.
- **Audio/SFX Prosedural & Kursor Kustom (`SoundFX`)**: 14 klip WAV 16-bit mono yang dibangkitkan di memori (`till`, `water`, `plant`, `harvest`, `coin`, `click`, `blip`, `step`, `pet`, `catch`, `quest`, `error`, `sleep`, `rain_loop`), tombol `Suara: Nyala / Bisu` di menu Jeda (`sound_muted` tersimpan di save), serta kursor tangan kustom (`ui_cursor` 3× nearest).
- **Save/Load Atomik Tervalidasi**: `user://slot1.json` + `.bak` + validasi skema dalam.
- **Manajemen Lahan & Tanah (`L`) + Tas → Hotbar (`G`)**: `LandManagementOverlay` (Ringkasan & Petak `10×6` interaktif + Toko Sarana Lahan), pengolahan tanah 2 tahap (`Cangkul` → `Gemburkan`), nutrisi `N/P/K` terpisah (`Pupuk Kompos` `+30`), `pH` tanah (`Kapur Dolomit`, `Mulsa Organik`), stok air (`water_supply/100`, isi ulang di sumur desa `well.vn` & harian di `L`), gulma & layu ketat (3 hari), pemulihan bera, serta rotasi vs monokultur. `Unit Irigasi` & `Unit Drainase` dikunci sebagai **Tech Level 2 (Coming Soon)** sambil mempertahankan backend simulasi `FarmField`. Hotbar dinamis **7 slot (`1–2` tetap, `3–7` diatur bebas dari `Tas` 4 tab kategori / grid 6 kolom scrollable: `32` item total / `30` aktif, termasuk `12` SKU `seedling`)**. Lihat detail lengkap di [`docs/GODOT_PORT.md`](../docs/GODOT_PORT.md).
- **Teknik Penanaman (`T`) & Persemaian (`@nursery` di `(15, 22)`)**: `PlantingTechniquesOverlay` (3 tab: *Persemaian*, *Atur Teknik*, *Pola & Rotasi*) + pill teknik aktif klik-langsung di HUD & Quick Menu 4 tombol (`G`/`B`/`L`/`T`). Mencakup **12 poin Planting Techniques**: persemaian 3 tingkat (`NurserySystem`: 6 → 12 → 18 slot, `+15%` daya kecambah), tanam pindah (`stage = 1`), jarak (`rapat`/`sedang`/`lebar`), kedalaman (`dangkal`/`sedang`/`dalam`), jumlah benih (`1–3`), pola (`bebas`/`baris`/`zigzag`/`blok` + panduan `WorldView`), tumpang sari vs monokultur ortogonal, rotasi 3 siklus (`crop_history`), rekomendasi varietas & kondisi lahan, serta aturan realistis ketat (`pre_evap_moist`). Data: **68** objek (`+seedbed`), **32** item (`30` aktif), **11** fakta jurnal (`+4` fakta teknik tanam). Lihat laporan lengkap di [`docs/PLANTING_TECHNIQUES.md`](../docs/PLANTING_TECHNIQUES.md).
- **Visual QA Tool**: `tools/visual_qa.tscn` menangkap **20 screenshot** layar kunci (`Title`, `Intro VN`, `Prolog Kabut`, `Wira VN Choice`, `Malam 6-pita`, `Bukit & Air Terjun`, `Quest`, `Journal`, `Inventory`, `Minigame`, `Sit`, `Seed Catalog`, `Seed Shop`, `VN Darto Scrollable`, `Land Management`, `Land Shop`, `Planting Nursery`, `Planting Config`, `Planting Analysis`, `Farm Planting World`).

## Seluruh Perbaikan Audit & Visual QA yang Diterapkan
- **H-01**: Cuaca Prolog (`act == 0`) berkabut pada Hari 1 (`GameClock.weather_for`).
- **H-02**: Misi `q_free` memakai objektif `debt_free` (tidak selesai sebelum utang benar-benar 0).
- **H-03**: Tidak ada kebocoran GPU buffer manual (dikelola Godot).
- **M-01**: Tombol `Esc` di fase `result` minigame menerapkan hasil panen (tidak bisa di-cancel setelah fakta terbuka).
- **M-02**: `TomatoPick` segera berakhir bila seluruh tomat non-hijau sudah dipetik (tanpa soft-wait).
- **M-03**: `SaveSystem.validate_snapshot()` menolak `version` non-integer (`bool`), versi lebih baru, dan isi `clock`/`farm`/`player` korup.
- **M-04**: `QuestOverlay` menyusun objektif dengan `VBoxContainer` (tidak bertumpuk bila > 1 objektif).
- **M-05**: `_mouse_to_tile()` memeriksa elevasi `MAX_LEVEL..0`.
- **M-06**: Pembelian benih di `darto_talk.vn` memakai `emit buy_item` dari `items.json`.
- **L-01..L-11**: Reset state mouse saat focus out (`L-01`), tombol `C` menutup `JournalOverlay` + `ScrollContainer` (`L-02`), rincian bintang `1*/2*/3*` di tas + toggle `mini_mode` di Jeda (`L-03`), autowrap pelajaran (`L-04`), popup delta koin di kiri pelat (`L-05`), 4 ukuran font baku (`L-06`), NPC & hewan tetap bergerak saat duduk (`L-07`), status `at_fired_<id>` persisten di `Game.state` (`L-08`), `q_lantern` memfilter `memory_id: "lantern"` (`L-09`), dan `kind: "chicken"` eksplisit di biome `meadow` (`L-11`).

## Menjalankan & Menguji

```powershell
# Import aset
& "D:\Program Files (x86)\Godot_v4.6.3-stable_win64_console.exe" --headless --path godot --import --quit

# Jalankan seluruh tes headless
& "D:\Program Files (x86)\Godot_v4.6.3-stable_win64_console.exe" --headless --path godot --script res://tests/run_tests.gd

# Tangkap 20 screenshot Visual QA
& "D:\Program Files (x86)\Godot_v4.6.3-stable_win64_console.exe" --path godot res://tools/visual_qa.tscn -- --out C:/temp/tandur_qa

# Mainkan (atau buka godot/project.godot di Godot 4.6.3)
& "D:\Program Files (x86)\Godot_v4.6.3-stable_win64.exe" --path godot
```
