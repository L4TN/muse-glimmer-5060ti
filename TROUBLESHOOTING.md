# Problemas encontrados e soluções

Todos estes erros aconteceram de verdade na instalação de referência (Windows 11 + WSL2 + RTX 5060 Ti). Os itens 1 a 11 estão na ordem em que aparecem num setup do zero. Os itens 2, 8, 8b, 8c e 8d só valem para o perfil antigo (`MUSE_PROFILE=glimmer`); os itens 12 a 16 vieram com o perfil `gsq`.

## 1. WSL2 não inicia: `HCS_E_HYPERV_NOT_INSTALLED`

```
WSL2 is unable to start since virtualization is not enabled on this machine.
Error code: Wsl/Service/CreateInstance/CreateVm/HCS/HCS_E_HYPERV_NOT_INSTALLED
```

**Causa:** os recursos do Windows estavam ligados (`VirtualMachinePlatform`, `Microsoft-Windows-Subsystem-Linux` e `Hyper-V` = Enabled), mas a virtualização estava **desligada no firmware**:

```powershell
(Get-CimInstance Win32_Processor).VirtualizationFirmwareEnabled   # False
```

**Solução:** entre na BIOS e ligue **SVM Mode** (AMD; em ASRock fica em *OC Tweaker → Advanced CPU Configuration*, em outras placas em *Advanced → CPU Configuration*) ou **Intel VT-x**. Reinicie. O comando acima passa a mostrar `True`.

## 2. Glimmer não compila no Windows nativo

```
CMake Error: Glimmer currently requires Linux and GGML_CUDA
```

**Causa:** `tools/server/glimmer/CMakeLists.txt` só aceita Linux. Os zips Windows do Betelgeuse (`windows-x86_64-cuda12/13.zip`) são builds GGUF genéricos, **sem Glimmer** e compilados **só para `sm_86`**, então nem rodam numa RTX 50.

**Solução:** use WSL2 + Docker (este repositório).

## 3. Outro LLM segurando a VRAM

Sintomas: `nvidia-smi` dentro de um container mostra só ~2 GB livres. No Windows a memória aparece no processo **`vmwp`** (a VM do WSL2). O Glimmer exige **≥ 11.600 MiB livres** na partida (`"Glimmer requires an idle 12 GiB SM86 device"`; no Blackwell, depois do patch, a mensagem é a mesma).

Onde procurar:

```bash
# dentro do WSL2
fuser -v /dev/dxg                       # quem tem a GPU aberta
systemctl list-units --type=service | grep -iE 'llama|qwen|ollama|vllm'
```

```powershell
# no Windows
nvidia-smi
Get-Counter '\GPU Process Memory(*)\Dedicated Usage'
Get-ScheduledTask | ? { $_.Actions.Execute -match 'llama|wsl|\.bat' }   # tarefas de logon
Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run     # ex.: LM Studio --run-as-service
```

No setup de referência havia dois concorrentes: um `llama-server` de outro modelo num serviço systemd do WSL2 e uma tarefa de logon do Windows que subia um `llama-server` nativo.

**Solução:** pare o concorrente e, se quiser alternar, instale o Muse com `./scripts/install-service.sh --conflicts nome-do-outro.service`: o systemd derruba um quando o outro sobe. Exporte tarefas agendadas antes de removê-las (`Export-ScheduledTask`).

## 4. `docker pull` / `docker build` travado depois de trocar de rede

Sintoma: uma camada fica parada (`38.80MB / 1.51GB`) por minutos.

**Causa:** conexões TCP do `dockerd` presas na rede antiga.

**Solução:** `sudo systemctl restart docker` e rode o build de novo. O que já foi baixado ou compilado fica no cache.

## 5. Build: `fatal error: liburing.h: No such file or directory`

```
/src/Betelgeuse/src/moe-uring.h:37:10: fatal error: liburing.h: No such file or directory
```

**Causa:** `src/CMakeLists.txt` linka `uring` (o `moe_pager.cpp` faz leituras `O_DIRECT` via io_uring). A doc upstream só diz que *"liburing is not bundled"*.

