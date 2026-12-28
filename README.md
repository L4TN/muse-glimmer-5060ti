# Um modelo de 30B com 256K de contexto numa RTX 5060 Ti de 16 GB

**O Muse Glimmer 1.5 30B pesa 53 GB no formato original, e a Meta indica placas de 24 a 32 GB até para as versões de 4 bits. Aqui ele roda numa placa de 16 GB, num PC comum, a ~212 tokens por segundo em código novo e ~351 ao reescrever um arquivo.**

| Código novo | Reescrever um arquivo | Raciocínio | Prosa | Contexto |
|:---:|:---:|:---:|:---:|:---:|
| **212 tok/s** | **351 tok/s** | **179 tok/s** | **71 tok/s** | **256K tokens** |

Tudo local: sem nuvem, sem assinatura e sem mandar seu código para ninguém. As 52 camadas do modelo, o draft e o contexto inteiro ficam na VRAM. Com 235 mil tokens já lidos, ele ainda escreve código a 87 tok/s e achou 3 de 3 informações escondidas no texto.

> **In English:** a 30B dense model that scores above Claude Opus 4.8 and close to Haiku 5.5 on Artificial Analysis' Progress Index (323 vs 317 and 327, original weights), with 256K context on a single 16 GB RTX 5060 Ti, at 212 tok/s on new code, 351 when rewriting a file, 179 on reasoning and 71 on prose. Quant: `Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt`. Engine: Basalt at commit `9890995`, int8 KV, `kv-resident: auto`, no VRAM reserve. OpenAI-compatible API, a web chat and a coding agent (Pi + oppi). [Exact settings and numbers](DETAIL.md).

## Nível de Claude Opus 4.8, dentro de casa

Em maio de 2026, o Opus 4.8 era o Opus mais novo da Anthropic. Hoje um modelo aberto de 30B passa dele, encosta no Haiku 5.5 e cabe numa placa de vídeo comum:

| Modelo | Capacidade geral<br>(Progress Index) | Programação<br>(DeepSWE v1.1) | Onde roda | Preço por 1M de tokens<br>(entrada / saída) |
|---|:---:|:---:|---|:---:|
| Claude Opus 5 (max) | 335 | 74% ± 4 | só na nuvem | US$ 5 / 25 |
| Claude Haiku 5.5 (max) | 327 | – | só na nuvem | pago |
| **Muse Glimmer 1.5 30B** (xhigh) | **323** | **74,1%** | **no seu PC** | **só a energia** |
| Claude Opus 4.8 (max) | 317 | 59% ± 2 | só na nuvem | US$ 5 / 25 |

