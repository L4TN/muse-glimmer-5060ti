# Detalhes técnicos

Medições, requisitos, instalação completa e configuração. O resumo do projeto está no [`README.md`](README.md).

## Velocidade

Mesma placa, mesmos prompts, `temperature 1.0 / top_p 0.95 / top_k 64`, mediana de 3 execuções. A linha do novo padrão é a mediana de 4 medições dessas, feitas em momentos diferentes:

| Configuração | Código | Raciocínio | Prosa | Contexto |
|---|---|---|---|---|
| Padrão antigo deste repo (FQ4-G256, modo Glimmer) | 65,5 tok/s | 54,1 | 23,8 | 256K |
| bxd + Win16G | 107,0 | 81,3 | 35,7 | 32K |
| **GSQ-RCO + DFlash-2 no Betelgeuse (novo padrão)** | **113,3** | **82,0** | **34,7** | **256K** |
| Ganho sobre o antigo | **+73%** | **+52%** | **+46%** | igual |

- **Por que ficou mais rápido:** o modelo antigo não cabia inteiro na placa e copiava pesos da RAM pela PCIe a cada rodada. O GSQ-RCO IQ3_XXS ocupa 9,9 GB, então as camadas, o draft e o KV de 256K ficam na VRAM. Só a tabela de embeddings fica na RAM.
- **Qualidade:** a ISTA-DASLab mede 99,7% do desempenho do modelo original no IQ3_XXS (média de AIME25, GPQA-D e LCB). Esse número é deles. Aqui fizemos só uma checagem rápida, que passou: 8 de 8 perguntas, chamada de ferramenta e uma chave achada em ~107 mil tokens.
- **Contexto longo:** achou 3 de 3 chaves em ~204 mil tokens. **A contrapartida é a leitura a frio:** ~674 tok/s, ou 5 min para esse texto, o dobro do tempo da primeira versão. No turno seguinte, com o texto em cache, a resposta começa em 2,4 s.
- **Código longo:** num DTO Java de ~5.400 tokens, 197 tok/s na fase de código, contra 135 no padrão antigo.
- **Limites:** rodadas iguais variam 10–15%; nas 4 medições, código ficou entre 106 e 116 tok/s e raciocínio entre 74 e 92. É uma máquina só, com Ryzen 5 5500, PCIe 3.0 x8 e memória da GPU com overclock de +2000. Tabelas, método e o que não funcionou estão em [`RESULTS.md`](RESULTS.md).

## Modelo e draft escolhidos

| | Arquivo | Tamanho |
|---|---|---|
| **Modelo** | `Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf` | 12,63 GB (9,94 GB na GPU) |
| **Draft** | `dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf` | 1,65 GB, todo na GPU |

