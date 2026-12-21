# Resultados medidos

**Status (2026-12-21): validação em andamento.** A primeira imagem `sm_120` ainda está compilando. Esta página recebe os números reais quando a Fase 6 terminar. Até lá, nada aqui é medição.

## Máquina de teste

| Item | Valor |
|---|---|
| GPU | RTX 5060 Ti 16 GB (compute 12.0), PCIe x8, driver Windows 621.24 (CUDA UMD 13.5) |
| CPU / RAM | Ryzen 5 5500, 16 GB (WSL2: `memory=13GB`, `swap=4GB`, 6 vCPU) |
| SO | Windows 11 Pro 26200 → WSL2 Ubuntu 24.04 (kernel 6.18) → Docker 29.10 + NVIDIA Container Toolkit 1.20.3 |
| Imagem | `nvidia/cuda:13.3.1`, Betelgeuse `6ead97b`, BasinKV `b57cbb9`, `CMAKE_CUDA_ARCHITECTURES=120` (→ `120a` no ggml) |
| Perfil | `--glimmer-mode agent --glimmer-draft drafts/Muse-Glimmer-DFlash-mix.gguf -c 262144`, BasinKV INT8 |

## Já verificado

- O container enxerga a GPU (`compute_cap 12.0`) via `--gpus all` no WSL2.
- O patch do guard SM86 aplica e o CMake configura (CUDA encontrado, `120` → `120a`). Os hashes do BasinKV `b57cbb9` batem com os que o `tools/server/glimmer/CMakeLists.txt` exige.
- SHA-256 OK do `Muse-Glimmer-1.5-30B-FQ4-G256.gguf` (14.381.453.504 bytes) e do `drafts/Muse-Glimmer-DFlash-mix.gguf` (1.109.625.280 bytes).

## Pendente

| Teste | Resultado |
|---|---|
| `bel-server --help` / partida em `sm_120` | — |
| `tool_calls` + `reasoning_content` | — |
| Java DTO: TPS raciocínio / código, aceitação DFlash-2 | — |
| ~220K tokens: prefill frio, 3/3 chaves, TPS de saída | — |
| Turno 2 com checkpoint de prompt: tempo até o 1º token | — |
| VRAM máx. / memória compartilhada / RSS / swap | — |