- **Acima do Opus 4.8** nas duas medidas.
- **A 4 pontos do Haiku 5.5** em capacidade geral.
- **Empatado com o Opus 5 em programação**, no teste da Meta.
- **O melhor modelo aberto com menos de 40B**, [segundo a Artificial Analysis](https://artificialanalysis.ai/articles/meta-muse-glimmer-1-5).

<sub>Capacidade geral: [Artificial Analysis](https://artificialanalysis.ai/models/claude-opus-5), independente, consultada em 2026-12-28. DeepSWE: Opus no [ranking oficial](https://deepswe.datacurve.ai/); Muse [medido pela própria Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B). As notas são do modelo original; aqui roda a versão de 3 bits, que deve ficar um pouco abaixo e não refez esses testes. O topo atual, como o Opus 5.6 (367), segue à frente. [O que essa comparação não diz](DETAIL.md#comparação-com-os-modelos-claude).</sub>

## O PC que faz isso

Nenhuma peça de servidor, e a placa ainda trabalha num barramento duas gerações abaixo do dela:

| Peça | Modelo | Barramento |
|---|---|---|
| **GPU** | NVIDIA GeForce RTX 5060 Ti, 16 GB GDDR7, 180 W | placa PCIe 5.0 x8, **rodando em PCIe 3.0 x8** (~7,9 GB/s) |
| **CPU** | AMD Ryzen 5 5500, 6 núcleos / 12 threads | PCIe 3.0, o limite do sistema |
| **Placa-mãe** | ASUS TUF Gaming B550M-Plus | AM4, chipset B550 |
| **RAM** | 16 GB (2x 8 GB) DDR4-2400 | dois canais, ~38 GB/s |
| **SSD do sistema e do modelo** | LITEON CV8 256 GB | SATA 6 Gb/s |
| **SSD de dados** | WD Green 2 TB | SATA 6 Gb/s |
| **Sistema** | Windows 11 Pro + WSL2 (Ubuntu 24.04) + Docker | |
| **Driver NVIDIA** | 621.24, no Windows | |

A memória da GPU está com overclock de +2000.

## A receita

| | Escolha | Por quê |
|---|---|---|
| **Modelo** | [Muse Glimmer 1.5 30B](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), da Meta | 30B denso, aberto, feito para código e agentes |
| **Quant** | [`Muse-Glimmer-1.5-30B-STQ-3.00bpw-Attn3.50.basalt`](https://huggingface.co/florian862-art/Muse-Glimmer-1.5-30B-STQ-Basalt), 14,88 GB | cerca de 3 bits por peso; ocupa 11,5 GiB na GPU, já com o draft |
| **Motor** | [Basalt](https://github.com/jesdga95/basalt), commit `9890995` | feito para RTX 50; o mais rápido com 256K entre os que testamos |
| **Draft** | DFlash-2 da Meta, dentro do mesmo arquivo | propõe vários tokens por vez e o modelo grande confere |
| **Contexto** | 256K, KV `int8`, todo na VRAM | `kv-resident: auto` e `vram-reserve-mib: 0`; com 300 MiB de folga, parte dele vai para a RAM |
| **Agente** | [Pi](https://github.com/earendil-works/pi) + [oppi](https://github.com/huggingface/oppi), da Hugging Face | lê, edita e roda código no seu projeto |

## Rode você também

Com Ubuntu (nativo ou no WSL2) e uma RTX 50 de 16 GB. No Windows, veja antes a [preparação do WSL2](DETAIL.md#instalação).

**1. O modelo:**

```bash
mkdir -p ~/llm-muse && cd ~/llm-muse
git clone https://github.com/L4TN/muse-glimmer-5060ti.git && cd muse-glimmer-5060ti
./scripts/setup-wsl2-ubuntu.sh        # Docker + suporte à GPU; abra um shell novo depois
docker build -t basalt-muse:9890995 docker/basalt/   # compila o motor: 13 min no PC acima
./scripts/download-model.sh           # 14,9 GB, com hash conferido
./scripts/install-service.sh --enable && ./scripts/start-muse.sh
```

Abra **http://127.0.0.1:18080/** para conversar. A API compatível com OpenAI fica em `http://127.0.0.1:18080/v1`.

**2. O agente de código:**

```bash
cd ~/llm-muse/muse-glimmer-5060ti
./scripts/install-pi.sh               # Node, Pi e oppi em versões fixas, sem sudo
```

Abra um shell novo, entre na pasta do seu projeto e rode `pi`. Do PowerShell, sem abrir o Ubuntu:

```powershell
wsl -d Ubuntu-24.04 --cd "C:\caminho\do\projeto" -- bash -lc pi
```

> **Atenção:** o Pi roda comandos e altera arquivos **sem pedir confirmação**. Use em uma pasta com Git ou com cópia. [Mais sobre o Pi](DETAIL.md#agente-de-código-pi--oppi).

## No dia a dia

Ligar e parar são dois scripts: [`scripts/start-muse.sh`](scripts/start-muse.sh) e [`scripts/stop-muse.sh`](scripts/stop-muse.sh). Abaixo, os comandos do PowerShell; dentro do Ubuntu, são os mesmos sem o `wsl -d Ubuntu-24.04 --`, com `curl` no lugar de `curl.exe`.

```powershell
# ligar (ou reiniciar) e esperar ficar pronto; leva de 30 s a pouco mais de 1 min
wsl -d Ubuntu-24.04 -- ~/llm-muse/muse-glimmer-5060ti/scripts/start-muse.sh

# parar e liberar a GPU
wsl -d Ubuntu-24.04 -- ~/llm-muse/muse-glimmer-5060ti/scripts/stop-muse.sh

# ver o que ele está fazendo, ao vivo (Ctrl+C sai sem parar o Muse)
wsl -d Ubuntu-24.04 -- tail -f ~/llm-muse/bel-server.log

# está pronto? deve responder {"status":"ok"}
curl.exe http://127.0.0.1:18080/health
```

**Com dois cliques:** copie [`start-muse.bat`](scripts/windows/start-muse.bat) e [`stop-muse.bat`](scripts/windows/stop-muse.bat) para a Área de Trabalho. No PowerShell, trocando `<usuario>` pelo seu nome no Ubuntu:

```powershell
Copy-Item \\wsl.localhost\Ubuntu-24.04\home\<usuario>\llm-muse\muse-glimmer-5060ti\scripts\windows\*.bat ([Environment]::GetFolderPath('Desktop'))
```

No Windows, o WSL2 desliga quando nada o está usando e leva o Muse junto. Para ele ficar no ar e subir com o Windows, [instale a tarefa de logon](DETAIL.md#instalação).

## Quer entender?

[`DETAIL.md`](DETAIL.md) traz a configuração exata, todas as medições, como conferir na sua máquina e os problemas comuns. [`PROMPT.md`](PROMPT.md) você entrega a um agente de IA para ele montar tudo.

<sub>Velocidades medidas em 2026-12-28, mediana de 3 respostas, `temperature 1.0`. Rodadas iguais variam 10–15%, e a prosa variou mais. Obrigado a Meta, Basalt, florian862-art, Pi e Hugging Face, que fizeram as peças; este repositório junta, mede e documenta. Scripts e documentação: MIT.</sub>
