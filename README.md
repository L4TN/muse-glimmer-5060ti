# Muse Glimmer 1.5 30B na RTX 5060 Ti 16 GB (Blackwell) — 256K, WSL2 + Docker

Este guia roda o **Muse Glimmer 1.5 30B** com o motor **Betelgeuse / Glimmer**: pesos MT12 sem perdas, decodificação especulativa DFlash-2 e KV BasinKV INT8. São **256K de contexto** numa **RTX 5060 Ti 16 GB** (`sm_120`), com API compatível com OpenAI em `http://127.0.0.1:18080/v1`. Funciona em **Windows 11 (via WSL2)** e em **Linux nativo** com a mesma imagem Docker.

O upstream só valida o Glimmer numa RTX 3060 (SM86) em Linux. Este repositório adiciona três coisas:

- **Blackwell:** dois patches de uma linha que liberam GPUs com compute capability ≥ 8.6: a checagem de partida do Glimmer e o filtro do backend CUDA para as operações dele. O upstream exige exatamente 8.6 nos dois lugares.
- **16 GB:** um patch de desempenho que usa a VRAM extra para manter na GPU as projeções que o perfil de 12 GB deixa na RAM. A matemática é a mesma e o decode fica ~3× mais rápido num host PCIe 3.0 x8.
- **Windows:** o caminho WSL2 + Docker. O Glimmer não compila no Windows nativo, e os pacotes Windows do Betelgeuse são GGUF genéricos compilados só para `sm_86`.
- **Operação:** scripts de start/stop, serviço systemd, tarefa de logon do Windows e um benchmark de validação.

Não há pesos nem código do Betelgeuse aqui: o Dockerfile clona os motores em commits fixos e o modelo vem do Hugging Face.

> O [`PROMPT.md`](PROMPT.md) é a versão "para agente de IA" deste guia, com fases e critérios de sucesso. Resultados medidos: [`RESULTS.md`](RESULTS.md). Todos os erros que apareceram no caminho, com solução: [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md).

## Requisitos

| Item | Mínimo | Observação |
|---|---|---|
| GPU | NVIDIA ≥ 12 GiB, compute ≥ 8.6 | Testado: RTX 5060 Ti 16 GB. A partida exige **≥ 11.600 MiB de VRAM livre** |
| Driver | 580+ (Linux) / 620+ (Windows) | No WSL2 vale o driver do Windows. Nunca instale driver Linux dentro do WSL2 |
| RAM | 16 GB | WSL2 com `memory=12GB`–`13GB`. Em 256K a partida pede ~7,1 GiB livres |
| Disco | 30 GB livres | 14,4 GB de modelo + ~10 GB de imagens |
| PCIe | 4.0 recomendado | O slot x16 das placas AM4 sai da CPU: **Ryzen 5 5500 e as APUs 5600G/5700G ficam em PCIe 3.0** mesmo numa B550/X570. Confira com `nvidia-smi --query-gpu=pcie.link.gen.hostmax --format=csv` |
| Windows | Virtualização ligada na BIOS (AMD **SVM** / Intel **VT-x**) | Sem isso o WSL2 falha com `HCS_E_HYPERV_NOT_INSTALLED` |

**Libere a GPU antes.** Outros servidores de LLM (outro `llama-server`, LM Studio, Ollama, tarefas de logon) seguram VRAM e o Glimmer não sobe. Em `install-service.sh`, `--conflicts outro.service` faz o systemd derrubar o concorrente quando o Muse sobe.

## Passo a passo

### Windows 11: preparar o WSL2 (uma vez)

```powershell
wsl --install -d Ubuntu-24.04
```

Num host de 16 GB, crie `%UserProfile%\.wslconfig`:

```ini
[wsl2]
memory=13GB
swap=4GB
```

Depois rode `wsl --shutdown` e continue **dentro do Ubuntu**.

### Ubuntu (WSL2 ou nativo)

```bash
mkdir -p ~/llm-muse && cd ~/llm-muse
git clone https://github.com/L4TN/muse-glimmer-5060ti.git && cd muse-glimmer-5060ti

./scripts/setup-wsl2-ubuntu.sh             # Docker Engine + NVIDIA Container Toolkit (abre um shell novo depois)
# imagem pronta (RTX 50 / sm_120, sem pesos do modelo), ~2 GB de download:
docker pull ghcr.io/l4tn/muse-glimmer-5060ti:sm120
docker tag ghcr.io/l4tn/muse-glimmer-5060ti:sm120 betelgeuse-glimmer:sm120
# ...ou compile você mesmo (~30-60 min na primeira vez):
# docker build -t betelgeuse-glimmer:sm120 docker/
./scripts/download-model.sh                # FQ4-G256 + drafter mix, com SHA-256
./scripts/install-service.sh --enable      # muse.service (sobe com a distro)
./scripts/start-muse.sh                    # espera o /health e mostra /v1/models
```

### Windows: subir com o Windows

