# Agenda com Deus — código-fonte

Código-fonte do app **Agenda com Deus** para iPhone: https://apps.apple.com/app/id6840453690

O app inclui o **espeak-ng** (GPL 3.0), usado pela voz natural (Alex e Dora). Por isso este código é publicado sob a **GNU GPL versão 3** (arquivo `LICENSE`).

## O que tem aqui
- `BibliaNaAgenda/`, `BibliaWidget/`, `Cerebro/`, `Compartilhado/`: código SwiftUI do app e do widget.
- `Sherpa/` e `ferramentas/baixar_sherpa.sh`: ligação com o sherpa-onnx (baixa o `sherpa-onnx.xcframework` e o `onnxruntime.xcframework` da versão v1.12.20).
- `ferramentas/montar_pacote.py`: monta o pacote da voz (modelo Kokoro, dados do espeak-ng em português, vozes).
- `fontes/` e `ferramentas/montar_banco.py`: texto bíblico (Bíblia Livre) e montagem do banco.

## Peças de terceiros
| Peça | Licença | Código-fonte |
|---|---|---|
| espeak-ng | GPL 3.0 ou posterior | https://github.com/espeak-ng/espeak-ng (versão usada pelo sherpa-onnx: https://github.com/k2-fsa/sherpa-onnx/tree/v1.12.20) |
| sherpa-onnx | Apache 2.0 | https://github.com/k2-fsa/sherpa-onnx |
| ONNX Runtime | MIT | https://github.com/microsoft/onnxruntime |
| Kokoro-82M (modelo de voz) | Apache 2.0 | https://huggingface.co/hexgrad/Kokoro-82M |
| Bíblia Livre | ver `fontes/` | — |

## Não incluído
O nome "Agenda com Deus", o ícone, a música e as falas gravadas da abertura não fazem parte desta licença e não estão aqui. Para compilar, use outro ícone e outro identificador de app (bundle id) e preencha a sua equipe (DEVELOPMENT_TEAM) no Xcode.

---

Source code of the iOS app "Agenda com Deus", released under the GNU GPL v3 because it links espeak-ng. App name, icon and audio assets are not covered by this license.
