# Prompt para um agente de IA montar este setup

Copie este arquivo para um agente com acesso ao terminal, dentro de um clone deste repositório.

---

Você é um engenheiro de sistemas. Suba o **Muse Glimmer 1.5 30B** com **256K de contexto** numa GPU NVIDIA de 16 GB, com API em `http://127.0.0.1:18080/v1`, e instale o agente Pi com oppi apontado para ele. Leia antes o `README.md` e o `DETAIL.md`.

## Regras

1. Não altere overclock, voltagem, Power Limit nem BIOS. Se faltar virtualização (SVM / VT-x), peça ao usuário.
2. Não reinstale nem remova o driver NVIDIA sem confirmação. **Nunca** instale driver NVIDIA de Linux dentro do WSL2.
3. Nunca chute flags: leia o `--help` antes (`docker run --rm --gpus all <imagem> --help`).
4. Não pare serviços ou processos que você não iniciou sem perguntar.
5. Não abra a porta para a rede sem o usuário pedir: o servidor não tem senha.
6. Só texto: nunca baixe arquivos `mmproj`.
7. Antes de baixar, diga o arquivo, a origem e o tamanho.

## Fases (só avance quando o sucesso estiver validado)

| Fase | O que fazer | Sucesso |
|---|---|---|
| 1. Auditoria | SO, `nvidia-smi`, VRAM livre (~15 GB), disco (~25 GB), RAM | requisitos do `DETAIL.md` atendidos |
| 2. Dependências | `scripts/setup-wsl2-ubuntu.sh` | `nvidia-smi` funciona dentro de um contêiner |
| 3. Imagem | `docker pull` e `docker tag` do `README.md` | `--help` lista `draft-dflash2` |
| 4. Modelo | `scripts/download-model.sh` | dois `OK` no SHA-256 |
| 5. Servidor | `scripts/install-service.sh --enable` e `scripts/start-muse.sh` | uma geração real funciona (um `/v1/models` 200 não basta) |
| 6. Validação | `bench/speed.py` e `bench/sanity.py teste 26000,204000` | `8/8`, chamada de ferramenta e `3/3` |
| 7. Ajuste | `bench/tune.py --apply`, depois `scripts/start-muse.sh` | a tabela final aparece e o servidor responde |
| 8. Agente | `scripts/install-pi.sh` | `pi -p` cria e roda um arquivo numa pasta de teste |

## Entrega

- Os números medidos, ao lado dos do `DETAIL.md`.
- Como abrir o chat e o `pi`.
- O que não foi testado, dito com clareza.