**Solução:** `liburing-dev` no estágio de build e `liburing2` no runtime (já está no `docker/Dockerfile`).

## 6. Build: `undefined reference to cuMemCreate` / `libcuda.so.1 not found`

```
/usr/bin/ld: warning: libcuda.so.1, needed by bin/libggml-cuda.so.1.2.0, not found
/usr/bin/ld: bin/libggml-cuda.so.1.2.0: undefined reference to `cuGetErrorString'
```

**Causa:** dentro do `docker build` não existe driver NVIDIA. O `libcuda.so.1` é injetado só quando o container roda com `--gpus all`, mas o linker dos executáveis tenta resolver os símbolos da API do driver.

**Solução:** `-DCMAKE_EXE_LINKER_FLAGS=-Wl,--allow-shlib-undefined`, igual ao `.devops/cuda.Dockerfile` do próprio Betelgeuse.

## 7. `bel-server: error while loading shared libraries: libcuda.so.1`

**Causa:** o container rodou sem GPU.

**Solução:** sempre `docker run --gpus all …` (até para `--help`). Se `--gpus all` falhar, rode `sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker`.

## 8. GPU recusada em tempo de execução (guard SM86)

```
Glimmer requires an idle 12 GiB SM86 device
```

**Causa:** `tools/server/glimmer/glimmer.cu` aceitava **só** compute capability 8.6 (`prop.major != 8 || prop.minor != 6`).

**Solução:** o Dockerfile troca essa condição por `(prop.major * 10 + prop.minor) < 86`. Se o upstream mudar a linha, o `grep` do Dockerfile falha de propósito.

## 8b. Servidor cai na primeira requisição: `compressed FQ4 requires SM86`

```
/src/Betelgeuse/src/llama-graph.cpp:1965: compressed FQ4 requires SM86
.../libggml-base.so.1(ggml_abort+0x15b)
.../libggml-cpu.so.1(ggml_graph_compute+0x1db)
```

O servidor sobe, carrega o modelo e responde `/v1/models`, mas **aborta na primeira geração** e o systemd o reinicia.

**Causa:** a mensagem engana. Esse `GGML_ABORT` é o *stub de CPU* da operação customizada do matmul FQ4 comprimido; ele só roda quando o backend CUDA recusa a operação, e a pilha mostra `ggml-cpu`. Em `ggml/src/ggml-cuda/ggml-cuda.cu`, o `supports_op` para `GGML_OP_CUSTOM` só aceitava as operações do Glimmer quando `cc == GGML_CUDA_CC_AMPERE_GA10X` (860). A RTX 5060 Ti tem `cc` 1200.

**Solução:** segundo patch do Dockerfile, `cc == GGML_CUDA_CC_AMPERE_GA10X` → `cc >= GGML_CUDA_CC_AMPERE_GA10X` nesse `return`. Os kernels do Glimmer (`mma.sync.m16n8k32.s8`, `cp.async`, `ldmatrix`) são válidos em `sm_120`. Os outros testes `== GA10X` do ggml-cuda (mmvq, fattn, gated-delta-net, lightning-indexer) só escolhem kernels mais rápidos para outros modelos e não bloqueiam nada.

> **Lição:** um `/v1/models` 200 não prova que a inferência funciona. Valide sempre com uma geração real.

## 8c. Decode lento (~17–20 tok/s) com a GPU "99%" mas consumindo pouco

Sintomas: `glimmer_round … proposal_ms≈10 verify_ms≈194`, a GPU a ~67 W de 180 W, e `nvidia-smi` mostrando `pcie.link.gen.current = 3`, width 8.

**Causa:** o perfil `agent` foi dimensionado para 12 GB. Ele mantém **156 projeções** (`attn_q`, `attn_output`, `attn_gate` de 52 layers, ~11,7 MiB cada, ~1,8 GB) em RAM pinned e as copia pela PCIe a cada rodada de verificação. Depois do prefill, promove para a VRAM no máximo **52** (só as gates), mesmo com VRAM sobrando. Num host **PCIe 3.0 x8** (Ryzen 5 5500/5600G e afins, ~6–7 GB/s), ~1,2 GB por rodada custa ~190 ms. A referência usa PCIe 4.0 x16.

**Solução (patch 3, `docker/patches/0003-glimmer-promote-spilled-projections.patch`):** depois das 52 gates, promover também as `attn_q`/`attn_output` que couberem, com 512 MiB de folga e 4 entradas mantidas no anel de DMA (o `next_after()` entra em loop se todas forem promovidas). Mesmos pesos e kernels, só a residência muda. Resultado na 5060 Ti: `promoted=152`, verificação **~63 ms**, decode **~64 tok/s** em código curto (era ~20), GPU a 130–145 W. Custo: ~350 ms por troca de prefill para decode (cópia das projeções). Para desligar: `--build-arg GLIMMER_PROMOTE=0`.

## 8d. "Memória compartilhada da GPU" de ~3,7 GB no Gerenciador de Tarefas

**Não é spill.** O `vmwp` (WSL2) aparece com ~3,6–3,7 GB de memória compartilhada porque o motor aloca **RAM pinned de propósito**: ~1,83 GB de cópias dos pesos para DMA, ~1,72 GB do BasinKV INT8 em 256K e ~47 MB de staging. O que importa é a **VRAM dedicada** ficar abaixo de 16 GB (13,6 GB com o patch 3) e o swap do WSL2 não crescer. O `bench/bench_muse.py` registra os dois.

## 9. Build lento (~1 h)

**Causa:** centenas de variantes de kernel CUDA (flash-attention × tipos de KV, MMQ × quantizações), cada uma passando por `cicc`/`ptxas`. O `.wslconfig` com `processors=6` só expõe metade dos threads.

**Solução:** `processors=` igual ao número de threads no `.wslconfig` e `--build-arg BUILD_JOBS=<threads>`. O ccache (cache mount do BuildKit) torna rebuilds coisa de minutos. Ou use a imagem pronta do GHCR, quando houver.

## 10. Erros de aspas ao chamar o WSL pelo PowerShell

Sintomas: `unexpected EOF while looking for matching '"'`, ou o PowerShell tentando executar `stat`/`systemctl` (ele expandiu `$(...)` antes de passar para o bash). Um `pkill -f 'docker build'` também chegou a matar o próprio `bash -c`, porque a linha de comando dele continha o padrão.

**Solução:** coloque os comandos num script `.sh` e rode `wsl -d Ubuntu-24.04 -- bash /caminho/script.sh`. Em scripts escritos no Windows, remova o CR com `tr -d '\r'`. Use `pgrep -f '^docker build'` com âncora.

## 11. WSL2 desliga sozinho e derruba o servidor

**Causa:** o WSL2 encerra a VM quando nenhum processo do Windows está ligado a ela, mesmo com serviços systemd rodando.

**Solução:** `scripts/windows/start-muse.ps1` mantém um keepalive headless (`conhost --headless wsl.exe … sleep infinity`), e `install-logon-task.ps1` faz isso no logon.

## 12. Fica lento ou cai com a VRAM quase cheia (perfil `gsq`)

**Causa:** o perfil `gsq` põe tudo na GPU. Com 256K de contexto e a área de trabalho do Windows aberta, medimos 15,5 a 15,9 GB usados de 16,3 GB. Um jogo ou navegador pesado pode tomar o que sobra.

**Solução:** feche o que usa a GPU ou reduza o contexto em `~/llm-muse/muse.env`. Pelas contas do KV em 8 bits, `MUSE_CTX=131072` libera cerca de 0,9 GB.

## 13. Carga lenta ou `Cannot allocate memory` lendo o modelo de `/mnt/c` ou `/mnt/d`

**Causa:** o WSL2 acessa os discos do Windows por 9p. No setup de referência ele leu o D: a ~147 MB/s, contra 542 MB/s de dentro da distro. Com outro modelo segurando RAM pinned, um `sha256sum` em `/mnt/d` falhou com `Cannot allocate memory`, com os arquivos intactos.

**Solução:** guarde o modelo dentro da distro (`~/llm-muse/models`). A partida do servidor caiu de 116 s para 59 s.

## 14. GSQ-RCO no BlackwellXceed-Dense (`bxd`): carrega, mas fica lento

**Sintoma:** com o `bxd` 0.3.0 o modelo cabe com 256K, mas o decode fica em ~15 tok/s em código, com ~350 ms por rodada de verificação.

**Causa:** para formatos GGML, com 16 tokens por rodada, o `bxd` expande todos os pesos para FP16 na VRAM a cada rodada. Abaixo de 16 ele usa um GEMV que também ficou lento aqui. Os formatos próprios dele (NVFP4/VTQ) não passam por esse caminho.

**O que tentamos:** expandir em fatias de 6 MB, que cabem no cache L2, levou uma sonda curta de 13,6 para 26,1 tok/s. Continua muito abaixo do Betelgeuse.

**Solução:** rode o GSQ-RCO no Betelgeuse. No `bxd`, use os pesos Win16G do autor.

## 15. O `bxd` recusa o draft da ISTA

**Causa:** os nomes não batem. O `bxd` procura `dflash.target_layer_ids`, `hidden_norm.weight` e `attn_conv_base.weight`; o arquivo da ISTA traz `dflash.target_layers`, `enc.output_norm.weight` e `attn_conv_base`. Conclusão pela leitura do código e do cabeçalho; não chegamos a rodar essa combinação.

**Solução:** no `bxd`, use o draft NVFP4 do autor. No Betelgeuse, o da ISTA funciona direto.

## 16. O chat não abre em outro aparelho da rede

**Causa:** por padrão o servidor só escuta em `127.0.0.1`, e o WSL2 em modo NAT não recebe conexões da rede local.

**Solução:** `MUSE_HOST=0.0.0.0` no `muse.env`, `networkingMode=mirrored` no `.wslconfig` e uma regra de firewall limitada à sua sub-rede. **Não há senha por padrão**: qualquer um na rede poderá usar o modelo. Para exigir uma chave, use `MUSE_EXTRA="--api-key SUA_CHAVE"`. O acesso a partir de outro aparelho ainda não foi confirmado no setup de referência.

## Dependências e arquivos extras (além do que a doc upstream lista)

| Item | Onde | Por quê |
|---|---|---|
| `liburing-dev` / `liburing2` | Dockerfile (build / runtime) | `moe_pager.cpp` usa io_uring |
| `-Wl,--allow-shlib-undefined` | Dockerfile | link sem driver no build |
| `-DGGML_NATIVE=OFF` | Dockerfile | imagem portátil (AVX2) para o GHCR |
| BasinKV commit `b57cbb9` exato | Dockerfile | o CMake confere SHA-256 de 3 arquivos |
| Patch 1: guard SM86 do `glimmer.cu` | Dockerfile | liberar a partida em compute ≥ 8.6 |
| Patch 2: `supports_op(GGML_OP_CUSTOM)` do `ggml-cuda.cu` | Dockerfile | rodar as operações do Glimmer na GPU em compute ≥ 8.6 |
| Patch 3: `docker/patches/0003-…promote-spilled-projections.patch` | Dockerfile (`GLIMMER_PROMOTE=1`) | ~3× no decode em placas de 16 GB / hosts PCIe 3.0 |
| Docker Engine + NVIDIA Container Toolkit | `scripts/setup-wsl2-ubuntu.sh` | GPU no container. O CUDA Toolkit **não** vai no host |
| `huggingface_hub` + `hf_xet` (venv) | `scripts/download-model.sh` | CLI `hf` sem mexer no Python do sistema |
| `systemd=true` no `/etc/wsl.conf` | WSL2 | `muse.service` e Docker como serviço |
| `.wslconfig` `memory=12–13GB` | Windows | o perfil `glimmer` em 256K pede ~7,1 GiB livres; o `gsq` foi testado com 13 GB |
| Keepalive / tarefa de logon | `scripts/windows/` | manter o WSL2 vivo |