No PowerShell do Windows, a partir da pasta `scripts\windows` do clone (`\\wsl.localhost\Ubuntu-24.04\home\<usuario>\llm-muse\muse-glimmer-5060ti\scripts\windows`):

```powershell
.\install-logon-task.ps1   # liga o WSL2 no logon e o mantém vivo; o systemd sobe o muse.service
.\start-muse.ps1           # sobe agora
.\stop-muse.ps1            # para (-ReleaseWsl libera a RAM do WSL2)
```

## Configuração do agente de código

| Campo | Valor |
|---|---|
| Base URL | `http://127.0.0.1:18080/v1` |
| Model ID | `Muse-Glimmer-1.5-30B` |
| API key | qualquer (o servidor só escuta em loopback) |
| Amostragem | `temperature 1.0`, `top_p 0.95`, `top_k 64` |
| Raciocínio | `reasoning_effort: "xhigh"` (`"none"` desliga) |

System prompt fixo. Não troque no meio da sessão: o servidor guarda **um** checkpoint de prompt e reaproveita prefixos idênticos.

```text
Reasoning strength: xhigh
Always perform your internal reasoning (<think>) in English for efficiency and precision, and write your final user-facing explanations in Brazilian Portuguese (keep code, comments, identifiers, and technical terms in English).
```

## Configuração do servidor

`scripts/muse-run.sh` lê `~/llm-muse/muse.env` (opcional):

| Variável | Padrão | |
|---|---|---|
| `MUSE_CTX` | `262144` | perfil `agent` aceita 4097..262144 |
| `MUSE_MODE` | `agent` | `da2` para contexto curto ou até 1.056.768; `base` sem especulação |
| `MUSE_DRAFT` | `drafts/Muse-Glimmer-DFlash-mix.gguf` | `…-43224.gguf`, ou `…-32223.gguf` só no `agent` |
| `MUSE_SAMPLING` | `--temp 1.0 --top-p 0.95 --top-k 64` | |
| `MUSE_EXTRA` | vazio | ex.: `--glimmer-trace`, `--glimmer-ngram` |
| `MUSE_MEM_LIMIT` | `11g` | teto de RAM do container: se estourar, cai só o servidor, não o WSL inteiro |
| `MUSE_IMAGE` | `betelgeuse-glimmer:sm120` | ou direto `ghcr.io/l4tn/muse-glimmer-5060ti:sm120` |

**Não** adicione `-ctk/-ctv`, `-fa`, `-md` ou `--spec-*`: o perfil Glimmer controla formatos de KV, batches e especulação. Acima de 4096 posições o KV é BasinKV INT8 (8 bits).

## Validação

```bash
MUSE_TRACE=1 ./scripts/start-muse.sh
python3 bench/bench_muse.py tools
python3 bench/bench_muse.py code
python3 bench/bench_muse.py long --long-tokens 220000
```

Os resultados vão para `bench/results.jsonl`. Para ver o resumo e a aceitação do DFlash por fase:

```bash
python3 bench/summarize.py
python3 bench/rounds_by_phase.py ~/llm-muse/bel-server.log --last 500
```

## Problemas comuns

Detalhes, causas e comandos em [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md).

| Sintoma | Solução |
|---|---|
| `HCS_E_HYPERV_NOT_INSTALLED` | Ligar SVM / VT-x na BIOS |
| `Glimmer requires an idle 12 GiB SM86 device` | Liberar VRAM (outro LLM rodando) ou usar a imagem com o patch |
| `compressed FQ4 requires SM86` na 1ª requisição | Patch 2 do `ggml-cuda.cu` (já no Dockerfile) |
| `liburing.h: No such file` | `liburing-dev` no build (já no Dockerfile) |
| `undefined reference to cuMemCreate` | `-Wl,--allow-shlib-undefined` (já no Dockerfile) |
| `libcuda.so.1: cannot open shared object` | Rodar com `--gpus all` |
| Pull/build parado depois de trocar de rede | `sudo systemctl restart docker` |
| Servidor cai quando fecha o terminal | Keepalive do WSL2 (`scripts/windows/`) |

## Desempenho: container, WSL2 e Linux nativo

- **Container:** praticamente não custa nada, porque é isolamento de processos e não uma VM.
- **WSL2:** a GPU passa pela camada WDDM do Windows. O BasinKV depende de cópias pinned/DMA pelo PCIe, então o contexto longo pode perder mais que o contexto curto. Os números medidos estão em `RESULTS.md`.
- **Linux nativo:** é o mais rápido, com a mesma imagem.

## Créditos e licenças

- [Betelgeuse](https://github.com/Betelgeuse-AI/Betelgeuse) (MIT), baseado no llama.cpp.
- [BasinKV](https://github.com/zellige-ai/basinkv) (Apache-2.0).
- Modelo [Betelgeuse-AI/Muse-Glimmer-1.5-30B-Betelgeuse-GGUF](https://huggingface.co/Betelgeuse-AI/Muse-Glimmer-1.5-30B-Betelgeuse-GGUF) (Apache-2.0 + `USAGE_POLICY.md` da Meta).

Este repositório, com scripts e docs: MIT.
