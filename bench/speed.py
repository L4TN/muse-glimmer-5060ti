#!/usr/bin/env python3
"""Short decode benchmark for any OpenAI-compatible server that reports llama.cpp "timings" (stdlib only).

Three prompts (code, reasoning, prose), 3 runs each, real sampling (temperature 1.0 / top_p 0.95 / top_k 64).
Prints the median decode tok/s and wall time, and appends JSON to speed.jsonl next to this script.
Equal runs differ by about 10-15%, so do not read smaller gaps as a win.

  python3 bench/speed.py my-label
  python3 bench/speed.py my-label --temp 0 --port 18080
"""
import argparse, http.client, json, os, statistics, subprocess, time

PROMPTS = {
    "code": ("low", 1200, "Write a complete Python 3 module lru.py implementing a thread-safe LRU cache class "
                          "with get/put/delete, type hints and docstrings, followed by a unittest test class "
                          "covering eviction order, updates and deletes. Output only the code in one block."),
    "reason": ("xhigh", 1200, "A train leaves city A at 08:10 at 72 km/h; another leaves city B, 340 km away, at "
                              "08:55 at 88 km/h towards A. At what time and at what distance from A do they meet? "
                              "Then generalise the formula."),
    "prose": ("low", 700, "Explique em portugues, em cerca de 350 palavras, como funciona a decodificacao "
                          "especulativa em modelos de linguagem, para um publico leigo."),
}
ap = argparse.ArgumentParser()
ap.add_argument("label")
ap.add_argument("--host", default="127.0.0.1")
ap.add_argument("--port", type=int, default=18080)
ap.add_argument("--temp", type=float, default=1.0)
ap.add_argument("--reps", type=int, default=3)
a = ap.parse_args()
SAMPLING = {"temperature": 0} if a.temp == 0 else {"temperature": a.temp, "top_p": 0.95, "top_k": 64}


def run(effort, max_tokens, prompt):
    body = {"messages": [{"role": "user", "content": prompt}], "max_tokens": max_tokens, "stream": False,
            "reasoning_effort": effort, **SAMPLING}
    c = http.client.HTTPConnection(a.host, a.port, timeout=900)
    t0 = time.perf_counter()
    c.request("POST", "/v1/chat/completions", json.dumps(body), {"Content-Type": "application/json"})
    r = c.getresponse()
    raw = r.read()
    c.close()
    if r.status != 200:
        raise SystemExit("HTTP %d: %r" % (r.status, raw[:300]))
    t = json.loads(raw).get("timings") or {}
    return (t.get("predicted_per_second") or 0.0, t.get("predicted_n") or 0, time.perf_counter() - t0,
            t.get("draft_n") or 0, t.get("draft_n_accepted") or 0)


def vram():
    try:
        return int(subprocess.check_output(["nvidia-smi", "--query-gpu=memory.used",
                                            "--format=csv,noheader,nounits"]).split()[0])
    except Exception:
        return -1


run("low", 32, "hi")  # warm-up, not counted
res, vmax = {}, 0
for name, (effort, mt, prompt) in PROMPTS.items():
    runs = []
    for _ in range(a.reps):
        runs.append(run(effort, mt, prompt))
        vmax = max(vmax, vram())
    res[name] = {"tps": round(statistics.median(r[0] for r in runs), 1),
                 "wall_s": round(statistics.median(r[2] for r in runs), 1),
                 "tokens": int(statistics.median(r[1] for r in runs))}
    drafted = sum(r[3] for r in runs)
    res[name]["accept_pct"] = round(100 * sum(r[4] for r in runs) / drafted, 1) if drafted else None
print("%-20s " % a.label + " | ".join("%s %.1f tok/s %.1fs%s" % (k, v["tps"], v["wall_s"],
      "" if v["accept_pct"] is None else " (%.0f%% accepted)" % v["accept_pct"]) for k, v in res.items()) +
      " | vram %d MiB" % vmax)
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "speed.jsonl"), "a") as f:
    f.write(json.dumps({"label": a.label, "temp": a.temp, **res, "vram": vmax, "ts": time.time()}) + "\n")
