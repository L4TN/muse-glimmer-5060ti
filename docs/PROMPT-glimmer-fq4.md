> **Guia do perfil antigo (`MUSE_PROFILE=glimmer`).** Desde 2026-12-22 o padrão deste repositório é o perfil `gsq`, descrito no [`PROMPT.md`](../PROMPT.md). Para seguir este guia, use `./scripts/download-model.sh glimmer` e ponha `MUSE_PROFILE=glimmer` em `~/llm-muse/muse.env`.

Você é um engenheiro de sistemas/MLOps. Sua missão é configurar, compilar, baixar, subir e validar localmente o modelo **Muse Glimmer 1.5 30B** em **inteligência máxima (`xhigh`)**, com **256K de contexto (262144 tokens)** e o **maior TPS possível sem sacrificar precisão**, expondo uma API compatível com OpenAI em `http://127.0.0.1:18080/v1`.

Este prompt é **agnóstico de sistema operacional**, mas o motor não é: o backend Glimmer do Betelgeuse **só compila e roda em Linux x86-64 com CUDA** (`tools/server/glimmer/CMakeLists.txt` aborta com `"Glimmer currently requires Linux and GGML_CUDA"`). Por isso o caminho é sempre um **container Docker Linux**: em Linux nativo direto, e no Windows 11 dentro do **WSL2**. Os arquivos prontos (Dockerfile, scripts, benchmark) estão no repositório `https://github.com/L4TN/muse-glimmer-5060ti`. Use-os em vez de reescrever.

> Guia revisado em 2026-12-21 contra Betelgeuse `6ead97b` / v0.10.1, BasinKV `b57cbb9`, CUDA 13.3.1, driver Windows 621.24. Se alguma versão mudou, **releia a documentação upstream** antes de seguir (regra 3) e atualize este arquivo.

---

### 1. Hardware-alvo e arquitetura obrigatória

* **GPU:** NVIDIA GeForce RTX 5060 Ti 16GB GDDR7 (Blackwell, compute capability **12.0** / `sm_120`, PCIe 5.0 x8). Link PCIe em Gen1 com a GPU ociosa é economia de energia normal.
* **RAM:** **16 GB já bastam** (é a RAM da máquina de referência do Betelgeuse). No perfil `agent` em 256K a checagem de partida exige ~7,1 GiB de `MemAvailable` e o pico medido upstream foi ~4,7 GiB de RSS. 32 GB dá mais folga, não é obrigatório.
* **Motor:** **Betelgeuse** (`https://github.com/Betelgeuse-AI/Betelgeuse`), backend **Glimmer**: pesos empacotados **MT12** sem perdas + decodificação especulativa **DFlash-2** + KV frio **BasinKV** (`https://github.com/zellige-ai/basinkv`, commit **exato** `b57cbb9e32d259c71356d2ab4ae47db08f2a8854`; o CMake confere o SHA-256 de 3 arquivos).
* **Modelo:** `Betelgeuse-AI/Muse-Glimmer-1.5-30B-Betelgeuse-GGUF`
  * Pesos: `Muse-Glimmer-1.5-30B-FQ4-G256.gguf` — **14.381.453.504 bytes (13,39 GiB)**, conversão bit-exata do INT4 oficial da Meta. O motor recusa outro tamanho.
  * Drafter DFlash-2: **`drafts/Muse-Glimmer-DFlash-mix.gguf`** — **1.109.625.280 bytes (1,03 GiB)**. Alternativas aceitas pelo motor: `drafts/Muse-Glimmer-DFlash-43224.gguf` e, só no modo `agent`, `drafts/Muse-Glimmer-DFlash-32223.gguf`.
  * Confira os dois com o `SHA256SUMS` do próprio repositório.
