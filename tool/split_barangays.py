import gzip
import json
from pathlib import Path


SOURCE_PATH = Path("tool/source/barangays.full.json")
OUTPUT_DIR = Path("lib/data/barangays")


def main() -> None:
    if not SOURCE_PATH.exists():
        raise FileNotFoundError(
            f"Expected source dataset at {SOURCE_PATH}. "
            "Place the full barangays JSON there before regenerating shards."
        )

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    data = json.loads(SOURCE_PATH.read_text(encoding="utf-8"))
    shards: dict[str, list[dict[str, object]]] = {}

    for row in data:
        province_code = str(row["provinceCode"])
        shards.setdefault(province_code, []).append(row)

    for old_shard in OUTPUT_DIR.glob("*.json.gz"):
        old_shard.unlink()

    for province_code, rows in shards.items():
        payload = json.dumps(
            rows,
            ensure_ascii=False,
            separators=(",", ":"),
        ).encode("utf-8")

        with gzip.open(
            OUTPUT_DIR / f"{province_code}.json.gz",
            "wb",
            compresslevel=9,
        ) as output_file:
            output_file.write(payload)

    print(f"Wrote {len(shards)} shard files to {OUTPUT_DIR}")


if __name__ == "__main__":
    main()
