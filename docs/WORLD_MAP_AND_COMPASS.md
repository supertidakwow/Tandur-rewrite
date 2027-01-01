# Laporan Teknis — Peta Wilayah Per Region, Mini-Map & Kompas (`M`)

Dokumen ini mencatat spesifikasi teknis sistem eksplorasi peta per region, antarmuka peta ilustrasi pixel-art [`WorldMapOverlay`](../godot/scripts/ui/world_map_overlay.gd), Mini-Map interaktif & kompas 8-arah [`TrackerCompass`](../godot/scripts/ui/tracker_compass.gd), serta perbaikan tata letak persegi hotbar & Quick Menu di [`hud.gd`](../godot/scripts/ui/hud.gd).

---

## 1. Model Eksplorasi Per Region ([`map_exploration.gd`](../godot/scripts/world/map_exploration.gd))

- **Aturan Visibilitas**:
  - **`HOME_REGION = "home"` (`Desa Sekar`, `0..45, 0..37`)**: terbuka **100% sejak awal** — seluruh jaringan jalan, sungai, bangunan, kebun, **16 landmark**, dan warga Desa Sekar langsung tampil di Peta Wilayah maupun Mini-Map.
  - **`CITY_REGION = "city"` (`Pusat Kota · Kota Lembah`, `Rect2i(48, 16, 32, 32)`)**: menyatukan 4 chunk kota `(3,1)`, `(4,1)`, `(3,2)`, `(4,2)` menjadi 1 region tunggal dengan **10 landmark kurasi** (`CITY_LANDMARKS`). Tetap tersembunyi sampai pemain berjalan ke timur melewati perbatasan Desa Sekar.
  - **Region luar (`"cx,cy"`, `16×16` per chunk)**: disembunyikan total di bawah kabut peta dan **tidak muncul** di bar pemilih region maupun daftar samping sampai pemain benar-benar mengeksplorasinya (`explore_around()` radius `9.0` ubin).
- **Persistensi**: disimpan di `Game.state["map_regions"]` (dictionary `region_id -> true`) dan `Game.state["map_waypoint"]`, sepenuhnya kompatibel dengan `SaveSystem` v1.
- **Arah Mata Angin 8-Arah**: menggunakan `atan2(dy, dx)` per `45°` yang konsisten dengan `signpost.vn` (`-y = Utara`, `+y = Selatan`, `+x = Timur`, `-x = Barat`). Tersedia `cardinal_dir()`, `cardinal_short()` (`U`, `TL`, `T`, `TG`, `S`, `BD`, `B`, `BL`), dan `grid_steps()` (jarak Pythagoras).

---

## 2. Peta Wilayah Ilustrasi Pixel-Art (`WorldMapOverlay`, tombol `M`)

- **Akses**: tekan **`M`**, klik tombol **`M`** di Quick Menu, atau klik **Mini-Map** di pojok kiri-atas.
- **Tata Letak**:
  - **Header**: ikon `icon_map`, judul, penghitung `Wilayah Terbuka: N`, dan tombol `Tutup`.
  - **Bar Pemilih Region** (scrollable horizontal): `Desa Sekar`, region luar yang sudah ditemukan (dengan `Pusat Kota (T)` selalu terurut tepat setelah `Desa Sekar`), dan tombol terkunci **`? Wilayah Lain (Eksplorasi dulu)`**.
  - **Kanvas Peta (`_MapCanvas`, `TEXTURE_FILTER_NEAREST`)**:
    - Medan kaya detail: variasi warna rumput, jalan bertelinga tepi gelap, tepi sungai berpasir & riak air, papan kayu, tebing elevasi/air terjun, dan status petak kebun (`till_stage`, tanaman tumbuh/matang).
    - Menggambar **sprite pixel-art asli** dari `SpriteDB` (bangunan, pohon, semak, batu, pagar, sumur, kincir, bedengan semai, gerobak, dll.) terurut `y` dari atas ke bawah.
    - Warga ditampilkan sebagai titik merah muda, pedagang sebagai titik oranye, dan **Tengkulak sebagai berlian emas**.
    - **Label Mengambang Anti-Tumpang Tindih**: memakai *collision check* antar pill, memprioritaskan `priority`, menggeser otomatis bila menabrak Pin, dan di-*clamp* terhadap tepi kanvas & tombol sudut `?` agar tidak pernah terpotong.
    - **Badge Tetangga Tepi Kanvas**: muncul **hanya** untuk region tetangga yang sudah dieksplorasi (mis. `→ Pusat Kota` di Desa Sekar dan `← Desa Sekar` di Pusat Kota) — klik langsung berpindah region.
    - **Kontrol Sudut Mengambang**: `?` (toggle legenda), `◎` (pusat ke pemain/region), `+`/`-` (zoom `0.70–2.60`), dan kompas `U/T/S/B` di pojok kanan-atas.
  - **Panel Samping Kanan**: status **Tujuan Kompas Aktif** (Pin & Cerita) serta tab daftar **`Lokasi`** dan **`Warga`** (Tengkulak diberi prefiks `[Tengkulak]`). Klik item daftar atau klik kiri di peta memasang **Pin tetesan merah-putih** dengan garis putus-putus; klik kanan menghapus Pin.

