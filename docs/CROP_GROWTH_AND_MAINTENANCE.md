# Laporan Teknis — Crop Growth & Maintenance (Pertumbuhan dan Perawatan)

Dokumen ini mencatat spesifikasi teknis, pemetaan 15 poin daftar cek, rumus simulasi, katalog pupuk **organik vs anorganik**, visualisasi `WorldView`, antarmuka `CropCareOverlay` (`K`), kompatibilitas simpanan, serta pengujian modul **Crop Growth & Maintenance** pada port **Godot 4.8** ([`godot/`](../godot/)).

> [!NOTE]
> Untuk pemisahan ekologi, gejala, dan pengendalian 4 ancaman hama/penyakit unik (**Wereng**, **Tikus**, **Blas**, **Tungro**), lihat dokumen lanjutan [`PEST_AND_DISEASE_ECOLOGY.md`](./PEST_AND_DISEASE_ECOLOGY.md).

---

## 1. Pemetaan 15 Poin Checklist

| # | Poin Pertumbuhan & Perawatan | Implementasi Godot | Berkas / Simbol Utama |
|---|---|---|---|
| 1 | Sistem fase pertumbuhan tanaman | 4 fase berurutan (`stage 0..3`) dengan fokus agronomi berbeda tiap fase. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd) (`PHASES`, `phase_info()`, `phase_name()`) |
| 2 | Fase perkecambahan | `stage 0`: fokus kelembapan tanah, kedalaman tanam, & kesegaran benih. | [`farm.gd`](../godot/scripts/world/farm.gd) (`end_day()`) |
| 3 | Fase vegetatif | `stage 1`: fokus Nitrogen (`N`) & kecukupan air; kekurangan `N < 40` menekan skor & kesehatan. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd) (`evaluate_environment()`) |
| 4 | Fase generatif | `stage 2`: fokus Fosfor (`P`), Kalium (`K`), & sinar cerah; rata-rata `P/K < 40` menekan skor & kesehatan. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd) (`evaluate_environment()`) |
| 5 | Fase pematangan | `stage 3`: siap dipanen dengan indikator kilau emas pada tanaman. | [`world_view.gd`](../godot/scripts/world/world_view.gd) |
| 6 | Sistem pertumbuhan berdasarkan waktu | Progres real-time siang hari (`06:00–18:00`, `720` menit = `100%` × `rate_mult`). | [`farm.gd`](../godot/scripts/world/farm.gd) (`tick_growth()`), [`play.gd`](../godot/scripts/scenes/play.gd) |
| 7 | Pengaruh cuaca dan musim | `weather_growth_mod()` + `season_suitability()` memengaruhi skor lingkungan & `rate_mult`. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd) |
| 8 | Pengaruh ketersediaan air | Kelembapan `< 25%` (`-14`), `40–75%` (`+8`), `> 85%` tanpa drainase (`-16`); defisit siraman menghambat fase & kesehatan. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd), [`farm.gd`](../godot/scripts/world/farm.gd) |
| 9 | Pengaruh nutrisi | Kebutuhan `N` di Vegetatif, `P/K` di Generatif, serta `soil_fertility` umum di fase lain. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd), [`farm.gd`](../godot/scripts/world/farm.gd) |
| 10 | Sistem pemupukan | `apply_fertilizer(x, y, item_id)` mendukung 4 jenis pupuk dengan efek berbeda terhadap `N/P/K`, `pH`, `health`, `chem_load`, dan `organic_boost_days`. | [`farm.gd`](../godot/scripts/world/farm.gd) (`apply_fertilizer()`) |
| 11 | Jenis pupuk organik dan anorganik | 2 **Organik** (`fertilizer`, `liquid_compost`) & 2 **Anorganik** (`urea`, `npk_chemical`). | [`crop_care.gd`](../godot/scripts/core/crop_care.gd) (`FERTILIZERS`), [`items.json`](../godot/assets/data/items.json) |
| 12 | Pengendalian hama | Awalnya generik via `pesticide_bio`; diperluas menjadi spesifik **Wereng** & **Tikus** (`rat_trap`). | [`farm.gd`](../godot/scripts/world/farm.gd), [`PEST_AND_DISEASE_ECOLOGY.md`](./PEST_AND_DISEASE_ECOLOGY.md) |
| 13 | Pengendalian penyakit tanaman | Awalnya generik via `fungicide`; diperluas menjadi spesifik **Blas** & **Tungro** (cabut sanitasi). | [`farm.gd`](../godot/scripts/world/farm.gd), [`PEST_AND_DISEASE_ECOLOGY.md`](./PEST_AND_DISEASE_ECOLOGY.md) |
| 14 | Pengaruh kondisi lingkungan terhadap produktivitas | Skor lingkungan `0–100%` (`Prima`/`Baik`/`Menurun`/`Kritis`) memengaruhi `yield_mod` & `star_mod` saat panen. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd), [`farm.gd`](../godot/scripts/world/farm.gd) (`harvest()`) |
| 15 | Indikator kesehatan tanaman | `health` (`0–100%`, tier `Prima`/`Cukup Sehat`/`Lemah`/`Kritis`) + mini health bar `WorldView` + layu bila `<= 0`. | [`crop_care.gd`](../godot/scripts/core/crop_care.gd), [`world_view.gd`](../godot/scripts/world/world_view.gd) |

---

## 2. Katalog Pupuk Organik vs Anorganik (`CropCare.FERTILIZERS`)

