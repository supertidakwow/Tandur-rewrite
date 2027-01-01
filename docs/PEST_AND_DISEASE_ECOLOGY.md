# Laporan Teknis — Ekologi 4 Hama & Penyakit Unik (Wereng, Tikus, Blas, Tungro)

Dokumen ini mencatat spesifikasi teknis perancangan ulang sistem hama & penyakit agar setiap ancaman memiliki **cara muncul, pola penyebaran, gejala visual, dampak kerusakan, dan penanganan** yang berbeda — mendorong pemain mengamati, mendiagnosis, dan memilih strategi pengendalian serta pencegahan per musim.

---

## 1. Perbandingan Lengkap 4 Ancaman (`CropCare.THREATS`)

| ID | Nama & Kategori | Musim & Pemicu Muncul | Pola Penyebaran Tiap Malam | Gejala Visual (`WorldView`) | Dampak Unik | Penanganan Tepat |
|---|---|---|---|---|---|---|
| `wereng` | **Wereng** (`pest`, *Hama Serangga*) | **Panas & Semi**; dipicu `nut_n >= 80`, jarak `rapat`, monokultur. | Meloncat ke **4 tetangga ortogonal (`+`)** (`55%`, `-20%` jika `lebar`, `-15%` tumpang sari kelas). Setelah ≥ 1 malam menularkan **virus Tungro** (`35%` radius `≤ 2`). | Titik cokelat kecil melompat di pangkal batang + tint *hopperburn* cokelat-oranye (`Color(1.16, 0.76, 0.42)`). | Kesehatan **`-22`/malam**, tumbuh berhenti, vektor virus Tungro. | **`Pestisida Nabati`** (`pesticide_bio`) → basmi, `+18` sehat, perisai 3 hari. |
| `tikus` | **Tikus** (`pest`, *Hama Pengerat*) | **Gugur** & fase pematangan (`stage >= 2`); muncul dari **petak tepi kebun** (`x=14/23`, `y=24/29`) atau bergulma (`weed_level >= 1`). | Menyusuri tepi & gulma ke **1 tetangga (`+`)** (`45%`, `+15%` bila bergulma). **0% bila terlindungi `Perangkap Tikus`** radius `+`. | Tanaman terpotong pendek (`scale_y = 0.80`) + goresan tanah gelap di pinggir petak. | Kesehatan **`-16`/malam** + **`rodent_damage += 1`** (pangkas hasil panen `-1`/malam; tanaman matang habis dimakan bila `threat_days >= 2`). | **`Perangkap Tikus`** (`rat_trap`, **`16` keping**) → usir tikus + lindungi petak & 4 tetangga **`+`** selama **5 hari**! Bersihkan gulma dengan Cangkul. |
| `blas` | **Blas** (`disease`, *Penyakit Jamur*) | **Hujan, berkabut, & Dingin**; dipicu kelembapan tinggi (`>= 75%`), jarak `rapat`, `N` tinggi. | **Spora terbawa angin & hujan** ke radius Manhattan **`1..2`** (`50%` saat hujan/angin/kabut, `20%` cerah; `-15%` jika `lebar`). | Bercak belah ketupat abu-cokelat di tengah daun + rona hijau pucat-kelabu (`Color(0.84, 0.90, 0.84)`). | Kesehatan **`-20`/malam**, tumbuh berhenti, panen sakit **`-1★`**. | **`Fungisida Tembaga`** (`fungicide`) → obati jamur, `+18` sehat, perisai 3 hari. |
| `tungro` | **Tungro** (`disease`, *Penyakit Virus*) | **HANYA muncul bila ada vektor `Wereng` aktif dalam radius `≤ 2`** (tidak muncul acak di kebun bebas wereng). | Menular ke tanaman muda (`stage <= 2`, `40%`/malam) **HANYA bila masih ada `Wereng` aktif radius `≤ 2`**. Berhenti total begitu Wereng dibasmi! | Daun **kuning-jingga mencolok (`Color(1.18, 0.92, 0.30)`)** + **kerdil (`scale_y = 0.76`)**. | Pertumbuhan macet permanen, kesehatan **`-14`/malam**. **Obat kimia apa pun gagal!** | **Cabut & Sanitasi dengan `Cangkul`** (`eradicate_tungro()` → `+10 N/P/K`), lalu basmi Wereng sekitar dengan `Pestisida Nabati`. |

---

## 2. Mekanika Anti-Salah-Obat & Sistem Diagnosis