---

## 3. Mini-Map & Kompas Layar (`TrackerCompass`)

- **Mini-Map (`124×124`, pojok kiri-atas)**:
  - Redraw ter-throttle (`0.12` detik) agar ringan.
  - Menampilkan Desa Sekar terbuka penuh + atap bangunan + area luar belum tereksplorasi tetap berkabut gelap.
  - Klik Mini-Map memancarkan `minimap_clicked` untuk membuka `WorldMapOverlay` dan dicegah menembus *click-to-move* lewat `tracker.is_mouse_over_ui()`.
- **Prioritas Penunjuk Arah**:
  - **Pin aktif (merah-oranye)** diprioritaskan di atas **Tujuan Cerita (emas)**.
  - Saat target di luar layar, menampilkan panah tepi layar + label arah mata angin & langkah (`contoh: Barat · 48 langkah`). Pin otomatis terhapus saat pemain tiba dalam radius `2.2` ubin.
  - Jika target cerita berada di region belum tereksplorasi, label disamarkan menjadi **`Wilayah tersembunyi`**.

---

## 4. Perbaikan Hotbar Persegi & Toast Queue

- **Masalah**: dock bawah `hud.gd` setinggi `90 px` sempat meregangkan slot hotbar & Quick Menu secara vertikal (`SIZE_FILL`), sehingga kotak tampak lonjong tinggi.
- **Perbaikan ([`hud.gd`](../godot/scripts/ui/hud.gd))**: seluruh slot hotbar (`1–7`) dan **7 tombol Quick Menu (`G/B/L/T/K/M/P`)** diset **`SIZE_SHRINK_CENTER`** dengan ukuran persegi identik **`48×48`** (ikon **`30×30`** terpusat, tinggi dock **`68 px`**).
- **Toast Queue ([`toast_queue.gd`](../godot/scripts/ui/toast_queue.gd))**: diset `grow_vertical = Control.GROW_DIRECTION_BEGIN` dan `MAX_VISIBLE = 3` agar notifikasi bertumpuk rapi ke atas dan tidak menimpa baris petunjuk kontrol.
- **BugFix Properti Kebun**: mengganti pembacaan `pl.get("tilled")` (tidak ada di `FarmField.plots`) menjadi `int(pl.get("till_stage", 1)) >= 1` di `world_map_overlay.gd` & `tracker_compass.gd`.

---

## 5. Pengujian & Visual QA

- **Tes headless**: `_test_map_exploration_and_compass()` di [`run_tests.gd`](../godot/tests/run_tests.gd) (Desa Sekar terbuka penuh, region luar tersembunyi sebelum eksplorasi, arah 8-mata angin, `grid_steps`, waypoint, dan roundtrip `SaveSystem`).
- **Screenshot QA**: `25_world_map_fog.png`, `26_world_map_outer_region.png`, `27_half_screen_map.png`, dan `33_world_map_city.png`.
