# Arsitektur Sistem — TANDUR

Dokumen ini menjelaskan struktur modul, alur eksekusi utama, pengelolaan scene, state bersama, event bus, konfigurasi, dan mekanisme persistensi save/load.

---

## 1. Gambaran Lapisan Arsitektur

TANDUR memisahkan **logika murni** (dapat diuji dengan `pytest` tanpa jendela OpenGL) dari **lapisan presentasi** (GLFW, PyOpenGL, input, rendering UI/dunia).

```mermaid
flowchart TD
    Main["main.py (CLI --sprites)"] --> Game["core/game.py (Game Loop & Services)"]
    Config["config.py (Konstanta Global)"] --> Game
    Game --> SceneStack["core/scene.py (SceneStack)"]
    Game --> Renderer["engine/renderer.py (OpenGL 3.3 Core)"]
    Game --> AtlasFont["engine/atlas.py + engine/font.py"]
    Game --> Input["engine/input.py"]
    Game --> Services["core/state.py, events.py, clock.py, save.py, vn/library.py"]

    SceneStack --> Title["scenes/title.py"]
    SceneStack --> Play["scenes/play.py"]
    SceneStack --> Overlays["Overlay: pause, quests, journal, minigame, sit, vn/scene"]

    Play --> World["world/ (chunks, tilemap, farm, pathfind, atmosphere, world_renderer)"]
    Play --> Entities["entities/ (character, player, npc, critter)"]
    Play --> CoreRules["core/ (debt, quests, knowledge, items, story, storyline)"]
    Play --> UI["ui/ (theme, nine, hud, tracker, toast, widgets, anim)"]
    Overlays --> MinigameLogic["minigames/logic.py"]
    Overlays --> VNRuntime["vn/ (script, runtime)"]
```

### Peran Setiap Package & Modul Utama

