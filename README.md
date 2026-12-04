# Benchmark Presisi Model (trial_model_app)

Aplikasi Flutter untuk menguji model klasifikasi hama padi (MobileNetV3-Small, 4 kelas)
langsung di perangkat Android, memakai ONNX Runtime. Aplikasi membandingkan **empat varian
presisi** dari model yang sama dan menghasilkan laporan akurasi, kecepatan, ukuran, memori,
serta **laporan per gambar** untuk keperluan pengujian.

| Varian | Keterangan |
|--------|------------|
| fp32   | Presisi penuh, dipakai sebagai acuan |
| fp16   | Setengah presisi |
| int8   | Kuantisasi statis 8-bit (PTQ) |
| int16  | Kuantisasi statis 16-bit |

Kelas: `penggerek_batang`, `wereng_batang_cokelat`, `walang_sangit`, `bukan_hama`.

Model berasal dari proyek [`../training-model`](../training-model) (folder
`train/outputs/mobilenet_v3_small/onnx_precisions/`). Gambar uji di `assets/test_images/`
adalah **split test** dari dataset yang sama (652 gambar), sehingga angka di aplikasi dapat
dibandingkan langsung dengan laporan evaluasi Python.

## Kebutuhan

- Flutter SDK (Dart `^3.14`), Android SDK, dan `adb` di `PATH`
- Emulator atau HP Android (debug build; `run-as` harus diizinkan)
- Python 3 (hanya untuk `scripts/run_isolated.py`, tanpa paket tambahan)

## Menjalankan aplikasi

```bash
flutter pub get
flutter emulators --launch Medium_Phone_API_37.0   # atau colok HP dengan USB debugging
adb devices                                        # pastikan perangkat terdeteksi
flutter run -d <id-perangkat>
```

Jalankan otomatis saat start (tanpa menekan tombol):

```bash
flutter run -d <id-perangkat> --dart-define=AUTORUN=true
```

> Latensi dan memori di **emulator tidak mewakili HP asli**. Gunakan HP untuk angka yang
> akan dilaporkan.

## Cara pakai (UI)

Aplikasi punya tiga tab:

1. **Jalankan**: pilih jumlah thread CPU (1/2/4) dan jumlah pengukuran latensi
   (30/100/300), lalu tekan *Jalankan benchmark*. Progres dan tahap yang sedang berjalan
   ditampilkan; setelah selesai aplikasi pindah ke tab Ringkasan.
2. **Ringkasan**: satu kartu per varian berisi akurasi (dengan selang kepercayaan 95%),
   ukuran berkas, waktu muat, latensi median dan p95, RSS puncak, kecocokan terhadap fp32,
   dan recall per kelas. Path berkas hasil dapat disalin.
3. **Per Gambar**: daftar semua gambar uji dengan thumbnail. Dapat dicari berdasarkan nama,
   difilter per varian, per kelas asli, dan per status (*Semua / Salah / Beda dari fp32 /
   Ditolak ambang*). Ketuk gambar untuk melihat foto besar, prediksi, probabilitas tiap
   kelas, dan latensi di setiap varian.

## Berkas hasil

Setiap benchmark dari tombol menulis tiga berkas di folder dokumen aplikasi (path ditampilkan
di tab Ringkasan):

| Berkas | Isi |
|--------|-----|
| `benchmark_<stamp>.json` | Laporan lengkap, termasuk `per_image` |
| `benchmark_<stamp>.csv` | Ringkasan satu baris per varian |
| `per_image_<stamp>.csv` | Laporan per gambar |

Kolom `per_image_<stamp>.csv` (satu baris per gambar × varian):

`image, precision, true_index, true_label, pred_index, pred_label, correct, confidence,
calibrated_confidence, accepted, prob_<kelas>…, latency_ms, agrees_with_fp32`

- `confidence`: probabilitas kelas terprediksi dari model.
- `calibrated_confidence` dan `accepted`: memakai temperature scaling dan ambang dari
  `assets/labels.json` (`p_kal = softmax(log(p)/T)`; ditolak bila di bawah ambang). Nilainya
  sama dengan `*_predictions.csv` dari evaluasi Python.
- `latency_ms`: satu kali inferensi pada gambar itu, **tanpa warm-up**, sehingga lebih
  berisik daripada median 100 iterasi. Pakai untuk mencari gambar yang janggal, bukan untuk
  membandingkan presisi.

Mengambil berkas dari emulator/HP (build debug):

