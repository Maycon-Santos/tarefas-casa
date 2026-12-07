#!/usr/bin/env bash
# Gera os arquivos de plataforma que não estão no repositório (o Flutter não
# sobrescreve os que já existem, como o AndroidManifest e o widget) e aplica
# os ajustes necessários. Rodado pelo GitHub Actions antes de compilar.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter create --org br.casa.tarefas --project-name tarefas_casa \
  --platforms android,linux --no-pub .
python3 tool/patch_platforms.py
flutter pub get
