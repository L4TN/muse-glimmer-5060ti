#!/usr/bin/env python3
"""Aggregate bel-server --glimmer-trace lines by phase: committed tok/s and DFlash-2 acceptance.

usage: python3 bench/rounds_by_phase.py ~/llm-muse/bel-server.log [--last N]
Throughput = committed tokens / total round time (engine-side, excludes HTTP), as defined upstream.
Acceptance = accepted draft tokens / offered draft tokens (width).
"""
import collections, re, sys

path = sys.argv[1] if len(sys.argv) > 1 else "bel-server.log"
last = int(sys.argv[sys.argv.index("--last") + 1]) if "--last" in sys.argv else 0
rows = [l for l in open(path, errors="replace") if l.startswith("glimmer_round:")]
if last:
    rows = rows[-last:]
agg = collections.defaultdict(lambda: [0, 0.0, 0, 0, 0, 0.0])
for l in rows:
    d = dict(re.findall(r"(\w+)=([\w.]+)", l))
    for key in (d.get("phase", "?"), "ALL"):
        a = agg[key]
        a[0] += int(d["committed"]); a[1] += float(d["total_ms"]); a[2] += int(d["accepted"])
        a[3] += int(d["width"]); a[4] += 1; a[5] += float(d["verify_ms"])
print(f"{'phase':12s} {'rounds':>6s} {'commit':>7s} {'tok/s':>7s} {'accept':>7s} {'commit/rd':>9s} {'verify_ms':>9s}")
for k, (c, ms, acc, w, n, v) in sorted(agg.items(), key=lambda kv: kv[0] == "ALL"):
    print(f"{k:12s} {n:6d} {c:7d} {c / ms * 1000:7.1f} {acc / max(w, 1):7.2f} {c / n:9.2f} {v / n:9.1f}")
