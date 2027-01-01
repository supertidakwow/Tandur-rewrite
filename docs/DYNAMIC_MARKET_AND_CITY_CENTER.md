# Laporan Teknis — Dynamic Market, Map Pusat Kota (`Pasar Besar`) & Tengkulak

Dokumen ini mencatat spesifikasi teknis **Dynamic Market & Supply-Demand System** (Bagian A–E, 48 poin), arsitektur **Map `Pusat Kota · Kota Lembah` (`32×32`)**, restorasi **Desa Sekar** sebagai pasar kecil Pak Darto, sistem **11 penjual di dalam tenda** + **16 pengunjung & Tengkulak aktif berkeliling**, anti-terjebak NPC, negosiasi tatap muka, serta **5 Tier Reputasi Pertanian**.

---

## 1. Pemetaan 48 Poin Dynamic Market ([`market_system.gd`](../godot/scripts/core/market_system.gd))

### A. Market Supply System
- **Stok total & per kualitas (`1★`/`2★`/`3★`)** di 3 wilayah (`lokal`, `regional`, `internasional`), dengan batas kapasitas (`90` / `140` / `180`).
- **Kontribusi pemain** (`record_player_harvest()`) & **5 produsen NPC harian** (*Bu Sari*, *Bu Lastri*, *Kakek Wira*, *Petani Lembah*, *Koperasi Pelabuhan*).
- **Status ketersediaan**: `Langka`, `Terbatas`, `Tersedia`, `Melimpah`.
- **Perubahan stok real-time** saat jual/beli + akumulasi & susut harian (`DAILY_DECAY_RATE = 0.06`).

### B. Market Demand System
- Permintaan konsumen dinamis per komoditas, kualitas (`quality_weights`), musim (`SEASON_DEMAND_MULT`), indeks ekonomi (`0.80–1.25×`), & **3 tier wilayah**:
  | Region ID | Nama Pasar | Pengali Harga | Ongkir Dinamis |
  |---|---|---|---|
  | `lokal` | Pasar Desa Sekar | `1.00×` | `0%` |
  | `regional` | Pasar Kota Lembah | `1.22×` | `8%–15%` |
  | `internasional` | Pelabuhan Ekspor Nusantara | `1.52×` | `18%–25%` |
- **Kontrak Pembelian / Kesepakatan Tengkulak**: maks `2–4` aktif sesuai tier reputasi, harga kunci `+18%–45%` di atas pasar, tenggat `3–5` hari, denda keterlambatan `5%` (`CONTRACT_PENALTY_RATE`) + `-20` reputasi.

### C. Dynamic Pricing System
- Harga jual menghitung: harga dasar (`items.json`) × elastisitas *supply/demand* × pengali bintang (`1.0 / 1.28 / 1.60`) × preferensi mutu wilayah × pengali musim (`SEASON_PRICE_MULT`) × fluktuasi harian deterministik (`±6%`) × bonus tier reputasi (`0%..+10%`) × event aktif.
- **Harga Beli** memakai spread **`BUY_SPREAD = 1.18×`** dari harga kotor sehingga bebas eksploit beli-jual berulang.
- **Riwayat harga 14 hari** (`HISTORY_LIMIT = 14`), **prediksi tren** (`predict_trend()`: `↑ Naik`, `→ Stabil`, `↓ Turun`), serta simulasi kondisi `Defisit Berat` hingga `Surplus Berat`.

### D. 10 Market Events (`EVENT_DEFS`)
`mass_crop_failure`, `drought_crisis` (sinkron otomatis kemarau cerita), `flood_disruption` (peluang saat hujan), `pest_outbreak`, `overproduction` (surplus ekstrem), `commodity_shortage` (defisit ekstrem), `demand_surge`, `distribution_cost_shift`, `export_demand_shift`, dan `macro_economy_shift`. Tercatat di buletin berita harian & laporan pagi.

