# Sistem Visual Novel & Skema Data — TANDUR

Dokumen ini mendokumentasikan spesifikasi bahasa skrip `.vn`, runtime & presenter visual novel, indeks seluruh 39 skrip `.vn`, serta skema JSON di `assets/data/`, `assets/vn/`, dan `assets/maps/`.

---

## 1. Spesifikasi Bahasa Skrip `.vn` (`vn/script.py`)

Skrip `.vn` adalah teks UTF-8 berbasis baris. Baris kosong dan baris diawali `#` diabaikan. Parser hanya menghasilkan struktur data (`Script`, `Node`) tanpa menyentuh OpenGL maupun `eval()`.

### Daftar Keyword & Sintaks

| Sintaks | Fungsi |
|---|---|
| `label <nama>` | Mendefinisikan titik lompatan (tidak boleh duplikat; divalidasi saat parse) |
| `bg <nama \| none>` | Menampilkan latar `bg_<nama>` (`dawn`, `festival`, `sepia`); `none` menghapusnya |
| `show <char> [at=slot] [expr=ekspresi]` | Menampilkan potret karakter di slot `left`, `center` (default), atau `right` |
| `hide <char>` | Menyembunyikan karakter (fade out) |
| `<speaker>[(expr)]: <teks>` | Dialog. Jika speaker kosong (`: teks`) atau `narrator:`, tampil sebagai narasi. Mendukung `\n` dan interpolasi `{var}` |
| `set <var> (= \| += \| -=) <nilai>` | Mengubah variabel di `GameState` (`true`/`false`, `int`, `float`, string berpetik, atau token) |
| `if <kondisi> goto <label>` | Melompat jika kondisi bernilai benar |
| `goto <label>` | Lompat tanpa syarat |
| `menu` diikuti `* <teks> -> <label> [if <kondisi>]` | Menampilkan pilihan dialog yang opsionalnya disaring oleh kondisi |
| `emit <event> [arg...]` | Mengirim event ke `EventBus` (argumen di-parse via `shlex.split` + `parse_value`) |
| `wait <detik>` | Menunggu sejumlah detik (float) sebelum melanjutkan |
| `run <skrip> [label]` | Berpindah ke skrip lain (tanpa kembali) |
| `end` | Mengakhiri skrip (`mode = "done"`) |

### Evaluasi Kondisi (`parse_condition`, `evaluate`)
- Operator logika: `and` (prioritas lebih tinggi) dan `or`.
- Klausa: `[not] <var>` (truthiness) atau `[not] <var> (== | != | >= | <= | > | <) <nilai>`.
- Jika terjadi `TypeError` saat perbandingan (mis. `False < 10`), klausa mengembalikan `False` sebelum negasi `not`.

---

## 2. Runtime & Presenter VN (`vn/runtime.py`, `vn/scene.py`, `vn/library.py`)

- **`VNLibrary`**: mem-cache skrip `.vn` yang sudah di-parse dan memuat registry karakter dari [`assets/vn/characters.json`](../assets/vn/characters.json). `CharacterDef.portrait_sprite()` otomatis jatuh kembali ke `<portrait>_neutral` bila ekspresi tidak tersedia.
- **`VNRuntime`**: state machine murni dengan mode `idle | say | choice | wait | done`, pengaman loop `MAX_STEPS = 5000`, `line_id` inkremental (untuk reset typewriter), dan list `history` (`(speaker, text)` siap dipakai backlog).
- **`VNScene`**: overlay transparan dengan:
  - Fade in/out `0.25s`, latar skala *cover*, dan dimming dunia saat tanpa `bg`.
  - Potret karakter skala `4×`, animasi *breathing* sinus + *hop* saat sedang mengetik, karakter tak bicara diredupkan (`tone = 0.55`, turun `10 px`).
  - Typewriter `48 CPS` dengan jeda tanda baca (`.!?` → `0.24s`, `,;:` → `0.11s`).
  - Fast-skip saat menahan `Ctrl` (`8×` kecepatan ketik dan auto-advance tiap `0.07s`).
  - Pilihan dialog dengan `Spring` lift dan dukungan keyboard (`W`/`S` + `Enter`) maupun mouse.

### Variabel `GameState` yang Dibaca/Ditulis oleh Skrip `.vn`

- **Disuntikkan oleh `PlayScene._sync_debt_vars()` / `_start_visit()`**:
  `t_debt`, `t_min`, `t_left`, `t_rate`, `t_days`, `t_gold`, `t_interest`, `t_fee`, `t_short`, `t_drought`, `chapter` (alias `rings_open`), `col_missed`, `col_grace`.
- **Diisi oleh event handler**:
  `last_sale` (`sell_all`), `pay_ok`, `pay_amount` (`pay_debt`), `gave_ok` (`take_produce`), `debt_free` (`Debt.pay`).
- **Flag cerita yang ditulis skrip `.vn`**:
  `intro_done`, `meeting_done`, `kitchen_done`, `festival_done`, `shared_water`, `wira_gift`, `read_sign`, `scarecrow_greeted`, `mem_well`, `mem_scarecrow`, `mem_windmill`, `mem_tree`, `mem_lantern`, serta `*_met` (`wira_met`, `mira_met`, `darto_met`, `lastri_met`, `rentenir_met`, `sari_met`, `joko_met`, `bayu_met`).

---

## 3. Indeks 39 Skrip Visual Novel (`assets/vn/scripts/`)