* **Travamento de Inteligência Máxima (NÃO negociar):**
  * **Contexto:** `-c 262144`.
  * **KV Cache 8-bit:** no perfil `--glimmer-mode agent`, acima de 4096 posições os 13 layers globais usam **BasinKV INT8** automaticamente (o perfil `agent` exige INT8 e recusa `--glimmer-basin 4`). **Não** passe `-ctk/-ctv`, `-fa`, `-md`, `--spec-*` nem outras flags genéricas: a documentação diz que o perfil controla layout, formatos de KV, batches e workspace.
  * **Amostragem oficial:** `temperature: 1.0`, `top_p: 0.95`, `top_k: 64` (padrão do servidor via `--temp 1.0 --top-p 0.95 --top-k 64`; também pode ir por requisição). O verificador do DFlash compara cada token aceito com o amostrador do alvo, então a amostragem não muda a saída, só a taxa de aceitação.
  * **Raciocínio:** o template ATEM do modelo usa `reasoning_effort` (`low|medium|high|xhigh`, padrão `xhigh`). Mande `"reasoning_effort": "xhigh"` por requisição. `--reasoning off` ou `"reasoning_effort": "none"` desligam o raciocínio de verdade.
  * **System Prompt fixo** (não mude no meio da sessão: o servidor guarda **um** checkpoint de prompt e reaproveita prefixos idênticos):
    ```text
    Reasoning strength: xhigh
    Always perform your internal reasoning (<think>) in English for efficiency and precision, and write your final user-facing explanations in Brazilian Portuguese (keep code, comments, identifiers, and technical terms in English).
    ```
  * **Modo 100% texto/código:** o repositório Betelgeuse do modelo não tem `mmproj`, e o Glimmer não suporta multimodal. Nunca baixe `mmproj` do repositório `meta-models`.

---

### 2. Regras de segurança e execução

1. **Não altere overclock, voltagem, Power Limit nem BIOS automaticamente.** Se precisar ligar virtualização (SVM/VT-x) na BIOS, peça ao usuário.
2. **Não reinstale nem remova o driver NVIDIA** sem confirmação explícita. No WSL2 **nunca** instale driver NVIDIA de Linux.
3. **Nunca chute flags:** leia `README.md`, `docs/glimmer-server.md`, `tools/server/glimmer/CMakeLists.txt` e `bel-server --help` antes de executar.
4. Execute **uma fase por vez** e valide o critério de sucesso antes de avançar.
5. **Não pare serviços, processos ou tarefas agendadas que você não iniciou** (por exemplo outro `llama-server`, LM Studio, Ollama, uma tarefa de logon) sem perguntar. Eles costumam segurar a VRAM.
6. **Diretório de trabalho:** `~/llm-muse` (Linux/WSL2). Repositório em `~/llm-muse/muse-glimmer-5060ti`, modelos em `~/llm-muse/models/betelgeuse`.

---

### 3. Decisão automática de SO

* **Linux nativo:** Docker + NVIDIA Container Toolkit direto no host (driver NVIDIA 580+). Melhor desempenho.
* **WSL2 (Ubuntu dentro do Windows):** o mesmo container. Checagens extras:
  * A distro precisa **iniciar**. Erro `HCS_E_HYPERV_NOT_INSTALLED` com os recursos do Windows já ligados = virtualização desligada na BIOS (`(Get-CimInstance Win32_Processor).VirtualizationFirmwareEnabled` = `False`). Peça ao usuário para ligar **SVM Mode** (AMD) ou **Intel VT-x** e reiniciar.
  * `free -h` dentro do WSL2: precisa de **≥ 8 GiB disponíveis** para 256K. Num host de 16 GB use `%UserProfile%\.wslconfig` com `memory=12GB`–`13GB` e `swap=4GB`.
  * `systemd=true` em `/etc/wsl.conf` (padrão no Ubuntu 24.04).
  * O WSL2 desliga a VM quando nenhum processo do Windows está ligado a ele: use o keepalive de `scripts/windows/`.
  * `localhost:18080` é encaminhado automaticamente para o Windows.
* **Windows 11 nativo:** **não existe** caminho Glimmer. Os pacotes Windows do Betelgeuse (`windows-x86_64-cuda12/13.zip`) são builds GGUF genéricos, compilados **só para `sm_86`** e sem o Glimmer. Vá para o WSL2. Se o WSL2 for impossível, informe o usuário: o Plano B (llama.cpp) não cabe em 16 GB com 256K (ver Fase 5).

---

### Fase 1 — Auditoria (entregue tabela `OK` / `FALTA` + versão)

1. SO e shell; no Windows, se o WSL2 **inicia** (`wsl -l -v` e um comando real) e o estado da virtualização no firmware.
2. GPU: `nvidia-smi --query-gpu=name,compute_cap,driver_version,memory.total,memory.free,pcie.link.gen.current,pcie.link.width.current --format=csv`.
3. **Processos na GPU:** liste quem usa VRAM (`nvidia-smi`; no Windows o contador `\GPU Process Memory(*)\Dedicated Usage`, onde a VM do WSL2 aparece como `vmwp`; dentro do WSL2 `fuser -v /dev/dxg`). O Glimmer **exige ≥ 11.600 MiB livres** na partida. Procure serviços systemd, tarefas agendadas e apps de inicialização que sobem LLMs.
4. Disco: **≥ 30 GB livres** no volume da distro (14,4 GB de modelo + ~10 GB de imagens Docker + cache).
5. RAM do host e, no WSL2, o limite efetivo (`free -h`).
6. Ferramentas: `git`, `curl`, `python3`, `docker`, `nvidia-ctk`, `hf`. O CUDA Toolkit **não** é necessário no host: ele fica na imagem de build.

