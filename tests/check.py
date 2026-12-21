"""Check the invariants of a run without relying on fixed timings or file sizes."""
import csv
import sys
from pathlib import Path


def read(name, *keys):
    with (directory / name).open(encoding="utf-8", newline="") as file:
        rows = list(csv.DictReader(file))
    indexed = {tuple(row[k] for k in keys): row for row in rows}
    assert len(rows) == len(indexed), f"Duplicate measurements in {name}"
    return indexed


directory = Path(sys.argv[1] if len(sys.argv) > 1 else "results")
heap = read("experiment-01.csv", "scenario", "phase")
assert len(heap) == 9
for scenario in ("control", "vacuum", "vacuum_full"):
    before = heap[scenario, "baseline"]
    loaded = heap[scenario, "after_workload"]
    after = heap[scenario, "after_maintenance"]
    assert int(before["live_rows"]) == 100_000
    assert int(loaded["live_rows"]) == int(after["live_rows"]) == 80_000
    assert int(loaded["heap_bytes"]) > int(before["heap_bytes"])
    if scenario == "control":
        assert int(after["dead_rows"]) > 0
    else:
        assert int(after["dead_rows"]) == 0
    if scenario == "vacuum":
        assert after["heap_bytes"] == loaded["heap_bytes"]
        assert float(after["free_percent"]) > float(loaded["free_percent"])
    elif scenario == "vacuum_full":
        assert int(after["heap_bytes"]) < int(loaded["heap_bytes"])

tree = read("experiment-02.csv", "phase")
assert len(tree) == 3
assert int(tree["baseline",]["live_rows"]) == 100_000
a, b = tree["after_insert",], tree["after_reindex",]
assert int(a["live_rows"]) == int(b["live_rows"]) == 130_000
assert a["heap_bytes"] == b["heap_bytes"]
for metric in ("index_bytes", "leaf_pages", "leaf_fragmentation"):
    assert float(a[metric]) > float(b[metric]), metric
assert float(a["avg_leaf_density"]) < float(b["avg_leaf_density"])
print("OK: heap, VACUUM, VACUUM FULL, B-tree, REINDEX")
