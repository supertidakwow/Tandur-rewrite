# Sistem Gameplay — TANDUR

Dokumen ini merangkum seluruh aturan permainan: waktu & kalender, bertani, ekonomi & utang, minigame panen, progresi cerita & misi, dunia chunk prosedural, cuaca, warga NPC, dan hewan.

---

## 1. Waktu & Kalender (`core/clock.py`)

- **Rentang hari**: `DAY_START = 360` (06:00) hingga `DAY_END = 1440` (24:00).
- **Durasi nyata**: `240.0` detik per hari (4 menit nyata; `4.5` menit game per detik nyata).
- **Tampilan jam**: dibulatkan per 10 menit (`clock_label`).
- **Musim**: `DAYS_PER_SEASON = 10` hari per musim, urutan `Semi → Panas → Gugur → Dingin` (1 tahun = 40 hari).
- **Tidur**:
  - Tidur manual (interaksi `E` di pintu rumah `home_door`) memulihkan energi ke `ENERGY_MAX = 100`.
  - Pingsan tepat pukul 24:00 (`forced=True`) memulihkan energi ke `FAINT_ENERGY = 60`.
  - Saat berganti hari, `farm.end_day()` menumbuhkan tanaman yang sudah disiram lalu mengeringkan seluruh petak; bila hujan turun di pagi hari (`atmo.raining`), seluruh petak otomatis tersiram.

### Keyframe Tint Siang–Malam (`_TINT`)

| Jam | RGB | Suasana |
|---|---|---|
| `06:00` | `(0.93, 0.82, 0.80)` | Fajar merah muda dingin |
| `08:00` | `(1.00, 0.97, 0.90)` | Pagi hangat |
| `12:00` | `(1.00, 1.00, 1.00)` | Siang cerah |
| `17:00` | `(1.00, 0.96, 0.86)` | Sore |
| `18:30` | `(1.00, 0.76, 0.58)` | *Golden hour* |
| `20:00` | `(0.70, 0.60, 0.80)` | Senja ungu |
| `21:30` | `(0.48, 0.52, 0.78)` | Malam awal |
| `24:00` | `(0.40, 0.45, 0.74)` | Tengah malam |

---

## 2. Sistem Bertani (`world/farm.py`, `scenes/play.py`)

Siklus hidup petak (`Plot`):
1. Petak baru dibuat saat mencangkul (`till`) tanah berjenis `farmland` yang tidak terhalang objek blocking.
2. Benih ditanam (`plant`) pada tanah tercangkul kosong → mulai pada `stage = 0`, `progress = 0`.
3. Setiap malam yang **disiram** (`watered = True`), `progress` bertambah 1; ketika mencapai `stage_days[stage]`, tanaman naik satu tahap hingga `stage == final_stage` (siap panen). Hari tanpa disiram tidak menumbuhkan tanaman dan tidak membuatnya layu.
4. Alat apa pun pada hotbar akan memanen tanaman matang lebih dulu dengan biaya energi `0`.

### Data Tanaman (`assets/data/crops.json`)

| ID | Nama | Benih | `stage_days` | Total Malam | `regrow_days` |
|---|---|---|---|---|---|
| `turnip` | Lobak | `turnip_seed` | `[1, 1, 2]` | 4 | `null` (habis setelah panen) |
| `carrot` | Wortel | `carrot_seed` | `[1, 2, 2]` | 5 | `null` (habis setelah panen) |
| `tomato` | Tomat | `tomato_seed` | `[2, 2, 3]` | 7 | `2` (kembali ke tahap 2) |

### Biaya Energi, Blok 2×2 & Mastery
- **Biaya energi dasar**: Cangkul `3`, Penyiram `2`, Tanam `1`, Panen `0`.
  - Saat **Kemarau** (Babak 3): menyiram `+1` energi (`DROUGHT_WATER_COST`).
  - Bila pemain memilih **berbagi sumur** (`shared_water == True`) di rapat desa: menyiram `+1` energi lagi selama kemarau (total `4` energi/petak).
