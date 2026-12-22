# Um modelo de 30B com 256K de contexto numa RTX 5060 Ti de 16 GB

**O Muse Glimmer 1.5 30B pesa 53 GB no formato original, e a Meta indica placas de 24 a 32 GB até para as versões de 4 bits. Aqui ele roda numa placa de 16 GB, num PC comum, a até 113 tokens por segundo.**

| Código | Raciocínio | Prosa | Contexto |
|:---:|:---:|:---:|:---:|
| **113 tok/s** | **82 tok/s** | **35 tok/s** | **256K tokens** |

Tudo local: sem nuvem, sem assinatura e sem mandar seu código para ninguém. As 52 camadas do modelo, o draft e o contexto inteiro ficam na VRAM. Em ~204 mil tokens de texto, ele achou 3 de 3 informações escondidas.

> **In English:** a 30B dense model with 256K context on a single 16 GB RTX 5060 Ti, at 113 tok/s on code, 82 on reasoning and 35 on prose. On Meta's own DeepSWE v1.1 run the original model scores 74.1%, level with Claude Opus 5 and above Opus 4.8. One Docker image, an OpenAI-compatible API and a web chat.

## Nível de Opus em programação, dentro de casa

No DeepSWE v1.1, que mede agentes resolvendo tarefas longas de engenharia em repositórios reais, o Muse passa o Claude Opus 4.8, de maio de 2026, e empata com o Opus 5:

| Modelo | DeepSWE v1.1 | Pesos |
|---|:---:|---|
| **Muse Glimmer 1.5 30B** (xhigh) | **74,1%** | **abertos: você baixa e roda** |
| Claude Opus 5 (max) | 74% ± 4 | fechados, só na nuvem |
| Claude Opus 4.8 (max) | 59% ± 2 | fechados, só na nuvem |

<sub>Muse: [medido pela Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B) com os pesos originais. Opus: [ranking oficial do DeepSWE](https://deepswe.datacurve.ai/). Todos com o mini-swe-agent. Aqui roda a versão de 3 bits, que mantém 99,7% da nota do original [nos testes da ISTA-DASLab](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF); não repetimos o DeepSWE com ela. O empate é em programação: em inteligência geral, os Opus atuais seguem bem à frente. [Detalhes da comparação](DETAIL.md#comparação-com-o-claude-opus).</sub>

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

A memória da GPU está com overclock de +2000.

## A receita

| | Escolha | Por quê |
|---|---|---|
| **Modelo** | [Muse Glimmer 1.5 30B](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), da Meta | 30B denso, aberto, feito para código e agentes |
| **Compressão** | [GSQ-RCO IQ3_XXS](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF), da ISTA-DASLab | leva o modelo de 53 GB para 9,9 GB na GPU |
| **Motor** | [Betelgeuse](https://github.com/Betelgeuse-AI/Betelgeuse), baseado no llama.cpp | o mais rápido com 256K entre os que testamos |
| **Draft** | [DFlash-2 `dflash-Muse-Glimmer-1.5-30B-Q4_K`](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF), 1,65 GB | o draft oficial da Meta, em GGUF pela ISTA-DASLab: propõe até 15 tokens por vez e o modelo grande confere |

Contra a nossa primeira versão, na mesma placa e com o mesmo contexto: **+73% em código, +52% em raciocínio e +46% em prosa.**

## Rode você também

Com Ubuntu (nativo ou no WSL2) e uma RTX 50 de 16 GB:

```bash
mkdir -p ~/llm-muse && cd ~/llm-muse
git clone https://github.com/L4TN/muse-glimmer-5060ti.git && cd muse-glimmer-5060ti
./scripts/setup-wsl2-ubuntu.sh        # Docker + suporte à GPU; abra um shell novo depois
docker pull ghcr.io/l4tn/muse-glimmer-5060ti:sm120
docker tag ghcr.io/l4tn/muse-glimmer-5060ti:sm120 betelgeuse-glimmer:sm120
./scripts/download-model.sh           # 14,3 GB, com hash conferido
./scripts/install-service.sh --enable && ./scripts/start-muse.sh
```

Abra **http://127.0.0.1:18080/** e converse, ou aponte seu agente de código para `http://127.0.0.1:18080/v1`. No Windows, veja antes a [preparação do WSL2](DETAIL.md#windows-11-preparar-o-wsl2-uma-vez).

## Quer os detalhes?

| | |
|---|---|
| [`DETAIL.md`](DETAIL.md) | requisitos, instalação completa, configuração, limites e créditos |
| [`RESULTS.md`](RESULTS.md) | todas as medições, inclusive o que não funcionou |
| [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) | erros que apareceram, com causa e solução |
| [`PROMPT.md`](PROMPT.md) | entregue a um agente de IA e ele monta tudo |

<sub>Velocidades: mediana de 4 medições em 2026-12-22, `temperature 1.0`; rodadas iguais variam 10–15%. Obrigado a Meta, ISTA-DASLab e Betelgeuse, que fizeram as peças; este repositório junta, mede e documenta. Scripts e documentação: MIT.</sub>
