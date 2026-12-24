# Um modelo de 30B com 256K de contexto numa RTX 5060 Ti de 16 GB

**O Muse Glimmer 1.5 30B pesa 53 GB no formato original, e a Meta indica placas de 24 a 32 GB até para as versões de 4 bits. Aqui ele roda numa placa de 16 GB, num PC comum, a ~105 tokens por segundo em código novo e ~285 ao reescrever um arquivo.**

| Código novo | Reescrever um arquivo | Raciocínio | Prosa | Contexto |
|:---:|:---:|:---:|:---:|:---:|
| **105 tok/s** | **286 tok/s** | **82 tok/s** | **41 tok/s** | **256K tokens** |

Tudo local: sem nuvem, sem assinatura e sem mandar seu código para ninguém. As 52 camadas do modelo, o draft e o contexto inteiro ficam na VRAM. Em ~219 mil tokens de texto, ele achou 3 de 3 informações escondidas.

> **In English:** a 30B dense model with 256K context on a single 16 GB RTX 5060 Ti, at 105 tok/s on new code, 286 when rewriting a file, 82 on reasoning and 41 on prose. On Meta's own DeepSWE v1.1 run the original model scores 74.1%, level with Claude Opus 5 and above Opus 4.8. One Docker image, an OpenAI-compatible API, a web chat and a coding agent (Pi + oppi). The engine carries [a small patch of ours](DETAIL.md#o-ajuste-que-fizemos-no-motor) that picks the draft length on its own: +24% on prose.

## Nível de Opus em programação, dentro de casa

No DeepSWE v1.1, que mede agentes resolvendo tarefas longas de engenharia em repositórios reais, o Muse passa o Claude Opus 4.8, de maio de 2026, e empata com o Opus 5:

| Modelo | DeepSWE v1.1 | Pesos |
|---|:---:|---|
| **Muse Glimmer 1.5 30B** (xhigh) | **74,1%** | **abertos: você baixa e roda** |
| Claude Opus 5 (max) | 74% ± 4 | fechados, só na nuvem |
| Claude Opus 4.8 (max) | 59% ± 2 | fechados, só na nuvem |

<sub>Muse: [medido pela Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B) com os pesos originais. Opus: [ranking oficial do DeepSWE](https://deepswe.datacurve.ai/). Aqui roda a versão de 3 bits, e não repetimos o DeepSWE com ela. O empate é em programação: em inteligência geral, os Opus atuais seguem bem à frente. [O que essa comparação não diz](DETAIL.md#comparação-com-o-claude-opus).</sub>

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
| **Compressão** | [GSQ-RCO IQ3_XXS](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF), da ISTA-DASLab | leva o modelo de 53 GB para 9,9 GB na GPU |
| **Motor** | [Betelgeuse](https://github.com/Betelgeuse-AI/Betelgeuse), baseado no llama.cpp | o mais rápido com 256K entre os que testamos |
| **Draft** | [DFlash-2 `dflash-Muse-Glimmer-1.5-30B-Q4_K`](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF), 1,88 GB | o draft oficial da Meta, em GGUF pela ISTA-DASLab: propõe 4 ou 15 tokens por vez, conforme o texto, e o modelo grande confere |
| **Agente** | [Pi](https://github.com/earendil-works/pi) + [oppi](https://github.com/huggingface/oppi), da Hugging Face | lê, edita e roda código no seu projeto |

## O ajuste que fizemos no motor

O draft propõe vários tokens por vez e o modelo grande confere. Propor 15 é ótimo para código, mas em prosa quase todos são recusados, e a placa perde tempo conferindo. O motor só aceitava um tamanho fixo para tudo.

Escrevemos um patch pequeno para o Betelgeuse que olha os acertos recentes e escolhe sozinho entre 4 e 15:

| Média de 3 comparações | Código | Raciocínio | Prosa | Reescrita |
|---|:---:|:---:|:---:|:---:|
| Tamanho fixo de 15 | 104 tok/s | 78 | 32,7 | 298 |
| **Tamanho automático** | **105** | **80** | **40,5 (+24%)** | **288** |

Código e raciocínio empatam. A reescrita ficou 3% abaixo, dentro da variação normal, mas pode haver uma perda pequena. A qualidade não muda: o modelo grande continua conferindo cada token.

Já vem ligado na imagem deste repositório. Também o propusemos ao Betelgeuse, no [PR #72](https://github.com/Betelgeuse-AI/Betelgeuse/pull/72). [Como funciona, o código e como usar no seu Betelgeuse](DETAIL.md#o-ajuste-que-fizemos-no-motor).

## Rode você também

Com Ubuntu (nativo ou no WSL2) e uma RTX 50 de 16 GB. No Windows, veja antes a [preparação do WSL2](DETAIL.md#instalação).

**1. O modelo:**

```bash
mkdir -p ~/llm-muse && cd ~/llm-muse
git clone https://github.com/L4TN/muse-glimmer-5060ti.git && cd muse-glimmer-5060ti
./scripts/setup-wsl2-ubuntu.sh        # Docker + suporte à GPU; abra um shell novo depois
docker pull ghcr.io/l4tn/muse-glimmer-5060ti:sm120
docker tag ghcr.io/l4tn/muse-glimmer-5060ti:sm120 betelgeuse-glimmer:sm120
./scripts/download-model.sh           # 14,5 GB, com hash conferido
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

No log, `processing task` é um pedido chegando e o `tokens per second` da linha `eval time` é a velocidade da resposta, mostrada quando ela termina.

No Windows, o WSL2 desliga quando nada o está usando e leva o Muse junto. Para ele ficar no ar e subir com o Windows, [instale a tarefa de logon](DETAIL.md#instalação).

## Dá para ir mais rápido?

Talvez no seu PC. A configuração já traz o que ganhou na máquina de referência em 2026-12-24. Este comando mede os ajustes do motor no seu PC e só troca o que ganhar duas vezes:

```bash
python3 bench/tune.py --apply && ./scripts/start-muse.sh
```

[O que ele testa e por quê](DETAIL.md#como-chegamos-aqui).

## Quer entender?

[`DETAIL.md`](DETAIL.md) explica como o modelo cabe em 16 GB, cada flag do motor, as medições, como conferir na sua máquina e os problemas comuns. [`PROMPT.md`](PROMPT.md) você entrega a um agente de IA para ele montar tudo.

<sub>Velocidades: média de duas rodadas em 2026-12-24, cada uma com a mediana de 4 respostas, `temperature 1.0`; rodadas iguais variam 10–15%. Obrigado a Meta, ISTA-DASLab, Betelgeuse, Pi e Hugging Face, que fizeram as peças; este repositório junta, mede e documenta. Scripts e documentação: MIT.</sub>
