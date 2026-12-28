#!/usr/bin/env python3
"""Quick sanity check (not a quality benchmark) for an OpenAI-compatible server on 127.0.0.1:18080.
8 questions with known answers, one tool call and optional long prompts with 3 codes hidden in them.
  python3 bench/sanity.py my-label 0               # questions + tool call
  python3 bench/sanity.py my-label 26000,204000    # also hide 3 codes in ~26K and ~204K tokens"""
import http.client, json, random, sys, time

label = sys.argv[1]
needles = [int(x) for x in (sys.argv[2] if len(sys.argv) > 2 else "30000").split(",") if int(x)]


def chat(content, effort="low", max_tokens=1500, **extra):
    body = {"messages": [{"role": "user", "content": content}], "max_tokens": max_tokens, "stream": False,
            "reasoning_effort": effort, "temperature": 0, **extra}
    c = http.client.HTTPConnection("127.0.0.1", 18080, timeout=900)
    t0 = time.perf_counter()
    c.request("POST", "/v1/chat/completions", json.dumps(body), {"Content-Type": "application/json"})
    r = c.getresponse()
    raw = r.read()
    if r.status != 200:
        return {"content": "HTTP %d %s" % (r.status, raw[:200])}, {}, time.perf_counter() - t0
    d = json.loads(raw)
    return d["choices"][0]["message"], d.get("usage", {}), time.perf_counter() - t0


QA = [
    ("What is 347 * 268? Answer with the number only.", "92996"),
    ("What is the sum of all primes below 60? Answer with the number only.", "440"),
    ("How many times does the letter r appear in 'strawberry refrigerator'? Number only.", "7"),
    ("What is the capital of Australia? One word.", "canberra"),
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

SECRETS = [("Zebra", "734918", 0.05), ("Falcon", "268355", 0.50), ("Otter", "591027", 0.95)]
rnd = random.Random(7)
W = "river stone market window silver garden bridge letter engine forest candle harbor paper mountain signal".split()
for n in needles:
    lines, i = [], 0
    while len(lines) * 13 < n:
        i += 1
        lines.append("Note %d: the %s near the %s %s was %s." % (i, *[rnd.choice(W) for _ in range(4)]))
    for project, code, position in SECRETS:
        lines.insert(int(len(lines) * position), "Important: the vault code of project %s is %s." % (project, code))
    question = "\n\nWhat are the vault codes of projects Zebra, Falcon and Otter? Answer with the three numbers only."
    m, u, w = chat("\n".join(lines) + question)
    pt = u.get("prompt_tokens", 0)
    found = sum(code in (m.get("content") or "") for _, code, _ in SECRETS)
    print("%-24s needles prompt=%s tok: %d/3  %.1fs (~%.0f tok/s)%s" %
          (label, pt, found, w, pt / w, "" if found == 3 else "  " + repr(m.get("content"))[:150]), flush=True)
