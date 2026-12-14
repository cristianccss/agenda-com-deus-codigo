# AstroEdit (iPhone)

Editor de fotos focado em **Via Láctea**, **golden hour**, **pôr/nascer do sol** e **nascer da Lua**.
SwiftUI + Core Image + Vision · iOS 17+ · JPEG, HEIC, PNG e **RAW** (DNG/ProRAW e demais RAW suportados pelo iOS).

## Rodar no Mac
```bash
brew install xcodegen
cd AstroEdit && xcodegen generate && open AstroEdit.xcodeproj
```
No Xcode: selecione seu Team em *Signing & Capabilities* e rode no iPhone.
O CI (`.github/workflows/astroedit-ios.yml`) compila e roda os testes em simulador a cada push.

## O que tem
- **Ajustes:** exposição, contraste, realces, sombras, brancos, pretos, clareza, dehaze, temperatura, tint, vibrance, saturação.
- **Curvas:** RGB + canais R/G/B (pontos arrastáveis, leitura entrada→saída).
- **HSL:** 8 faixas (matiz / saturação / luminância).
- **Máscaras em camadas** (cada uma com todos os ajustes acima): gradiente linear, radial, faixa de luminância,
  pincel, céu (horizonte automático), Via Láctea (eixo automático por PCA), sujeito (Vision). Inverter e **intersectar** com a camada anterior.
- **Presets (receitas dos vídeos de referência):** Cosmos 10, Cosmos Natural, Ouro 10, Pôr do Sol Fogo, Nascer Rosa, Lua Nascente — com slider de intensidade.
- Antes/depois (segure o olho), desfazer/refazer, exporta JPEG em resolução total na Fototeca.

## Arquitetura
- `Engine/CubeBuilder` — todo o "look" (WB, tons, saturação, HSL, curvas) vira um cubo 3D (`CIColorCubeWithColorSpace`, sRGB codificado).
- `Engine/RenderEngine` — global → máscaras (`CIBlendWithMask`) → overlay. Cache de cubos.
- `Engine/ImageAnalysis` — horizonte, ponto mais brilhante e Via Láctea por heurística (sem IA pesada).
- `Presets/Presets.swift` — presets são `EditState` gerado a partir da análise da foto.

## Limitações conhecidas
- Valores dos presets são ponto de partida calibrado nos vídeos; cada foto pede ajuste fino.
- Sem redução de ruído própria (Via Láctea em ISO alto: use RAW/ProRAW e reduza Clareza nas máscaras).
- Máscara de sujeito usa Vision (iOS 17) — pode não funcionar no simulador.
- Lua nascendo em foto única estoura facilmente; o preset recupera realces mas não substitui bracketing.
