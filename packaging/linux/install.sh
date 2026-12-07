#!/usr/bin/env bash
# Instala o Tarefas de Casa para o seu usuário (sem sudo) e liga a
# inicialização automática junto com o computador.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/.local/share/tarefas-casa"
APPS="$HOME/.local/share/applications"
ICONS="$HOME/.local/share/icons/hicolor/256x256/apps"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"

pkill -f "$DEST/tarefas_casa" 2>/dev/null || true
rm -rf "$DEST"
mkdir -p "$DEST" "$APPS" "$ICONS" "$AUTOSTART" "$HOME/.local/bin"
cp -r "$DIR/bundle/." "$DEST/"
cp "$DIR/tarefas-casa.png" "$ICONS/tarefas-casa.png"
ln -sf "$DEST/tarefas_casa" "$HOME/.local/bin/tarefas-casa"

cat > "$APPS/tarefas-casa.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Tarefas de Casa
Comment=Lembrete e registro das tarefas de casa
Exec="$DEST/tarefas_casa"
Icon=tarefas-casa
Categories=Utility;
Terminal=false
DESK

cat > "$AUTOSTART/tarefas-casa.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Tarefas de Casa
Comment=Lembrete e registro das tarefas de casa
Exec="$DEST/tarefas_casa" --hidden
Icon=tarefas-casa
X-GNOME-Autostart-enabled=true
DESK

update-desktop-database "$APPS" 2>/dev/null || true

echo "✅ Instalado! Abra 'Tarefas de Casa' no menu de aplicativos."
echo "   Ele vai iniciar sozinho (escondido na bandeja) quando você ligar o PC."

if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  echo
  echo "⚠️  Seu firewall (ufw) está ativo. Para o celular achar o PC, rode:"
  echo "   sudo ufw allow 47821/tcp && sudo ufw allow 47822/udp"
fi
if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
  echo
  echo "⚠️  Seu firewall (firewalld) está ativo. Para o celular achar o PC, rode:"
  echo "   sudo firewall-cmd --permanent --add-port=47821/tcp --add-port=47822/udp && sudo firewall-cmd --reload"
fi

nohup "$DEST/tarefas_casa" >/dev/null 2>&1 &
