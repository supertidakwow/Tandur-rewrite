# Engine Grafika & Sistem UI — TANDUR

Dokumen ini membahas implementasi OpenGL 3.3 Core Profile, shader GLSL, batching geometri, texture atlas, rasterisasi font, proyeksi isometrik, pencahayaan, atmosfer, dan framework UI 9-slice.

---

## 1. Pipeline OpenGL 3.3 Core (`engine/renderer.py`, `engine/shader.py`)

Semua transformasi, pewarnaan, transparansi, dan pencahayaan dijalankan lewat **satu pasang shader GLSL 330 core** tanpa fixed-function pipeline dan tanpa depth buffer (visibilitas diatur painter's algorithm).

```mermaid
flowchart LR
    CPU["CPU: Logika 60 Hz & Susun Quad NumPy float32"] --> VBO["VBO (glBufferSubData / StaticMesh)"]
    VBO --> VS["Vertex Shader (view space -> NDC, flip Y)"]
    VS --> RS["Rasterisasi"]
    RS --> FS["Fragment Shader (tekstur x ambient + 24 point lights)"]
    FS --> BL["Alpha Blending (SRC_ALPHA, 1-SRC_ALPHA)"]
    BL --> FB["Framebuffer -> glfwSwapBuffers"]
```

### Uniform & Kontrak Shader (`engine/shader.py`)

| Uniform | Tipe | Peran |
|---|---|---|
| `u_camera` | `vec2` | Titik pusat layar dalam ruang view |
| `u_screen` | `vec2` | Ukuran framebuffer aktual (piksel) |
| `u_zoom` | `float` | Skala unit ruang view → piksel framebuffer |
| `u_tex` | `sampler2D` | Texture atlas tunggal (unit tekstur 0) |
| `u_tint` | `vec4` | Cahaya ambient (waktu × musim × cuaca × kemarau) sekaligus fade UI |
| `u_light_count` | `int` | Jumlah lampu aktif (maks `MAX_LIGHTS = 24`; selalu `0` di UI view) |
| `u_lights[24]` | `vec4[]` | `(x, y, radius, intensity)` dalam piksel dunia |
| `u_light_colors[24]` | `vec3[]` | Warna RGB lampu |
| `u_pixel` | `float` | Ukuran grid kuantisasi pencahayaan (`1.0` piksel art) |

Model pencahayaan di fragment shader:
1. Sample tekstur dikali vertex color; fragmen dengan `tex.a < 0.004` di-`discard`.
2. Jika `u_light_count > 0`, posisi `v_world` di-*snap* ke grid `u_pixel` (`floor(v_world / u_pixel) * u_pixel`).
3. Jarak dihitung secara **isometrik** dengan skala `(1.0, 2.0)` agar genangan cahaya berbentuk elips datar di tanah.
4. Falloff kuadratik `f = f * f`, lalu **dikuantisasi menjadi 6 pita** (`floor(f * 6.0 + 0.5) / 6.0`) agar konsisten dengan gaya pixel art.
5. Cahaya total `min(u_tint.rgb + add, vec3(1.35))` dikalikan RGB tekstur.

`Renderer` juga memfilter dan mengurutkan lampu berdasarkan jarak Manhattan ke kamera, lalu hanya mengirim hingga 24 lampu terdekat per frame.

---

## 2. Geometri & Sprite Batching (`engine/batch.py`)

Format setiap vertex adalah **8 float32 (stride 32 byte)**:
- `location 0`: `a_position` (`vec2`: `x, y`)
- `location 1`: `a_uv` (`vec2`: `u, v`)
- `location 2`: `a_color` (`vec4`: `r, g, b, a`)

| Kelas | Tipe Buffer | Kegunaan |
|---|---|---|
| `SpriteBatch` | `GL_DYNAMIC_DRAW` | Menampung hingga `8192` quad (49.152 vertex) dalam array NumPy dan otomatis `flush()` bila penuh. Mendukung `quad()`, `sprite()` (berbasis anchor + `flip_x` + `shear`), `rect()`, dan `freeze()`. |
| `StaticMesh` | `GL_STATIC_DRAW` | Salinan GPU permanen hasil `batch.freeze()` untuk petak tanah datar tiap chunk 16×16 yang sudah *revealed*. |

Flip horizontal (`flip_x=True`) dilakukan cukup dengan menukar `u0` dan `u1`. Transformasi **angin (`shear`)** menggeser dua vertex atas quad secara horizontal sementara dua vertex bawah tetap menancap di tanah.

---

## 3. Texture Atlas & Font (`engine/atlas.py`, `engine/font.py`)

### Texture Atlas
[`AtlasBuilder`](../engine/atlas.py#L46-L100) mengemas seluruh PNG sprite dan glyph font ke **satu texture atlas** menggunakan *shelf packing* (mengurutkan gambar dari paling tinggi ke terpendek, padding 1 px). Ukuran otomatis dipilih dari `1024 → 2048 → 4096`.

Parameter OpenGL:
- `GL_NEAREST` (min & mag) agar pixel art tetap tajam tanpa blur.
- `GL_CLAMP_TO_EDGE` untuk mencegah *bleeding* warna antarsprite.
- Dua region sintetis selalu ditambahkan: `white` (`2×2` putih untuk menggambar persegi polos `rect()`) dan `missing` (`16×16` papan catur magenta/hitam sebagai placeholder bila sprite tidak ada).

### Font Bitmap (`engine/font.py`)
- Menggunakan typeface tunggal [`assets/fonts/PixelifySans.ttf`](../assets/fonts/PixelifySans.ttf) (lisensi OFL di `OFL.txt`).
- Di-rasterisasi oleh Pillow dengan `draw.fontmode = "1"` (tanpa anti-aliasing) pada 4 ukuran baku: **`(16, 24, 32, 56)`**.
- Charset: ASCII `32..126` ditambah karakter beraksen `éèàü`.
- Perbaikan khusus **`_square_five()`**: angka `5` pada Pixelify Sans mirip dengan huruf `S`, sehingga glyph `'5'` digambar ulang menggunakan garis persegi agar angka utang dan harga mudah dibaca.
- Helper `Font`: `line_height(size)`, `measure(text, size)`, `wrap(text, size, max_width)`, `draw(...)`, dan `draw_centered(...)`.

---

## 4. Proyeksi Isometrik, View Modes & Kamera

### Proyeksi Isometrik 2:1 (`engine/iso.py`)
Dengan `TILE_WIDTH = 32` dan `TILE_HEIGHT = 16`:

```text
wx = (gx - gy) * 16
wy = (gx + gy) * 8

gx = wx / 32 + wy / 16
gy = wy / 16 - wx / 32
```

Ketinggian (`level` 0–2) menggeser posisi layar ke atas sebesar `level * LEVEL_PX` (`LEVEL_PX = 16` art px).

### Dua Mode View (`engine/renderer.py`)
- **World view (`view_world`)**: zoom **bilangan bulat** `max(1, fb_h // 360)` (pada 1280×720 → zoom `2`, pada 1080p → zoom `3`) agar setiap piksel art menjadi kotak piksel layar yang seragam.
- **UI view (`view_ui`)**: ruang virtual tetap setinggi `720 px` dengan skala `fb_h / 720.0`, tanpa point light (`u_light_count = 0`).

### Kamera (`engine/camera.py`)
Mengikuti pemain dengan *exponential smoothing* yang independen dari frame rate: `t = 1 - e^(-smoothing * dt)`. Properti `pixel_position` membulatkan koordinat `(x, y)` ke bilangan bulat piksel art guna menghindari *shimmering*.

---

## 5. Rendering Dunia (`world/world_renderer.py`)

`WorldRenderer.draw()` melaksanakan tahapan berikut setiap frame:
1. **Frustum culling 2D** per chunk 16×16 menggunakan padding `(40, 120, 140)`.
2. **Ground pass**:
   - Chunk `revealed`: menggambar `StaticMesh` yang sudah di-bake (termasuk tebing pulau `cliff_l`/`cliff_r` pada tepi selatan/timur yang belum berbatasan dengan chunk `revealed`), lalu menggambar ulang tile air animasi 4 frame (`tile_water_0..3`, atau `tile_dry` di biome `falls`/`pond` saat kemarau).
   - Chunk `revealing`: setiap tile naik dari bawah sebesar `RISE_PIXELS = 44` menggunakan `ease_out_cubic` dengan delay diagonal dari bawah ke atas (`TILE_SPAN = 0.75`, `TILE_TIME = 0.55`).
3. **Pengumpulan render item** ke array `items` bertuple `(depth, order, kind, payload)`:
   - `order = 0`: blok terrain terangkat (`_blocks`, cached per chunk; menggambar `wall_l/r`, `stairs_l/r`, atau `fall_l/r` animasi 7 fps). Tile tinggi sedikit dicerahkan (`1.0 + 0.05 * h`).
   - `order = 1`: objek peta (sway angin gelombang berjalan `_sway`, animasi `frames`/`fps` seperti kincir yang makin cepat saat berangin, pergantian sprite malam `lit` pada `night > 0.25`, `lantern_on` saat Babak ≥ 4, serta bobbing pada objek kategori `water`) dan tanaman kebun (`crop_<id>_<stage>`). Objek pada chunk baru menyusul masuk dengan `ease_out_back` (`OBJECT_LAG = 0.4`, `OBJECT_RISE = 70`).
   - `order = 2`: entitas dinamis (pemain, NPC, hewan). Jika berdiri di petak terangkat, `depth = max(depth, tx + ty)` agar tidak tertutup tebing sendiri.
4. **Pengurutan Painter's Algorithm** berdasarkan `(depth, order)` lalu menggambar seluruh `items`.
5. **Kursor petak**: `cursor_ok`/`cursor_bad`/`cursor_info` digambar di atas tanah datar (atau tepat di atas blok terangkat bila berada di bukit).
6. **Partikel & atmosfer world-space**.

---

## 6. Atmosfer, Pencahayaan Malam & Partikel

### Atmosfer (`world/atmosphere.py`)
- **Tint gabungan**: `clock.tint() × SEASON_TINT[season] × WEATHER_TINT[weather] × DROUGHT_TINT`.
- **Faktor malam**: `night = clamp01((minutes - 18.2 * 60) / 100.0)`.
- **Bayangan awan**: 7 sprite `cloud_0..2` berputar di area wrapping `760×460` piksel dunia.
- **Halo cahaya malam**: pass kedua `view_world` dengan ambient putih penuh (dan tanpa point light) agar sprite `glow` tidak ikut gelap.
- **Kunang-kunang**: 26 titik berkedip saat malam (`fireflies = 1.0` di `forest`/`falls`/`pond`, `0.35` di tempat lain).
- **Efek layar (UI space)**: hujan (90 garis), salju (80 butir), kabut (lapisan mist bergerak), debu kemarau (26 partikel naik), kelopak bunga Semi (16), serbuk sari Panas (10), daun gugur Gugur (22), dan konfeti Epilog (40).

### Sumber Cahaya (`scenes/play.py`)
`LIGHT_SOURCES` menetapkan array `(dx, dy, radius, intensity, rgb)` untuk: `house`, `house_blue`, `house_green`, `stall`, `windmill`, `lantern_off` (aktif di Babak ≥ 4), `well` (biru dingin), `lamp_post`, `campfire`, `shrine`, `barn`, dan `hut`, ditambah lentera pribadi pemain (radius `58`, intensitas `0.55 * night`).

`CHIMNEYS` menghasilkan asap pada jam masak (06:00–09:30 dan 17:00–22:00); `campfire` selalu memancarkan asap dan percikan api.

### Partikel (`engine/particles.py`)
Dua list terpisah:
- `items`: partikel piksel bergravitasi (`90.0 px/s²`) dengan redaman horizontal untuk percikan air, tanah cangkul, kilau panen, bunga hati elus hewan, bulu ayam, dan busa air terjun.
- `puffs`: partikel asap tanpa gravitasi yang naik, membesar (`2..6 px`), dan memudar.

---

## 7. Framework UI (`ui/`)

| Modul | Komponen Utama |
|---|---|
| [`ui/nine.py`](../ui/nine.py) | Render 9-slice **tiled** (bukan stretched) dengan `SCALE = 3`. Lebar border `BORDERS` (wajib sinkron dengan `tools/art/ui.py:NINE`): `ui_wood/paper/btn/btn_hover/btn_down = 6`, `ui_barframe/keycap = 4`, `ui_slot/slot_sel = 3`. |
| [`ui/theme.py`](../ui/theme.py) | Satu sistem warna (`OUTLINE`, `WOOD`, `WOOD_HI`, `GOLD`, `CREAM`, `DIM`, `INK`, `INK_DIM`, `LEAF`, `BERRY`, `SKY`), 4 ukuran font (`SMALL=16`, `UI=24`, `BODY=32`, `TITLE=56`), dan helper `panel()`, `slot()`, `button()`, `frame()`, `text()`, `text_centered()`, `ink()`. |
| [`ui/anim.py`](../ui/anim.py) | `clamp01`, `ease_out_cubic`, `ease_in_cubic`, `ease_out_back`, `ease_in_out`, `Spring` (sub-stepped damped spring), `Counter` (odometer rolling + pop + delta), `wobble`. |
| [`ui/hud.py`](../ui/hud.py) | Jam langit (`ui_dial` + matahari/bulan bergerak + pelat emas), tabung energi vertikal (dengan *damage trail*, segmen warna hijau/kuning/merah, shake saat lelah), hotbar alat (`SLOT=66`, bounce ikon saat ganti alat, tag nama sementara), tooltip hover, dan pengingat kontrol 30 detik pertama. |
| [`ui/tracker.py`](../ui/tracker.py) | Plakat kiri-atas menampilkan beat cerita aktif (ikon bintang emas), misi aktif bab terendah (`[Q]`), dan peringatan cicilan bila `days <= 3`. |
| [`ui/toast.py`](../ui/toast.py) | Antrean maksimal 4 notifikasi di kiri-bawah (`ttl = 3.4s`) dengan animasi *slide* spring & deduplikasi pesan beruntun. |
| [`ui/widgets.py`](../ui/widgets.py) | `draw_tooltip()` (perkamen clamp ke batas layar) dan `ButtonStack` (navigasi mouse + keyboard `W`/`S`/`Enter`, lift & pop spring). |