### Fase 2 — Instalar o que falta

* Ubuntu (nativo ou WSL2): `scripts/setup-wsl2-ubuntu.sh` instala Docker Engine (repositório oficial `download.docker.com`) e NVIDIA Container Toolkit (`nvidia.github.io`), registra o runtime `nvidia` e roda um `nvidia-smi` dentro de um container.
* **Critério de sucesso:** `docker run --rm --gpus all nvidia/cuda:13.3.1-base-ubuntu24.04 nvidia-smi` mostra a GPU com `compute_cap` 12.0.

### Fase 3 — Compilar a imagem do Betelgeuse para `sm_120`

1. `docker build -t betelgeuse-glimmer:sm120 docker/`. O Dockerfile clona Betelgeuse e BasinKV nos commits fixados e compila `llama-server`, `llama-cli` e `bel-monitor` com `-DCMAKE_CUDA_ARCHITECTURES=120 -DBEL_GLIMMER_BASINKV=/src/basinkv` (o ggml troca `120` por `120a` sozinho).
2. **Dependências e flags de build que a doc upstream não lista** (já estão no Dockerfile): `liburing-dev` no build e `liburing2` no runtime (`moe_pager.cpp` usa io_uring); `-DCMAKE_EXE_LINKER_FLAGS=-Wl,--allow-shlib-undefined`, porque não há `libcuda.so.1` durante o `docker build`; `-DGGML_NATIVE=OFF` para a imagem rodar em qualquer x86-64 com AVX2. Para todo erro conhecido, consulte `TROUBLESHOOTING.md` antes de improvisar.
3. **Dois patches de código**, ambos trocando "exatamente SM 8.6" por "≥ 8.6". Kernels, orçamentos de memória e perfis não mudam:
   * `tools/server/glimmer/glimmer.cu`: guard de partida (`"Glimmer requires an idle 12 GiB SM86 device"`), `prop.major != 8 || prop.minor != 6` → `(prop.major * 10 + prop.minor) < 86`.
   * `ggml/src/ggml-cuda/ggml-cuda.cu`, `supports_op(GGML_OP_CUSTOM)`: `cc == GGML_CUDA_CC_AMPERE_GA10X` → `cc >= …`. Sem isso o servidor sobe, mas aborta na primeira geração com `compressed FQ4 requires SM86`, porque a operação cai no stub de CPU.

   Se alguma linha mudar no upstream, o build falha de propósito: releia o código antes de ajustar.
   * **Patch 3, de desempenho** (`docker/patches/0003-glimmer-promote-spilled-projections.patch`, `--build-arg GLIMMER_PROMOTE=1`, padrão): no decode, promove para a VRAM livre também as `attn_q`/`attn_output` que o perfil de 12 GB deixa em RAM pinned. Upstream o teto é 52 gates; com o patch são 152 projeções, com 512 MiB de folga. A matemática não muda. Na 5060 Ti com host PCIe 3.0 x8, a verificação caiu de ~194 para ~63 ms por rodada.
   * **Diagnóstico de banda:** confira `pcie.link.gen.current`/`width` **sob carga**. Ryzen 5 5500/5600G têm só PCIe 3.0. O BasinKV e o DMA de pesos dependem dessa banda.
4. Tempo: ~45–60 min na primeira vez com 4 jobs e 6 vCPU num Ryzen 5 5500; rebuilds com ccache levam minutos. Imagem final: ~4,7 GB.
* **Critério de sucesso:** `docker run --rm --gpus all betelgeuse-glimmer:sm120 --help` lista `--glimmer-mode` e `--glimmer-draft`. Sem `--gpus all` o binário falha com `libcuda.so.1: cannot open shared object file`, o que é esperado.

### Fase 4 — Baixar o modelo (sem `mmproj`)

* `scripts/download-model.sh` baixa só `Muse-Glimmer-1.5-30B-FQ4-G256.gguf`, `drafts/Muse-Glimmer-DFlash-mix.gguf` e `SHA256SUMS`, e confere os hashes.
* **Critério de sucesso:** `sha256sum -c` OK nos dois, tamanhos exatos acima, nenhum `mmproj`.