- **Preview kursor**: `ok` (aksi valid), `bad` (di luar jangkauan `TOOL_REACH = 2.8` atau aksi tidak valid pada farmland), `info` (petak bukan farmland).
- **Panen Blok 2×2**: jika 4 petak bersebelahan membentuk persegi 2×2 tanaman matang sejenis, keempatnya dipanen sekaligus dengan bonus `+1` hasil bila meraih 3 bintang. Tahan `Shift` untuk memanen 1 petak saja.
- **Mastery (`MASTERY_STREAK = 3`)**: tiga kali panen bintang 3 beruntun untuk satu jenis tanaman membuatnya otomatis terpanen bintang 3 (kecuali mode `mini_mode == "always"` di menu Jeda atau menahan `Ctrl` saat panen).

---

## 3. Ekonomi, Inventori & Utang Warisan

### Item & Harga (`assets/data/items.json`, `core/items.py`)

| ID | Nama | Jenis | Harga Beli | Harga Jual (1★) | Harga Jual (2★) | Harga Jual (3★) |
|---|---|---|---|---|---|---|
| `turnip_seed` | Benih Lobak | `seed` | 10 | — | — | — |
| `carrot_seed` | Benih Wortel | `seed` | 14 | — | — | — |
| `tomato_seed` | Benih Tomat | `seed` | 22 | — | — | — |
| `turnip` | Lobak | `produce` | — | 22 | 28 | 33 |
| `carrot` | Wortel | `produce` | — | 32 | 40 | 48 |
| `tomato` | Tomat | `produce` | — | 20 | 25 | 30 |

Pengali kualitas: `STAR_MULT = {1: 1.0, 2: 1.25, 3: 1.5}` (hasil panen disimpan per bintang dengan key `item_<id>`, `item_<id>#2`, `item_<id>#3`; `remove()` memakai bintang terendah dulu).

