# Detalhes técnicos

Como funciona, o que foi medido e como reproduzir. O resumo está no [`README.md`](README.md).

## Como cabe em 16 GB

| Parte | Tamanho | Onde fica |
|---|---|---|
| Modelo `Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf` | 12,63 GB | 9,94 GB na GPU; a tabela de embeddings fica na RAM |
| Draft `dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf` | 1,88 GB | todo na GPU |
| Contexto de 256K (KV em 8 bits) | | todo na GPU |

No pico, a placa usa 15,5 a 15,9 GB dos 16,3 GB, incluindo ~0,7 GB da área de trabalho do Windows.

- **Compressão (GSQ-RCO IQ3_XXS):** cerca de 3 bits por peso, contra 16 no original. A ISTA-DASLab mede 99,7% do desempenho do modelo original (média de AIME25, GPQA-D e LCB). Esse número é deles.
- **Draft (DFlash-2):** um modelo pequeno propõe 4 ou 15 tokens de uma vez, conforme o quanto vem acertando, e o modelo grande confere todos numa rodada. Acerta muito em código e pouco em prosa, por isso 105 contra 41 tok/s. É o [assistant oficial da Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-assistant), convertido pela ISTA-DASLab.
- **Motor (Betelgeuse, commit `6ead97b`):** um fork do llama.cpp com DFlash-2, usado no modo comum. A imagem leva o nosso patch do tamanho automático do draft, e também os do modo Glimmer, da primeira versão deste repositório, que este setup não usa.

### As flags do motor

Estão em [`scripts/muse-run.sh`](scripts/muse-run.sh):

| Flag | Para quê |
|---|---|
| `-ngl all` / `--spec-draft-ngl all` | todas as camadas do modelo e do draft na GPU |
| `--fit off` | não deixa o motor ajustar parâmetros sozinho para caber |
| `--load-mode none` | carrega sem `mmap` |
| `--spec-type draft-dflash2 --spec-draft-n-max 15` | decodificação especulativa, até 15 tokens por rodada |
| `--spec-type ngram-mod` e `--spec-ngram-mod-*` | copia trechos que já estão no contexto |
| `--spec-draft-sampling probabilistic` | aceita os chutes por rejeição, na proporção em que os dois modelos concordam |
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
| **GSQ-RCO + DFlash-2 no Betelgeuse** (2026-12-22) | **113,3** | **82,0** | **34,7** | **256K** |