### E. Market Analytics & UI ([`market_overlay.gd`](../godot/scripts/ui/market_overlay.gd), tombol `P`)
4 tab responsif:
1. **`Bursa & Transaksi`**: 3 wilayah, 3 komoditas dalam `ScrollContainer`, jual/beli real-time per mutu `1★–3★`.
2. **`Grafik & Analitik`**: grafik garis harga 14 hari 3 wilayah + grafik batang *Supply vs Demand*, statistik pemain vs NPC, analisis margin profit, dan rekomendasi waktu jual.
3. **`Tengkulak & Tier`**: banner progres **5 Tier Reputasi Pertanian**, kesepakatan aktif, dan daftar Tengkulak hari ini + tombol **`Cari di Peta (Pin)`**.
4. **`Berita & Event`**: indeks ekonomi, ongkir aktif, daftar event aktif, dan buletin pasar.

---

## 2. 5 Tier Reputasi Pertanian & Negosiasi Tengkulak Tatap Muka

### 2.1 Tabel Tier (`MarketSystem.FARMING_TIERS`)
| Tier | Nama | Reputasi | Maks Janji | Peluang Tawar | Bonus Harga | Akses Wilayah |
|---|---|---|---|---|---|---|
| 1 | Petani Pemula | `0–99` | `2` | `35%` | `+0%` | Lokal |
| 2 | Petani Andal | `100–249` | `2` | `50%` | `+2%` | Lokal, Regional |
| 3 | Petani Terpercaya | `250–499` | `3` | `65%` | `+5%` | Lokal, Regional |
| 4 | Pemasok Unggulan | `500–849` | `3` | `78%` | `+8%` | Lokal, Regional, Internasional |
| 5 | Maestro Agraris | `850+` | `4` | `90%` | `+10%` | Lokal, Regional, Internasional |

### 2.2 Roster 7 Tengkulak (`BROKER_ROSTER`)
- **Lokal**: *Bang Karman*, *Ibu Marni*, *Pak Udin*
- **Regional**: *Koh Anton*, *Bu Ratna*
- **Internasional**: *Tuan Wijaya*, *Nona Laras*
- Setiap hari **2–3 Tengkulak** hadir fisik di dunia (berikon koin emas di atas kepala di `WorldView` & berlian emas di `WorldMapOverlay`).
- Dialog negosiasi dibangun dinamis melalui **`VNOverlay.start_inline(..., speaker_override)`** (tidak menambah file `.vn`, menjaga jumlah skrip shipped tetap **39**):
  - **Terima Kesepakatan**, **Tawar Harga `+10%` (`1×`/hari)**, **Serahkan Hasil Panen**, atau **Jual Borongan Tunai (`+8%`)**.

---

## 3. Map `Pusat Kota · Kota Lembah` (`32×32`) & Restorasi Desa Sekar

### 3.1 Restorasi Desa Sekar ([`farm.json`](../godot/assets/maps/farm.json))
- `farm.json` dikembalikan ke versi bersih `HEAD` sehingga **Pak Darto kembali menjadi pasar kecil desa (`1` lapak asli di `(27, 17)`)** dan alun-alun kembali tenang.
- Jalan tanah timur diperpanjang lurus pada `ground[15] x=32..45`, disambungkan oleh strip tepi anchor `(46..47, 15..23)` di `ChunkWorld.init_with_anchor()` langsung menuju Gerbang Barat Pusat Kota.
- `signpost.vn` & `darto_talk.vn` mengarahkan pemain ke timur untuk transaksi besar dan tengkulak.