### Fase 5 — Subir o servidor

Comando efetivo (montado por `scripts/muse-run.sh` e executado pelo `muse.service`):

```text
docker run --rm --name muse --gpus all --network host --ipc host --ulimit memlock=-1 \
  -v ~/llm-muse/models/betelgeuse:/models:ro betelgeuse-glimmer:sm120 \
  -m /models/Muse-Glimmer-1.5-30B-FQ4-G256.gguf \
  -c 262144 --parallel 1 --host 127.0.0.1 --port 18080 -a Muse-Glimmer-1.5-30B \
  --temp 1.0 --top-p 0.95 --top-k 64 \
  --glimmer-mode agent --glimmer-draft /models/drafts/Muse-Glimmer-DFlash-mix.gguf
```

* Use `--glimmer-mode`/`--glimmer-draft`. As variáveis `BEL_GLIMMER`/`BEL_GLIMMER_DRAFT` são só fallback legado.
* `--glimmer-trace` acrescenta uma linha por rodada no log, com tempos e aceitação. Use nos benchmarks.
* `scripts/install-service.sh [--enable] [--conflicts outro.service]` instala o `muse.service`. Logs em `~/llm-muse/bel-server.log`, PID em `~/llm-muse/bel-server.pid`.
* **Plano B (só se o Glimmer falhar de vez):** `llama-server` oficial com `meta-models/Muse-Glimmer-1.5-30B-GGUF` (`INT4-Q4_K` de 14,6 GB + `dflash-…` de 1,75 GB). **Atenção:** os dois juntos já passam de 16 GB antes do KV de 256K, então o `--fit on` empurra camadas para a RAM. Isso viola a regra anti-spill e derruba o TPS. Informe o usuário antes.
* **Critério de sucesso:** `curl http://127.0.0.1:18080/v1/models` retorna HTTP 200 com o id `Muse-Glimmer-1.5-30B`, sem erro no log.

### Fase 6 — Validação (`bench/bench_muse.py`)

Todos os testes usam o System Prompt fixo, `temperature 1.0 / top_p 0.95 / top_k 64` e `reasoning_effort: xhigh`, e gravam JSON em `bench/results.jsonl`.

1. `python3 bench/bench_muse.py tools` — `tool_calls` JSON válido (`write_file`) com raciocínio separado em `reasoning_content`.
2. `python3 bench/bench_muse.py code` — DTO Java 8 de RH (15 campos, 2 construtores, 30 getters/setters, validação, `equals/hashCode/toString`, `main` com testes). Mede TPS do raciocínio, TPS do código (tokens contados pelo `/tokenize` do servidor) e, com `--glimmer-trace`, a aceitação do DFlash-2 (`python3 /opt/betelgeuse/scripts/glimmer/rounds.py` sobre o log).
3. `python3 bench/bench_muse.py long --long-tokens 220000` — ~220K tokens de código sintético com 3 chaves (5%, 50%, 95%). Turno 1 frio: prefill TPS, **3/3** e TPS de saída. Turno 2 (mesmo system + mesmo bloco + instrução nova): o tempo até o primeiro token deve cair para segundos (checkpoint de prompt). Prefill frio de ~220K leva vários minutos: use timeouts longos.
4. **Anti-spill:** o harness amostra `nvidia-smi`, RSS do `bel-server`, `MemAvailable` e swap a cada 0,5 s. No Windows confira também a memória compartilhada da GPU (`\GPU Adapter Memory(*)\Shared Usage`) contra o *Sysmem Fallback* do WDDM, e liste outros apps usando VRAM.

### Entrega final

1. Scripts: `scripts/start-muse.sh` / `stop-muse.sh` (Linux/WSL2) e `scripts/windows/start-muse.ps1` / `stop-muse.ps1` / `install-logon-task.ps1` (Windows + WSL2).
2. Configuração do agente de código: **Base URL** `http://127.0.0.1:18080/v1`, **Model ID** `Muse-Glimmer-1.5-30B`, **API key** qualquer, System Prompt fixo acima, `temperature 1.0`, `top_p 0.95`, `top_k 64`, `reasoning_effort: xhigh`.
3. Relatório com os números medidos na máquina (ver `RESULTS.md` do repositório): SO, motor, flags, KV INT8, VRAM vs RAM, TPS de raciocínio e de código (curto e ~220K), prefill frio vs com cache, 3/3.
4. Servidor rodando em `http://127.0.0.1:18080/v1`.
