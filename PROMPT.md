# Prompt para um agente de IA montar este setup

Copie este arquivo inteiro para um agente com acesso ao terminal (Claude Code, Codex etc.). Ele descreve o perfil **`gsq`**, o padrão deste repositório desde 2026-12-22. O guia do perfil antigo está em [`docs/PROMPT-glimmer-fq4.md`](docs/PROMPT-glimmer-fq4.md).

---

Você é um engenheiro de sistemas. Configure, suba e valide localmente o **Muse Glimmer 1.5 30B** com **256K de contexto** numa GPU NVIDIA de 16 GB, com API compatível com OpenAI em `http://127.0.0.1:18080/v1`.

## 1. Alvo

- **GPU:** RTX 50 com 16 GB (`sm_120`). Testado numa RTX 5060 Ti. Em outra geração, compile a imagem com `--build-arg CUDA_ARCH=...`; isso não foi testado aqui.
- **Motor:** Betelgeuse no commit `6ead97b`, em modo llama.cpp comum (não é o modo Glimmer). A imagem pronta é `ghcr.io/l4tn/muse-glimmer-5060ti:sm120`.
- **Modelo:** `ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF`
  - `Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf`: 12.627.774.976 bytes
  - `dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf`: 1.645.665.280 bytes (draft DFlash-2)
- **Só texto:** nunca baixe os arquivos `mmproj`.
- **Meta de referência:** ~113 tok/s em código, ~82 em raciocínio e ~35 em prosa, com `temperature 1.0` (ver `RESULTS.md`).

## 2. Regras

1. Não altere overclock, voltagem, Power Limit nem BIOS. Se faltar virtualização (SVM / VT-x), peça ao usuário.
2. Não reinstale nem remova o driver NVIDIA sem confirmação. **Nunca** instale driver NVIDIA de Linux dentro do WSL2.
3. Nunca chute flags: leia o `--help` do binário antes. `docker run --rm --gpus all <imagem> --help`; sem `--gpus all` ele falha com `libcuda.so.1`.
4. Uma fase por vez, com o critério de sucesso validado antes de avançar.
5. Não pare serviços ou processos que você não iniciou sem perguntar. Outro LLM na GPU impede este de caber.
6. Não abra a porta para a rede sem o usuário pedir: o servidor não tem senha por padrão.

## 3. Fases

### Fase 1: auditoria
- SO; no Windows, se o WSL2 inicia (`wsl -l -v` e um comando real).
- `nvidia-smi --query-gpu=name,compute_cap,driver_version,memory.total,memory.free --format=csv`. O setup usa cerca de 14,8 GB de VRAM; precisa haver ~15 GB livres.
- Disco: ~25 GB livres no volume da distro (14,3 GB de modelo + imagem).
- RAM: testado com 16 GB no host e `memory=13GB` no `.wslconfig`.

### Fase 2: dependências
- `scripts/setup-wsl2-ubuntu.sh` instala Docker Engine e NVIDIA Container Toolkit.
- **Sucesso:** `docker run --rm --gpus all nvidia/cuda:13.3.1-base-ubuntu24.04 nvidia-smi` mostra a GPU.

### Fase 3: imagem
- `docker pull ghcr.io/l4tn/muse-glimmer-5060ti:sm120` e `docker tag … betelgeuse-glimmer:sm120`, ou `docker build -t betelgeuse-glimmer:sm120 docker/`.
- **Sucesso:** o `--help` lista `draft-dflash2` em `--spec-type`.

### Fase 4: modelo
- `scripts/download-model.sh` baixa os dois arquivos e confere o SHA-256.
- No WSL2, guarde o modelo **dentro da distro**. Ler de `/mnt/c` ou `/mnt/d` é bem mais lento.
- **Sucesso:** dois `OK` no `sha256sum` e nenhum `mmproj` na pasta.

### Fase 5: servidor
- `scripts/install-service.sh --enable` e `scripts/start-muse.sh`.
- Comando efetivo:

```text
docker run --rm --name muse --gpus all --network host --ipc host --ulimit memlock=-1 \
  --memory 11g --memory-swap 11g -v ~/llm-muse/models/gsq-rco:/models:ro betelgeuse-glimmer:sm120 \
  -m /models/Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf -ngl all --fit off --load-mode none \
  --spec-draft-model /models/dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf --spec-draft-ngl all \
  --spec-type draft-dflash2 --spec-draft-n-max 15 \
  -fa on -ctk q8_0 -ctv q8_0 --cache-ram 2048 --jinja \
  -c 262144 --parallel 1 --host 127.0.0.1 --port 18080 -a Muse-Glimmer-1.5-30B \
  --temp 1.0 --top-p 0.95 --top-k 64
```

- **Sucesso:** `/health` responde 200 **e** uma geração real funciona. Um `/v1/models` com 200 não prova nada sozinho.

### Fase 6: validação
1. `python3 bench/sanity.py teste 26000`: 8/8 perguntas, uma chamada de ferramenta e `PASS` na busca.
2. `python3 bench/speed.py teste`: compare com a tabela do `RESULTS.md`. Rodadas iguais variam 10–15%.
3. `python3 bench/bench_muse.py all --long-tokens 220000`: ferramenta, código longo e ~204K tokens com 3 chaves. Leva vários minutos.
4. Se a velocidade vier muito abaixo, veja se a VRAM estourou para a memória compartilhada (feche outros programas que usam a GPU ou reduza `MUSE_CTX`).

## 4. Entrega

- Tabela com os números medidos na máquina, ao lado dos do `RESULTS.md`.
- Configuração do cliente: Base URL `http://127.0.0.1:18080/v1`, modelo `Muse-Glimmer-1.5-30B`, qualquer API key, `temperature 1.0`, `top_p 0.95`, `top_k 64`, `reasoning_effort` de `low` a `xhigh`.
- O que não foi testado, dito com clareza.
