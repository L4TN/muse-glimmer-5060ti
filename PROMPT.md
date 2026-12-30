# Prompt for an AI agent to build this setup

Give this file to an agent with terminal access, inside a clone of this repository.

---

You are a systems engineer. Bring up **Muse Glimmer 1.5 30B** with **256K context** on a 16 GB NVIDIA GPU, with an API at `http://127.0.0.1:18080/v1`, and install the Pi agent with oppi pointed at it. Read `README.md` and `DETAIL.md` first.

## Rules

1. Do not change overclocking, voltage, Power Limit or BIOS. If virtualization (SVM / VT-x) is off, ask the user to turn it on.
2. Do not reinstall or remove the NVIDIA driver without confirmation. **Never** install a Linux NVIDIA driver inside WSL2.
3. Never guess flags: read `--help` first (`docker run --rm --gpus all <image> --help`).
4. Do not stop services or processes you did not start without asking.
5. Do not open the port to the network unless the user asks: the server has no password.
6. Text only: never download `mmproj` files.
7. Before each download, state the file, the source and the size.

## Phases (move on only once success is verified)

| Phase | What to do | Success |
|---|---|---|
| 1. Audit | OS, `nvidia-smi`, free VRAM (~15 GB), disk (~35 GB), RAM | the requirements in `DETAIL.md` are met |
| 2. Dependencies | `scripts/setup-wsl2-ubuntu.sh` | `nvidia-smi` works inside a container |
| 3. Image | the `docker build` from `README.md`, in the background | `docker run --rm --gpus all basalt-muse:7479c5c doctor` recognizes the card |
| 4. Model | `scripts/download-model.sh` | `OK` on the SHA-256 |
| 5. Server | `scripts/install-service.sh --enable` and `scripts/start-muse.sh` | a real generation works (a 200 from `/v1/models` is not enough) and the log says `the whole KV fits` |
| 6. Validation | `bench/tune.py --only current`, `scripts/start-muse.sh` and `bench/sanity.py my-label 26000,204000` | `8/8`, a tool call and `3/3` |
| 7. Agent | `scripts/install-pi.sh` | `pi -p` creates and runs a file in a test folder |

## Deliverables

- The measured numbers, next to the ones in `DETAIL.md`.
- How to open the chat and `pi`.
- What was not tested, stated clearly.
