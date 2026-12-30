# Laporan Audit Menyeluruh — TANDUR

Laporan ini merangkum hasil audit statis, penelusuran logika, audit aset/skrip, dan eksekusi suite pengujian pada repositori **TANDUR - Where the Seasons Begin**.

---

## 1. Ringkasan Eksekutif & Cakupan Audit

Cakupan pemeriksaan:
- **Entrypoint & konfigurasi**: [`main.py`](../main.py), [`config.py`](../config.py), [`requirements.txt`](../requirements.txt), [`requirements-dev.txt`](../requirements-dev.txt).
- **8 package inti**: `core/`, `engine/`, `entities/`, `minigames/`, `scenes/`, `ui/`, `vn/`, `world/`.
- **Tooling**: `tools/gen_assets.py`, `tools/gen_map.py`, `tools/snap.py`, `tools/cairo_assets.py`, dan `tools/art/*.py`.
- **Aset & data**: `assets/data/*.json` (6 file), `assets/vn/characters.json`, `assets/vn/scripts/*.vn` (39 file), `assets/maps/farm.json`, `assets/sprites/` (423 PNG + `meta.json`), `assets/sprites_cairo/` (250 PNG + `meta.json`).
- **Pengujian**: 6 file tes (`tests/test_*.py`, total 67 tes).

### Ringkasan Temuan per Severitas

| Severitas | Jumlah | Fokus Utama |
|---|---|---|
| **High** | 3 | Bug logika cuaca Prolog, kondisi selesai misi akhir `q_free`, kebocoran GPU `StaticMesh` |
| **Medium** | 7 | Exploit hasil minigame, soft-wait `TomatoPick`, validasi save file, bug layout objektif ganda, picking elevasi bukit, harga hardcoded VN, ketidaklengkapan mode `--sprites cairo` |
| **Low** | 11 | Polish UX input/UI, ukuran font terkuantisasi, state `_at_fired`, presisi `q_lantern`, skrip `snap.py`, fallback critter |
| **Info (Dead Code & Drift)** | 7 grup | 3 modul rendering usang, binding/parameter tak terpakai, duplikasi konstanta, sprite tak terpakai, drift `README.md` |

---

## 2. Temuan High Severity

