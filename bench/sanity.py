#!/usr/bin/env python3
"""Quick sanity check (not a quality benchmark) for an OpenAI-compatible server on 127.0.0.1:18080.
8 questions with known answers, one tool call and optional needle-in-a-haystack prompts.
  python3 bench/sanity.py my-label 0               # questions + tool call
  python3 bench/sanity.py my-label 26000,100000    # also hide a code in ~26K and ~100K tokens"""
import http.client, json, random, sys, time

label = sys.argv[1]
needles = [int(x) for x in (sys.argv[2] if len(sys.argv) > 2 else "30000").split(",") if int(x)]


def chat(content, effort="low", max_tokens=1500, **extra):
    body = {"messages": [{"role": "user", "content": content}], "max_tokens": max_tokens, "stream": False,
            "reasoning_effort": effort, "temperature": 0, **extra}
    c = http.client.HTTPConnection("127.0.0.1", 18080, timeout=600)
    t0 = time.perf_counter()
    c.request("POST", "/v1/chat/completions", json.dumps(body), {"Content-Type": "application/json"})
    r = c.getresponse()
    raw = r.read()
    if r.status != 200:
        return {"content": "HTTP %d %s" % (r.status, raw[:200])}, {}, time.perf_counter() - t0
    d = json.loads(raw)
    return d["choices"][0]["message"], d.get("usage", {}), time.perf_counter() - t0


QA = [
    ("Quanto e 347 * 268? Responda so o numero.", "92996"),
    ("What is the sum of all primes below 60? Answer with the number only.", "440"),
    ("How many times does the letter r appear in 'strawberry refrigerator'? Number only.", "7"),
    ("Qual a capital da Australia? Uma palavra.", "canberra"),
    ("Evaluate in Python: sum(i*i for i in range(1,21) if i%3==0). Number only.", "819"),
    ("If 5 machines make 5 parts in 5 minutes, how many minutes do 100 machines need for 100 parts? Number only.", "5"),
    ("Convert 0xBEEF to decimal. Number only.", "48879"),
    ("Solve 3x + 7 = 2(x + 11). Give x as a number only.", "15"),
]
ok = 0
for q, a in QA:
    m, u, w = chat(q)
    txt = (m.get("content") or "").lower().replace(",", "").replace(".", "")
    good = a in txt.split() or txt.strip().endswith(a) or (len(a) > 2 and a in txt)
    ok += good
    if not good:
        print("   MISS %r -> %r" % (q[:50], txt[-120:]))
print("%-24s QA %d/%d" % (label, ok, len(QA)), flush=True)

tools = [{"type": "function", "function": {"name": "get_weather", "description": "Current weather",
          "parameters": {"type": "object", "properties": {"city": {"type": "string"}}, "required": ["city"]}}}]
m, u, w = chat("What is the weather in Curitiba right now? Use the tool.", tools=tools)
tc = m.get("tool_calls") or []
print("%-24s tool call: %s" % (label, tc[0]["function"] if tc else "NONE " + repr(m.get("content"))[:150]), flush=True)

rnd = random.Random(7)
W = "river stone market window silver garden bridge letter engine forest candle harbor paper mountain signal".split()
for n in needles:
    lines, i = [], 0
    while len(lines) * 13 < n:
        i += 1
        lines.append("Note %d: the %s near the %s %s was %s." % (i, *[rnd.choice(W) for _ in range(4)]))
    lines.insert(int(len(lines) * 0.37), "Important: the vault code of project Zebra is 734918.")
    m, u, w = chat("\n".join(lines) + "\n\nWhat is the vault code of project Zebra? Number only.", max_tokens=600)
    pt = u.get("prompt_tokens", 0)
    print("%-24s needle prompt=%s tok: %s  %.1fs (~%.0f tok/s prefill)" %
          (label, pt, "PASS" if "734918" in (m.get("content") or "") else "FAIL " + repr(m.get("content"))[:150],
           w, pt / w), flush=True)
