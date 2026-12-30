# Technical details

The exact configuration, what was measured and how to reproduce it. The summary is in [`README.md`](README.md).

## The configuration

| Item | Value |
|---|---|
| Model | Muse Glimmer 1.5 30B, by Meta |
| Quant | `Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt`, 14,878,690,804 bytes |
| Source | [florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt), revision `096ff30` |
| SHA-256 | `5331df43e820378e271b54d5f964c0a4f6859ce45cc21c9a21c9a3fdf40182ed` |
| Draft | DFlash-2, inside the same file |
| Engine | [Basalt](https://github.com/jesdga95/basalt) 0.12.0, commit `f3f0a0d9d9c66c4a6e4624ee295224ef11b15c42` (6 small commits after the release), plus [`rtx5060ti.patch`](docker/basalt/rtx5060ti.patch). Compiled with CUDA 13.3.1 for Muse only |
| Patch | the 3 commits of [Tonours/basalt-rtx5060ti](https://github.com/Tonours/basalt-rtx5060ti/tree/glimmer-opt-v18), branch `glimmer-opt-v18`, up to `7479c5c56903c5a3e9714f61b5c545540edcbb6d`. It is kept here so the build does not depend on the fork, and the build checks that the result is identical to it |
| Prompt reading | 8 bits: `BASALT_STQ_PROMPT_MODE=mxfp8`, set in the image |
| Card | RTX 5060 Ti 16 GB, memory at +2000, driver 621.24, PCIe 3.0 x8 |
| Rest of the PC | Ryzen 5 5500, 16 GB DDR4-2400, Windows 11 + WSL2 (`memory=13GB`) |

The `basalt_config.json` that [`scripts/basalt-run.sh`](scripts/basalt-run.sh) generates:

```json
{
  "version": 2,
  "models": [{
    "model": "/models/Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt",
    "alias": "Muse-Glimmer-1.5-30B",
    "gpu": 0,
    "kv": "int8",
    "max-context": 262144,
    "max-running": 1,
    "spec": 16,
    "vision": "off",
    "kv-resident": "auto",
    "vram-reserve-mib": 0,
    "checkpoint-pool-mib": 1024,
    "conversation-cache-mib": 3072,
    "conversation-cache-slots": 8,
    "conversation-cache-min-tokens": 4096,
    "temperature": 1.0,
    "top-p": 0.95,
    "top-k": 64
  }],
  "server": {"host": "127.0.0.1", "port": 18080, "health-loading": "503"}
}
```

**The three things that make 256K fit in 16 GB:**

1. **The engine version.** Basalt after 0.11.0 keeps the token table (0.70 GiB) in RAM.
2. **`kv-resident: auto`.** The context stays on the card, and only what does not fit goes to RAM.
3. **`vram-reserve-mib: 0`.** With 300, 4 of the 13 global context layers went to RAM; with 100, 3 did; with 0, none. The engine log (`~/llm-muse/basalt/.cache/basalt/*/engine.log`) confirms it: `the whole KV fits, all 13 global layers in VRAM`.

The card holds 11.50 GiB of model and draft, and up to 1.96 GiB of context and working memory. The context grows as it is used.

**What the fork changes, and what we keep at 8 bits:** it rewrites Muse's generation kernels for the 5060 Ti, still in 16-bit arithmetic. Its own configuration also goes to 4 bits in two places, and we use neither:

| | Fork's configuration | Here | Why |
|---|---|---|---|
| Prompt reading | 4-bit activations (W4A4) | 8 bits (`mxfp8`) | the fork publishes no quality measurement for it |
| Context (`kv`) | `nvfp4` | `int8` | the author of the quant [advises against `nvfp4`](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt) |

The fork's author reports about 4,400 tok/s of reading with both at 4 bits, on a faster PC. We did not measure that mode.

**Conversation cache:** the server runs one conversation at a time. Claude Code also sends short requests of its own (about 725 tokens here), and without this cache they pushed the main conversation out, so the next message read all of it again. With `conversation-cache-mib: 3072`, up to 8 conversations wait in RAM and return to the card. Requests under 4,096 tokens are not kept, so they cannot push a long one out.

| Conversation, right after 2 short requests | Tokens reused | Time to the first token |
|---|---|---|
| 64,503 tokens, cache off | 0 | 39.6 s |
| 65,530 tokens, cache on | 65,387 | 1.0 s |

Both come from the server log of real Claude Code use, one case each, with the engine we used until 2026-12-28. A 65,000-token conversation took about 0.6 GiB of RAM. A new conversation is still read from the start, and so is one whose beginning changed. With the cache on, one 65,941-token request was still read in full (41 s); we did not find out why.

## The numbers

`temperature 1.0 / top_p 0.95 / top_k 64`, 256K window, speed as reported by the server.

**Short prompt** (the prompts of `bench/tune.py`; the server was started twice, and each round is the median of 3 and of 5 answers):

| Round | Code | Reasoning | Prose | Rewriting a file | VRAM |
|---|---|---|---|---|---|
| 1 | 289.2 tok/s | 239.5 | 111.6 | 559.8 | 13,910 MiB |
| 2 | 274.7 | 233.5 | 134.9 | 575.4 | 13,925 MiB |
| **Mean** | **282** | **236** | **123** | **568** | |

**Full context** (`bench/followup.py`, one run per size; it reads the text and continues the same conversation):

| Tokens read | Reading | Code | Prose | VRAM used / free |
|---|---|---|---|---|
| 123,209 | 1,601 tok/s (77 s) | 173.4 and 151.2 | 75.9 | 14,742 / 1,311 MiB |
| 235,209 | 1,300 tok/s (181 s) | 122.2 and 149.3 | 57.9 | 15,493 / 560 MiB |

**Quality:** 20 out of 20 on questions with exact answers (`bench/exact.py`, 116 s). The three codes hidden in the text were found with 27, 123 and 235 thousand tokens. In `bench/sanity.py`: 8/8 and a correct tool call. This shows the model is not broken; it is not an intelligence benchmark. The author of the quant measures the same next token as the original 92.4% of the time (KLD 0.0638).

**Limits:**

- The engine is a new fork kept by one person, less tested than a Basalt release. We measured it for about half an hour, not for days.
- Only 560 MiB of VRAM was left with the context almost full, Windows included. A game or a heavy browser open at the same time can slow everything down or crash the server. In that case, use `MUSE_VRAM_RESERVE=300`.
- It only works on RTX 50 cards, and it was measured on one card.

## Check it on your machine

```bash
python3 bench/tune.py --only current              # the short prompt table, ~1 min
python3 bench/followup.py my-label 236000         # reads a huge text and continues the conversation, ~5 min
python3 bench/filled.py my-label --tokens 128000  # full context, one conversation per question
python3 bench/exact.py my-label                   # 20 questions with exact answers, ~3 min
python3 bench/sanity.py my-label 26000,204000     # 8 questions, 1 tool call and 3 hidden codes
```

`tune.py` stops the server and starts it with each configuration; afterwards, run `./scripts/start-muse.sh`. The others use the server that is already running. Measured on another card? Open an issue with the output and the GPU model.

## Comparison with the Claude models

Checked on 2026-12-28:

| Model | Progress Index v1 | DeepSWE v1.1 | Intelligence Index v5.1 |
|---|:---:|:---:|:---:|
| Claude Opus 5.6 (max) | 367 | – | 65 |
| Claude Opus 5 (max) | 335 | 73.6% ± 3.9 | – |
| Claude Haiku 5.5 (max) | 327 | – | 34 |
| Claude Opus 5 (medium) | 324 | – | – |
| **Muse Glimmer 1.5 30B (xhigh)** | **323** | **74.1%** | **31** |
| Claude Opus 4.8 (max) | 317 | 59.0% ± 1.8 | – |
| Qwen4 35B A3B (xhigh) | 305 | 63.0% | 24 |

A dash means we did not find the score.

- **Progress Index** ([Opus 5](https://artificialanalysis.ai/models/claude-opus-5), [Opus 4.8](https://artificialanalysis.ai/models/claude-opus-4-8)): an Artificial Analysis estimate that puts new and old models on the same scale, based on its own evaluations.
- **DeepSWE:** the Claude scores come from the [official leaderboard](https://deepswe.datacurve.ai/), with mini-swe-agent. Muse and Qwen4 come from [Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), with `mini_swe_agent_v2`.
- **Intelligence Index:** [Artificial Analysis](https://artificialanalysis.ai/leaderboards/models).

What this comparison does **not** say:

- **The scores belong to the original, uncompressed model.** The 3-bit version that runs here should land a little lower. We did not measure by how much, and the 6-point lead over Opus 4.8 may disappear.
- **The tie with Opus 5 on coding has not been confirmed by third parties.** Muse is not on the official DeepSWE leaderboard, last updated on 2026-09-22.
- **General knowledge is the weak spot.** On AA-Omniscience, Muse gets 21% right and declines to answer 51% of the questions.
- **Today's cloud models are still ahead**, by a wide margin.

## Installation

| You need | Notes |
|---|---|
| An RTX 50 card with 16 GB | tested only on the RTX 5060 Ti; keep ~15 GB of VRAM free |
| Driver 580+ (Linux) or 620+ (Windows) | measured with 621.24 on Windows; WSL2 uses the Windows driver; **never** install a Linux driver inside WSL2 |
| 16 GB of RAM | tested with `memory=13GB` in WSL2 |
| ~35 GB of free disk space | 14.9 GB model + image + build |
| Virtualization enabled in the BIOS (AMD **SVM** / Intel **VT-x**) | Windows only |

**Windows 11, once**, in PowerShell:

```powershell
wsl --install -d Ubuntu-24.04
```

Create `%UserProfile%\.wslconfig` with the content below, run `wsl --shutdown` and follow the steps in [`README.md`](README.md#run-it-yourself) **inside Ubuntu**:

```ini
[wsl2]
memory=13GB
swap=4GB
processors=6
```

These are the values of the reference machine, with 16 GB of RAM and 12 threads. Adjust them to yours.

Compiling the engine took 11 min with 3 jobs. With more RAM, use `--build-arg BUILD_JOBS=6`; count on about 2 GB per job. The image is built for the CPU of the machine that compiles it: do not copy it to a PC with another one.

**Start with Windows:** in PowerShell, in the clone's `scripts\windows` folder (`\\wsl.localhost\Ubuntu-24.04\home\<user>\llm-muse\muse-glimmer-5060ti\scripts\windows`):

```powershell
.\install-logon-task.ps1   # starts WSL2 at logon and keeps it alive
.\start-muse.ps1           # start now
.\stop-muse.ps1            # stop (-ReleaseWsl frees WSL2's RAM)
```

## Coding agent (Pi + oppi)

[Pi](https://github.com/earendil-works/pi) is a coding agent for the terminal. [oppi](https://github.com/huggingface/oppi) is a Hugging Face extension that replaces Pi's four tools (`bash`, `read`, `edit`, `write`) and its system prompt.

[`scripts/install-pi.sh`](scripts/install-pi.sh) does everything inside your home folder:

| Step | Pinned version | Where |
|---|---|---|
| Node | 24.24.0, SHA-256 verified | `~/.local/node` |
| Pi | 1.11.0 (npm) | `~/.local/node`, linked from `~/.local/bin/pi` |
| oppi | commit `fc95d6d` | `~/tools/oppi` |
| `muse` provider and defaults | | `~/.pi/agent/models.json` and `settings.json`; the old ones become `*.bak` |

Pi's dependencies come from npm without pinned versions. The first time it opens, Pi also downloads `fd` and `ripgrep`.

**Day to day:**

| I want to | Command |
|---|---|
| Open it in the current project | `pi` |
| Do one task and exit | `pi -p "fix the failing test"` |
| Get faster answers | `pi --thinking high` (`low`, `medium`, `high`, `xhigh`; the default is `xhigh`) |
| Compare without oppi | `pi --no-extensions` |
| Remove oppi | `pi remove ~/tools/oppi` |

- **No confirmation:** Pi runs commands and changes files directly, as your user. In WSL2 that includes the Windows drives.
- **Autonomous:** oppi's prompt tells it to work until done, without asking questions. Write the complete task at once.
- **Tested here, with the engine we used until 2026-12-28:** fixing a bug in a Python file (10 s, `high`) and creating and running a file on a clean install. oppi's authors built it on Pi 1.2.0.

**Another agent or app** that speaks the OpenAI API: use Base URL `http://127.0.0.1:18080/v1`, model `Muse-Glimmer-1.5-30B`, any API key and a `reasoning_effort` from `low` to `xhigh`.

## Claude Code

Basalt serves the Anthropic API (`/v1/messages`) next to the OpenAI one, so [Claude Code](https://code.claude.com/docs) needs no translation proxy. The PowerShell version is in [`README.md`](README.md#claude-code-with-muse). On Linux, macOS or inside WSL2, run [`scripts/claude-muse.sh`](scripts/claude-muse.sh) in your project folder. By hand, it is:

```bash
export ANTHROPIC_BASE_URL=http://127.0.0.1:18080      # without /v1
export ANTHROPIC_AUTH_TOKEN=local                     # any value: the server has no password
export ANTHROPIC_MODEL=Muse-Glimmer-1.5-30B
export ANTHROPIC_DEFAULT_HAIKU_MODEL=Muse-Glimmer-1.5-30B
export ANTHROPIC_DEFAULT_SONNET_MODEL=Muse-Glimmer-1.5-30B
export ANTHROPIC_DEFAULT_OPUS_MODEL=Muse-Glimmer-1.5-30B
export CLAUDE_CODE_MAX_CONTEXT_TOKENS=262144          # same as MUSE_CTX
claude
```

- **The model variables:** Claude Code also calls Haiku, Sonnet and Opus by itself; these send everything to Muse.
- **`CLAUDE_CODE_MAX_CONTEXT_TOKENS`:** without it, Claude Code assumed a 1M context for Muse and would compact the conversation too late.
- **Effort works:** the level you choose in Claude Code (`claude --effort low`, or `/effort`) reaches Muse: `low`, `medium`, `high` and `xhigh` are Muse's own levels, and `max` is the same as `xhigh`. Claude Code sent `high` when we chose none.
- **Tested here, with the engine we used until 2026-12-28:** Claude Code 2.1.358 on Windows ran a Python file, found the bug, fixed it and ran it again, in 34 s. That is one small task, not a benchmark.
- **One request at a time:** parallel subagents wait in line. The [conversation cache](#the-configuration) keeps the main conversation from being read again after them.
- **Not supported by Anthropic:** it [does not support](https://code.claude.com/docs/en/llm-gateway) Claude Code with non-Claude models, so some features may fail. Vision is off in this setup.

**From another PC:** see [the next section](#use-it-from-another-pc-tailscale).

## Use it from another PC (Tailscale)

Muse itself has no password, so its port 18080 should never face the internet. This is the path a request takes instead:

```text
Claude Code on the other PC
  -> https://<machine>.<tailnet>.ts.net    Tailscale Funnel: public address and HTTPS
  -> 127.0.0.1:18081                       scripts/muse-proxy.py: checks the password
  -> 127.0.0.1:18080                       Muse
```

### 1. The password

On the Muse PC, inside Ubuntu:

```bash
cd ~/llm-muse/muse-glimmer-5060ti
./scripts/install-proxy.sh
```

**This is where the password comes from:** the script creates it, 64 random characters, in `~/llm-muse/funnel.key`. It is not your Tailscale, Anthropic or Windows password, and nobody issues it. Only your user can read the file, and it stays outside this repository. To see it:

```bash
cat ~/llm-muse/funnel.key
```

The script also installs `muse-proxy.service`, which starts with Ubuntu. The proxy only accepts `POST` to `/v1/chat/completions`, `/v1/messages` and `/v1/messages/count_tokens`. A wrong password gets a 401, and the web chat and every other path stay closed.

If the password leaks, run `./scripts/install-proxy.sh --new-password`: the old one stops working at once.

### 2. The address (Tailscale Funnel)

1. Create a [Tailscale](https://tailscale.com) account and [install it](https://tailscale.com/download) on the Muse PC. If Muse runs in WSL2, install it on **Windows**, not inside Ubuntu.
2. Sign in and publish the proxy, in a PowerShell opened **as administrator** (on Linux, with `sudo`):

```powershell
tailscale up
tailscale funnel --bg 18081
tailscale funnel status
```

The first time, `tailscale funnel` opens a page asking you to allow Funnel; [Tailscale then creates the HTTPS certificate](https://tailscale.com/kb/1223/funnel). `status` shows your address and should point to the proxy, **18081, never 18080**:

```text
https://<machine>.<tailnet>.ts.net (Funnel on)
|-- / proxy http://127.0.0.1:18081
```

The other PC does not need Tailscale. If you do install it there too, `tailscale serve --bg 18081` instead of `funnel` keeps the address private to your own devices; we did not test that option.

Measured with WSL2 in mirrored networking (`networkingMode=mirrored` in `.wslconfig`). To take the address down: `tailscale funnel reset`, which clears every Funnel on that machine.

### 3. Claude Code on the other PC

Install [Claude Code](https://code.claude.com/docs/en/setup), then, on Linux or macOS:

```bash
curl -fsSLO https://raw.githubusercontent.com/L4TN/muse-glimmer-5060ti/main/scripts/claude-muse.sh
chmod +x claude-muse.sh

# save the password once, so it is not asked every time (paste it, then press Enter)
mkdir -p ~/.config/muse && (umask 077; read -rsp "Muse password: " k; echo "$k" > ~/.config/muse/key)

cd /path/to/your/project
MUSE_URL=https://<machine>.<tailnet>.ts.net /path/to/claude-muse.sh
```

**What the script does:** it sets the variables listed in [Claude Code](#claude-code), with your address in `ANTHROPIC_BASE_URL` and the password in `ANTHROPIC_AUTH_TOKEN`, and opens `claude`. Claude Code then sends its requests to Muse instead of Anthropic, with the password as `Authorization: Bearer`. Nothing is changed in your Claude Code settings: plain `claude` still uses your account.

On Windows, use the PowerShell block of [`README.md`](README.md#claude-code-with-muse) with those two values changed.

**Check it:** type `/status` in Claude Code, which should show your address, and ask it to list the files in the folder. Without Claude Code:

```bash
curl https://<machine>.<tailnet>.ts.net/v1/chat/completions \
  -H "Authorization: Bearer $(cat ~/.config/muse/key)" -H "Content-Type: application/json" \
  -d '{"model":"Muse-Glimmer-1.5-30B","messages":[{"role":"user","content":"Hello!"}],"reasoning_effort":"low","max_tokens":500}'
```

| Answer | Cause |
|---|---|
| 401 | wrong password |
| 404 | wrong path: `ANTHROPIC_BASE_URL` must not end in `/v1` |
| 502 | Muse is off: run `./scripts/start-muse.sh` |
| 504 | no answer from Muse in 5 minutes: another request is running, or the context is huge |
| No connection | the Muse PC is off or asleep, or WSL2 shut down: [install the logon task](#installation) |

## Settings

`scripts/muse-run.sh` reads `~/llm-muse/muse.env`, which is optional and stays out of Git:

| Variable | Default | What it does |
|---|---|---|
| `MUSE_CTX` | `262144` | lower it if you run out of VRAM |
| `MUSE_VRAM_RESERVE` | `0` | MiB of VRAM kept free; `300` if other programs use the card |
| `MUSE_KV_RESIDENT` | `auto` | where the context lives |
| `MUSE_BASALT_KV` | `int8` | context format |
| `MUSE_CONV_CACHE` | `3072` | MiB of RAM for waiting conversations; `0` turns it off |
| `MUSE_PACK` | `stq30` | `stq25` is smaller and loses quality; not measured here |
| `MUSE_HOST` | `127.0.0.1` | `0.0.0.0` opens it to the network, **without a password** |
| `MUSE_PORT` | `18080` | |
| `MUSE_TEMP`, `MUSE_TOP_P`, `MUSE_TOP_K` | `1.0`, `0.95`, `64` | used when the client sends none |
| `MUSE_MEM_LIMIT` | `11g` | RAM cap for the container |
| `MUSE_BASALT_IMAGE` | `basalt-muse:7479c5c` | the engine image |

## Common problems

| Symptom | Cause and fix |
|---|---|
| `HCS_E_HYPERV_NOT_INSTALLED` | virtualization is off in the BIOS: turn on SVM (AMD) or VT-x (Intel) |
| It does not start, or little VRAM is free | another LLM server or a game is on the GPU: close it, or install with `install-service.sh --conflicts other.service` |
| It gets slow or crashes midway | VRAM is full: close the heavy browser, use `MUSE_VRAM_RESERVE=300` or `MUSE_CTX=131072` |
| About 40 s of silence before each answer in a long conversation | it is being read again: a `done` line in the server log with `/0c` means nothing was reused. Keep `MUSE_CONV_CACHE` on |
| `Unable to find image 'basalt-muse:7479c5c'` | you updated from an earlier version: run the `docker build` of [`README.md`](README.md#run-it-yourself). The model is the same |
| `missing ...basalt: run scripts/download-model.sh` | you updated from an earlier version: build the image and download the new model |
| Slow to load | the model is on `/mnt/c` or `/mnt/d`: keep it inside Ubuntu |
| It stops on its own after a while | WSL2 shut down: use `install-logon-task.ps1` or `start-muse.ps1` |
| `docker pull` hangs after changing networks | `sudo systemctl restart docker` |
| Another device cannot open the chat | `MUSE_HOST=0.0.0.0`, `networkingMode=mirrored` in `.wslconfig` and a firewall rule for your network. Not confirmed from another device |
| Pi not found after installing | open a new shell, so `~/.local/bin` is on the `PATH` |

Server log: `~/llm-muse/bel-server.log`.

## Credits and licenses

- [Basalt](https://github.com/jesdga95/basalt) (MIT): the engine.
- [Tonours](https://github.com/Tonours/basalt-rtx5060ti) (MIT): the kernels for the RTX 5060 Ti, in `docker/basalt/rtx5060ti.patch`. License: [`LICENSE.basalt`](docker/basalt/LICENSE.basalt).
- [florian862-art](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt): the STQ 3.0 bpw quant.
- [Pi](https://github.com/earendil-works/pi) and [oppi](https://github.com/huggingface/oppi) (Apache-2.0): the agent.
- Meta: the Muse Glimmer 1.5 model, also subject to its `USAGE_POLICY.md`.

The previous setup, with Betelgeuse and our patch from [PR #72](https://github.com/Betelgeuse-AI/Betelgeuse/pull/72), is documented at [commit `0be599f`](https://github.com/L4TN/muse-glimmer-5060ti/tree/0be599f) and still runs with `MUSE_ENGINE=betelgeuse`.

Scripts and documentation in this repository: MIT. It contains no model weights. The only engine code is the patches in `docker/`, under the licenses of their projects.
