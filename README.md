# Muse Glimmer 1.5 30B with 256K context on a 16 GB RTX 5060 Ti

**Muse Glimmer 1.5 30B weighs 53 GB in its original format, and Meta recommends 24 to 32 GB cards even for the 4-bit versions. Here it runs on a 16 GB card, in an ordinary PC, at ~282 tokens per second on new code and ~568 when rewriting a file.**

| New code | Rewriting a file | Reasoning | Prose | Context |
|:---:|:---:|:---:|:---:|:---:|
| **282 tok/s** | **568 tok/s** | **236 tok/s** | **123 tok/s** | **256K tokens** |

All local: no cloud, no subscription, and your code is not sent to anyone. The model's 52 layers, the draft and the whole context stay in VRAM. With 235 thousand tokens already read, it still writes code at 122 to 149 tok/s, and it found 3 of 3 facts hidden in the text.

## Claude Opus 4.8 level, at home

In May 2026, Opus 4.8 was Anthropic's newest Opus. Today an open 30B model scores above it, comes close to Haiku 5.5 and fits on a consumer graphics card:

| Model | General capability<br>(Progress Index) | Coding<br>(DeepSWE v1.1) | Where it runs | Price per 1M tokens<br>(input / output) |
|---|:---:|:---:|---|:---:|
| Claude Opus 5 (max) | 335 | 74% ± 4 | cloud only | US$ 5 / 25 |
| Claude Haiku 5.5 (max) | 327 | – | cloud only | paid |
| **Muse Glimmer 1.5 30B** (xhigh) | **323** | **74.1%** | **on your PC** | **electricity only** |
| Claude Opus 4.8 (max) | 317 | 59% ± 2 | cloud only | US$ 5 / 25 |

