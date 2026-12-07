#!/usr/bin/env bash
# Remove o app. Seus dados ficam em ~/.local/share/br.casa.tarefas.tarefas_casa
# (apague essa pasta também se quiser zerar tudo).
set -euo pipefail
DEST="$HOME/.local/share/tarefas-casa"
pkill -f "$DEST/tarefas_casa" 2>/dev/null || true
rm -rf "$DEST" "$HOME/.local/bin/tarefas-casa" \
  "$HOME/.local/share/applications/tarefas-casa.desktop" \
  "$HOME/.local/share/icons/hicolor/256x256/apps/tarefas-casa.png" \
  "${XDG_CONFIG_HOME:-$HOME/.config}/autostart/tarefas-casa.desktop"
echo "Removido."
