#!/usr/bin/env python3
"""Jalankan benchmark SATU VARIAN PER PROSES lewat adb, lalu gabungkan hasilnya.

Tiap kombinasi (thread, varian, ulangan) dijalankan di proses app yang baru
(force-stop -> tulis bench_config.json -> start -> tunggu file hasil -> tarik).
Dengan begitu memori (RSS) tidak tercampur antar varian dan tiap run mulai dari
kondisi yang sama. Kecocokan terhadap fp32 dihitung di sini dari prediksi tiap run.

Syarat: app debug sudah terpasang (flutter run / flutter install), perangkat
terhubung lewat adb, dan `run-as` diizinkan (build debug).

Contoh:
  python scripts/run_isolated.py                       # semua varian, thread 1 2 4, 300 iterasi
  python scripts/run_isolated.py --threads 2 --iterations 100 --repeats 1
  python scripts/run_isolated.py --serial emulator-5554 --variants fp32 int8
"""
import argparse
import csv
import json
import statistics
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

PKG = "com.example.app_example_model"
ACTIVITY = f"{PKG}/.MainActivity"
APP_DIR = "app_flutter"  # getApplicationDocumentsDirectory() di Android
ALL_VARIANTS = ["fp32", "fp16", "int8", "int16"]


class Adb:
    def __init__(self, serial):
        self.base = ["adb"] + (["-s", serial] if serial else [])

    def run(self, *args, check=True, binary=False):
        p = subprocess.run(self.base + list(args), capture_output=True)
        if check and p.returncode != 0:
            raise RuntimeError(f"adb {' '.join(args)} gagal: {p.stderr.decode(errors='replace')}")
        return p.stdout if binary else p.stdout.decode(errors="replace")

    def shell(self, cmd, **kw):
        return self.run("shell", cmd, **kw)

    def runas(self, cmd, **kw):
        return self.run("shell", f"run-as {PKG} {cmd}", **kw)


def device_info(adb):
    def prop(k):
        return adb.shell(f"getprop {k}", check=False).strip()
    return {
        "model": prop("ro.product.model"),
        "manufacturer": prop("ro.product.manufacturer"),
        "soc": prop("ro.soc.model") or prop("ro.board.platform"),
        "abi": prop("ro.product.cpu.abi"),
        "android": prop("ro.build.version.release"),
        "sdk": prop("ro.build.version.sdk"),
        "is_emulator": prop("ro.kernel.qemu") == "1" or "emu" in prop("ro.hardware"),
    }


def battery(adb):
    out = adb.shell("dumpsys battery", check=False)
    info = {}
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("temperature:"):
            info["temp_c"] = int(line.split(":")[1]) / 10
        elif line.startswith("level:"):
            info["level"] = int(line.split(":")[1])
    return info


def run_one(adb, variant, threads, iterations, warmup, timeout):
    out_name = f"iso_{variant}_t{threads}_{int(time.time() * 1000)}.json"
    adb.shell(f"am force-stop {PKG}")
    cfg = json.dumps({"variant": variant, "threads": threads, "iterations": iterations,
                      "warmup": warmup, "out": out_name})
    tmp = Path(__file__).with_name("_bench_config.tmp.json")
    tmp.write_text(cfg)
    try:
        adb.run("push", str(tmp), "/data/local/tmp/bench_config.json")
    finally:
        tmp.unlink(missing_ok=True)
    adb.runas(f"cp /data/local/tmp/bench_config.json {APP_DIR}/bench_config.json")
    adb.shell("rm /data/local/tmp/bench_config.json", check=False)

    t0 = time.time()
    adb.shell(f"am start -n {ACTIVITY}")
    while time.time() - t0 < timeout:
        time.sleep(3)
        exists = adb.runas(f"ls {APP_DIR}/{out_name}", check=False)
        if out_name in exists:
            time.sleep(1)  # pastikan penulisan selesai
            data = adb.run("exec-out", f"run-as {PKG} cat {APP_DIR}/{out_name}", binary=True)
            adb.runas(f"rm {APP_DIR}/{out_name}", check=False)
            adb.shell(f"am force-stop {PKG}")
            res = json.loads(data.decode("utf-8"))
            if "error" in res:
                raise RuntimeError(f"app melaporkan error: {res['error']}")
            return res
    adb.shell(f"am force-stop {PKG}")
    raise TimeoutError(f"{variant} t{threads}: tidak ada hasil dalam {timeout}s")


