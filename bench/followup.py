#!/usr/bin/env python3
"""One long read with three hidden codes, then follow-up turns in the same conversation, the way an agent uses it.

  python3 bench/followup.py my-label 236000      # tokens of synthetic text, ~5 min
"""
import http.client, json, random, subprocess, sys, time
label, size = sys.argv[1], int(sys.argv[2])
W = ("river stone market window silver garden bridge letter engine forest candle harbor paper mountain signal "
     "ledger tenant queue worker session audit policy metric vector").split()
rnd = random.Random(time.time_ns())
lines = ["Note %d: the %s near the %s %s was %s." % (i, *(rnd.choice(W) for _ in range(4))) for i in range(size // 14)]
sec = {p: "%06d" % rnd.randrange(10 ** 6) for p in ("Zebra", "Falcon", "Otter")}
for (p, c), pos in zip(sec.items(), (0.05, 0.5, 0.95)):
    lines.insert(int(len(lines) * pos), "Important: the vault code of project %s is %s." % (p, c))
msgs = [{"role": "user", "content": "\n".join(lines) + "\n\nWhat are the vault codes of projects Zebra, Falcon and Otter? Numbers only."}]


def turn(max_tokens):
    c = http.client.HTTPConnection("127.0.0.1", 18080, timeout=3600)
    t0 = time.perf_counter()
    c.request("POST", "/v1/chat/completions", json.dumps({"messages": msgs, "max_tokens": max_tokens, "stream": False,
              "reasoning_effort": "low"}), {"Content-Type": "application/json"})
    r = c.getresponse(); raw = r.read()
    if r.status != 200:
        sys.exit("HTTP %d %r" % (r.status, raw[:300]))
    d = json.loads(raw); m = d["choices"][0]["message"]
    msgs.append({"role": "assistant", "content": m.get("content") or ""})
    return m.get("content") or "", d.get("timings") or {}, d["usage"]["completion_tokens"], time.perf_counter() - t0


a, t, n, w = turn(400)
print("%s: %d tokens lidos a %.0f tok/s (%.0fs), codigos %d/3" % (label, t.get("prompt_n", 0), t.get("prompt_per_second", 0),
      t.get("prompt_ms", 0) / 1000, sum(c in a for c in sec.values())), flush=True)
for kind, q in (("codigo", "Now ignore the notes. Write a complete Python 3 module lru.py implementing a thread-safe LRU cache class with get/put/delete, "
                 "type hints and docstrings, followed by a unittest test class. Output only the code in one block."),
                ("prosa", "Agora explique em portugues, em cerca de 350 palavras, como funciona a decodificacao especulativa em modelos de linguagem, "
                 "para um publico leigo."),
                ("codigo2", "Now write a TypeScript event emitter with typed events, once, off and wildcard listeners, plus tests. Output only the code.")):
    msgs.append({"role": "user", "content": q})
    a, t, n, w = turn(700)
    print("  %-8s %.1f tok/s | %d tokens, %.1fs no total | releu %d, reaproveitou %d" % (kind, t.get("predicted_per_second", 0), n, w,
          t.get("prompt_n", 0), t.get("cache_n", 0)), flush=True)
print("  VRAM", subprocess.check_output(["nvidia-smi", "--query-gpu=memory.used,memory.free", "--format=csv,noheader"]).decode().strip())
