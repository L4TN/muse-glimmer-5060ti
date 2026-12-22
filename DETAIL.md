# Detalhes técnicos

Como funciona, o que foi medido e como reproduzir. O resumo está no [`README.md`](README.md).

## Como cabe em 16 GB

| Parte | Tamanho | Onde fica |
|---|---|---|
| Modelo `Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf` | 12,63 GB | 9,94 GB na GPU; a tabela de embeddings fica na RAM |
| Draft `dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf` | 1,65 GB | todo na GPU |
| Contexto de 256K (KV em 8 bits) | | todo na GPU |

No pico, a placa usa 15,5 a 15,9 GB dos 16,3 GB, incluindo ~0,7 GB da área de trabalho do Windows.

- **Compressão (GSQ-RCO IQ3_XXS):** cerca de 3 bits por peso, contra 16 no original. A ISTA-DASLab mede 99,7% do desempenho do modelo original (média de AIME25, GPQA-D e LCB). Esse número é deles.
- **Draft (DFlash-2):** um modelo pequeno propõe até 15 tokens de uma vez e o modelo grande confere todos numa rodada. Acerta muito em código e pouco em prosa, por isso 113 contra 35 tok/s. É o [assistant oficial da Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-assistant), convertido pela ISTA-DASLab.
- **Motor (Betelgeuse, commit `6ead97b`):** um fork do llama.cpp com DFlash-2, usado no modo comum. A imagem leva patches do modo Glimmer, da primeira versão deste repositório, que este setup não usa.

### As flags do motor

Estão em [`scripts/muse-run.sh`](scripts/muse-run.sh):

| Flag | Para quê |
|---|---|
| `-ngl all` / `--spec-draft-ngl all` | todas as camadas do modelo e do draft na GPU |
| `--fit off` | não deixa o motor ajustar parâmetros sozinho para caber |
| `--load-mode none` | carrega sem `mmap` |
| `--spec-type draft-dflash2 --spec-draft-n-max 15` | decodificação especulativa, até 15 tokens por rodada |
| `-fa on` | Flash Attention |
| `-ctk q8_0 -ctv q8_0` | contexto (KV) em 8 bits |
| `-c 262144 --parallel 1` | 256K para uma conversa por vez |
| `--cache-ram 2048` | cache de prompts na RAM, em MiB |
| `--jinja` | usa o template de chat do modelo (ferramentas e raciocínio) |

## Velocidade

RTX 5060 Ti, memória da GPU com +2000, `temperature 1.0 / top_p 0.95 / top_k 64`, decode informado pelo servidor:

| Configuração | Código | Raciocínio | Prosa | Contexto |
|---|---|---|---|---|
| Primeira versão deste repo (FQ4-G256, modo Glimmer) | 65,5 tok/s | 54,1 | 23,8 | 256K |
| BlackwellXceed-Dense (`bxd`) + Win16G | 107,0 | 81,3 | 35,7 | 32K |
| **GSQ-RCO + DFlash-2 no Betelgeuse** | **113,3** | **82,0** | **34,7** | **256K** |

A última linha é a mediana de 4 medições (cada uma, mediana de 3 execuções). As outras foram medidas uma vez. Rodadas iguais variam 10–15%.

**O que testamos e não entrou:**