### 2.1 Penolakan Edukatif (`CropCare.wrong_tool_hint()`)
Setiap aksi pengendalian di [`farm.gd`](../godot/scripts/world/farm.gd) (`apply_pest_control()`, `apply_rat_trap()`, `apply_disease_control()`, `use_tool()`) memeriksa kecocokan antara alat/obat dan `threat_id`:
- **`fungicide` / `rat_trap` pada `wereng`** → ditolak dengan penjelasan serangga & risiko Tungro.
- **`pesticide_bio` / `fungicide` pada `tikus`** → ditolak dengan arahan memasang `Perangkap Tikus`.
- **`pesticide_bio` / `rat_trap` pada `blas`** → ditolak dengan arahan memakai `Fungisida Tembaga`.
- **Semua obat kimia pada `tungro`** → ditolak; wajib dicabut & sanitasi dengan `Cangkul`.
- Khusus `hoe` pada petak `tikus` yang bergulma → memprioritaskan `clear_weed()` agar pemain dapat mengurangi daya tarik tikus.
- Fungsi legacy `treat()` tetap dipertahankan khusus untuk status tanpa `threat_id` agar tes kompatibilitas lama tetap lulus.

### 2.2 Diagnosis Interaktif (`FarmField.diagnose_plot()`)
- Saat ancaman baru muncul malam hari (`_inflict_threat()`), `threat_diagnosed = false`.
- Peta `10×6` di `CropCareOverlay` menampilkan badge **`?`** merah.
- Panel Inspector menyajikan **Observasi Gejala Lapangan** (gejala visual + jumlah malam berlangsung) beserta **4 tombol Diagnosis (`Wereng`, `Tikus`, `Blas`, `Tungro`)**.
- Tebakan **salah** menampilkan perbandingan gejala tebakan vs gejala nyata di petak (`CropCare.diagnose_hint()`).
- Tebakan **benar** menetapkan `threat_diagnosed = true`, mengganti badge menjadi **`W` / `T` / `B` / `V`**, membuka kartu **Strategi Pengendalian & Pencegahan** lengkap, serta membuka fakta jurnal terkait.

---

## 3. Simulasi Penyebaran Malam Hari (`FarmField.end_day()`)

- **Snapshot Pra-Mutasi (`active_threats`)**: daftar petak terserang diambil sebelum loop penyebaran agar 1 malam tidak pernah memicu rantai penularan ganda melintasi seluruh kebun.
- **Tahap A — Penyebaran**: menjalankan aturan penyebaran spesifik per ancaman (`wereng` loncat `+` & tularkan `tungro`; `tikus` serang 1 tetangga `+` yang tidak `is_rodent_protected()`; `blas` spora radius `≤ 2`; `tungro` hanya bila `has_nearby_wereng(src_k, 2)`).
- **Tahap B — Wabah Baru (`_roll_specific_threat()`)**: menghitung bobot terpisah per ancaman sesuai musim, cuaca, kelembapan, `nut_n`, `spacing`, `weed_level`, posisi tepi (`is_edge_plot()`), perisai aktif, dan vektor Wereng.
- **Tahap C — Dampak & Peluruhan**: mengurangi kesehatan sesuai jenis ancaman, menambah `rodent_damage` untuk `tikus`, menaikkan `threat_days`, dan menurunkan `rodent_trap_days`.
- Laporan pagi (`last_end_day_report`) merekam `outbreaks`, `spreads`, dan `threat_counts`.

---

## 4. Aset, Data, UI, Persistensi & Pengujian

- **Item baru ([`items.json`](../godot/assets/data/items.json))**: **`rat_trap`** (*Perangkap Tikus*, `buy: 16`, ikon `icon_rat_trap` `16×16` di [`sprite_db.gd`](../godot/scripts/core/sprite_db.gd)). Total: **38 item** (**36 aktif** di `bag_defs()`, **12 item** di kategori `other`).
- **Fakta jurnal baru ([`facts.json`](../godot/assets/data/facts.json))**: **`threat_wereng_tungro`** dan **`threat_tikus_blas`** (total **18 fakta**).
- **UI `CropCareOverlay` (`K`)** ([`crop_care_overlay.gd`](../godot/scripts/ui/crop_care_overlay.gd)): diperluas menjadi **3 tab** — *Pantau & Diagnosis*, *Toko Obat & Pupuk* (`7` sarana), dan *Panduan Hama* (banner risiko musim/cuaca saat ini + 4 kartu ekologi lengkap). Baris ringkasan perisai memakai `autowrap_mode` agar tidak terpotong.
- **Visual `WorldView`** ([`world_view.gd`](../godot/scripts/world/world_view.gd)): `_draw_sprite()` mendukung parameter **`scale_y`** untuk menampilkan tanaman kerdil (`tungro`) dan terpotong (`tikus`), animasi serangga melompat (`wereng`), bercak daun (`blas`), serta penanda mini **`Perangkap Tikus`** di sudut petak.
- **Persistensi (`FarmField.to_dict()` `ext`)**: `threat_id`, `threat_days`, `threat_diagnosed`, `rodent_damage`, `rodent_trap_days` (mundur-kompatibel 100%).
- **Pengujian (Godot 4.8-stable)**:
  - Suite `_test_distinct_pests_and_diseases()` di [`run_tests.gd`](../godot/tests/run_tests.gd) — total **`6.316 lulus, 0 gagal`**.
  - Screenshot QA: `23_crop_care_monitor.png`, `24_crop_care_shop.png`, dan `35_crop_care_guide.png`.