Os números de hoje estão em [Como chegamos aqui](#como-chegamos-aqui). A última linha é a mediana de 4 medições (cada uma, mediana de 3 execuções). As outras foram medidas uma vez. Rodadas iguais variam 10–15%.

**O que testamos e não entrou:**

- `bxd` + Win16G: empata em velocidade, mas medido só com 32K.
- O mesmo GSQ-RCO no `bxd`: carrega, mas fica em ~15 tok/s em código.
- Draft com 10 ou 7 tokens por rodada: código caiu de 115 para 97 e 89 tok/s.
- A primeira versão lê um texto enorme e novo ~2x mais rápido (1.348 contra ~674 tok/s), mas decodifica bem mais devagar. O código e as medições dela estão no [histórico, no commit `ba49f75`](https://github.com/L4TN/muse-glimmer-5060ti/tree/ba49f75).

## Como chegamos aqui

Medido em 2026-12-24 nesta máquina, com 256K, `temperature 1.0 / top_p 0.95 / top_k 64`. Os três ajustes abaixo viraram padrão. Nenhum muda a qualidade da resposta: o modelo grande continua conferindo cada token.

| Configuração (tok/s) | Código | Raciocínio | Prosa | Reescrita |
|---|---|---|---|---|
| Antes: draft de 15, `greedy` | 99,8 | 72,2 | 31,9 | 202,7 |
| + cópia de trechos do contexto | 92,7 a 108,5 | 70,1 a 75,5 | 32,7 a 33,1 | 281,7 a 294,1 |
| + draft de 23/12 da ISTA, `probabilistic` | 98,3 a 117,2 | 75,5 a 86,4 | 32,2 a 34,0 | 277,5 a 300,2 |
| **+ tamanho automático do draft (padrão)** | **104,8 / 105,2** | **84,8 / 78,8** | **43,4 / 39,0** | **283,5 / 288,3** |

"Reescrita" pede um arquivo Python de volta com duas funções renomeadas. As faixas juntam todas as rodadas de cada configuração.

- **Cópia do contexto (`MUSE_COPY`):** `ngram-mod`, do llama.cpp. Quando os últimos 16 tokens já apareceram no texto, propõe o que vinha depois. Só ajuda quando há o que copiar.
- **Tamanho automático (`MUSE_DRAFT_AUTO`):** conferir 15 chutes custa cerca de 1,4 vez o que custa conferir 4. Em prosa só 8% dos 15 são aceitos, então o draft cai para 4; nos outros textos fica em 15. É o patch [`0004`](docker/patches/0004-dflash2-auto-width.patch), nosso, e precisa da imagem deste repositório. O `0.038` é o custo de cada token a mais, em fração de uma rodada, medido aqui.
- **A primeira versão do patch foi descartada:** ela também usava 7 e encurtava cedo demais. Prosa +20%, mas código -10%, raciocínio -12% e reescrita -7%.
- **Tamanho fixo menor também perdeu:** com 4, prosa foi a 39, mas código caiu para 75 a 82 e reescrita para 92.

**Com o contexto cheio**, na configuração padrão:

| Tokens no contexto | Leitura tok/s | Código tok/s | Prosa tok/s | VRAM MiB |
|---|---|---|---|---|
| 33.636 | 825 | 75,6 | 35,9 | 15.606 |
| 68.104 | 847 | 73,2 | 33,9 | 15.622 |
| 137.026 | 750 | 65,5 | 28,6 | 15.612 |
| 214.558 | 662 | 64,3 | 27,8 | 15.614 |

O `bench/sanity.py` passou: 8/8, chamada de ferramenta certa e 3/3 códigos com 27 mil e com 219 mil tokens. A VRAM chegou a 15.916 MiB numa das rodadas.

## O que foi testado antes

Hipóteses tiradas do código do motor e de testes de outras pessoas, medidas com o draft antigo e sem a cópia do contexto. Sozinhas, nenhuma ganhou. As do Basalt não foram testadas.

**Resultado do `bench/tune.py`** (16 GB de RAM, GSQ-RCO no Betelgeuse, 256K, `temperature 1.0 / top_p 0.95 / top_k 64`, mediana de 3; entre parênteses, chutes do draft aceitos). Para trocar, um candidato precisa ganhar 5% na média sem perder 5% em nenhum dos três textos:

| Candidato | Código | Raciocínio | Prosa | Média | VRAM MiB |
|---|---|---|---|---|---|
| **atual** (daquela hora) | 107,4 (41%) | 72,6 (26%) | 31,9 (7%) | 62,9 | 15.591 |
| `grafo` | 99,0 (39%) | 87,3 (30%) | 33,0 (8%) | 65,8 | 15.591 |
| `prob` | 112,7 (44%) | 70,4 (25%) | 34,8 (8%) | 65,1 | 15.579 |
| `prob-grafo` | 99,9 (40%) | 75,4 (28%) | 32,1 (7%) | 62,3 | 15.576 |
| `corte-30` | 97,2 (44%) | 65,6 (31%) | 29,8 (17%) | 57,5 | 15.570 |
| `corte-60` | 90,5 (65%) | 58,0 (61%) | 28,5 (53%) | 53,1 | 15.576 |

Os cortes fazem o que prometem (mais chutes aceitos), mas a velocidade cai.

**A configuração daquela hora mediu menos que os 113 / 82 / 35 de 2026-12-22.** No mesmo dia, sem mudar nada, o `bench/speed.py` deu 108,9 / 79,6 / 33,6 numa rodada e 103,3 / 65,6 / 32,9 em outra. Raciocínio foi o que mais variou.

**Com o contexto cheio** (`bench/filled.py`, duas rodadas da mesma configuração, escritas como primeira / segunda):

| Tokens no contexto | Leitura tok/s | Código tok/s | Prosa tok/s | VRAM MiB |
|---|---|---|---|---|
| 33.636 | 889 / 883 | 85,7 / 70,5 | 31,2 / 29,2 | 15.685 |
| 68.104 | 838 / 835 | 80,1 / 60,9 | 28,3 / 26,3 | 15.676 |
| 137.026 | 740 / 738 | 61,4 / 73,5 | 25,8 / 24,8 | 15.684 |
| 214.558 | 655 / 653 | 53,1 / 54,4 | 22,2 / 22,8 | 15.629 |

O trecho escondido no texto foi achado em todos os tamanhos. Com 214 mil tokens no contexto, o código sai a cerca de metade da velocidade de um prompt curto. O `bench/sanity.py` passou: 8/8, chamada de ferramenta certa e 3/3 códigos com 27 mil e com 219 mil tokens.

**O que limita hoje.** Em cada rodada, a placa confere 15 chutes do draft. Nos testes do Basalt com este modelo, cerca de 13% dos chutes são aceitos em prosa, 21% em conversa e 97% em texto estruturado. Encurtar o draft não resolve: neste motor, conferir 16 tokens custa quase o mesmo que conferir 8 ([medição do Betelgeuse](https://github.com/Betelgeuse-AI/Betelgeuse/blob/main/research/glimmer/g10/REPORT.md)), e por isso `GSQ_NMAX` 10 e 7 pioraram. O caminho é aceitar mais chutes ou perder menos tempo por rodada.

| Candidato | Muda o quê | Por que pode ganhar | Risco |
|---|---|---|---|
| `prob` | `--spec-draft-sampling probabilistic` | Com `temperature 1.0`, hoje um chute só vale se for igual ao token sorteado. Neste modo ele é aceito na proporção em que os dois modelos concordam | pode piorar código, onde o modelo grande tem mais certeza que o draft |
| `corte-30`, `corte-60` | `--spec-draft-p-min` | não confere chutes de baixa confiança; em prosa sobra uma rodada curta | ganho só se a rodada curta for mesmo mais barata |
| `grafo` | `--cuda-graph-min-free-mib 96` | o motor desliga os grafos CUDA com menos de 256 MiB livres, e aqui a VRAM chega a 15,9 de 16,3 GB | nenhum ganho se já estavam ligados |
| `basalt-*` | motor [Basalt](https://github.com/jesdga95/basalt) 0.11.0 com packs [STQ](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt) | kernels próprios para RTX 50. Numa RTX 5070 Ti, que tem o dobro da banda, fez 171 em conversa, 609 em estruturado e 122 em prosa | menos contexto ou menos qualidade, veja abaixo |

Os três primeiros usam o mesmo modelo e os mesmos 256K, e não mudam a qualidade da resposta. O `prob` virou padrão depois, com o draft novo.

```bash
python3 bench/tune.py --list                     # o que será testado
python3 bench/tune.py --apply                    # ~25 min: mede, repete a disputa com o atual e grava o vencedor em muse.env
```

**Para incluir o Basalt no teste:**

```bash
docker build -t basalt:0.11.0 docker/basalt/     # pacote oficial com hash conferido, não compila nada
./scripts/download-model.sh stq30                # 14,9 GB; stq25 tem 13,3 GB
python3 bench/tune.py --only basalt-128k,basalt-256k-nvfp4
```

| Opção no Basalt | Contexto | Fidelidade ao original (mesmo próximo token) | VRAM necessária, por conta |
|---|---|---|---|
| STQ 3.0 bpw, KV `int8` | 128K | 92,4% | 14.811 MiB |
| STQ 3.0 bpw, KV `nvfp4` | 256K | menor: o autor do pack não recomenda este KV | 15.065 MiB |
| STQ 2.5 bpw, KV `int8` | 256K | 89,6% | 14.318 MiB |

A conta não inclui o que o Windows usa (~0,7 GB aqui). Se não couber, o Basalt se recusa a subir e diz quanto falta. O autor dos packs espera só 16K a 32K para o de 3.0 bpw no Windows, então pode não caber. Para usar: `MUSE_ENGINE=basalt`, `MUSE_CTX` e, se quiser, `MUSE_PACK=stq25` em `muse.env`.

O `tune.py` mostra o Basalt na tabela, mas nunca o escolhe sozinho, porque ele troca contexto ou qualidade por velocidade.

## Conferir na sua máquina

```bash
python3 bench/speed.py teste                   # a tabela de velocidade, ~1 a 2 min
python3 bench/sanity.py teste 26000,204000     # 8 perguntas, 1 ferramenta e 3 códigos escondidos em texto longo, ~6 min
python3 bench/filled.py teste                  # velocidade da resposta com 32K, 64K, 128K e 200K já preenchidos, ~20 min
```

As velocidades da tabela principal são de prompts curtos dentro de uma janela de 256K. Com a janela cheia são menores, como mostra [o resultado do `filled.py`](#como-chegamos-aqui).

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
| `GSQ_NMAX` | `15` | máximo de tokens por rodada do draft |
| `GSQ_CACHE_RAM` | `2048` | cache de prompts na RAM, em MiB |
| `MUSE_COPY` | `1` | copia trechos do contexto; `0` desliga |
| `MUSE_DRAFT_AUTO` | `0.038` | tamanho automático do draft; `0` desliga |
| `MUSE_DRAFT_SAMPLING` | `probabilistic` | aceita chutes por rejeição; `greedy` só aceita o chute igual ao token sorteado |
| `MUSE_DRAFT_PMIN` | vazio (0) | corta o draft no primeiro chute abaixo desta confiança, como `0.3` |
| `MUSE_GRAPH_MIN_FREE` | vazio (256) | MiB livres exigidos para usar grafos CUDA |
| `MUSE_ENGINE` | `betelgeuse` | `basalt` usa `scripts/basalt-run.sh` |
| `MUSE_PACK`, `MUSE_BASALT_KV`, `MUSE_VRAM_RESERVE` | `stq30`, `int8`, `300` | só no Basalt; lá o padrão de `MUSE_CTX` é `131072` |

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
- [Basalt](https://github.com/jesdga95/basalt) (MIT): motor alternativo, com packs [STQ](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt) da comunidade.
- Meta: o modelo Muse Glimmer 1.5, sujeito também à `USAGE_POLICY.md` dela.

Scripts e documentação deste repositório: MIT. Não há pesos nem código dos motores aqui.