| ID Item | Nama | Kategori | Harga | N / P / K | `ph_delta` | `health_delta` | `chem_delta` | Efek Khusus |
|---|---|---|---|---|---|---|---|---|
| `fertilizer` | Pupuk Kompos | Organik | `12` | `+30 / +30 / +30` | `0.0` | `+5` | `-1` | `organic_days = 3` (aman pH) |
| `liquid_compost` | Pupuk Organik Cair | Organik | `18` | `+15 / +20 / +20` | `0.0` | `+20` | `-1` | `organic_days = 2` (pemulihan cepat) |
| `urea` | Pupuk Urea (Anorganik) | Anorganik | `20` | `+55 / +5 / +5` | `-0.25` | `0` | `+1` | `veg_boost = true` (pacu fase Vegetatif) |
| `npk_chemical` | Pupuk NPK Mutiara | Anorganik | `26` | `+35 / +45 / +45` | `-0.20` | `+5` | `+1` | `gen_boost = true` (pacu fase Generatif) |

- **Beban Kimia (`chem_load`)**: pemakaian pupuk anorganik menambah `+1 chem_load`; pada `chem_load >= 3` skor lingkungan turun **`-8`**. Pupuk organik & istirahat bera menurunkan `chem_load` sebesar `-1`.

---

## 3. Rumus Cuaca, Produktivitas Lingkungan & Kesehatan

### 3.1 Pengali Cuaca (`weather_growth_mod()`)
| Cuaca / Kondisi | `score_delta` | `rate_mult` | Keterangan |
|---|---|---|---|
| `clear` (selain `Dingin`) | `+8` | `1.15` | Sinar matahari optimal |
| `clear` (`Dingin`) | `+2` | `0.92` | Dingin membatasi laju tumbuh |
| `rain` | `+6` | `1.08` | Air alami tercukupi |
| `fog` | `-6` | `0.85` | Cahaya berkurang |
| `wind` | `-4` | `0.92` | Stres ringan |
| `snow` | `-14` | `0.70` | Tumbuh melambat |
| `drought` / `dry` | `-16` | `0.72` | Kemarau panas, penguapan tinggi |

### 3.2 Skor Lingkungan (`0–100`) & Dampak Panen
- Basis skor **`72`**, dihitung dari cuaca, kecocokan musim (`+10`/`-12`) & tanah (`+6`/`-8`), kelembapan (`+8`/`-14`/`-16`), nutrisi spesifik fase (`+8..+10`/`-10..-12`), pH (`+6`/`-10`), kesehatan (`-8`/`-18`), gulma (`-6 × weed_level`), ancaman aktif (`-20..-26`), beban kimia (`-8`), bahan organik (`+5`), serta sistem pertanaman (`+6`/`-6`).
- **Tier & Dampak Panen (`harvest()`)**:
  - `Prima` (`avg >= 85` & `health >= 80`): **`+1` hasil** dan **`+1★`**.
  - `Baik` (`60–84`) / `Menurun` (`35–59`): netral.
  - `Kritis` (`avg < 35` atau `health < 30`): **`-1` hasil** (min `1`) dan **`-1★`**.
- **Perubahan Kesehatan Malam (`end_day()`)**:
  - Tidak disiram & `pre_evap_moist < 30%`: `-12` (`-16` saat kemarau).
  - Siram kurang dari `water_need`: `-8`.
  - Genangan `moisture > 85%` tanpa drainase: `-15`.
  - Gulma: `-6 × weed_level`.
  - Nutrisi fase kritis (`N < 40` di Vegetatif / rata-rata `P/K < 40` di Generatif): `-8`.
  - Ancaman aktif: `-14` hingga `-22` (rincian per ancaman di [`PEST_AND_DISEASE_ECOLOGY.md`](./PEST_AND_DISEASE_ECOLOGY.md)).
  - Terawat (disiram, tanpa ancaman, `env_score >= 70`): **`+10`**.
  - Jika `health <= 0`, tanaman **layu** (`_clear_crop_state()`).

---

## 4. Antarmuka (`CropCareOverlay`), Visual & Persistensi

- **Overlay `Perawatan Tanaman` (`K`)** ([`crop_care_overlay.gd`](../godot/scripts/ui/crop_care_overlay.gd), `1140×650`): awalnya 2 tab (*Pantau & Kesehatan* + *Toko Pupuk & Obat*), diperluas menjadi **3 tab** (+ *Panduan Hama*).
- **Visual `WorldView`** ([`world_view.gd`](../godot/scripts/world/world_view.gd)): bar kesehatan mini di atas tanaman (`health < 85` atau terserang), titik perisai biru-hijau, dan kilau emas pada fase Pematangan (`stage >= 3`).
- **Aset Sintetis (`sprite_db.gd`)**: `icon_liquid_compost`, `icon_urea`, `icon_npk_chemical`, `icon_pesticide_bio`, `icon_fungicide`, `icon_crop_care` (serta `icon_rat_trap` pada tahap ekologi ancaman).
- **Skema Simpanan (`FarmField.to_dict()` elemen ke-12 `ext`)**: `health`, `age_days`, `day_growth_pct`, `env_score_sum`, `env_score_days`, `pest_shield_days`, `disease_shield_days`, `chem_load`, `organic_boost_days`, `last_fert_kind` (100% mundur-kompatibel untuk save lama).
- **Pengujian**: `_test_crop_growth_and_maintenance()` di [`run_tests.gd`](../godot/tests/run_tests.gd) + screenshot Visual QA `23_crop_care_monitor.png` & `24_crop_care_shop.png`.
