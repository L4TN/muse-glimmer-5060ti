# Resultados medidos

**Resumo (2026-12-22):** o GSQ-RCO IQ3_XXS com DFlash-2 no Betelgeuse é o mais rápido entre o que testamos nesta RTX 5060 Ti 16 GB, com 256K de contexto. Virou o padrão do repositório (`MUSE_PROFILE=gsq`). Os resultados do perfil anterior estão na [segunda parte](#perfil-anterior-fq4-g256-no-modo-glimmer-2026-12-21).

## Máquina de teste

| Item | Valor |
|---|---|
| GPU | RTX 5060 Ti 16 GB (compute 12.0), memória com overclock de +2000, driver Windows 621.24 |
| Link PCIe | Gen 3 x8: o Ryzen 5 5500 só tem PCIe 3.0 |
| CPU / RAM | Ryzen 5 5500, 16 GB DDR4-2400 (WSL2: `memory=13GB`, `swap=4GB`, 6 vCPU) |
| SO | Windows 11 Pro → WSL2 Ubuntu 24.04 → Docker |
| Imagem | `ghcr.io/l4tn/muse-glimmer-5060ti:sm120` (Betelgeuse `6ead97b`, CUDA 13.3.1) |

## Comparação

`bench/speed.py` ou a versão anterior dele, com os mesmos prompts: código (effort low, até 1200 tokens), raciocínio (xhigh, até 1200) e prosa (low, até 700). `temperature 1.0 / top_p 0.95 / top_k 64`, mediana de 3 execuções, decode informado pelo servidor em tok/s. A VRAM é a total da placa e inclui ~0,7 GB da área de trabalho do Windows. **Rodadas iguais variam 10–15%.**

| Configuração | Contexto | Código | Raciocínio | Prosa | VRAM |
|---|---|---|---|---|---|
| FQ4-G256, Glimmer `agent` + `mix` (padrão antigo) | 256K | 65,5 | 54,1 | 23,8 | 13.796 MiB |
| idem, com 64K | 64K | 67,4 | 52,8 | 26,1 | 13.875 MiB |
| idem, com 32K | 32K | 69,1 | 46,6 | 24,4 | 13.973 MiB |
| bxd 0.3.0, Win16G + draft NVFP4 | 32K | 107,0 | 81,3 | 35,7 | 15.612 MiB |
| **GSQ-RCO IQ3_XXS + DFlash-2, Betelgeuse: mediana das 4** | **256K** | **113,3** | **82,0** | **34,7** | |
| 1ª medição | 256K | 115,5 | 85,3 | 34,3 | 15.536 MiB |
| 2ª medição (como serviço) | 256K | 111,1 | 78,7 | 35,1 | 15.579 MiB |
| 3ª medição (modelo dentro do WSL2) | 256K | 115,6 | 92,3 | 33,2 | 15.884 MiB |
| 4ª medição (scripts como publicados) | 256K | 106,5 | 74,5 | 35,4 | 15.760 MiB |

O README usa a mediana das 4 medições do GSQ-RCO. As outras configurações desta tabela foram medidas uma vez. No padrão antigo, `temperature 0` deu 84,8 / 54,8 / 27,5, e forçar effort baixo em tudo deu 69,9 / 49,3 / 21,9.

O `bxd` com Win16G empata em velocidade, dentro do ruído. Escolhemos o GSQ-RCO pelo contexto de 256K inteiro na placa e pela qualidade publicada. O planejador do `bxd` prevê até ~100K para o Win16G com margem de VRAM menor (`--vram-margin-mb 256`); isso não foi medido.

## Ajuste do draft (GSQ-RCO, 256K)

Uma medição por linha; a linha de cima é a 1ª medição da tabela anterior.

| `--spec-draft-n-max` | Amostragem do draft | Código | Raciocínio | Prosa |
|---|---|---|---|---|
| **15 (padrão)** | greedy | **115,5** | **85,3** | 34,3 |
| 15 | probabilistic | 106,8 | 87,2 | 36,0 |
| 10 | greedy | 96,7 | 64,0 | 34,7 |
| 7 | greedy | 89,2 | 72,8 | 36,8 |

A aceitação do draft explica a diferença entre os tipos de texto. Em raciocínio, cada rodada rendeu ~4,5 a 6 tokens; em prosa, só ~2.

## Validação longa (GSQ-RCO, 256K)

`bench/bench_muse.py all --long-tokens 220000`, com system prompt fixo e `reasoning_effort: xhigh`. A coluna da direita é o mesmo teste no padrão antigo.

| Teste | GSQ-RCO (novo) | FQ4-G256 (antigo) |
|---|---|---|
| `tool_calls` (`write_file`) | OK, JSON válido, 6,5 s | OK, 14,8 s |
| Código longo (DTO Java): raciocínio | **61,8 tok/s** | 43,0 |
| Código longo: código | **196,9 tok/s** | 135,4 |
| Código longo: decode total | **88,7 tok/s** (12.241 tokens, 139 s) | 59,3 (12.186 tokens, 207 s) |
| ~204 mil tokens: chaves achadas | **3/3** | 3/3 |
| ~204 mil tokens: leitura a frio | 674 tok/s, **304 s** até o 1º token | **1.348 tok/s, 152 s** |
| ~204 mil tokens: raciocínio / código na saída | 38,1 / 80,1 tok/s | 34,3 / 168,5 |
| 2º turno, com o texto em cache: 1º token | 2,4 s | **1,25 s** |
| 2º turno: raciocínio / código na saída | 37,0 / 120,0 tok/s | 32,3 / 93,6 |
| VRAM máxima / RAM mínima livre no WSL2 | 15.885 MiB / 6.340 MiB | 13.803 MiB / 7.676 MiB |

**O perfil antigo ainda ganha na leitura a frio de prompts gigantes:** lê ~2x mais rápido. Numa sessão que reaproveita o contexto isso pesa uma vez só; se você manda textos enormes e diferentes a cada pergunta, `MUSE_PROFILE=glimmer` pode ser melhor. No turno longo as respostas em código têm só algumas centenas de tokens, então 80 contra 168 tok/s é uma amostra pequena.

## Checagem rápida de respostas

`bench/sanity.py`, com temperatura 0. Serve para pegar um modelo quebrado, **não** para medir qualidade.

| Configuração | Perguntas | Ferramenta | Chave em ~27K tokens | Chave em ~107K tokens |
|---|---|---|---|---|
| GSQ-RCO no Betelgeuse, 256K | 8/8 | OK | OK (30 s, ~900 tok/s) | OK (135 s, ~790 tok/s) |
| Win16G no bxd, 32K | 8/8 | OK | OK (25 s, ~1.090 tok/s) | não cabe |

O número de qualidade do IQ3_XXS (99,7% do modelo original em AIME25, GPQA-D e LCB) é da ISTA-DASLab. Não o reproduzimos.

## O que não funcionou: GSQ-RCO no bxd

O `bxd` carrega o arquivo da ISTA com o draft NVFP4 do autor do `bxd`, e tudo cabe com 256K. Mas o decode fica lento:

- **Sem ajuste:** 14,8 tok/s em código (mediana de 3) e ~350 ms por rodada, contra ~37 ms previstos pelo planejador dele.
- **Causa:** com 16 tokens por rodada, ele expande todos os pesos GGML para FP16 na VRAM a cada rodada.
- **Nossa tentativa:** expandir em fatias que cabem no cache L2 da GPU. Numa sonda curta de código (temperatura 0, 200 tokens):

| Variante | tok/s | ms por rodada |
|---|---|---|
| Original | 13,6 | 541 |
| Fatias de 20 / 12 MB | 16,0 / 16,0 | 462 / 460 |
| **Fatias de 6 MB** | **26,1** | **282** |
| Fatias de 4 / 3 / 2 / 1 MB | 14,6 / 23,0 / 21,0 / 15,3 | 488 / 321 / 352 / 482 |
| GEMV, janela de 15 / 4 tokens | 8,1 / 10,2 | 882 / 325 |

Os valores entre 1 e 6 MB não seguem uma linha, então há ruído nessa sonda. Mesmo o melhor caso fica muito abaixo do Betelgeuse, e a mudança não foi publicada.

## O que outros publicaram para placas de 16 GB

Condições diferentes das nossas; não compare direto.

- Autor do `bxd`, RTX 5060 Ti, Win16G: 253 tok/s em código e 71 em prosa, com temperatura 0, 256 tokens e melhor de 3. No nosso teste, com temperatura 1.0 e respostas maiores: 107 e 36.
- [TheInfamousJrod](https://github.com/TheInfamousJrod/muse-glimmer-1.5-30b-sm86-sm120-tuning), RTX 5060 Ti, llama.cpp: 54,9 tok/s com 64K e draft; 32,3 com 131K sem draft.

**Correção:** até 2026-12-22 este arquivo dizia que o recorde publicado em 16 GB era "131K a 54,9 tok/s". Estava errado: 54,9 é com 64K, e com 131K são 32,3 sem draft.

---

# Perfil anterior: FQ4-G256 no modo Glimmer (2026-12-21)

Tudo abaixo vale para `MUSE_PROFILE=glimmer` e fica como histórico. Onde se lê "padrão", é o padrão daquela data.

**Status (2026-12-21): Fase 6 completa na RTX 5060 Ti.** `tool_calls` OK, benchmark de código medido, contexto longo de 204K com 3/3 chaves, cache de prefixo em 1,25 s, sem spill de VRAM.

### Máquina de teste

| Item | Valor |
|---|---|
| GPU | RTX 5060 Ti 16 GB (compute 12.0), driver Windows 621.24 (CUDA UMD 13.5) |
| Link PCIe | **Gen 3 x8** (`hostmax=3`, `gpumax=5`): o **Ryzen 5 5500** (chip Cezanne) só tem PCIe 3.0, mesmo numa B550 |
| CPU / RAM | Ryzen 5 5500, 16 GB (WSL2: `memory=13GB`, `swap=4GB`, 6 vCPU), ASUS TUF B550M-PLUS |
| SO | Windows 11 Pro 26200 → WSL2 Ubuntu 24.04 (kernel 6.18) → Docker 29.10 + NVIDIA Container Toolkit 1.20.3 |
| Imagem | `nvidia/cuda:13.3.1`, Betelgeuse `6ead97b`, BasinKV `b57cbb9`, `sm_120` (→ `120a` no ggml), patches 1+2+3 |
| Perfil | `--glimmer-mode agent --glimmer-draft drafts/Muse-Glimmer-DFlash-mix.gguf -c 262144`, BasinKV INT8, `--temp 1.0 --top-p 0.95 --top-k 64` |

### Partida e memória

- Partida em ~40 s até `listening`: `glimmer: MT12 mode=agent context=262144 batch=512 basin=8 DMA=4 ZipVerify=1`.
- `/v1/models` → `Muse-Glimmer-1.5-30B`, `n_ctx 262144`, `ftype FQ4_G256 MT12`. HTTP 200 também pelo Windows.
- VRAM dedicada: 11.835 MiB ocioso sem o patch 3; **13.582–13.628 MiB** em decode com o patch 3 (`promoted=152`). Fica abaixo dos 16.311 MiB.
- Memória compartilhada da GPU no Windows (`vmwp`): ~3.692 MiB. É a RAM **pinned de propósito** (1.827 MiB de cópias de pesos + 1.716 MiB do BasinKV INT8 + 47 MiB de staging), não *Sysmem Fallback*.
- Processo: RSS máx. **4,6 GB**, `MemAvailable` mín. 7,8 GB, swap do WSL2 intacto (4.095 MiB livres o tempo todo).

- Autostart: com `wsl --shutdown` seguido da tarefa de logon `install-logon-task.ps1`, o `muse.service` (enabled) subiu sozinho e o `/health` respondeu em **51 s**.

### Efeito do patch 3 (decode)

Mesma requisição curta de código (`reasoning_effort: low`), em regime estável:

| | Patches 1+2 | Patches 1+2+3 |
|---|---|---|
| Projeções na VRAM no decode | 52 | **152** |
| Verificação por rodada | ~194 ms | **~63 ms** |
| Proposta (drafter) por rodada | ~10 ms | ~10 ms |
| Decode | 17–20 tok/s | **64 tok/s** |
| Potência da GPU | ~67 W | 130–145 W |

### Fase 6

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

### Varredura de perfis (2026-12-21)

Sondagem curta com amostragem real (`temperature 1.0 / top_p 0.95 / top_k 64`), média de 2 execuções por tipo: código (effort low, 1200 tokens), raciocínio (effort xhigh, 1200 tokens) e prosa (effort low, 700 tokens). Os valores são o decode do servidor em tok/s. **O ruído entre rodadas iguais é de ±10–15%**: compare as duas linhas `agent + mix`.

| Perfil | Código | Raciocínio | Prosa | VRAM | RAM livre WSL |
|---|---|---|---|---|---|
| **`agent` + `mix`, 256K (padrão)** | 72.2 | 46.3 | 28.4 | 13 703 MiB | 7 687 MiB |
| `agent` + `mix`, 256K (repetição) | 64.5 | 55.4 | 24.7 | 13 693 MiB | 7 933 MiB |
| `agent` + `mix` + `--glimmer-ngram` | 68.5 | 51.1 | 26.9 | 13 704 MiB | 7 927 MiB |
| `agent` + `32223` | 63.4 | 44.4 | 22.2 | 13 771 MiB | 7 812 MiB |
| `agent` + `43224` | 71.8 | 48.6 | 21.9 | 13 909 MiB | 7 936 MiB |
| `da2` + `mix`, **512K** | 19.1 | 16.5 | 6.8 | 12 113 MiB | 6 165 MiB |
| `da2` + `mix`, **1M** | não sobe: `insufficient host memory for Glimmer and KV reserve` (o guard pede ~12,3 GiB livres; o WSL com 16 GB tem ~11,9) | | | | |

O que se conclui:

- **O padrão (`agent` + `mix`, 256K) já é o melhor perfil nesta máquina.** Os drafts `32223` e `43224`, que no RTX 3060 do upstream ganharam em raciocínio e em código, aqui ficaram iguais ou piores dentro do ruído. A prosa caiu nos dois.
- O `--glimmer-ngram` fica dentro do ruído numa sondagem curta. Ele só ajuda quando a resposta copia trechos longos do contexto (edição de arquivos). Por isso fica opcional (`MUSE_EXTRA=--glimmer-ngram`).
- **A VRAM já está praticamente toda aproveitada.** O patch 3 promove todas as projeções menos as 4 que o anel de DMA exige. Os ~2,5 GB livres não têm mais pesos para receber.
- O `da2` acima de 256K é ~3× mais lento, porque perde a promoção para a VRAM do perfil `agent`. Use só se precisar de mais de 256K num único prompt.
- Comparação com o que foi publicado para GPUs de 16 GB ([lifeidle/muse-glimmer-1.5-30b-benchmarks](https://github.com/lifeidle/muse-glimmer-1.5-30b-benchmarks)): a referência citada aqui estava errada; veja a correção na primeira parte deste arquivo.

#### Quando a RAM for para 32 GB

1. Ligar o XMP na BIOS.
2. No `.wslconfig`, colocar `memory=26GB`; no `muse-run.sh`, colocar `MUSE_MEM_LIMIT=14g` (o perfil 1M usa ~10,4 GB de RSS de pico no upstream).
3. Testar `MUSE_MODE=da2 MUSE_CTX=1056768` (1M). Se o decode ficar baixo como em 512K, o 1M fica como perfil separado para documentos gigantes, e o dia a dia continua em `agent` 256K.

Os tokens por fase são contados com o `/tokenize` do próprio servidor sobre o texto recebido, divididos pelo tempo de parede de cada fase no cliente (inclui HTTP). A aceitação vem de `bench/rounds_by_phase.py` sobre o log com `--glimmer-trace`.
