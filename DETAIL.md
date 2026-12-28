# Detalhes técnicos

A configuração exata, o que foi medido e como reproduzir. O resumo está no [`README.md`](README.md).

## A configuração

| Item | Valor |
|---|---|
| Modelo | Muse Glimmer 1.5 30B, da Meta |
| Quant | `Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt`, 14.878.690.804 bytes |
| Origem | [florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt), revisão `096ff30` |
| SHA-256 | `5331df43e820378e271b54d5f964c0a4f6859ce45cc21c9a21c9a3fdf40182ed` |
| Draft | DFlash-2, dentro do mesmo arquivo |
| Motor | [Basalt](https://github.com/jesdga95/basalt), commit `9890995ec3fdc54110e6f449874c8df4a703b88b`, compilado com CUDA 13.3.1 só para o Muse |
| Placa | RTX 5060 Ti 16 GB, memória com +2000, driver 621.24, PCIe 3.0 x8 |
| Resto do PC | Ryzen 5 5500, 16 GB DDR4-2400, Windows 11 + WSL2 (`memory=13GB`) |

O `basalt_config.json` que [`scripts/basalt-run.sh`](scripts/basalt-run.sh) gera:

```json
{
  "version": 2,
  "models": [{
    "model": "/models/Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt",
    "alias": "Muse-Glimmer-1.5-30B",
    "gpu": 0,
    "kv": "int8",
    "max-context": 262144,
    "max-running": 1,
    "spec": 16,
    "vision": "off",
    "kv-resident": "auto",
    "vram-reserve-mib": 0,
    "checkpoint-pool-mib": 1024,
    "temperature": 1.0,
    "top-p": 0.95,
    "top-k": 64
  }],
  "server": {"host": "127.0.0.1", "port": 18080, "health-loading": "503"}
}
```

**Os três pontos que fazem os 256K caberem em 16 GB:**

1. **O commit do Basalt.** É mais novo que a versão 0.11.0 e deixa a tabela de tokens (0,70 GiB) na RAM.
2. **`kv-resident: auto`.** O contexto fica na placa, e só vai para a RAM o que não couber.
3. **`vram-reserve-mib: 0`.** Com 300, 4 das 13 camadas globais do contexto foram para a RAM; com 100, foram 3; com 0, nenhuma. O log confirma: `the whole KV fits, all 13 global layers in VRAM`.

Na placa ficam 11,50 GiB de modelo e draft, e até 1,96 GiB de contexto e memória de trabalho. O contexto cresce conforme é usado.

## Os números

`temperature 1.0 / top_p 0.95 / top_k 64`, janela de 256K, velocidade informada pelo servidor.

**Prompt curto** (`bench/tune.py`, mediana de 3):

| Código | Raciocínio | Prosa | Reescrever um arquivo | VRAM |
|---|---|---|---|---|
| 212,3 tok/s | 179,0 | 71,3 | 350,7 | 13.922 MiB |

Rodadas iguais variam. Entre todas as que fizemos, código foi de 190 a 214, prosa de 64 a 95 e reescrita de 351 a 406. Pelo relógio do Windows, com o pedido inteiro incluído, o código saiu a 179–205 tok/s.

**Contexto cheio:**

| Tokens lidos | Leitura | Código | Prosa | Teste |
|---|---|---|---|---|
| 124.203 | 1.361 tok/s (91 s) | 111,2 e 123,7 | 48,9 | `bench/followup.py` |
| 137.026 | 1.311 tok/s | 115,8 | 42,8 | `bench/filled.py` |
| 235.209 | 1.032 tok/s (228 s) | 87,0 e 95,7 | 34,7 | `bench/followup.py` |

O `followup.py` continua a mesma conversa, e o `filled.py` faz cada pergunta em uma conversa nova sobre o mesmo texto. As informações escondidas no texto foram achadas em todos os tamanhos. O pico de VRAM foi 15.509 MiB.

**Qualidade:** 20 de 20 em perguntas de resposta exata (`bench/exact.py`, 150 s). No `bench/sanity.py`: 8/8, chamada de ferramenta certa e 3/3 códigos com 27 mil e com 219 mil tokens. Isso mostra que o modelo não está quebrado; não é um benchmark de inteligência. O autor do quant mede o mesmo próximo token que o original em 92,4% das vezes (KLD 0,0638).

**Limites:**

- O motor é um commit de desenvolvimento, menos testado que uma versão publicada.
- Sobram cerca de 540 MiB de VRAM com o contexto quase cheio. Um jogo ou navegador pesado aberto junto pode deixar tudo lento ou derrubar o servidor. Nesse caso, use `MUSE_VRAM_RESERVE=300`.
- Só funciona em RTX 50, e foi medido em uma placa.

## Conferir na sua máquina

```bash
python3 bench/tune.py --only atual             # a tabela de prompt curto, ~1 min
python3 bench/followup.py teste 236000         # lê um texto enorme e continua a conversa, ~5 min
python3 bench/filled.py teste --tokens 128000  # contexto cheio, uma conversa por pergunta
python3 bench/exact.py teste                   # 20 perguntas de resposta exata, ~3 min
python3 bench/sanity.py teste 26000,204000     # 8 perguntas, 1 ferramenta e 3 códigos escondidos
```

O `tune.py` para o servidor e o liga com cada configuração; depois dele, rode `./scripts/start-muse.sh`. Os outros usam o que já está no ar. Mediu em outra placa? Abra uma issue com a saída e o modelo da GPU.

## Comparação com os modelos Claude

Consultado em 2026-12-28:

| Modelo | Progress Index v1 | DeepSWE v1.1 | Intelligence Index v5.1 |
|---|:---:|:---:|:---:|
| Claude Opus 5.6 (max) | 367 | – | 65 |
| Claude Opus 5 (max) | 335 | 73,6% ± 3,9 | – |
| Claude Haiku 5.5 (max) | 327 | – | 34 |
| Claude Opus 5 (medium) | 324 | – | – |
| **Muse Glimmer 1.5 30B (xhigh)** | **323** | **74,1%** | **31** |
| Claude Opus 4.8 (max) | 317 | 59,0% ± 1,8 | – |
| Qwen4 35B A3B (xhigh) | 305 | 63,0% | 24 |

Um traço quer dizer que não achamos a nota.

- **Progress Index** ([Opus 5](https://artificialanalysis.ai/models/claude-opus-5), [Opus 4.8](https://artificialanalysis.ai/models/claude-opus-4-8)): estimativa da Artificial Analysis que põe modelos novos e antigos na mesma régua, a partir das avaliações dela.
- **DeepSWE:** os Claude vêm do [ranking oficial](https://deepswe.datacurve.ai/), com o mini-swe-agent. O Muse e o Qwen4 vêm da [Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), com o `mini_swe_agent_v2`.
- **Intelligence Index:** [Artificial Analysis](https://artificialanalysis.ai/leaderboards/models).

O que essa comparação **não** diz:

- **As notas são do modelo original, sem compressão.** A versão de 3 bits que roda aqui deve ficar um pouco abaixo. Não medimos quanto, e a vantagem de 6 pontos sobre o Opus 4.8 pode sumir.
- **O empate com o Opus 5 em programação não foi confirmado por terceiros.** O Muse não está no ranking oficial do DeepSWE, atualizado em 2026-09-22.
- **Conhecimento geral é o ponto fraco.** No AA-Omniscience, o Muse acerta 21% e se recusa a responder 51% das perguntas.
- **Os modelos de nuvem atuais seguem à frente**, com folga.

## Instalação

| Precisa | Observação |
|---|---|
| RTX 50 com 16 GB | testado só na RTX 5060 Ti; deixe ~15 GB de VRAM livres |
| Driver 580+ (Linux) ou 620+ (Windows) | medido com o 621.24 no Windows; no WSL2 vale o driver do Windows; **nunca** instale driver Linux dentro do WSL2 |
| 16 GB de RAM | testado com `memory=13GB` no WSL2 |
| ~35 GB livres em disco | 14,9 GB de modelo + imagem + compilação |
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
processors=6
```

São os valores da máquina de referência, com 16 GB de RAM e 12 threads. Ajuste aos seus.

A compilação do motor levou 13 min, com 2 processos. Com mais RAM, use `--build-arg BUILD_JOBS=6`; conte uns 2 GB por processo.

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
| `MUSE_CTX` | `262144` | reduza se faltar VRAM |
| `MUSE_VRAM_RESERVE` | `0` | MiB de VRAM livres; `300` se outros programas usam a placa |
| `MUSE_KV_RESIDENT` | `auto` | onde fica o contexto |
| `MUSE_BASALT_KV` | `int8` | formato do contexto |
| `MUSE_PACK` | `stq30` | `stq25` é menor e perde qualidade; não medido aqui |
| `MUSE_HOST` | `127.0.0.1` | `0.0.0.0` abre para a rede, **sem senha** |
| `MUSE_PORT` | `18080` | |
| `MUSE_TEMP`, `MUSE_TOP_P`, `MUSE_TOP_K` | `1.0`, `0.95`, `64` | usados quando o cliente não manda |
| `MUSE_MEM_LIMIT` | `11g` | teto de RAM do contêiner |

## Problemas comuns

| Sintoma | Causa e solução |
|---|---|
| `HCS_E_HYPERV_NOT_INSTALLED` | virtualização desligada na BIOS: ligue SVM (AMD) ou VT-x (Intel) |
| Não sobe, ou pouca VRAM livre | outro servidor de LLM ou jogo na GPU: feche, ou instale com `install-service.sh --conflicts outro.service` |
| Fica lento ou cai no meio | VRAM cheia: feche o navegador pesado, use `MUSE_VRAM_RESERVE=300` ou `MUSE_CTX=131072` |
| `missing ...basalt: run scripts/download-model.sh` | atualizou de uma versão anterior: compile a imagem e baixe o modelo novo |
| Demora a carregar | modelo em `/mnt/c` ou `/mnt/d`: mantenha dentro do Ubuntu |
| Para sozinho depois de um tempo | o WSL2 desligou: use `install-logon-task.ps1` ou `start-muse.ps1` |
| `docker pull` travado após trocar de rede | `sudo systemctl restart docker` |
| Outro aparelho não abre o chat | `MUSE_HOST=0.0.0.0`, `networkingMode=mirrored` no `.wslconfig` e regra de firewall para a sua rede. Não confirmado a partir de outro aparelho |
| Pi não encontrado após instalar | abra um shell novo, para `~/.local/bin` entrar no `PATH` |

Log do servidor: `~/llm-muse/bel-server.log`.

## Créditos e licenças

- [Basalt](https://github.com/jesdga95/basalt) (MIT): o motor.
- [florian862-art](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt): o quant STQ 3.0 bpw.
- [Pi](https://github.com/earendil-works/pi) e [oppi](https://github.com/huggingface/oppi) (Apache-2.0): o agente.
- Meta: o modelo Muse Glimmer 1.5, sujeito também à `USAGE_POLICY.md` dela.

A configuração anterior, com o Betelgeuse e o nosso patch do [PR #72](https://github.com/Betelgeuse-AI/Betelgeuse/pull/72), está documentada no [commit `0be599f`](https://github.com/L4TN/muse-glimmer-5060ti/tree/0be599f) e ainda roda com `MUSE_ENGINE=betelgeuse`.

Scripts e documentação deste repositório: MIT. Não há pesos nem código dos motores aqui.