O draft é o DFlash-2 oficial da Meta ([`Muse-Glimmer-1.5-30B-assistant`](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-assistant)), convertido para GGUF em Q4_K pela ISTA-DASLab e publicado [junto com o modelo](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF). Ele propõe até 15 tokens por rodada (`--spec-type draft-dflash2 --spec-draft-n-max 15`), com escolha greedy, e o modelo grande confere todos. Com 7 e 10 tokens, código e raciocínio ficaram mais lentos; os números estão em [`RESULTS.md`](RESULTS.md#ajuste-do-draft-gsq-rco-256k).

## Comparação com o Claude Opus

O README diz que o Muse passa o Opus 4.8 e empata com o Opus 5 **em programação com agentes**. A base é o DeepSWE v1.1, consultado em 2026-12-22:

| Modelo | Nota | Quem mediu |
|---|---|---|
| Muse Glimmer 1.5 30B (xhigh) | 74,1% | [Meta, no model card](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), com o `mini_swe_agent_v2` |
| Claude Opus 5 (max) | 73,6% ± 3,9 | [ranking oficial](https://deepswe.datacurve.ai/), com o mini-swe-agent |
| Claude Opus 4.8 (max) | 59,0% ± 1,8 | ranking oficial, com o mini-swe-agent |

O que essa comparação **não** diz:

- **É um benchmark só, e a nota do Muse é da própria Meta.** Em 2026-12-22 o Muse não estava no ranking oficial.
- **A nota é do modelo original, sem compressão.** A ISTA-DASLab mede 99,7% de recuperação no IQ3_XXS, mas em AIME25, GPQA-Diamond e LiveCodeBench v6. Ninguém publicou, que saibamos, o DeepSWE dessa versão, e nós não o rodamos.
- **Não vale para inteligência geral.** No [índice da Artificial Analysis](https://artificialanalysis.ai/articles/meta-muse-glimmer-1-5) v5.1, o Muse marca 31, o maior entre os modelos abertos com menos de 40B. O Claude Opus 5.6 marca 65 e o Claude Haiku 5.5, 34. Não achamos a nota do Opus 4.8 nessa versão do índice.

## Requisitos

| Item | Precisa | Observação |
|---|---|---|
| GPU | RTX 50 com 16 GB | Testado só na RTX 5060 Ti. O servidor usa ~14,8 GB: deixe ~15 GB livres |
| Driver | 580+ (Linux) / 620+ (Windows) | No WSL2 vale o driver do Windows. Nunca instale driver Linux dentro do WSL2 |
| RAM | 16 GB | Testado com `memory=13GB` no WSL2 |
| Disco | ~25 GB livres | 14,3 GB de modelo + imagem Docker |
| Windows | Virtualização ligada na BIOS (AMD **SVM** / Intel **VT-x**) | Sem isso o WSL2 falha com `HCS_E_HYPERV_NOT_INSTALLED` |

Feche outros servidores de LLM, jogos e programas que usam a GPU. A folga de VRAM é pequena.

## Instalação

### Windows 11: preparar o WSL2 (uma vez)

```powershell
wsl --install -d Ubuntu-24.04
```

Num host de 16 GB, crie `%UserProfile%\.wslconfig`, rode `wsl --shutdown` e continue **dentro do Ubuntu**:

```ini
[wsl2]
memory=13GB
swap=4GB
```

### Ubuntu (WSL2 ou nativo)

```bash
mkdir -p ~/llm-muse && cd ~/llm-muse
git clone https://github.com/L4TN/muse-glimmer-5060ti.git && cd muse-glimmer-5060ti

./scripts/setup-wsl2-ubuntu.sh             # Docker + NVIDIA Container Toolkit (abra um shell novo depois)
docker pull ghcr.io/l4tn/muse-glimmer-5060ti:sm120
docker tag ghcr.io/l4tn/muse-glimmer-5060ti:sm120 betelgeuse-glimmer:sm120
# ...ou compile você mesmo: docker build -t betelgeuse-glimmer:sm120 docker/

./scripts/download-model.sh                # GSQ-RCO IQ3_XXS + draft, 14,3 GB, com SHA-256
./scripts/install-service.sh --enable      # sobe junto com a distro
./scripts/start-muse.sh                    # espera ficar pronto (~1 min)
```

Abra **http://127.0.0.1:18080/** para o chat, ou aponte seu cliente para `http://127.0.0.1:18080/v1`.

### Subir junto com o Windows

No PowerShell do Windows, na pasta `scripts\windows` do clone (`\\wsl.localhost\Ubuntu-24.04\home\<usuario>\llm-muse\muse-glimmer-5060ti\scripts\windows`):

```powershell
.\install-logon-task.ps1   # liga o WSL2 no logon e o mantém vivo
.\start-muse.ps1           # sobe agora
.\stop-muse.ps1            # para (-ReleaseWsl libera a RAM do WSL2)
```

## Usar num agente de código

| Campo | Valor |
|---|---|
| Base URL | `http://127.0.0.1:18080/v1` |
| Model ID | `Muse-Glimmer-1.5-30B` |
| API key | qualquer uma |
| Amostragem | `temperature 1.0`, `top_p 0.95`, `top_k 64` |
| Raciocínio | `reasoning_effort` de `low` a `xhigh`; `none` desliga |

Mantenha o mesmo system prompt durante a sessão: o servidor reaproveita prefixos idênticos.

## Configuração

`scripts/muse-run.sh` lê `~/llm-muse/muse.env`, que é opcional e não vai para o Git:

| Variável | Padrão | Para quê |
|---|---|---|
| `MUSE_CTX` | `262144` | reduza se faltar VRAM (`131072` libera ~0,9 GB, pelas contas do KV) |
| `MUSE_HOST` | `127.0.0.1` | `0.0.0.0` abre para a rede, **sem senha** (veja o item 16 do [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md)) |
| `MUSE_PORT` | `18080` | |
| `MUSE_SAMPLING` | `--temp 1.0 --top-p 0.95 --top-k 64` | padrão quando o cliente não manda |
| `MUSE_EXTRA` | vazio | flags extras do `bel-server` |
| `MUSE_MEM_LIMIT` | `11g` | teto de RAM do contêiner |
| `GSQ_FILE` | `…-IQ3_XXS.gguf` | outro arquivo GSQ-RCO da ISTA, baixado à parte |
| `GSQ_NMAX` | `15` | tokens por rodada do draft; 7 e 10 foram piores em código |
| `GSQ_CACHE_RAM` | `2048` | cache de prompts na RAM, em MiB |

## Medir na sua máquina

```bash
python3 bench/sanity.py teste 26000                    # respostas, ferramenta e busca em ~26K tokens
python3 bench/speed.py teste                           # a tabela de velocidade, ~1 a 2 min
python3 bench/bench_muse.py all --long-tokens 220000   # validação longa, vários minutos
```

Mediu em outra placa? Abra uma issue com a saída do `speed.py` e o modelo da GPU.

## O que há aqui

| Arquivo | Conteúdo |
|---|---|
| [`README.md`](README.md) | o resumo do projeto |
| [`RESULTS.md`](RESULTS.md) | todas as medições, inclusive o que não funcionou |
| [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) | os erros que apareceram, com causa e solução |
| [`PROMPT.md`](PROMPT.md) | o guia em formato de prompt, para um agente de IA montar tudo |
| `docker/`, `scripts/`, `bench/` | imagem, operação e benchmarks |

## Créditos e licenças

O ganho vem do trabalho destes projetos. Este repositório junta, testa e documenta:

- [ISTA-DASLab](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF): quantização GSQ-RCO e o draft em GGUF (Apache-2.0).
- [Betelgeuse](https://github.com/Betelgeuse-AI/Betelgeuse) (MIT), baseado no llama.cpp: o motor, com DFlash-2.
- [BasinKV](https://github.com/zellige-ai/basinkv) (Apache-2.0) e [Betelgeuse-AI](https://huggingface.co/Betelgeuse-AI/Muse-Glimmer-1.5-30B-Betelgeuse-GGUF): usados na primeira versão deste repositório.
- [BlackwellXceed-Dense](https://github.com/wjsghk7664/BlackwellXceed-Dense): o `bxd`, usado na comparação.
- Meta: o modelo Muse Glimmer 1.5, sujeito também à `USAGE_POLICY.md` dela.

Scripts e documentação deste repositório: MIT. Não há pesos nem código dos motores aqui.
