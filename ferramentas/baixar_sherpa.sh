#!/bin/zsh
# Baixa o motor de voz (sherpa-onnx 1.12.20 para iOS) em Frameworks/ (fica fora do git: é grande).
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
curl -sL -o $T/s.tar.bz2 https://github.com/k2-fsa/sherpa-onnx/releases/download/v1.12.20/sherpa-onnx-v1.12.20-ios.tar.bz2
tar xjf $T/s.tar.bz2 -C $T
mkdir -p Frameworks
rsync -a $T/build-ios/sherpa-onnx.xcframework Frameworks/
rsync -aL $T/build-ios/ios-onnxruntime/1.17.1/onnxruntime.xcframework Frameworks/
rm -rf Frameworks/onnxruntime.xcframework/macos-arm64_x86_64 $T
echo "Pronto. (Tire a fatia macos do Info.plist do onnxruntime se o build reclamar.)"