### Pembuka & Babak (6 skrip)
| Skrip | Ringkasan |
|---|---|
| `intro` | Cutscene pembuka satu kali; mengatur `intro_done = true` |
| `act_1` | Babak 1: *Bertahan* (setelah mencangkul / Hari 2) |
| `act_2` | Babak 2: *Akar* (cicilan pertama dibayar; lembah terbuka) |
| `act_3` | Babak 3: *Kemarau* (awal musim krisis kering) |
| `act_4` | Babak 4: *Lentera* (hujan kembali; lentera Sekar menyala) |
| `act_5` | Epilog: *Festival Panen* (`bg festival`, 4 cabang ending + penutup `festival_done`) |

### Beat Cerita Utama (12 skrip)
| Skrip | Ringkasan |
|---|---|
| `s_wira_meet` | Pertemuan pertama dengan Kakek Wira; memberi 5 `turnip_seed` |
| `s_darto_meet` | Pak Darto memberikan benih awal (3 `turnip_seed`) |
| `s_chickens` | Hari peristiwa: 3 ayam Kakek Wira lepas |
| `s_chickens_done` | Outro setelah ketiga ayam tertangkap |
| `s_rentenir_meet` | Pak Rentenir menjelaskan aturan utang & bunga |
| `s_mira_page` | Mira menemukan sobekan buku catatan Sekar |
| `s_dream` | Hari peristiwa: mimpi tentang sumur |
| `s_wira_truth` | Pengakuan dan penyesalan Kakek Wira |
| `s_hill` | Cutscene setelah duduk di bangku puncak Bukit Batu |
| `s_meeting` | Rapat desa kemarau: pilihan permanen `shared_water` (berbagi sumur vs simpan) |
| `s_kitchen` | Dapur umum Bu Lastri; memanggil `emit take_produce 5` |
| `s_truth` | Terungkapnya alasan sebenarnya di balik Pak Rentenir |

### Dialog Warga (8 skrip)
`wira_talk`, `mira_talk`, `darto_talk` (toko benih & `sell_all`), `lastri_talk`, `rentenir_talk` (menu pembayaran utang `min`/`big`/`max`), `sari_talk`, `joko_talk`, `bayu_talk`.

### Landmark, Kenangan & Papan (11 skrip)
- **5 Kenangan Sekar (`emit memory <nama>`, latar `bg sepia`)**: `well`, `windmill`, `scarecrow`, `tree_giant`, `lentera`.
- **Landmark & objek lain**: `spring`, `stones`, `beehive`, `sign_farm`, `signpost`, `noticeboard` (`emit open_quests`).

### Sistem (2 skrip)
- `sleep` — konfirmasi tidur di pintu rumah (`emit sleep`).
- `penagih` — kunjungan awal musim Pak Rentenir (masa tenggang, tepat waktu, atau menunggak dengan opsi bayar langsung).

---

## 4. Skema File Data JSON

| File | Bentuk Root | Field Utama | Jumlah |
|---|---|---|---|
| [`assets/data/crops.json`](../assets/data/crops.json) | `dict[crop_id, obj]` | `name`, `seed`, `produce`, `stage_days` (list int), `regrow_days` (int\|null) | 3 |
| [`assets/data/items.json`](../assets/data/items.json) | `dict[item_id, obj]` | `name`, `kind` (`seed`\|`produce`), `buy` (opsional), `sell` (opsional), `desc` | 6 |
| [`assets/data/objects.json`](../assets/data/objects.json) | `dict[obj_id, obj]` | `sprite`, `category`, `footprint` (`[w, h]`), `blocking` (bool), `frames`, `fps`, `sway`, `lit` | 67 |
| [`assets/data/quests.json`](../assets/data/quests.json) | `list[obj]` | `id`, `chapter`, `title`, `giver`, `desc`, `requires`, `min_act`, `objectives` (`type`, `n`, `kind`, `crop`, `biome`, `min_stars`, `label`), `reward` (`gold`, `items`, `rings`), `lesson` | 18 |
| [`assets/data/story.json`](../assets/data/story.json) | `list[obj]` | `id`, `act`, `text`, `target` (`npc`\|`tile`\|`script`\|`memory`), `talk`, `at` (`tile`, `r`, `script`), `done` (`talk`\|`quest`\|`flag`\|`var`+`min`\|`act`), `intro`, `outro`, `morning`, `spawn`, `reward` | 21 |
| [`assets/data/facts.json`](../assets/data/facts.json) | `dict[fact_id, obj]` | `title`, `crop` (str\|null), `text` | 7 |
| [`assets/vn/characters.json`](../assets/vn/characters.json) | `dict[char_id, obj]` | `name`, `color` (hex), `portrait` (prefix sprite), `expressions` (list) | 9 |
| [`assets/maps/farm.json`](../assets/maps/farm.json) | `obj` | `name`, `ground` (list string `46×38`), `spawn` (`[9, 9]`), `objects` (`type`, `x`, `y`), `entities` (`npc`, `interact`, `critter`) | 361 obj, 38 ent |

### Distribusi Entitas `farm.json`
- **8 `npc`**: `wira`, `mira`, `darto`, `lastri`, `rentenir`, `sari`, `joko`, `bayu`.
- **13 `interact`**: `home_door` (`sleep`), `sign_farm`, `noticeboard`, `well`, `scarecrow`, `windmill`, `spring`, `signpost`, `bench_square` (`@sit`), `bench_square2` (`@sit`), `bench_pond` (`@sit`), `campfire` (`@sit`), `beehive`.
- **17 spawner `critter`**: ayam, kambing, bebek, kucing, anjing, burung, dan kupu-kupu.