```bash
adb exec-out run-as com.example.app_example_model cat app_flutter/per_image_<stamp>.csv > per_image.csv
```

## Benchmark terisolasi (disarankan untuk angka memori)

Bila semua varian dijalankan dalam satu proses, RSS bercampur antar varian. Skrip
`scripts/run_isolated.py` menjalankan **satu varian per proses** lewat adb
(force-stop → tulis `bench_config.json` → start → tunggu hasil → tarik), lalu menghitung
kecocokan terhadap fp32.

```bash
# semua varian, thread 1/2/4, 300 iterasi
python scripts/run_isolated.py

# contoh lebih ringan
python scripts/run_isolated.py --serial emulator-5554 --threads 2 --iterations 100 --repeats 1
python scripts/run_isolated.py --variants fp32 int8 --repeats 3 --cooldown 30
```

Opsi: `--serial`, `--variants`, `--threads`, `--iterations`, `--warmup`, `--repeats`
(saran ≥ 3 di HP asli), `--cooldown` (jeda antar run agar HP tidak panas), `--timeout`,
`--out`.

Keluaran di `results/`:

| Berkas | Isi |
|--------|-----|
| `isolated_<stamp>.json` | Ringkasan semua run (tanpa prediksi mentah) |
| `isolated_<stamp>.csv` | Satu baris per run |
| `isolated_<stamp>_per_image.csv` | Laporan per gambar semua run, plus `agrees_with_fp32` |
| `isolated_<stamp>_full.json` | Lengkap, termasuk `predictions` dan `probs` |

Aplikasi harus sudah terpasang dari kode terbaru (`flutter run` atau `flutter install`)
sebelum skrip ini dipakai; jika tidak, hasil tidak memuat data per gambar. Jika konfigurasi
tidak valid, aplikasi menulis `{"error": …}` ke berkas hasil sehingga skrip langsung
melaporkannya, bukan menunggu timeout.

## Struktur kode

```
lib/
  main.dart, app.dart
  core/        theme/app_theme.dart, utils/{math_utils,csv}.dart
  data/
    models/    variant, bench_config, test_image, labels_meta,
               variant_result, bench_report
    services/  test_image_loader, ort_inference, report_exporter,
               isolated_launcher
  domain/      benchmark_runner.dart       logika benchmark, tanpa UI
  features/benchmark/
    benchmark_controller.dart              state (ChangeNotifier)
    benchmark_page.dart                    tiga tab + navigasi
    tabs/      run_tab, summary_tab, images_tab
    widgets/   section_card, image_detail_sheet
scripts/run_isolated.py                    benchmark terisolasi lewat adb
assets/        labels.json, models/*.onnx, test_images/
results/       hasil benchmark yang sudah dijalankan
```

Alur: `BenchmarkPage` mendengarkan `BenchmarkController`; controller memanggil
`BenchmarkRunner`, yang memakai `TestImageLoader` dan `OrtInference`; hasil disusun menjadi
`BenchReport` dan ditulis oleh `ReportExporter`. Tidak ada paket state management tambahan.

## Metodologi pengukuran

- Praproses: decode, resize bilinear 224×224, RGB, nilai piksel 0–255, tata letak NCHW.
  Normalisasi ImageNet sudah ada di dalam graf ONNX.
- Latensi: `OrtValue.fromList` + `session.run` + baca output (end-to-end sisi Dart),
  **tanpa** decode/resize. Default: 10× warm-up, 100× ukur, 2 thread.
- Akurasi: satu lintasan atas seluruh gambar uji; selang kepercayaan Wilson 95%.
- Kecocokan vs fp32: persentase gambar dengan argmax sama, dan selisih probabilitas maksimum.
- Mode terisolasi mengambil RSS sebelum lintasan akurasi, agar tidak terpengaruh 652 gambar
  yang dimuat.

## Menyalin model baru dari training-model

Jika model dilatih ulang, salin keempat berkas ke `assets/models/` dengan nama:

```
mobilenet_v3_small_fp32.onnx
mobilenet_v3_small_fp16.onnx
mobilenet_v3_small_int8.onnx
mobilenet_v3_small_int16.onnx
```

Perbarui juga `assets/labels.json` (berisi temperature dan ambang kalibrasi) dari
`train/outputs/mobilenet_v3_small/labels.json`, lalu jalankan ulang benchmark.

## Tes dan analisis

```bash
flutter analyze
flutter test
```