### H-01 — Cuaca kabut Prolog (`act == 0`) tidak pernah terpicu `[FIXED]`
- **Lokasi**: [`world/atmosphere.py#L19-L22`](../world/atmosphere.py#L19-L22), [`core/story.py#L93`](../core/story.py#L93)
- **Akar masalah**: Di `weather_for()`, pemeriksaan `if day <= 1 or act == 5: return "clear"` dievaluasi **sebelum** `if act == 0: return "fog"`.
- **Dampak**: Pada Hari 1 (Prolog), cuaca selalu `"clear"`. Pada Hari 2, `Story.advance()` langsung memajukan `PROLOG` ke `BERTAHAN` karena syarat `day >= 2`. Akibatnya cabang `act == 0 -> "fog"` tidak pernah aktif dalam permainan nyata, bertentangan dengan [`README.md`](../README.md) yang menyatakan Prolog Hari 1 berkabut.
- **Rekomendasi**: Pindahkan pengecekan `if act == 0: return "fog"` di atas `if day <= 1 or act == 5`, lalu perbarui ekspektasi `test_weather_is_deterministic_and_follows_the_story` di [`tests/test_story_world.py`](../tests/test_story_world.py#L60-L68) bila perlu.

### H-02 — Misi akhir `q_free` ("Bebas Utang") selesai sebelum utang benar-benar lunas `[FIXED]`
- **Lokasi**: [`assets/data/quests.json#L36`](../assets/data/quests.json#L36), [`core/quests.py#L94`](../core/quests.py#L94), [`core/debt.py#L72-L76`](../core/debt.py#L72-L76)
- **Akar masalah**: `q_free` menggunakan objektif `{"type": "paid_total", "n": 6000}` yang membaca `debt_paid`.
- **Dampak**: Setelah musim tenggang pertama, utang 6.000 keping berbunga 5%–9% per musim. Pemain hampir pasti mencapai total pembayaran ≥ 6.000 keping **sebelum** sisa utang mencapai 0 (`debt_free == True`). Misi `"Bebas Utang"` otomatis selesai dan membuka `rings: 5` padahal pemain masih memiliki sisa utang.
- **Rekomendasi**: Tambahkan tipe objektif baru (mis. `debt_free` atau evaluasi flag `debt_free`) di `QuestLog.progress()` / `QuestLog._matches()`, dan gunakan tipe tersebut pada `q_free`.

### H-03 — Kebocoran GPU buffer (`StaticMesh` VAO/VBO) saat keluar dari `PlayScene` `[FIXED]`
- **Lokasi**: [`scenes/play.py#L424-L426`](../scenes/play.py#L424-L426), [`world/world_renderer.py#L100-L102`](../world/world_renderer.py#L100-L102), [`engine/batch.py#L47-L49`](../engine/batch.py#L47-L49)
- **Akar masalah**: `PlayScene.on_exit()` hanya melepas handler `EventBus`, tanpa memanggil `ch.mesh.destroy()` untuk setiap chunk yang sudah di-bake di `self.map.chunks`.
- **Dampak**: Setiap siklus "Simpan & ke judul" lalu memulai/melanjutkan game kembali akan membocorkan seluruh VAO dan VBO OpenGL milik sesi sebelumnya.
- **Rekomendasi**: Di `PlayScene.on_exit()`, lakukan iterasi pada `self.map.chunks.values()` dan panggil `ch.mesh.destroy()` lalu set `ch.mesh = None` jika ada.

---

## 3. Temuan Medium Severity

### M-01 — Exploit & inkonsistensi tombol `Esc` pada fase hasil minigame panen `[FIXED]`
- **Lokasi**: [`scenes/minigame.py#L48-L50`](../scenes/minigame.py#L48-L50), [`scenes/minigame.py#L62-L66`](../scenes/minigame.py#L62-L66)
- **Akar masalah**: Saat minigame selesai (`gl.done`), fakta Catatan Tani langsung dibuka via `self.play.journal.unlock(gl.result.facts)` sebelum pemain menekan lanjut. Namun `if inp.pressed("cancel"): self._close(False)` tetap aktif di fase `"result"`.
- **Dampak**: Jika pemain mendapat 1 bintang di layar hasil lalu menekan `Esc`, panen dibatalkan sehingga tanaman tetap matang di ladang untuk dicoba ulang, sementara fakta Catatan Tani tetap terbuka.
- **Rekomendasi**: Pada fase `"result"`, ubah perilaku `Esc` menjadi `self._close(True)` (atau abaikan pembatalan setelah hasil keluar).

### M-02 — Soft-wait pada minigame `TomatoPick` saat tomat kuning dipetik terlalu dini `[FIXED]`
- **Lokasi**: [`minigames/logic.py#L197-L220`](../minigames/logic.py#L197-L220)
- **Akar masalah**: `self.targets` selalu menghitung seluruh tomat `red` dan `yellow`. Ketika pemain memetik tomat `yellow` sebelum `self.t >= self.ripe_at[i]`, tomat ditandai `picked[i] = True` dan `wrong += 1`, tetapi `targets` tidak berubah.
- **Dampak**: `self.good` tidak mungkin lagi mencapai `self.targets`. Pemain terpaksa menunggu hingga `time_limit` (18–22 detik) habis walaupun semua tomat merah/kuning sudah habis dipetik.
- **Rekomendasi**: Di `pick()`/`update()`, akhiri minigame segera apabila tidak ada lagi tomat non-hijau yang belum dipetik: `all(self.picked[i] for i, k in enumerate(self.kinds) if k != "green")`.

### M-03 — Validasi save file dangkal & celah `bool` sebagai `int` `[FIXED]`
- **Lokasi**: [`core/save.py#L42-L50`](../core/save.py#L42-L50), [`core/game.py#L86-L93`](../core/game.py#L86-L93), [`scenes/play.py#L109-L118`](../scenes/play.py#L109-L118)
- **Akar masalah**: `SaveManager._read()` hanya memeriksa keberadaan key top-level (`REQUIRED`) dan `isinstance(data["version"], int)`. Di Python, `bool` adalah subclass `int`, sehingga nilai `True`/`False` lolos. Isi `state`, `clock`, `farm`, `world`, dan `player` tidak divalidasi.
- **Dampak**: File save yang korup sebagian (mis. `clock` bukan dict, `farm` berisi tuple kurang dari 6 elemen, `player` bukan pasangan angka) dapat menyebabkan `KeyError`/`TypeError`/`ValueError` saat memuat alih-alih jatuh kembali ke file cadangan `.bak`.
- **Rekomendasi**: Tolak `isinstance(data["version"], bool)` dan validasi tipe/skema inti setiap section di `SaveManager._read()`.

### M-04 — Bug layout objektif ganda bertumpuk di `QuestScene._draw_quests` `[FIXED]`
- **Lokasi**: [`scenes/quests.py#L125`](../scenes/quests.py#L125)
- **Akar masalah**: Ekspresi `by = cy + 88 + j * 0` mengalikan indeks objektif `j` dengan `0`.
- **Dampak**: Laten. Saat ini seluruh 18 misi di [`quests.json`](../assets/data/quests.json) hanya memiliki 1 objektif, sehingga belum terlihat. Jika kelak ditambahkan misi dengan 2 objektif, bar progres dan teks kedua akan menumpuk tepat di atas yang pertama.
- **Rekomendasi**: Beri offset vertikal per objektif (mis. `j * 22`) dan sesuaikan `CARD_H` bila misi memiliki lebih dari 1 objektif.

### M-05 — Mouse tile picking mengabaikan elevasi ketinggian bukit `[FIXED]`
- **Lokasi**: [`scenes/play.py#L553-L561`](../scenes/play.py#L553-L561)
- **Akar masalah**: `_mouse_to_tile()` mengonversi koordinat layar ke grid datar `(gx, gy)` tanpa memperhitungkan elevasi `height_at * LEVEL_PX` (16 atau 32 art piksel).
- **Dampak**: Saat kursor berada di atas Bukit Batu atau teras Air Terjun Lentera (level 1–2), petak yang ter-highlight meleset ke petak datar di belakangnya.
- **Rekomendasi**: Uji kandidat petak dari level tertinggi (`MAX_LEVEL` turun ke `0`) dengan menggeser `wy + level * LEVEL_PX`, lalu kembalikan petak pertama yang benar-benar memiliki `height_at == level`.

### M-06 — Harga benih ditulis hardcoded di skrip `darto_talk.vn` `[FIXED]`
- **Lokasi**: [`assets/vn/scripts/darto_talk.vn#L15-L40`](../assets/vn/scripts/darto_talk.vn#L15-L40) vs [`assets/data/items.json`](../assets/data/items.json)
- **Akar masalah**: Harga beli benih (`10`, `14`, `22`) ditulis hardcoded di label menu dan `set gold -= ...`, terpisah dari field `buy` di `items.json`.
- **Dampak**: Saat ini nilainya sinkron, namun perubahan harga di `items.json` tidak akan berpengaruh pada transaksi di lapak Pak Darto.
- **Rekomendasi**: Tambahkan event `buy_item <item_id> <qty>` yang membaca harga langsung dari `ItemDB`.

### M-07 — Mode `--sprites cairo` tidak lengkap (kurang 173 dari 423 sprite) `[BY DESIGN / DOCUMENTED]`
- **Lokasi**: [`tools/cairo_assets.py`](../tools/cairo_assets.py), `assets/sprites_cairo/`, [`core/game.py#L42-L46`](../core/game.py#L42-L46), [`main.py#L9-L11`](../main.py#L9-L11)
- **Akar masalah**: `assets/sprites_cairo/` hanya memiliki **250 PNG** dibanding **423 PNG** di `assets/sprites/` (selisih **173 sprite**, tidak ada sprite eksklusif di `sprites_cairo`).
- **Dampak** saat menjalankan `python main.py --sprites cairo`:
  - **64 sprite objek** hilang (`tree_pine`, `tree_birch`, `bush_berry`, `rock_big`, `stump`, `fence_*`, `well`, `sign`, `noticeboard`, `scarecrow`, `barrel`, `house_blue`, `house_green`, `windmill_0..3`, `stall`, `bench`, `menhir`, `tree_giant`, `lantern_off`, `tree_palm`, `tree_banana`, `bamboo`, `tree_fruit`, `tree_sakura`, `tree_maple`, `tree_willow`, `tree_dead`, `log`, `rock_moss`, `mushroom`, `fern`, `reeds`, `pumpkin`, `lilypad_*`, `boat`, `haystack`, `hay_bale`, `crates`, `cart`, `woodpile`, `lamp_post*`, `flowerbed`, `clothesline`, `beehive`, `signpost`, `tent`, `campfire_*`, `flag_*`, `ruin`, `shrine*`, `coop`, `barn`, `hut`) → dirender sebagai kotak magenta placeholder.
  - **32 portrait VN** hilang (mis. `portrait_bayu_*`, `portrait_darto_*`, `portrait_joko_*`, `portrait_lastri_*`, `portrait_mira_*`, dst.) → karakter tidak tampil di panggung dialog karena `portrait_sprite()` mengembalikan `None`.
  - **10 sprite UI** hilang (`ui_dial`, `ui_dial_front`, `ui_keycap`, `ui_marker`, `ui_moon`, `ui_next`, `ui_star`, `ui_star_off`, `ui_sun`, `ui_tail`).
  - **Seluruh sprite hewan, awan, serta `bg_festival` dan `bg_sepia`** hilang.
- **Rekomendasi**: Dokumentasikan `--sprites cairo` secara eksplisit sebagai mode demo edukasi parsial, atau lengkapi sprite yang hilang bila mode ini ditujukan untuk dimainkan penuh.

---

## 4. Temuan Low Severity & Polish

| ID | Lokasi | Masalah | Dampak & Rekomendasi |
|---|---|---|---|
| **L-01** `[FIXED]` | [`engine/input.py#L56-L58`](../engine/input.py#L56-L58) | `_on_focus()` membersihkan `_held`, tetapi tidak mereset `_mouse_held`. | Status tahan klik mouse dapat nyangkut setelah Alt-Tab. Tambahkan `self._mouse_held = False`. |
| **L-02** `[FIXED]` | [`scenes/journal.py#L42-L50`](../scenes/journal.py#L42-L50) | Tombol `C` (`journal`) tidak menutup `JournalScene`; tidak ada scrolling untuk >7 entri; `len(self.facts) == 0` memicu `ZeroDivisionError`. | Tambahkan cek `inp.pressed("journal")`, jaga `if n == 0:`, dan tambahkan scroll jika daftar bertambah. |
| **L-03** `[FIXED]` | [`scenes/pause.py#L41`](../scenes/pause.py#L41), [`scenes/pause.py#L79-L80`](../scenes/pause.py#L79-L80), [`scenes/pause.py#L129`](../scenes/pause.py#L129) | `PauseScene` tertutup oleh tombol `inventory`; `PauseScene.play` di-inject lewat atribut eksternal; posisi `close_btn` di `InventoryScene` berbeda antara `update()` (`h/2 + 150`) dan `draw()` (`py + ph - 100`); inventori tidak menampilkan rincian bintang (1★/2★/3★). | Satukan posisi tombol ke helper `_origin()`, terima `play` di `__init__`, hapus cek `inventory` di `PauseScene`, dan tampilkan breakdown bintang di tooltip tas. |
| **L-04** `[FIXED]` | [`scenes/quests.py#L99`](../scenes/quests.py#L99) | Teks fallback pelajaran ("Selesaikan misi untuk membuka pelajaran bertani dan keuangan.") digambar tanpa `font.wrap()`. | Teks dapat keluar dari kotak panel selebar 422 px. Bungkus dengan `font.wrap()`. |
| **L-05** `[FIXED]` | [`ui/hud.py#L161-L162`](../ui/hud.py#L161-L162) | Popup delta koin (`+300`) diletakkan di sebelah kanan angka koin. | Saat jumlah koin ≥ 4 digit, popup delta berpotensi terpotong tepi kanan layar. Geser popup ke kiri atau di atas angka koin. |
| **L-06** `[FIXED]` | [`ui/theme.py`](../ui/theme.py), [`engine/font.py#L72-L73`](../engine/font.py#L72-L73) | Beberapa scene memakai ukuran `theme.SMALL + 4` (20) atau `theme.SMALL + 2` (18), sementara atlas font hanya di-bake pada `(16, 24, 32, 56)`. | `Font._size()` memilih ukuran terdekat, sehingga `20` diam-diam dirender sebagai `16` (dan jarak 20/24 jadi tidak konsisten). Gunakan 4 konstanta skala `theme` secara ketat. |
| **L-07** `[FIXED]` | [`scenes/sit.py#L34-L43`](../scenes/sit.py#L34-L43) | `SitScene.update()` mempercepat jam 8× tetapi tidak memperbarui NPC dan critter. | Warga dan hewan tampak membeku saat pemain menonton matahari terbenam. Panggil update NPC/critter bila diinginkan. |
| **L-08** `[FIXED]` | [`scenes/play.py#L217-L222`](../scenes/play.py#L217-L222) | `self._at_fired` hanya disimpan di memori instance `PlayScene`, bukan di `GameState`. | Jika pemain save/reload tepat di tengah beat `at` (mis. `b_meeting`) sebelum flag `meeting_done` ter-set, cutscene bisa terpicu ulang (aman tapi tidak ideal). |
| **L-09** `[FIXED]` | [`assets/data/quests.json#L32`](../assets/data/quests.json#L32) | Misi `q_lantern` memakai objektif generik `{"type": "memory", "n": 1}` pada `min_act: 4`. | Jika pemain belum menemukan `tree_giant` lalu memeriksanya di Babak 4, `q_lantern` selesai tanpa benar-benar memeriksa lentera air terjun. |
| **L-10** `[FIXED]` | [`tools/snap.py#L45`](../tools/snap.py#L45) | Memindahkan pemain ke `(8.0, 8.0)` dengan komentar berjalan ke Wira untuk `4_prompt.png`. | Posisi `(8.0, 8.0)` berada di depan `home_door` (`Tidur`), bukan Wira (jadwal pagi Wira berada di `(7, 19)`). |
| **L-11** `[FIXED]` | [`world/chunks.py#L183`](../world/chunks.py#L183) | Entitas `critter` biome `meadow` tidak menyertakan key `"kind"`. | Mengandalkan fallback default `"chicken"` di `critter.make()`. Tambahkan `"kind": "chicken"` secara eksplisit. |

---

## 5. Dead Code & Aset Tidak Terpakai

| Kategori | Item | Keterangan |
|---|---|---|
| **Modul usang** `[FIXED]` | `engine/mesh.py`, `engine/shapes.py`, `world/tile_renderer.py` | Dihapus. Tidak diimpor oleh kode runtime mana pun; memakai format vertex 5-float (`x, y, r, g, b`). |
| **Binding input tak terpakai** `[FIXED]` | `"debug": (glfw.KEY_F3,)` di [`engine/input.py`](../engine/input.py) | Dihapus karena tidak ada kode yang memeriksa `inp.pressed("debug")`. |
| **Parameter tak terpakai** `[FIXED]` | `gfx` di [`world/world_renderer.py`](../world/world_renderer.py), `only_color` di [`tools/art/common.py`](../tools/art/common.py), `_clock` di [`ui/tracker.py`](../ui/tracker.py) | Dihapus beserta pembaruan call site di `PlayScene`. |
| **Duplikasi konstanta** `[FIXED]` | `GROUND_KIND` di [`world/world_renderer.py`](../world/world_renderer.py) | Diganti dengan impor `GROUND_LEGEND` dari [`world/tilemap.py`](../world/tilemap.py). |
| **Import tak terpakai** `[FIXED]` | `from PIL import Image` di [`tests/test_core.py`](../tests/test_core.py) | Dihapus; tes `test_all_shipped_scripts_are_valid` kini lulus tanpa Pillow. |
| **Sprite tak terpakai** `[PARTIAL FIXED]` | `cat_idle` kini dipakai di `Pet.draw()`. `ui_marker_side` dan 18 sprite `sekar_*` di `assets/sprites/` tetap dipertahankan. | Sekar hanya tampil sebagai portrait di `act_5.vn` (tidak ada entitas NPC `sekar` di peta). |

---

## 6. Audit Drift Dokumentasi (`README.md`) `[FIXED]`

Beberapa perbedaan antara [`README.md`](../README.md) root dan kondisi kode saat ini:
1. **`pycairo` tidak disebutkan**: `README.md` tidak mencatat `pycairo==1.29.2`, padahal [`tools/art/common.py`](../tools/art/common.py) kini sepenuhnya menggunakan PyCairo untuk membangkitkan `assets/sprites/`.
2. **Fitur `--sprites` tidak terdokumentasi**: `README.md` tidak menjelaskan flag CLI `--sprites default|cairo|none`, skrip [`tools/cairo_assets.py`](../tools/cairo_assets.py), maupun direktori `assets/sprites_cairo/`.
3. **Versi Python vs lock dependensi**: `README.md` menyarankan `py -3.11 -m venv .venv`, sementara [`requirements.txt`](../requirements.txt) mengunci `numpy==2.4.6` dan `Pillow==13.0.0`.
4. **Prolog berkabut**: Tabel babak di `README.md` menyebut Prolog Hari 1 berkabut, bertolak belakang dengan temuan **H-01**.

---

## 7. Audit Keamanan, Persistensi & Pengujian

### Keamanan & Integritas Data
- **Parser `.vn` aman**: [`vn/script.py`](../vn/script.py) tidak memakai `eval()`/`exec()`; menggunakan regex terstruktur + `shlex.split()`. Interpreter [`vn/runtime.py`](../vn/runtime.py) memiliki pengaman infinite loop `MAX_STEPS = 5000`.
- **Save atomik**: [`core/save.py`](../core/save.py) menulis ke `.tmp`, menyalin file lama ke `.bak`, lalu melakukan `os.replace()` atomik.
- **Audit karakter font**: Seluruh 39 skrip `.vn` dan 6 file JSON di `assets/data/` terverifikasi **bebas** dari karakter di luar charset font (`ASCII 32..126` + `éèàü`).
- **Validitas referensi skrip & aset**:
  - Tidak ada skrip `.vn` yatim (semua 39 skrip direferensikan oleh `farm.json`, `story.json`, `chunks.py`, `play.py`, atau konvensi `act_1..5`).
  - Seluruh `emit` di skrip `.vn` (`give_item`, `sell_all`, `memory`, `open_quests`, `pay_debt`, `take_produce`, `sleep`) memiliki handler terdaftar di `PlayScene._handlers()`.
  - Seluruh 67 objek di `objects.json` dan semua portrait/background yang dirujuk skrip `.vn` lengkap di `assets/sprites/`.
  - `meta.json` sinkron 100% dengan PNG baik di `assets/sprites/` maupun `assets/sprites_cairo/`.

### Hasil Eksekusi Pengujian

| Tahap | Environment | Hasil | Penyebab Gagal |
|---|---|---|---|
| Awal audit | Python 3.13 global (tanpa `pycairo`) | **66 passed, 1 failed** (1.03s) | `test_nine_borders_match_art_generator` (`ModuleNotFoundError: No module named 'cairo'`) |
| Awal audit | Python 3.15 global (tanpa `PIL` & `pycairo`) | **65 passed, 2 failed** (1.23s) | `test_all_shipped_scripts_are_valid` (unused import `PIL`) + `test_nine_borders_match_art_generator` (`ModuleNotFoundError: No module named 'cairo'`) |
| Pasca-perbaikan | Python 3.13 global (tanpa `pycairo`) | **69 passed, 1 failed** (1.00s) | `test_nine_borders_match_art_generator` (`ModuleNotFoundError: No module named 'cairo'`) |
| Pasca-perbaikan | Python 3.15 global (tanpa `PIL` & `pycairo`) | **69 passed, 1 failed** (0.95s) | `test_nine_borders_match_art_generator` (`ModuleNotFoundError: No module named 'cairo'`) |
| Pasca-perbaikan | Godot 4.6.3 headless (`godot/tests/run_tests.gd`) | **5886 lulus, 0 gagal** | — |

### Kesenjangan Cakupan Tes
- Belum ada tes integrasi untuk `PlayScene` (handler `EventBus`, lifecycle save/load end-to-end, pembersihan GPU mesh).
- Belum ada tes logika/navigasi UI untuk `TitleScene`, `PauseScene`, `InventoryScene`, `QuestScene`, dan `JournalScene`.
- Belum ada tes validasi struktur dalam save file korup sebagian (mis. `clock`/`farm`/`player` salah tipe).
- Belum ada tes otomatis yang mencegah `TomatoPick` soft-wait saat tomat kuning dipetik dini.

---

## 8. Roadmap Prioritas Perbaikan

| Prioritas | ID | Status | Tindakan |
|---|---|---|---|
| **P0** | H-01, H-02, H-03 | `[FIXED]` | Perbaiki urutan cek cuaca Prolog, ganti kondisi selesai `q_free` ke `debt_free`, hancurkan `StaticMesh` chunk di `PlayScene.on_exit()` |
| **P1** | M-01, M-02, M-03, M-05 | `[FIXED]` | Perbaiki `Esc` di hasil minigame, akhiri `TomatoPick` saat semua tomat non-hijau dipetik, perketat validasi `SaveManager._read()`, dukung elevasi pada `_mouse_to_tile()` |
| **P2** | M-04, M-06, L-01..L-11 | `[FIXED]` | Perbaiki offset `j * 0` di `QuestScene`, event `buy_item` dari `ItemDB`, bersihkan dead code (`mesh.py`, `shapes.py`, `tile_renderer.py`, unused import `PIL`) dan polish UI |
| **P2** | M-07 | `[BY DESIGN / DOCUMENTED]` | Dokumentasikan `--sprites cairo` sebagai subset demo edukasi parsial (250 dari 423 sprite) di `README.md` |
