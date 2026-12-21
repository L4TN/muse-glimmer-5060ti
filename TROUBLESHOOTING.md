# Problemas encontrados e soluções

Todos estes erros aconteceram de verdade na instalação de referência (Windows 11 + WSL2 + RTX 5060 Ti). Estão na ordem em que aparecem num setup do zero.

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

No setup de referência havia um `llama-server` em serviço systemd (`qwen3.8-27b.service`) e uma tarefa de logon do Windows que subia outro `llama-server` com ngrok.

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

**Solução:** o Dockerfile troca essa condição por `(prop.major * 10 + prop.minor) < 86`. É o único patch de código. Se o upstream mudar a linha, o `grep` do Dockerfile falha de propósito.

## 9. Build lento (~1 h)

**Causa:** centenas de variantes de kernel CUDA (flash-attention × tipos de KV, MMQ × quantizações), cada uma passando por `cicc`/`ptxas`. O `.wslconfig` com `processors=6` só expõe metade dos threads.

**Solução:** `processors=` igual ao número de threads no `.wslconfig` e `--build-arg BUILD_JOBS=<threads>`. O ccache (cache mount do BuildKit) torna rebuilds coisa de minutos. Ou use a imagem pronta do GHCR, quando houver.

## 10. Erros de aspas ao chamar o WSL pelo PowerShell

Sintomas: `unexpected EOF while looking for matching '"'`, ou o PowerShell tentando executar `stat`/`systemctl` (ele expandiu `$(...)` antes de passar para o bash). Um `pkill -f 'docker build'` também chegou a matar o próprio `bash -c`, porque a linha de comando dele continha o padrão.

**Solução:** coloque os comandos num script `.sh` e rode `wsl -d Ubuntu-24.04 -- bash /caminho/script.sh`. Em scripts escritos no Windows, remova o CR com `tr -d '\r'`. Use `pgrep -f '^docker build'` com âncora.

## 11. WSL2 desliga sozinho e derruba o servidor

**Causa:** o WSL2 encerra a VM quando nenhum processo do Windows está ligado a ela, mesmo com serviços systemd rodando.

**Solução:** `scripts/windows/start-muse.ps1` mantém um keepalive headless (`conhost --headless wsl.exe … sleep infinity`), e `install-logon-task.ps1` faz isso no logon.

## Dependências e arquivos extras (além do que a doc upstream lista)

| Item | Onde | Por quê |
|---|---|---|
| `liburing-dev` / `liburing2` | Dockerfile (build / runtime) | `moe_pager.cpp` usa io_uring |
| `-Wl,--allow-shlib-undefined` | Dockerfile | link sem driver no build |
| `-DGGML_NATIVE=OFF` | Dockerfile | imagem portátil (AVX2) para o GHCR |
| BasinKV commit `b57cbb9` exato | Dockerfile | o CMake confere SHA-256 de 3 arquivos |
| Patch do guard SM86 | Dockerfile | liberar Blackwell / compute ≥ 8.6 |
| Docker Engine + NVIDIA Container Toolkit | `scripts/setup-wsl2-ubuntu.sh` | GPU no container. O CUDA Toolkit **não** vai no host |
| `huggingface_hub` + `hf_xet` (venv) | `scripts/download-model.sh` | CLI `hf` sem mexer no Python do sistema |
| `systemd=true` no `/etc/wsl.conf` | WSL2 | `muse.service` e Docker como serviço |
| `.wslconfig` `memory=12–13GB` | Windows | a partida em 256K pede ~7,1 GiB livres |
| Keepalive / tarefa de logon | `scripts/windows/` | manter o WSL2 vivo |