Bonus penjualan tambahan di [`PlayScene._on_sell_all()`](../scenes/play.py#L439-L456):
- **Kemarau** (Babak 3): `+25%` (`DROUGHT_PRICE_BONUS = 0.25`).
- **Berbagi sumur** (`shared_water == True`): `+10%` (`SHARE_PRICE_BONUS = 0.10`) permanen.
  *(Catatan: kedua bonus dihitung terhadap harga dasar `base` secara aditif, sehingga saat kemarau + berbagi sumur total bonusnya `+35%`.)*

### Utang Warisan (`core/debt.py`)
- **Saldo awal**: `START_DEBT = 6000` keping.
- **Cicilan minimal**: `INSTALLMENT = 300` keping per musim.
- **Masa tenggang**: `debt_grace = 1` musim (musim pertama tanpa bunga & tanpa denda).
- **Bunga per musim**: `BASE_RATE = 0.05` (5%) atas sisa utang.
- **Menunggak**: jika `season_paid < min(INSTALLMENT, debt)` saat musim berakhir:
  - Denda `10%` (`LATE_FEE`) dari kekurangan (`shortfall`).
  - Bunga naik `+1%` (`RATE_STEP = 0.01`), maksimal `9%` (`MAX_RATE = 0.09`).
  - Saat pemain kembali membayar cicilan penuh di musim berikutnya, bunga kembali ke `5%`.
- Tidak ada *game over*; penagih (`penagih.vn`) datang setiap pagi hari pertama musim baru selama `!debt.free`.

---

## 4. Minigame Panen & Catatan Tani (`minigames/logic.py`, `core/knowledge.py`)

Semua minigame dirancang tanpa kondisi gagal mutlak (hasil terburuk adalah 1 bintang) dan menghasilkan `MiniResult(stars, message, facts, bonus, detail)`:

| Tanaman | Kelas | Mekanika | Normal | Blok 2×2 | Syarat 3★ | Syarat 2★ |
|---|---|---|---|---|---|---|
| Lobak | `TurnipPull` | Tahan `Spasi`/klik untuk menarik, jaga jarum di zona hijau dengan `A`/`D` atau mouse. Batas 28s. | `zone = 0.30` | `zone = 0.22` | `snaps == 0` dan `eff >= 0.75` | `snaps <= 1` dan `eff >= 0.50` |
| Wortel | `CarrotRhythm` | 3 ronde; tekan `Spasi`/klik saat penanda melintasi tengah (kecepatan `0.55, 0.75, 0.95`). | `perfect = 0.05`, `good = 0.13` | `perfect = 0.035`, `good = 0.10`, speed ×1.15 | `pts >= 5` (maks 6) | `pts >= 3` |
| Tomat | `TomatoPick` | Petik semua tomat merah; tomat kuning matang setelah `6.0..8.5s`; hindari tomat hijau. | 3 merah, 2 kuning, 3 hijau, 18s | 4 merah, 3 kuning, 3 hijau, 22s | Semua target tepat, `wrong == 0` | `good >= 60%`, `wrong <= 1` |

*(Lihat [AUDIT.md](./AUDIT.md#m-02--soft-wait-pada-minigame-tomatopick-saat-tomat-kuning-dipetik-terlalu-dini) dan [AUDIT.md](./AUDIT.md#m-01--exploit--inkonsistensi-tombol-esc-pada-fase-hasil-minigame-panen) untuk dua temuan bug di minigame.)*

Setiap minigame membuka ID fakta di [`assets/data/facts.json`](../assets/data/facts.json): `turnip_first`, `turnip_perfect`, `carrot_first`, `carrot_perfect`, `tomato_first`, `tomato_perfect`, dan `block_first`.

---

## 5. Cerita, Babak, Ending & Misi

### 6 Babak Cerita (`core/story.py`)

```mermaid
stateDiagram-v2
    Prolog : "0. Prolog: Kedatangan"
    Bertahan : "1. Bertahan"
    Akar : "2. Akar"
    Kemarau : "3. Kemarau (10 hari)"
    Lentera : "4. Lentera"
    Epilog : "5. Epilog: Festival Panen"

    Prolog --> Bertahan : "day >= 2 atau q_till selesai"
    Bertahan --> Akar : "q_first_pay selesai"
    Akar --> Kemarau : "awal musim & (debt_paid >= 1500 atau tunggu >= 30 hari)"
    Kemarau --> Lentera : "day >= drought_until"
    Lentera --> Epilog : "debt_free == True (dari babak mana pun)"
    Epilog --> [*]
```

- **4 Ending** (dievaluasi berurutan di `Story.ending(day)` saat memasuki `EPILOG`):
  1. `penjaga` (*Penjaga Kenangan*): `memories >= 5` (semua kenangan Sekar: `scarecrow`, `well`, `windmill`, `tree`, `lantern`).
  2. `gigih` (*Petani yang Gigih*): `debt_missed_total >= 2`.
  3. `cepat` (*Si Teliti*): lunas dalam `<= 60` hari (6 musim).
  4. `tekun` (*Tangan yang Tekun*): kondisi default lainnya.
- **Duduk sejenak (`@sit`, `scenes/sit.py`)**: HUD disembunyikan, letterbox hitam `78 px`, waktu berjalan `8×` lebih cepat (berhenti sebelum 40 menit terakhir menjelang tengah malam agar tidak pingsan), serta menampilkan pikiran tokoh sesuai babak/malam.

### Rantai Kisah Utama (`core/storyline.py`, `assets/data/story.json`)
Terdiri dari **21 beat** berurutan (`b_wira` sampai `b_home`). Hanya satu beat aktif pada satu waktu; tampil di kiri-atas dengan bintang emas dan diarahkan oleh **kompas cerita** (`ui_marker` di layar atau `ui_arrow_0..7` di tepi layar disertai hitungan langkah).
- Tipe beat: `talk` (menggantikan dialog standar NPC), `at` (cutscene otomatis saat memasuki radius tile), `morning` (hari peristiwa dimulai saat bangun tidur, seperti `b_chickens` & `b_dream`), `spawn: "chickens"` (mengejar 3 ayam lepas di `(15, 21)`, `(12, 13)`, `(29, 13)`).
- Kondisi selesai (`done`): `talk`, `quest`, `flag`, `var` + `min`, atau `act`.

### Sistem Misi (`core/quests.py`, `assets/data/quests.json`)
Tersedia **18 misi** dengan 7 tipe objektif: `action` (`till`/`water`/`plant`), `harvest` (opsional `crop`, `min_stars`), `earn`, `discover` (opsional `biome`), `memory`, `sit`, dan `paid_total`. Setiap misi dapat memiliki `requires` (prasyarat misi), `min_act` (syarat babak), `reward` (`gold`, `items`, `rings`), dan `lesson` (pelajaran bertani/keuangan).

*(Lihat [AUDIT.md](./AUDIT.md#h-02--misi-akhir-q_free-bebas-utang-selesai-sebelum-utang-benar-benar-lunas) terkait `q_free` dan [AUDIT.md](./AUDIT.md#4-temuan-low-severity--polish) terkait `q_lantern`.)*

---

## 6. Dunia Chunk Prosedural & Cuaca (`world/chunks.py`, `world/atmosphere.py`)

### Legenda Tile Tanah (`GROUND_LEGEND`)

| Simbol | Jenis | Walkable | Keterangan |
|---|---|---|---|
| `g` | `grass` | Ya | Rumput |
| `d` | `path` | Ya | Jalan tanah (menghubungkan antar chunk di baris/kolom `7`) |
| `s` | `sand` | Ya | Pasir tepi kolam |
| `w` | `water` | Tidak | Air (khusus objek kategori `water` & bebek) |
| `f` | `farmland` | Ya | Lahan kebun (dapat dicangkul) |
| `b` | `planks` | Ya | Jembatan papan & dermaga |
| `c` | `stone` | Ya | Alun-alun batu |
| `p` | `paddy` | Tidak | Sawah berair (berjalan di pematang rumputnya) |

### Generasi Chunk 16×16
- **Anchor**: peta Desa Sekar (`46×38`) ditempatkan di chunk `(0..2, 0..2)` (`ANCHOR_BLOCK = (0, 0, 2, 2)`), selalu `revealed`.
- **Determinisme**: `mix_seed(seed, cx, cy, salt)` memastikan chunk dengan koordinat positif maupun negatif selalu identik untuk seed yang sama.
- **Pembukaan kabut (`REVEAL_RADIUS = 9`)**: chunk tersembunyi mulai naik dari bawah saat pemain mendekat, selama `ring_of(cx, cy) <= rings_open`. Cincin (`rings_open`) dimulai dari `1` dan dibuka oleh misi (`q_first_pay → 2`, `q_half → 3`, `q_drought → 4`, `q_free → 5`).
- **Biome yang dipaksa (`FORCED_BIOMES`)**: `(3, 1)`, `(1, 3)`, `(-1, 1)` = `fields`; `(1, -1)` = `meadow`; `(3, 3)` = `pond`; `(-1, -1)` = `forest`; `(3, -1)`, `(0, -1)` = `rocky`; `(-2, 1)` = `falls`.
- **Distribusi biome acak**: `meadow` (28%), `forest` (24%), `fields` (12%), `pond` (10%), `falls` (8%), `rocky` (18%).
- **Batas per chunk (`CHUNK_CAPS`)**: `tree: 34`, `bush: 8`, `rock: 18`, `flower: 24`, `tuft: 46`, `decor: 14`, `reed: 12`, `water: 6`.
- **Ketinggian & tangga (`level` 0–2)**: `plateau()` membangun bukit dengan dinding tebing di dua sisi depan dan tangga selebar 2 petak. `ChunkWorld.passable(a, b)` hanya mengizinkan perpindahan beda 1 level tepat melalui petak tangga (`ramps`) yang menghadap ke petak rendah tujuan.

### Cuaca Deterministik (`weather_for`)
Dihitung dari `(seed, day, season, act)` sehingga tidak perlu disimpan:
- `Semi`: hujan 28%, angin 10%, kabut 14%, sisanya cerah.
- `Panas`: hujan 12%, angin 16%, kabut 4%, sisanya cerah.
- `Gugur`: hujan 24%, angin 26%, kabut 14%, sisanya cerah.
- `Dingin`: salju 30%, angin 10%, kabut 18%, sisanya cerah.
- Babak 3 (`KEMARAU`) dan Babak 5 (`EPILOG`) selalu `clear`. *(Lihat [AUDIT.md](./AUDIT.md#h-01--cuaca-kabut-prolog-act--0-tidak-pernah-terpicu) mengenai bug Hari 1 Prolog.)*

---

## 7. Entitas: Pemain, NPC & Hewan (`entities/`, `world/pathfind.py`)

### `Player` (`entities/player.py`)
- Gerakan layar 8 arah dinormalisasi lalu dikonversi ke delta grid via `world_to_grid`.
- Kolisi *sliding* per sumbu dengan 4 sudut bounding box (`RADIUS = 0.22` tile) + pengecekan `tilemap.passable()`.
- Animasi ayun alat selama `ACTION_TIME = 0.36` detik (ikon alat digambar di belakang tubuh saat menghadap `up`).

### `NPC` (`entities/npc.py`) & Pathfinding (`world/pathfind.py`)
8 warga dengan jadwal harian `[minute, x, y, facing]` (kecuali Pak Darto yang menetap di lapak):

| ID | Nama | Peran | Fitur Khusus |
|---|---|---|---|
| `wira` | Kakek Wira | Tetangga & mentor | 4 jadwal harian (rumah → kebun → alun-alun → rumah) |
| `mira` | Mira | Pemancing / pengamat desa | 4 jadwal harian (dermaga ↔ alun-alun ↔ rumah Bu Lastri) |
| `darto` | Pak Darto | Pemilik lapak benih & pembeli | Tetap di lapak `(26, 17)` |
| `lastri` | Bu Lastri | Pemilik dapur umum | 5 jadwal harian (rumah → sumur → rumah → alun-alun → rumah) |
| `rentenir` | Pak Rentenir | Penagih utang warisan | 3 jadwal harian di alun-alun |
| `sari` | Bu Sari | Petani sawah | 4 jadwal harian di area sawah & gubuk |
| `joko` | Pak Joko | Nelayan tua | 3 jadwal harian di kolam & alun-alun |
| `bayu` | Bayu | Anak desa | 4 jadwal harian, `wander = 3`, `speed = 1.9` |

NPC berjalan menggunakan **BFS 4-arah** (`find_path`, `margin=14`, `max_nodes=6000`) dan berhenti otomatis ketika pemain berada dalam `PERSONAL_SPACE = 1.5` tile.

### `Critter` (`entities/critter.py`)

| Kind | Perilaku | Interaksi `E` |
|---|---|---|
| `chicken` | Mematuk & berjalan; lari saat pemain berlari (`running`). Varian `loose=True` (beat `b_chickens`) selalu menjauh. | `Tangkap` (hanya `loose`) |
| `butterfly` | Mengikuti kurva Lissajous di atas bunga; bersembunyi saat `night > 0.3` atau hujan. | — |
| `bird` | Mematuk & melompat; terbang dalam lintasan parabola dengan bayangan tetap di tanah saat didekati; sembunyi saat `night > 0.55`. | — |
| `duck` | Berenang hanya di petak `water` dengan gerakan mengapung; diam saat `night > 0.6`. | — |
| `goat` | Merumput di dalam kandang; diam saat `night > 0.6`. | — |
| `cat` (*Jahe*) | Duduk & berjalan santai. | `Elus` (melompat senang) |
| `dog` (*Si Belang*) | Berkeliling & mengendus. | `Elus` (mengikuti pemain selama 90s hingga jarak > 12 tile) |
