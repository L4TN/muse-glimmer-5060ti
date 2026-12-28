#!/usr/bin/env python3
"""20 questions whose answers are computed here. Catches a damaged model; too small to rank two good ones.

  python3 bench/exact.py my-label      # ~3 min
"""
import http.client, itertools, json, re, sys, time
from math import comb, gcd


def bubble(a, passes):
    for i in range(passes):
        for j in range(len(a) - 1 - i):
            if a[j] > a[j + 1]:
                a[j], a[j + 1] = a[j + 1], a[j]
    return int("".join(map(str, a)))


Q = []
def q(text, ans): Q.append((text, str(ans)))
def collatz(n):
    s = 0
    while n != 1: n = n // 2 if n % 2 == 0 else 3 * n + 1; s += 1
    return s
def is_p(n): return n > 1 and all(n % i for i in range(2, int(n ** .5) + 1))
q("How many integers from 1 to 1000 are divisible by 3 or 5 but not by 7?", sum((i % 3 == 0 or i % 5 == 0) and i % 7 != 0 for i in range(1, 1001)))
q("How many Collatz steps does 97 need to reach 1? (n/2 if even, 3n+1 if odd; count each application)", collatz(97))
q("What is 7^222 mod 1000?", pow(7, 222, 1000))
q("How many ways can 8 people sit around a round table if two specific people must not be adjacent? Rotations are the same.", 5040 - 2 * 720)
q("What is the sum of the digits of 2^100?", sum(map(int, str(2 ** 100))))
q("How many 5-card hands from a 52-card deck have exactly 3 cards of one suit and 2 of another suit?", 4 * 3 * comb(13, 3) * comb(13, 2))
q("Find the smallest positive integer x with x = 3 mod 11, x = 5 mod 13 and x = 9 mod 17.", next(x for x in range(1, 5000) if x % 11 == 3 and x % 13 == 5 and x % 17 == 9))
q("How many permutations of 1..6 have no fixed point?", sum(all(p[i] != i for i in range(6)) for p in itertools.permutations(range(6))))
q("What does this Python print?\nd = {}\nfor w in 'the cat the dog a cat the end'.split():\n    d[w] = d.get(w, 0) + len(w)\nprint(sum(v * v for v in d.values()))", (lambda d: sum(v * v for v in d.values()))({w: 'the cat the dog a cat the end'.split().count(w) * len(w) for w in set('the cat the dog a cat the end'.split())}))
def f(n, memo={}):
    if n < 3: return n
    if n not in memo: memo[n] = f(n - 1) + 2 * f(n - 3)
    return memo[n]
q("f(0)=0, f(1)=1, f(2)=2, and f(n)=f(n-1)+2*f(n-3) for n>=3. What is f(20)?", f(20))
q("What does this Python print?\na = [5, 3, 8, 1, 9, 2]\nfor i in range(3):\n    for j in range(5 - i):\n        if a[j] > a[j+1]: a[j], a[j+1] = a[j+1], a[j]\nprint(int(''.join(map(str, a))))", bubble([5, 3, 8, 1, 9, 2], 3))
q("How many pairs (a, b) with 1 <= a < b <= 30 are coprime?", sum(gcd(a, b) == 1 for a in range(1, 31) for b in range(a + 1, 31)))
q("What is the 100th prime number?", [n for n in range(600) if is_p(n)][99])
q("A tank fills by pipe A in 6 h, by pipe B in 9 h, and drains by C in 12 h. All open, empty tank. After how many minutes is it full? Round to the nearest integer.", round(60 / (1 / 6 + 1 / 9 - 1 / 12)))
q("A principal of 10000 dollars earns 1.5% per month, compounded monthly. What is the amount after 24 months, rounded to the nearest dollar?", round(10000 * 1.015 ** 24))
q("In how many ways can you make change for 100 cents with coins of 5, 10, 25 and 50 cents?", sum(5 * a + 10 * b + 25 * c + 50 * d == 100 for a in range(21) for b in range(11) for c in range(5) for d in range(3)))
q("SQL: table t(a INT) has rows 1,2,2,3,NULL,NULL,5. What does SELECT COUNT(*) * 100 + COUNT(DISTINCT a) * 10 + SUM(a > 1) FROM t return in SQLite?", 7 * 100 + 4 * 10 + 4)
q("How many bit strings of length 10 contain no two consecutive 1s?", sum('11' not in format(i, '010b') for i in range(1024)))
q("Convert the hexadecimal number 3F7A to decimal and subtract the binary number 101101110.", 0x3F7A - 0b101101110)
q("What is the determinant of the matrix [[2,1,3,0],[1,4,0,2],[0,5,1,1],[3,0,2,6]]?", (lambda M: sum((-1) ** sum(p[i] > p[j] for i in range(4) for j in range(i + 1, 4)) * M[0][p[0]] * M[1][p[1]] * M[2][p[2]] * M[3][p[3]] for p in itertools.permutations(range(4))))([[2, 1, 3, 0], [1, 4, 0, 2], [0, 5, 1, 1], [3, 0, 2, 6]]))
label, ok, tok, t0 = sys.argv[1], 0, 0, time.perf_counter()
for i, (text, ans) in enumerate(Q, 1):
    c = http.client.HTTPConnection("127.0.0.1", 18080, timeout=600)
    c.request("POST", "/v1/chat/completions", json.dumps({"messages": [{"role": "user", "content": text + "\n\nEnd with a last line in the form: ANSWER: <integer>"}],
              "max_tokens": 6000, "stream": False, "reasoning_effort": "high", "temperature": 0}), {"Content-Type": "application/json"})
    d = json.loads(c.getresponse().read()); tok += d["usage"]["completion_tokens"]
    m = re.findall(r"ANSWER:\W*(-?[\d,. ]*\d)", d["choices"][0]["message"].get("content") or "")
    got = re.sub(r"[,. ]", "", m[-1]) if m else None
    ok += got == ans
    if got != ans: print("  wrong on %d: expected %s, got %s (%s, %d tokens)" % (i, ans, got, d["choices"][0]["finish_reason"], d["usage"]["completion_tokens"]), flush=True)
w = time.perf_counter() - t0
print("%s: %d/%d correct, %d tokens, %.0fs" % (label, ok, len(Q), tok, w))