def write_per_image(path, runs):
    """Laporan per gambar: satu baris per (thread, ulangan, varian, gambar), plus kecocokan vs fp32."""
    rows = []
    for r in runs:
        base = next((x for x in runs if x["precision"] == "fp32"
                     and x["config"]["intra_op_threads"] == r["config"]["intra_op_threads"]
                     and x["repeat"] == r["repeat"]), None)
        for i, row in enumerate(r.get("per_image", [])):
            row = dict(row)
            row["threads"] = r["config"]["intra_op_threads"]
            row["repeat"] = r["repeat"]
            row["agrees_with_fp32"] = "" if base is None else row["pred_index"] == base["predictions"][i]
            rows.append(row)
    if not rows:
        return
    with open(path, "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--serial", help="serial adb (kosong = satu-satunya perangkat)")
    ap.add_argument("--variants", nargs="+", default=ALL_VARIANTS, choices=ALL_VARIANTS)
    ap.add_argument("--threads", nargs="+", type=int, default=[1, 2, 4])
    ap.add_argument("--iterations", type=int, default=300)
    ap.add_argument("--warmup", type=int, default=10)
    ap.add_argument("--repeats", type=int, default=1, help="ulang tiap kombinasi (saran: >=3 di HP asli)")
    ap.add_argument("--cooldown", type=int, default=20, help="jeda antar run (detik) agar HP tidak panas")
    ap.add_argument("--timeout", type=int, default=900, help="batas waktu tiap run (detik)")
    ap.add_argument("--out", default=str(Path(__file__).resolve().parent.parent / "results"))
    args = ap.parse_args()

    adb = Adb(args.serial)
    dev = device_info(adb)
    print("Perangkat:", dev)
    if dev["is_emulator"]:
        print("PERINGATAN: ini emulator; latensi dan memori TIDAK mewakili HP asli.")

    runs = []
    plan = [(t, rep, v) for t in args.threads for rep in range(args.repeats) for v in args.variants]
    for i, (t, rep, v) in enumerate(plan, 1):
        b = battery(adb)
        print(f"[{i}/{len(plan)}] {v} thread={t} ulangan={rep + 1} suhu_baterai={b.get('temp_c')}C ...", flush=True)
        res = run_one(adb, v, t, args.iterations, args.warmup, args.timeout)
        res["repeat"] = rep + 1
        res["battery_before"] = b
        runs.append(res)
        print(f"    median={res['latency_ms_median']} ms  p95={res['latency_ms_p95']} ms  "
              f"akurasi={res['accuracy']}  RSS puncak={res['memory_mb']['rss_peak_before_accuracy_pass']} MB")
        if i < len(plan):
            time.sleep(args.cooldown)

    # Kecocokan vs fp32 (acuan: fp32 pada thread & ulangan yang sama bila ada).
    ref = {}
    for r in runs:
        if r["precision"] == "fp32":
            ref[(r["config"]["intra_op_threads"], r["repeat"])] = r
    any_ref = next(iter(ref.values()), None)
    for r in runs:
        base = ref.get((r["config"]["intra_op_threads"], r["repeat"])) or any_ref
        if base is None:
            continue
        n = len(r["predictions"])
        r["argmax_agreement_vs_fp32"] = round(
            sum(a == b for a, b in zip(r["predictions"], base["predictions"])) / n, 4)
        r["max_prob_diff_vs_fp32"] = round(max(
            abs(a - b) for pa, pb in zip(r["probs"], base["probs"]) for a, b in zip(pa, pb)), 4)

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    full = {"device": dev, "args": vars(args), "runs": runs}
    (out_dir / f"isolated_{stamp}_full.json").write_text(json.dumps(full))
    slim = [{k: v for k, v in r.items() if k not in ("predictions", "probs", "per_image")} for r in runs]
    write_per_image(out_dir / f"isolated_{stamp}_per_image.csv", runs)
    (out_dir / f"isolated_{stamp}.json").write_text(json.dumps(
        {"device": dev, "args": vars(args), "runs": slim}, indent=2))

    cols = ["precision", "threads", "repeat", "size_mb", "load_ms", "latency_ms_median", "latency_ms_p95",
            "rss_after_model_load", "rss_peak", "model_load_delta", "inference_delta",
            "accuracy", "accuracy_ci95_low", "accuracy_ci95_high", "argmax_agreement_vs_fp32",
            "max_prob_diff_vs_fp32"]
    with open(out_dir / f"isolated_{stamp}.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(cols)
        for r in runs:
            m = r["memory_mb"]
            w.writerow([r["precision"], r["config"]["intra_op_threads"], r["repeat"], r["size_mb"], r["load_ms"],
                        r["latency_ms_median"], r["latency_ms_p95"], m["rss_after_model_load"],
                        m["rss_peak_before_accuracy_pass"], m["model_load_delta"], m["inference_delta"],
                        r["accuracy"], r["accuracy_ci95_low"], r["accuracy_ci95_high"],
                        r.get("argmax_agreement_vs_fp32", ""), r.get("max_prob_diff_vs_fp32", "")])

    print("\nRingkasan (median antar ulangan):")
    print(f"{'presisi':<7}{'thr':>4}{'MB':>7}{'muat ms':>9}{'median':>8}{'p95':>8}{'RSS muat':>10}{'RSS puncak':>11}{'akurasi':>9}{'cocok':>8}")
    groups = {}
    for r in runs:
        groups.setdefault((r["config"]["intra_op_threads"], r["precision"]), []).append(r)
    for (t, p), rs in sorted(groups.items(), key=lambda kv: (kv[0][0], ALL_VARIANTS.index(kv[0][1]))):
        med = lambda f: statistics.median(f(x) for x in rs)
        print(f"{p:<7}{t:>4}{rs[0]['size_mb']:>7.2f}{med(lambda x: x['load_ms']):>9.0f}"
              f"{med(lambda x: x['latency_ms_median']):>8.2f}{med(lambda x: x['latency_ms_p95']):>8.2f}"
              f"{med(lambda x: x['memory_mb']['model_load_delta']):>10.1f}"
              f"{med(lambda x: x['memory_mb']['rss_peak_before_accuracy_pass']):>11.1f}"
              f"{rs[0]['accuracy'] * 100:>8.1f}%{rs[0].get('argmax_agreement_vs_fp32', 0) * 100:>7.1f}%")
    print(f"\nTersimpan di {out_dir}\\isolated_{stamp}.(json|csv|_full.json)")


if __name__ == "__main__":
    sys.exit(main())