- `bxd` + Win16G: empata em velocidade, mas medido só com 32K.
- O mesmo GSQ-RCO no `bxd`: carrega, mas fica em ~15 tok/s em código.
- Draft com 10 ou 7 tokens por rodada: código caiu de 115 para 97 e 89 tok/s.
- A primeira versão lê um texto enorme e novo ~2x mais rápido (1.348 contra ~674 tok/s), mas decodifica bem mais devagar. O código e as medições dela estão no [histórico, no commit `ba49f75`](https://github.com/L4TN/muse-glimmer-5060ti/tree/ba49f75).

## Conferir na sua máquina

```bash
python3 bench/speed.py teste                   # a tabela de velocidade, ~1 a 2 min
python3 bench/sanity.py teste 26000,204000     # 8 perguntas, 1 ferramenta e 3 códigos escondidos em texto longo, ~6 min
```

Na máquina de referência: `QA 8/8`, uma chamada `get_weather` e `3/3` em ~27 mil e ~219 mil tokens (o maior leva ~5,5 min para ser lido, ~650 tok/s). O `sanity.py` pega um modelo quebrado; **não** mede qualidade. Mediu em outra placa? Abra uma issue com a saída e o modelo da GPU.

## Comparação com o Claude Opus

Consultado em 2026-12-22:

| Modelo | DeepSWE v1.1 | Quem mediu |
|---|---|---|
| Muse Glimmer 1.5 30B (xhigh) | 74,1% | [Meta, no model card](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), com o `mini_swe_agent_v2` |
| Claude Opus 5 (max) | 73,6% ± 3,9 | [ranking oficial](https://deepswe.datacurve.ai/), com o mini-swe-agent |
| Claude Opus 4.8 (max) | 59,0% ± 1,8 | ranking oficial, com o mini-swe-agent |

O que essa comparação **não** diz:

- **É um benchmark só, e a nota do Muse é da própria Meta.** Em 2026-12-22 o Muse não estava no ranking oficial.
- **A nota é do modelo original, sem compressão.** Os 99,7% da ISTA-DASLab são em AIME25, GPQA-Diamond e LiveCodeBench v6. Não rodamos o DeepSWE na versão de 3 bits, e a nota foi obtida com outro agente, não com o Pi + oppi.
- **Não vale para inteligência geral.** No [índice da Artificial Analysis](https://artificialanalysis.ai/articles/meta-muse-glimmer-1-5) v5.1, o Muse marca 31, o maior entre os modelos abertos com menos de 40B. O Claude Opus 5.6 marca 65 e o Claude Haiku 5.5, 34.

## Instalação

| Precisa | Observação |
|---|---|
| RTX 50 com 16 GB | testado só na RTX 5060 Ti; deixe ~15 GB de VRAM livres |
| Driver 580+ (Linux) ou 620+ (Windows) | no WSL2 vale o driver do Windows; **nunca** instale driver Linux dentro do WSL2 |
| 16 GB de RAM | testado com `memory=13GB` no WSL2 |
| ~25 GB livres em disco | 14,3 GB de modelo + imagem |
| Virtualização ligada na BIOS (AMD **SVM** / Intel **VT-x**) | só no Windows |

**Windows 11, uma vez**, no PowerShell:

```powershell
wsl --install -d Ubuntu-24.04
```

Crie `%UserProfile%\.wslconfig` com o conteúdo abaixo, rode `wsl --shutdown` e siga os passos do [`README.md`](README.md#rode-você-também) **dentro do Ubuntu**:

```ini
[wsl2]
memory=13GB
swap=4GB
```

Para compilar a imagem em vez de baixar (cerca de 1 h): `docker build -t betelgeuse-glimmer:sm120 docker/`.

**Subir junto com o Windows:** no PowerShell, na pasta `scripts\windows` do clone (`\\wsl.localhost\Ubuntu-24.04\home\<usuario>\llm-muse\muse-glimmer-5060ti\scripts\windows`):

```powershell
.\install-logon-task.ps1   # liga o WSL2 no logon e o mantém vivo
.\start-muse.ps1           # sobe agora
.\stop-muse.ps1            # para (-ReleaseWsl libera a RAM do WSL2)
```

## Agente de código (Pi + oppi)

[Pi](https://github.com/earendil-works/pi) é um agente de código no terminal. [oppi](https://github.com/huggingface/oppi) é uma extensão da Hugging Face que troca as quatro ferramentas (`bash`, `read`, `edit`, `write`) e o prompt de sistema do Pi.

[`scripts/install-pi.sh`](scripts/install-pi.sh) faz tudo dentro da sua pasta de usuário:

| Passo | Versão fixa | Onde |
|---|---|---|
| Node | 24.24.0, com SHA-256 conferido | `~/.local/node` |
| Pi | 1.11.0 (npm) | `~/.local/node`, atalho em `~/.local/bin/pi` |
| oppi | commit `fc95d6d` | `~/tools/oppi` |
| Provedor `muse` e padrões | | `~/.pi/agent/models.json` e `settings.json`; os antigos viram `*.bak` |

As dependências do Pi vêm do npm sem versão travada. Na primeira vez que abre, o Pi também baixa `fd` e `ripgrep`.

**No dia a dia:**

| Quero | Comando |
|---|---|
| Abrir no projeto atual | `pi` |
| Uma tarefa e sair | `pi -p "corrija o teste que falha"` |
| Responder mais rápido | `pi --thinking high` (`low`, `medium`, `high`, `xhigh`; o padrão é `xhigh`) |
| Comparar sem o oppi | `pi --no-extensions` |
| Remover o oppi | `pi remove ~/tools/oppi` |

- **Sem confirmação:** o Pi executa comandos e altera arquivos direto, com o seu usuário. No WSL2 isso alcança os discos do Windows.
- **Autônomo:** o prompt do oppi manda trabalhar até terminar, sem fazer perguntas. Escreva a tarefa completa de uma vez.
- **Testado aqui:** corrigir um bug num arquivo Python (10 s, `high`) e criar e rodar um arquivo numa instalação limpa. Os autores do oppi o montaram sobre o Pi 1.2.0.

**Outro agente ou app:** use Base URL `http://127.0.0.1:18080/v1`, modelo `Muse-Glimmer-1.5-30B`, qualquer API key e `reasoning_effort` de `low` a `xhigh`.

## Configuração

`scripts/muse-run.sh` lê `~/llm-muse/muse.env`, que é opcional e não vai para o Git:

| Variável | Padrão | Para quê |
|---|---|---|
| `MUSE_CTX` | `262144` | reduza se faltar VRAM (`131072` libera ~0,9 GB, pelas contas do KV) |
| `MUSE_HOST` | `127.0.0.1` | `0.0.0.0` abre para a rede, **sem senha** |
| `MUSE_PORT` | `18080` | |
| `MUSE_SAMPLING` | `--temp 1.0 --top-p 0.95 --top-k 64` | usado quando o cliente não manda |
| `MUSE_EXTRA` | vazio | flags extras, como `--api-key SUA_CHAVE` |
| `MUSE_MEM_LIMIT` | `11g` | teto de RAM do contêiner |
| `GSQ_NMAX` | `15` | tokens por rodada do draft |
| `GSQ_CACHE_RAM` | `2048` | cache de prompts na RAM, em MiB |

## Problemas comuns

| Sintoma | Causa e solução |
|---|---|
| `HCS_E_HYPERV_NOT_INSTALLED` | virtualização desligada na BIOS: ligue SVM (AMD) ou VT-x (Intel) |
| Não sobe, ou pouca VRAM livre | outro servidor de LLM ou jogo na GPU: feche, ou instale com `install-service.sh --conflicts outro.service` |
| Fica lento ou cai no meio | VRAM cheia: feche o navegador pesado ou use `MUSE_CTX=131072` |
| Demora a carregar | modelo em `/mnt/c` ou `/mnt/d`: mantenha dentro do Ubuntu |
| Para sozinho depois de um tempo | o WSL2 desligou: use `install-logon-task.ps1` ou `start-muse.ps1` |
| `docker pull` travado após trocar de rede | `sudo systemctl restart docker` |
| Outro aparelho não abre o chat | `MUSE_HOST=0.0.0.0`, `networkingMode=mirrored` no `.wslconfig` e regra de firewall para a sua rede. Não confirmado a partir de outro aparelho |
| Pi não encontrado após instalar | abra um shell novo, para `~/.local/bin` entrar no `PATH` |

Log do servidor: `~/llm-muse/bel-server.log`.

## Créditos e licenças

- [ISTA-DASLab](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF): quantização GSQ-RCO e o draft em GGUF (Apache-2.0).
- [Betelgeuse](https://github.com/Betelgeuse-AI/Betelgeuse) (MIT), baseado no llama.cpp: o motor.
- [BasinKV](https://github.com/zellige-ai/basinkv) (Apache-2.0): compilado junto na imagem.
- [Pi](https://github.com/earendil-works/pi) e [oppi](https://github.com/huggingface/oppi) (Apache-2.0): o agente.
- [BlackwellXceed-Dense](https://github.com/wjsghk7664/BlackwellXceed-Dense): usado na comparação.
- Meta: o modelo Muse Glimmer 1.5, sujeito também à `USAGE_POLICY.md` dela.

Scripts e documentação deste repositório: MIT. Não há pesos nem código dos motores aqui.