### 3.2 Arsitektur 4 Chunk Hand-Crafted ([`chunk_world.gd`](../godot/scripts/world/chunk_world.gd))
- **Koordinat**: `CITY_CHUNKS = [(3,1), (4,1), (3,2), (4,2)]` (`x: 48..79, y: 16..47`, total **`32×32` tile**).
- **Unified Reveal**: dapat dibuka sejak `rings_open >= 1`; begitu 1 chunk kota tersentuh, ke-3 chunk kota lain ikut terbuka otomatis bersamaan dan dipetakan sebagai **1 region tunggal `Pusat Kota (T)`** di `MapExploration`.
- **Invarian Terjaga**: seluruh 4 chunk lolos `CHUNK_CAPS` (`decor <= 14`) dan membiarkan jalur silang `lx == 7` / `ly == 7` bebas objek *blocking* maupun air.
- **Fasilitas Kota**: alun-alun & boulevard batu lebar, **11 tenda/lapak (`stall`)**, **3 gudang (`barn`)**, rumah kota, lampu jalan, bendera, gerobak, peti, tong, bangku (`@sit`), papan kota (`@city_sign`), papan berita pasar (`@city_board` → `MarketOverlay.TAB_NEWS`), dan sumur kota (`@city_well` `+50` air).

---

## 4. Penempatan 11 Penjual di Tenda, Keramaian Keliling & Anti-Terjebak

- **Anti-Terjebak NPC ([`play.gd`](../godot/scripts/scenes/play.gd))**: `_update_dynamic_blockers()` tidak lagi memasukkan NPC ke `map_data.dynamic_blockers`. Pemain bebas berjalan keluar-masuk di keramaian pasar maupun desa, sementara bangunan/tenda/pagar/pohon tetap padat via `map_data.blockers`.
- **Penjual Di Dalam Jendela Terbuka Tenda (`stall.png` `57×70`, `anchor [29, 55]`)**:
  - Berdasarkan peta piksel asli `stall.png`, jendela terbuka di bawah atap loreng berada pada offset **`(sx + 0.94, sy - 0.56)`** (`depth < stall.depth`), sehingga wajah & badan seluruh **11 penjual** tampak jelas di balik meja sayur tanpa tertutup atap!
  - Titik interaksi & gelembung `E` digeser ke depan meja pembeli melalui **`interact_offset = [-0.30, 1.56]`**.
  - Pedagang (`role == "merchant"`) tetap tenang menjaga tendanya: *Bu Rina*, *Pak Hendra*, *Bu Dewi* (Bibit), *Kang Rudi*, *Pak Bambang* (Pupuk & Obat), *Mbak Santi* (Sarana Lahan), *Pak Surya* (Pos Borongan), *Nyonya Mei* (Ekspor), *Pak Tarno*, *Bu Yati*, dan *Ko Hendri*.
- **Pengunjung & Tengkulak Aktif Berkeliling ([`npc.gd`](../godot/scripts/entities/npc.gd))**:
  - Properti `roam_points` menggerakkan **16 pengunjung kota** (`role == "shopper"`, *personal space* `0.0` agar tidak membeku di depan pemain) dan **Tengkulak** (`role == "tengkulak"`, jeda `0.90` ubin) secara kontinu memutari seluruh 4 kuadran boulevard `Pusat Kota`.
  - Tengkulak ke-1 (Lokal) berpatroli pagi di tepi kebun `(19, 23)` lalu menuju Pusat Kota `(62, 24)` saat siang (fallback `(25, 17)` bila kota belum dibuka).

---

## 5. Pengujian & Visual QA

- **Tes headless (`run_tests.gd`)**: `_test_dynamic_market_system()` dan `_test_city_center_grand_market()` (1 lapak `farm.json`, determinisme 4 chunk kota, reveal terpadu `32×32`, 10 landmark, ruang pembeli 11 tenda walkable, `depth` penjual di balik meja, pathfinding `(45,15) → (48,17) → (55,23) → (67,27)`, `shopper` aktif berkeliling dengan `roam_points`, dan `merchant` diam di dalam tenda).
- **Visual QA (`visual_qa.tscn`)**: `28_market_trade.png`, `29_market_analytics.png`, `30_market_contracts.png`, `31_village_small_market.png`, `32_city_grand_market.png`, `33_world_map_city.png`, dan `34_tengkulak_negotiation.png`.
