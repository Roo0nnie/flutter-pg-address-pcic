#!/usr/bin/env python3
"""Regenerate the bundled address JSON assets from the three PCIC CSV files.

Inputs (default: tool/source/csv/):
  Province 01272026.csv       ProvinceID,RegionNo,provinceCode,provinceName
  Municipality 01272026.csv   MunicipalityID,RegionNo,provinceCode,municipalityCode,municipalityName
  Barangay 01272026.csv       barangayID,RegionNo,barangayCode,barangayName,provinceCode,municipalityCode

Outputs (lib/data/):
  provinces.json, municipalities.json, barangays/<provinceCode>.json.gz

Rules
  * Row set, codes, ids and names come from the CSVs exactly; nothing is added,
    dropped, deduplicated or "corrected".
  * Text is decoded per field: strict UTF-8 first, otherwise cp1252/latin-1
    (a lone 0xD1 byte is a Latin-1 "N-tilde"). Double-encoded UTF-8 such as
    "Ã‘" is repaired back to "Ñ". Output is UTF-8 with real "Ñ" characters.
  * Only leading/trailing whitespace (including tabs) is trimmed from names.
  * Fields the CSVs do not carry (da_* names, districtNo, regionCode,
    regionSubCode, region, dry/wet..., isActive) are carried over by id from the
    existing assets when the same id exists there, otherwise "NULL"/defaults.
  * provinceName / municipalityName denormalised into municipality and barangay
    rows come from the strict CSV join (RegionNo + provinceCode [+ municipalityCode]);
    "NULL" when that parent row does not exist in the same RegionNo.
  * Barangays are sharded by provinceCode, as before.

Usage: python tool/generate_assets_from_csv.py [--csv-dir DIR] [--data-dir DIR]
"""
import argparse
import collections
import csv
import gzip
import io
import json
import re
import sys
from pathlib import Path

EXPECTED = {"provinces": 1106, "municipalities": 22416, "barangays": 538996}
CSV_NAMES = {
    "provinces": "Province 01272026.csv",
    "municipalities": "Municipality 01272026.csv",
    "barangays": "Barangay 01272026.csv",
}
MOJI_RE = re.compile("[ÃÂâ]")
stats = collections.Counter()


def decode_field(raw: bytes) -> str:
    try:
        text = raw.decode("utf-8")
        stats["utf8_fields_with_non_ascii"] += any(ord(c) > 127 for c in text)
    except UnicodeDecodeError:
        try:
            text = raw.decode("cp1252")
        except UnicodeDecodeError:
            text = raw.decode("latin-1")
        stats["single_byte_fields_with_non_ascii"] += 1
    for _ in range(3):  # repair (double-)encoded UTF-8: "Ã‘" -> "Ñ"
        if not MOJI_RE.search(text):
            break
        fixed = None
        for codec in ("cp1252", "latin-1"):
            try:
                fixed = text.encode(codec).decode("utf-8")
                break
            except (UnicodeEncodeError, UnicodeDecodeError):
                continue
        if fixed is None:
            break
        if fixed == text:
            break
        text = fixed
        stats["moji_repaired"] += 1
    return text.strip()


def read_csv(path: Path):
    raw = path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        raw = raw[3:]
    # latin-1 is a lossless byte<->str mapping, so csv can parse quoting and we
    # can recover each field's original bytes afterwards.
    reader = csv.reader(io.StringIO(raw.decode("latin-1"), newline=""))
    header = [decode_field(h.encode("latin-1")) for h in next(reader)]
    rows = []
    for line_no, fields in enumerate(reader, start=2):
        if not fields:
            continue
        if len(fields) != len(header):
            raise SystemExit(f"{path.name}:{line_no}: expected {len(header)} fields, got {len(fields)}")
        rows.append({h: decode_field(f.encode("latin-1")) for h, f in zip(header, fields)})
    return rows


def load_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else []


def load_old_barangays(barangay_dir: Path):
    old = {}
    if barangay_dir.exists():
        for shard in barangay_dir.glob("*.json.gz"):
            for rec in json.loads(gzip.decompress(shard.read_bytes()).decode("utf-8")):
                old[str(rec["barangayID"])] = rec
    return old


def num(value: str):
    return int(value) if re.fullmatch(r"-?\d+", value) else value


