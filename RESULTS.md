# Resultados medidos

**Status (2026-12-21): Fase 6 completa na RTX 5060 Ti.** `tool_calls` OK, benchmark de código medido, contexto longo de 204K com 3/3 chaves, cache de prefixo em 1,25 s, sem spill de VRAM.

## Máquina de teste

| Item | Valor |
|---|---|
| GPU | RTX 5060 Ti 16 GB (compute 12.0), driver Windows 621.24 (CUDA UMD 13.5) |
| Link PCIe | **Gen 3 x8** (`hostmax=3`, `gpumax=5`): o **Ryzen 5 5500** (chip Cezanne) só tem PCIe 3.0, mesmo numa B550 |
| CPU / RAM | Ryzen 5 5500, 16 GB (WSL2: `memory=13GB`, `swap=4GB`, 6 vCPU), ASUS TUF B550M-PLUS |
| SO | Windows 11 Pro 26200 → WSL2 Ubuntu 24.04 (kernel 6.18) → Docker 29.10 + NVIDIA Container Toolkit 1.20.3 |
| Imagem | `nvidia/cuda:13.3.1`, Betelgeuse `6ead97b`, BasinKV `b57cbb9`, `sm_120` (→ `120a` no ggml), patches 1+2+3 |
| Perfil | `--glimmer-mode agent --glimmer-draft drafts/Muse-Glimmer-DFlash-mix.gguf -c 262144`, BasinKV INT8, `--temp 1.0 --top-p 0.95 --top-k 64` |

## Partida e memória

- Partida em ~40 s até `listening`: `glimmer: MT12 mode=agent context=262144 batch=512 basin=8 DMA=4 ZipVerify=1`.
- `/v1/models` → `Muse-Glimmer-1.5-30B`, `n_ctx 262144`, `ftype FQ4_G256 MT12`. HTTP 200 também pelo Windows.
- VRAM dedicada: 11.835 MiB ocioso sem o patch 3; **13.582–13.628 MiB** em decode com o patch 3 (`promoted=152`). Fica abaixo dos 16.311 MiB.
- Memória compartilhada da GPU no Windows (`vmwp`): ~3.692 MiB. É a RAM **pinned de propósito** (1.827 MiB de cópias de pesos + 1.716 MiB do BasinKV INT8 + 47 MiB de staging), não *Sysmem Fallback*.
- Processo: RSS máx. **4,6 GB**, `MemAvailable` mín. 7,8 GB, swap do WSL2 intacto (4.095 MiB livres o tempo todo).

- Autostart: com `wsl --shutdown` seguido da tarefa de logon `install-logon-task.ps1`, o `muse.service` (enabled) subiu sozinho e o `/health` respondeu em **51 s**.

## Efeito do patch 3 (decode)

Mesma requisição curta de código (`reasoning_effort: low`), em regime estável:

| | Patches 1+2 | Patches 1+2+3 |
|---|---|---|
| Projeções na VRAM no decode | 52 | **152** |
| Verificação por rodada | ~194 ms | **~63 ms** |
| Proposta (drafter) por rodada | ~10 ms | ~10 ms |
| Decode | 17–20 tok/s | **64 tok/s** |
| Potência da GPU | ~67 W | 130–145 W |

## Fase 6

Todos os testes com o system prompt fixo, `temperature 1.0 / top_p 0.95 / top_k 64` e `reasoning_effort: xhigh`.

| Teste | Resultado |
|---|---|
| `tool_calls` (`write_file`) | ✅ `finish=tool_calls`, nome certo, argumentos JSON válidos com `path` e `content`, raciocínio só em `reasoning_content` (nada vazou para `content`), 14,8 s |
| DTO Java 8 de RH: tempo até o 1º token | **0,91 s** |
| DTO Java 8: raciocínio | 7.288 tokens a **43,0 tok/s** |
| DTO Java 8: código | 4.917 tokens a **135,4 tok/s** |
| DTO Java 8: decode total | **59,3 tok/s** (12.186 tokens, 206,9 s de parede) |
| DTO Java 8: conteúdo | `equals`, `hashCode`, `toString`, `main` com testes presentes |
| Aceitação DFlash-2 por fase (trace) | código **87%** (~14 tokens/rodada); raciocínio e texto livre ~17–21% com `temperature 1.0` |
| Contexto longo: tamanho | **204.288 tokens** populados (código sintético; chaves a 5%, 50% e 95%) |
| Contexto longo: chaves | ✅ **3/3** na resposta (módulo `keys.py` com as três) |
| Contexto longo: prefill frio | **1.348 tok/s** (151,8 s); a referência upstream mede ~880 tok/s |
| Contexto longo: saída com 204K | raciocínio **34,3 tok/s**, código **168,5 tok/s**, decode 35,9 tok/s (3.874 tokens) |
| Turno 2 (mesmo system + mesmo bloco + nova instrução) | 204.288 tokens do cache, 265 novos, **tempo até o 1º token de 1,25 s** (prompt em 954 ms) |
| Turno 2: saída | raciocínio 32,3 tok/s, código 93,6 tok/s, decode 42,4 tok/s |
| Memória no contexto longo | VRAM máx. **13.803 MiB**, RSS 4,8 GB, swap intacto |

Comparação com a referência upstream (RTX 3060 12 GB, PCIe 4.0 x16, `agent` + `mix`, turnos curtos do Pi, greedy): ~51 tok/s de raciocínio, ~111 de código, ~60 no total. Aqui, com `temperature 1.0`: 43 / 135 / 59.

Os tokens por fase são contados com o `/tokenize` do próprio servidor sobre o texto recebido, divididos pelo tempo de parede de cada fase no cliente (inclui HTTP). A aceitação vem de `bench/rounds_by_phase.py` sobre o log com `--glimmer-trace`.