| Path | Peran |
|---|---|
| [`main.py`](../main.py) | Entry point CLI; mem-parsing `--sprites` (`default`/`cairo`/`none`), membuat `Game`, mendorong `TitleScene`, menjalankan `game.run()`. |
| [`config.py`](../config.py) | Konstanta ukuran jendela, ukuran tile isometrik, kecepatan, biaya energi, durasi hari, batas objek peta (`OBJECT_LIMITS`), dan path `ASSETS`. |
| `core/` | Loop utama (`game.py`), `SceneStack` (`scene.py`), `GameState` (`state.py`), `EventBus` (`events.py`), waktu (`clock.py`), utang (`debt.py`), misi (`quests.py`), inventori (`items.py`), catatan tani (`knowledge.py`), babak cerita (`story.py`), rantai beat cerita (`storyline.py`), dan save/load atomik (`save.py`). |
| `engine/` | Wrapper OpenGL 3.3 Core: `renderer.py`, `shader.py`, `batch.py`, `atlas.py`, `font.py`, `camera.py`, `input.py`, `iso.py`, `particles.py`. (Tersisa modul usang `mesh.py` & `shapes.py` — lihat [AUDIT.md](./AUDIT.md#5-dead-code--aset-tidak-terpakai)). |
| `world/` | Data dunia chunk tanpa batas (`chunks.py`), validasi peta (`tilemap.py`), aturan bertani (`farm.py`), BFS pathfinding (`pathfind.py`), cuaca & atmosfer (`atmosphere.py`), dan renderer dunia (`world_renderer.py`). (Tersisa `tile_renderer.py` yang tidak dipakai). |
| `entities/` | Hierarki `Character` (`character.py`), `Player` (`player.py`), `NPC` + `Interactable` (`npc.py`), dan 7 jenis `Critter` (`critter.py`). |
| `minigames/` | Logika murni tiga minigame panen (`TurnipPull`, `CarrotRhythm`, `TomatoPick`) di `logic.py`. |
| `vn/` | Parser skrip `.vn` (`script.py`), cache pustaka karakter & skrip (`library.py`), interpreter murni (`runtime.py`), dan presenter overlay (`scene.py`). |
| `scenes/` | Layar dan overlay: `title.py`, `play.py`, `pause.py` (`PauseScene` & `InventoryScene`), `quests.py`, `journal.py`, `minigame.py`, `sit.py`. |
| `ui/` | Sistem desain `theme.py`, 9-slice `nine.py`, animasi `anim.py`, HUD `hud.py`, pelacak misi `tracker.py`, notifikasi `toast.py`, serta widget `widgets.py`. |
| `tools/` | Generator sprite PyCairo (`gen_assets.py`, `art/*.py`, `cairo_assets.py`), generator peta (`gen_map.py`), dan screenshot off-screen (`snap.py`). |
| `tests/` | 6 file pengujian unit & integrasi logika murni (`pytest`, tanpa jendela). |

---

## 2. Konfigurasi Global (`config.py`)

Seluruh konstanta inti berada di [`config.py`](../config.py):

| Konstanta | Nilai | Keterangan |
|---|---|---|
| `WINDOW_WIDTH`, `WINDOW_HEIGHT` | `1280`, `720` | Resolusi awal jendela GLFW |
| `TILE_WIDTH`, `TILE_HEIGHT` | `32`, `16` | Ukuran tile isometrik 2:1 dalam piksel art |
| `WORLD_VIEW_HEIGHT` | `360` | Target tinggi dunia (menentukan zoom integer `fb_h // 360`) |
| `UI_VIRTUAL_HEIGHT` | `720` | Ruang koordinat virtual UI (di-scale ke tinggi framebuffer) |
| `FIXED_DT` | `1.0 / 60.0` | Fixed timestep logika (60 Hz) |
| `PLAYER_WALK_SPEED` | `56.0` | Kecepatan jalan dalam piksel art/detik |
| `PLAYER_RUN_MULT` | `1.7` | Pengali kecepatan saat menahan `Shift` |
| `CAMERA_SMOOTHING` | `7.0` | Faktor *exponential smoothing* kamera |
| `INTERACT_RADIUS` | `1.9` | Jarak maksimal interaksi `E` (dalam petak) |
| `TOOL_REACH` | `2.8` | Jangkauan maksimal penggunaan alat (dalam petak) |
| `ENERGY_MAX` | `100` | Stamina penuh setiap pagi setelah tidur normal |
| `ENERGY_COST` | `hoe: 3, can: 2, seed: 1` | Biaya energi dasar per aksi bertani |
| `FAINT_ENERGY` | `60` | Energi saat bangun setelah pingsan tengah malam |
| `MASTERY_STREAK` | `3` | Jumlah panen bintang 3 beruntun untuk membuka panen otomatis |
| `DAY_REAL_SECONDS` | `240.0` | Durasi satu hari in-game (06:00–24:00) = 4 menit nyata |
| `START_MAP` | `assets/maps/farm.json` | Peta anchor desa awal |
| `FPS_TITLE` | `True` | Menampilkan FPS di title bar jendela setiap 1 detik |

Batas dekorasi peta anchor (`OBJECT_LIMITS`): `tree: 110`, `bush: 20`, `rock: 16`, `flower: 70`, `tuft: 90`, `reed: 26`, `water: 14`, `decor: 80`, `building: 12`.

---

## 3. Siklus Hidup `Game` (`core/game.py`)

Class [`Game`](../core/game.py#L24-L154) menginisialisasi konteks GLFW **OpenGL 3.3 Core Profile** (forward-compatible) dan menyimpan layanan bersama (*service locator*) yang dapat diakses semua scene melalui `self.game`:

- `self.atlas` — texture atlas tunggal berisi semua sprite PNG + glyph font.
- `self.font` — raster font `PixelifySans.ttf` dalam 4 ukuran (`16, 24, 32, 56`).
- `self.gfx` — `Renderer` OpenGL (`program`, `SpriteBatch`, dua view mode).
- `self.input` — sistem input berbasis aksi (`engine/input.py`).
- `self.state` — `GameState` aktif.
- `self.saves` — `SaveManager` (`slot1.json`).
- `self.pending_load` — payload save yang menunggu diterapkan `PlayScene.on_enter()`.
- `self.events` — `EventBus` pub/sub.
- `self.clock` — `GameClock(DAY_REAL_SECONDS)`.
- `self.vn` — `VNLibrary(ASSETS / "vn")`.
- `self.scenes` — `SceneStack(self)`.

### Fixed-Timestep Game Loop

```text
glfw.poll_events()
accumulator += min(now - last, 0.25)   # cegah spiral of death saat stall
while accumulator >= FIXED_DT (1/60):
    self.scenes.update(FIXED_DT)
    self.input.end_step()              # reset pressed/clicked/scroll per step
    accumulator -= FIXED_DT
self.render()                          # draw scene stack + kursor tangan kustom
glfw.swap_buffers(self.window)
```

`Game.screenshot(path)` membaca framebuffer dengan `glReadPixels`, membalik sumbu vertikal (`FLIP_TOP_BOTTOM`), lalu menyimpannya sebagai PNG RGB menggunakan Pillow.

---

## 4. `SceneStack` & Peta Transisi Scene

[`SceneStack`](../core/scene.py#L25-L61) mengelola tumpukan layar:
- Hanya scene **paling atas** (`stack[-1]`) yang menerima `update(dt)`.
- Saat `draw(gfx)`, stack mencari scene non-transparan terdekat dari puncak (`transparent = False`), lalu menggambar dari scene tersebut hingga puncak. Scene overlay (`transparent = True`) membiarkan dunia game terlihat di bawahnya.

```mermaid
stateDiagram-v2
    [*] --> TitleScene
    TitleScene --> PlayScene : "Mulai / Lanjutkan (replace)"
    PlayScene --> VNScene : "Intro / Bicara / Event (push overlay)"
    VNScene --> PlayScene : "end / selesai (pop)"
    PlayScene --> PauseScene : "Esc (push overlay)"
    PauseScene --> TitleScene : "Simpan & ke judul (replace)"
    PauseScene --> PlayScene : "Lanjutkan (pop)"
    PlayScene --> InventoryScene : "G / Tab / I (push overlay)"
    InventoryScene --> PlayScene : "Tutup / Esc / G (pop)"
    PlayScene --> QuestScene : "Q / Papan Desa (push overlay)"
    QuestScene --> PlayScene : "Tutup / Esc / Q (pop)"
    PlayScene --> JournalScene : "C (push overlay)"
    JournalScene --> PlayScene : "Tutup / Esc (pop)"
    PlayScene --> MinigameScene : "Panen tanaman matang (push overlay)"
    MinigameScene --> PlayScene : "Selesai / Esc (pop)"
    PlayScene --> SitScene : "E di bangku / api unggun (push overlay)"
    SitScene --> PlayScene : "E / Esc / gerak (pop)"
```

| Scene | File | `transparent` | Pemicu |
|---|---|---|---|
| `TitleScene` | [`scenes/title.py`](../scenes/title.py) | `False` | Layar awal; menampilkan `Lanjutkan` bila ada save valid |
| `PlayScene` | [`scenes/play.py`](../scenes/play.py) | `False` | Mode gameplay utama di Desa Sekar & chunk dunia |
| `VNScene` | [`vn/scene.py`](../vn/scene.py) | `True` | Dialog, cutscene babak, kenangan Sekar, tidur, penagih |
| `PauseScene` | [`scenes/pause.py`](../scenes/pause.py) | `True` | `Esc`; toggle `mini_mode` (`skip`/`always`) & keluar ke judul |
| `InventoryScene` | [`scenes/pause.py`](../scenes/pause.py) | `True` | `G` / `Tab` / `I`; grid tas `6×3` dan tooltip harga |
| `QuestScene` | [`scenes/quests.py`](../scenes/quests.py) | `True` | `Q` atau event `open_quests` dari Papan Desa |
| `JournalScene` | [`scenes/journal.py`](../scenes/journal.py) | `True` | `C`; buku *Catatan Tani* |
| `MinigameScene` | [`scenes/minigame.py`](../scenes/minigame.py) | `True` | Panen tanaman matang (bila belum *mastered* / menahan `Ctrl`) |
| `SitScene` | [`scenes/sit.py`](../scenes/sit.py) | `True` | Interaksi `@sit` pada bangku atau api unggun |

---

## 5. `GameState` & `EventBus`

### `GameState` (`core/state.py`)
Seluruh progres pemain disimpan sebagai dictionary datar (`self.vars`) berisi tipe data primitif JSON agar proses save/load cukup berupa `to_dict()` / `from_dict()`. Nilai awal default adalah `{"player_name": "Nak"}`.

Kelompok variabel utama di `state.vars`:
- **Ekonomi & energi**: `gold` (default `150`), `energy` (`100`), `last_sale`, `item_<id>` dan `item_<id>#2` / `item_<id>#3` (kualitas bintang 2–3).
- **Utang**: `debt` (`6000`), `debt_start`, `debt_paid`, `debt_season_paid`, `debt_missed`, `debt_missed_total`, `debt_rate`, `debt_grace`, `debt_free`.
- **Progres dunia & mode**: `world_seed`, `rings_open`, `mini_mode` (`skip`/`always`), `seen_<biome>`, `mastery_<crop>`.
- **Misi & catatan**: `quests` (dict status & progres per misi), `facts` (list ID catatan terbuka), `last_lesson` (`[judul, isi]`).
- **Cerita**: `act`, `act_day`, `beat`, `beat_on`, `drought_until`, `ending`, `memories`, `mem_<name>`, `mem_<name>_counted`, `shared_water`, `chickens_caught`, `intro_done`, `meeting_done`, `kitchen_done`, `festival_done`, `talked_<beat_id>`, `*_met`, `wira_gift`.
- **Variabel tampilan VN sementara**: `t_debt`, `t_min`, `t_left`, `t_rate`, `t_days`, `t_gold`, `t_interest`, `t_fee`, `t_short`, `t_drought`, `chapter`, `pay_ok`, `pay_amount`, `col_missed`, `col_grace`, `gave_ok`.

### `EventBus` (`core/events.py`)
Pub/sub ringan yang menghubungkan perintah `emit` dari skrip `.vn` ke handler di [`PlayScene._handlers()`](../scenes/play.py#L204-L207).

| Nama Event | Argumen | Aksi Handler |
|---|---|---|
| `give_item` | `(item_id, amount=1)` | Menambah item ke inventori + menampilkan toast |
| `sell_all` | — | Menjual semua hasil panen (dengan bonus bintang, kemarau +25%, dan berbagi sumur +10%), menyimpan total ke `last_sale` |
| `sleep` | — | Memulai transisi tidur normal (`forced=False`) |
| `pay_debt` | `(mode="min")` | Membayar utang (`min`=300, `big`=1000, `max`=semua emas/sisa utang); mengisi `pay_ok` & `pay_amount` |
| `open_quests` | — | Menandai `_want_quests = True` agar `QuestScene` dibuka setelah dialog tutup |
| `memory` | `(name)` | Mencatat kenangan Sekar (`well`, `scarecrow`, `windmill`, `tree`, `lantern`) sekali saja & memicu objektif misi `memory` |
| `take_produce` | `(amount=5)` | Menyerahkan hasil panen termurah lebih dulu (untuk dapur umum Bu Lastri); mengisi `gave_ok` |
| `region_revealed` | `(cx, cy, biome)` | Dipancarkan saat chunk baru mulai muncul (*reveal*) |

---

## 6. Sistem Save / Load (`core/save.py`)

[`SaveManager`](../core/save.py#L27-L84) mengelola satu slot save (`slot1.json`) dengan fallback cadangan (`.bak`):
- **Lokasi default** (`default_dir()`):
  1. Env var `TANDUR_SAVE_DIR` (jika di-set).
  2. `%APPDATA%/TANDUR/slot1.json` (Windows).
  3. `$XDG_DATA_HOME/TANDUR/slot1.json` atau `~/.local/share/TANDUR/slot1.json`.
- **Penulisan atomik**: menulis JSON UTF-8 ke `slot1.tmp`, menyalin `slot1.json` lama ke `slot1.bak`, lalu menjalankan `os.replace(tmp, path)`.
- **Pemicu simpan**: manual (`F5`), otomatis saat tidur (`_end_day`), dan otomatis saat memilih `"Simpan & ke judul"` di `PauseScene`.
- **Skema JSON** (`SAVE_VERSION = 1`, dihasilkan `make_snapshot()`):

```json
{
  "version": 1,
  "saved_at": "2026-12-30T16:30:00",
  "state": { "...GameState.vars..." },
  "clock": { "day": 11, "minutes": 360.0 },
  "farm": [[18, 25, false, "turnip", 1, 0]],
  "world": { "seed": 20240, "revealed": [[3, 1], [-1, 1]] },
  "player": [9.0, 9.0]
}
```

Hanya perubahan pemain dan daftar koordinat chunk yang telah terbuka yang disimpan; seluruh isi terrain dan objek chunk dibangkitkan ulang secara deterministik dari `world.seed`.