def main():
    here = Path(__file__).resolve().parent
    root = here.parent
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv-dir", default=str(here / "source" / "csv"))
    ap.add_argument("--data-dir", default=str(root / "lib" / "data"))
    args = ap.parse_args()
    csv_dir, data_dir = Path(args.csv_dir), Path(args.data_dir)
    shard_dir = data_dir / "barangays"

    provinces = read_csv(csv_dir / CSV_NAMES["provinces"])
    municipalities = read_csv(csv_dir / CSV_NAMES["municipalities"])
    barangays = read_csv(csv_dir / CSV_NAMES["barangays"])
    got = {"provinces": len(provinces), "municipalities": len(municipalities), "barangays": len(barangays)}
    if got != EXPECTED:
        raise SystemExit(f"row counts {got} differ from expected {EXPECTED}")

    old_p = {str(r["ProvinceID"]): r for r in load_json(data_dir / "provinces.json")}
    old_m = {str(r["MunicipalityID"]): r for r in load_json(data_dir / "municipalities.json")}
    old_b = load_old_barangays(shard_dir)

    prov_name = {(r["RegionNo"], r["provinceCode"]): r["provinceName"] for r in provinces}
    muni_name = {
        (r["RegionNo"], r["provinceCode"], r["municipalityCode"]): r["municipalityName"]
        for r in municipalities
    }

    def parent(name):
        return name if name is not None else "NULL"

    out_p = []
    for r in provinces:
        rec = dict(old_p.get(r["ProvinceID"]) or {
            "da_provinceName": "NULL", "regionCode": "NULL", "regionSubCode": "NULL",
            "region": "NULL", "isActive": "1"})
        rec.update({k: r[k] for k in ("ProvinceID", "RegionNo", "provinceCode", "provinceName")})
        out_p.append(rec)

    out_m = []
    for r in municipalities:
        rec = dict(old_m.get(r["MunicipalityID"]) or {
            "da_municipalityName": "NULL", "da_provinceName": "NULL", "districtNo": "NULL",
            "regionCode": "NULL", "regionSubCode": "NULL", "dry": "NULL", "wet": "NULL",
            "corndry": "NULL", "cornwet": "NULL", "isActive": "1", "": ""})
        rec.update({k: r[k] for k in ("MunicipalityID", "RegionNo", "provinceCode",
                                      "municipalityCode", "municipalityName")})
        rec["provinceName"] = parent(prov_name.get((r["RegionNo"], r["provinceCode"])))
        out_m.append(rec)

    shards = collections.defaultdict(list)
    for r in barangays:
        rec = dict(old_b.get(r["barangayID"]) or {
            "da_barangayName": "NULL", "da_provinceName": "NULL", "da_municipalityName": "NULL",
            "districtNo": "NULL", "regionCode": "NULL", "regionSubCode": "NULL",
            "region": "NULL", "isActive": 1})
        for k in ("barangayID", "RegionNo", "barangayCode", "provinceCode", "municipalityCode"):
            rec[k] = num(r[k])
        rec["barangayName"] = r["barangayName"]
        rec["provinceName"] = parent(prov_name.get((r["RegionNo"], r["provinceCode"])))
        rec["municipalityName"] = parent(
            muni_name.get((r["RegionNo"], r["provinceCode"], r["municipalityCode"])))
        shards[r["provinceCode"]].append(rec)

    def dump(obj):
        return json.dumps(obj, ensure_ascii=False, separators=(",", ":"))

    data_dir.mkdir(parents=True, exist_ok=True)
    (data_dir / "provinces.json").write_text(dump(out_p), encoding="utf-8", newline="\n")
    (data_dir / "municipalities.json").write_text(dump(out_m), encoding="utf-8", newline="\n")
    shard_dir.mkdir(parents=True, exist_ok=True)
    for code, recs in shards.items():
        payload = dump(recs).encode("utf-8")
        with open(shard_dir / f"{code}.json.gz", "wb") as fh:
            with gzip.GzipFile(fileobj=fh, mode="wb", compresslevel=9, mtime=0) as gz:
                gz.write(payload)

    stale = sorted(p.name for p in shard_dir.glob("*.json.gz") if p.name[:-8] not in shards)
    print(f"provinces={len(out_p)} municipalities={len(out_m)} barangays={sum(map(len, shards.values()))} shards={len(shards)}")
    print("decode stats:", dict(stats))
    if stale:
        print("WARNING stale shards (no CSV rows):", stale)


if __name__ == "__main__":
    sys.exit(main())