- **Above Opus 4.8** on both measures.
- **4 points behind Haiku 5.5** in general capability.
- **Level with Opus 5 on coding**, in Meta's own test.
- **The best open model under 40B**, [according to Artificial Analysis](https://artificialanalysis.ai/articles/meta-muse-glimmer-1-5).

<sub>General capability: [Artificial Analysis](https://artificialanalysis.ai/models/claude-opus-5), independent, checked on 2026-12-28. DeepSWE: Opus from the [official leaderboard](https://deepswe.datacurve.ai/); Muse [measured by Meta itself](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B). The scores belong to the original model; what runs here is a 3-bit version, which should land a little lower and has not taken these tests. The current top models, such as Opus 5.6 (367), are still ahead. [What this comparison does not say](DETAIL.md#comparison-with-the-claude-models).</sub>

## The PC that does it

No server parts, and the card even runs on a bus two generations older than its own:

| Part | Model | Bus |
|---|---|---|
| **GPU** | NVIDIA GeForce RTX 5060 Ti, 16 GB GDDR7, 180 W | PCIe 5.0 x8 card, **running at PCIe 3.0 x8** (~7.9 GB/s) |
| **CPU** | AMD Ryzen 5 5500, 6 cores / 12 threads | PCIe 3.0, the system's limit |
| **Motherboard** | ASUS TUF Gaming B550M-Plus | AM4, B550 chipset |
| **RAM** | 16 GB (2x 8 GB) DDR4-2400 | dual channel, ~38 GB/s |
| **System and model SSD** | LITEON CV8 256 GB | SATA 6 Gb/s |
| **Data SSD** | WD Green 2 TB | SATA 6 Gb/s |
| **System** | Windows 11 Pro + WSL2 (Ubuntu 24.04) + Docker | |
| **NVIDIA driver** | 621.24, on Windows | |

The GPU memory is overclocked by +2000.

## The recipe

| | Choice | Why |
|---|---|---|
| **Model** | [Muse Glimmer 1.5 30B](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), by Meta | dense 30B, open, made for code and agents |
| **Quant** | [`Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt`](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt), 14.88 GB | about 3 bits per weight; takes 11.5 GiB on the GPU, draft included |
| **Engine** | [Basalt](https://github.com/jesdga95/basalt) 0.12.0 with the [5060 Ti kernels by Tonours](https://github.com/Tonours/basalt-rtx5060ti/tree/glimmer-opt-v18), commit `7479c5c` | rewritten for this exact card; the fastest at 256K among those we tested |
| **Prompt reading** | 8 bits (`BASALT_STQ_PROMPT_MODE=mxfp8`) | the fork's default is 4 bits: faster reading, but it rounds more |
| **Draft** | Meta's DFlash-2, inside the same file | proposes several tokens at a time and the large model checks them |
| **Context** | 256K, `int8` KV, all in VRAM | `kv-resident: auto` and `vram-reserve-mib: 0`; with a 300 MiB reserve, part of it goes to RAM |
| **Agent** | [Pi](https://github.com/earendil-works/pi) + [oppi](https://github.com/huggingface/oppi), by Hugging Face | reads, edits and runs code in your project; [Claude Code](#claude-code-with-muse) works too |

## Run it yourself

You need Ubuntu (native or in WSL2) and a 16 GB RTX 50 card. On Windows, see the [WSL2 setup](DETAIL.md#installation) first.

**1. The model:**

```bash
mkdir -p ~/llm-muse && cd ~/llm-muse
git clone https://github.com/L4TN/muse-glimmer-5060ti.git && cd muse-glimmer-5060ti
./scripts/setup-wsl2-ubuntu.sh        # Docker + GPU support; open a new shell afterwards
docker build -t basalt-muse:7479c5c docker/basalt/   # compiles the engine: 11 min on the PC above
./scripts/download-model.sh           # 14.9 GB, hash verified
./scripts/install-service.sh --enable && ./scripts/start-muse.sh
```

Open **http://127.0.0.1:18080/** to chat. The OpenAI-compatible API is at `http://127.0.0.1:18080/v1`.

**2. The coding agent:**

```bash
cd ~/llm-muse/muse-glimmer-5060ti
./scripts/install-pi.sh               # Node, Pi and oppi at pinned versions, no sudo
```

Open a new shell, go to your project folder and run `pi`. From PowerShell, without opening Ubuntu:

```powershell
wsl -d Ubuntu-24.04 --cd "C:\path\to\project" -- bash -lc pi
```

> **Warning:** Pi runs commands and changes files **without asking for confirmation**. Use it in a folder that is under Git or backed up. [More about Pi](DETAIL.md#coding-agent-pi--oppi).

## Claude Code with Muse

Basalt also speaks the Anthropic API, so Claude Code connects straight to it, with no proxy. In PowerShell, in your project folder:

```powershell
$env:ANTHROPIC_BASE_URL = "http://127.0.0.1:18080"
$env:ANTHROPIC_AUTH_TOKEN = "local"
$env:ANTHROPIC_MODEL = "Muse-Glimmer-1.5-30B"
$env:ANTHROPIC_DEFAULT_HAIKU_MODEL = "Muse-Glimmer-1.5-30B"
$env:ANTHROPIC_DEFAULT_SONNET_MODEL = "Muse-Glimmer-1.5-30B"
$env:ANTHROPIC_DEFAULT_OPUS_MODEL = "Muse-Glimmer-1.5-30B"
$env:CLAUDE_CODE_MAX_CONTEXT_TOKENS = "262144"
claude
```

On Linux, macOS or inside WSL2, [`scripts/claude-muse.sh`](scripts/claude-muse.sh) does the same. It applies only to that session; everywhere else Claude Code keeps its usual models. [Limits](DETAIL.md#claude-code).

**From another PC**, over the internet, with a password and HTTPS:

```bash
# on the Muse PC, inside Ubuntu: creates the password and puts a proxy in front of Muse
./scripts/install-proxy.sh
# on the Muse PC, in an administrator PowerShell: gives the proxy a public HTTPS address
tailscale funnel --bg 18081
# on the other PC, inside your project: asks for the password and opens Claude Code
MUSE_URL=https://<machine>.<tailnet>.ts.net ./claude-muse.sh
```

[Step by step: Tailscale, where the password comes from, and Claude Code](DETAIL.md#use-it-from-another-pc-tailscale).

## Day to day

Two scripts start and stop it: [`scripts/start-muse.sh`](scripts/start-muse.sh) and [`scripts/stop-muse.sh`](scripts/stop-muse.sh). These are the PowerShell commands; inside Ubuntu, drop `wsl -d Ubuntu-24.04 --` and use `curl` instead of `curl.exe`.

```powershell
# start (or restart) and wait until ready; takes 30 s to a little over 1 min
wsl -d Ubuntu-24.04 -- ~/llm-muse/muse-glimmer-5060ti/scripts/start-muse.sh

# stop and free the GPU
wsl -d Ubuntu-24.04 -- ~/llm-muse/muse-glimmer-5060ti/scripts/stop-muse.sh

# watch what it is doing, live (Ctrl+C leaves without stopping Muse)
wsl -d Ubuntu-24.04 -- tail -f ~/llm-muse/bel-server.log

# is it ready? should answer {"status":"ok"}
curl.exe http://127.0.0.1:18080/health
```

**With a double-click:** copy [`start-muse.bat`](scripts/windows/start-muse.bat) and [`stop-muse.bat`](scripts/windows/stop-muse.bat) to your Desktop. In PowerShell, replacing `<user>` with your Ubuntu user name:

```powershell
Copy-Item \\wsl.localhost\Ubuntu-24.04\home\<user>\llm-muse\muse-glimmer-5060ti\scripts\windows\*.bat ([Environment]::GetFolderPath('Desktop'))
```

On Windows, WSL2 shuts down when nothing is using it and takes Muse with it. To keep it running and start it with Windows, [install the logon task](DETAIL.md#installation).

## Want the details?

[`DETAIL.md`](DETAIL.md) has the exact configuration, every measurement, how to check it on your machine and common problems. [`PROMPT.md`](PROMPT.md) is for handing to an AI agent so it sets everything up.

<sub>Speeds measured on 2026-12-29, mean of two rounds, `temperature 1.0`. Equal runs vary, prose the most (112 and 135 tok/s). Thanks to Meta, Basalt, Tonours, florian862-art, Pi and Hugging Face, who made the parts; this repository puts them together, measures and documents. Scripts and documentation: MIT.</sub>
