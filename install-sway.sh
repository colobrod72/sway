#!/bin/bash
# Минимальное окружение Sway для Artix Linux (OpenRC) + paru (AUR)
# Использование: sudo ./install-sway.sh <имя_пользователя>
set -e

if [ "$EUID" -ne 0 ]; then
echo "Запусти от root: sudo ./install-sway.sh <имя_пользователя>"; exit 1
fi
USER_NAME="${1:?Укажи имя пользователя}"

# ── 1. Пакеты ────────────────────────────────────────────────
pacman -S --needed --noconfirm \
sway swaybg mako \
brightnessctl \
pipewire pipewire-pulse wireplumber \
connman connman-openrc connman-gtk \
dbus-openrc elogind-openrc polkit polkit-gnome \
xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk \
xdg-utils xorg-xwayland \
ttf-dejavu noto-fonts pavucontrol \
terminology geany feh nwg-look bleachbit ffmpeg cmus

# ── 2. paru (AUR-хелпер) ─────────────────────────────────────
if ! command -v paru >/dev/null 2>&1; then
  # Сборочные зависимости
  pacman -S --needed --noconfirm base-devel git

  # makepkg не работает от root — собираем от имени пользователя,
  # ставим готовый пакет от root (sudo пользователю не нужен)
  su - "$USER_NAME" -c '
    git clone https://aur.archlinux.org/paru.git ~/paru-build &&
    cd ~/paru-build &&
    makepkg -sf --noconfirm
  '
  pacman -U --noconfirm "/home/$USER_NAME/paru-build/"paru-*.pkg.tar.zst
  rm -rf "/home/$USER_NAME/paru-build"
else
  echo "paru уже установлен, пропускаю."
fi

# ── 3. Браузер Brave из AUR ──────────────────────────────────
# paru нельзя запускать от root — запускаем от имени пользователя
if ! command -v brave >/dev/null 2>&1; then
  su - "$USER_NAME" -c 'paru -S --noconfirm brave-bin'
else
  echo "Brave уже установлен, пропускаю."
fi

# ── 4. Службы OpenRC (именно пакеты *-openrc ставят unit-файлы) ──
rc-update add dbus default
rc-update add elogind boot
rc-update add connman default

# ── 5. Права пользователю (доступ к seat, input и монтирование) ──
usermod -aG video,input,storage "$USER_NAME"

# ── 6. ~/.bash_profile с автозапуском sway на tty1 ───────────
cat > "/home/$USER_NAME/.bash_profile" <<'EOF'
# ~/.bash_profile
[ -f ~/.bashrc ] && . ~/.bashrc

# Автозапуск sway на tty1 (только там, где ещё не запущен)
if [ -z "$WAYLAND_DISPLAY" ] && [ -z "$DISPLAY" ] \
 && [ "$(tty)" = "/dev/tty1" ] \
 && command -v sway >/dev/null 2>&1
then
export XDG_SESSION_TYPE=wayland
export XDG_SESSION_DESKTOP=sway
export XDG_CURRENT_DESKTOP=sway
export MOZ_ENABLE_WAYLAND=1
# dbus-run-session поднимает пользовательскую dbus-шину —
# это обязательно без display manager'а
exec dbus-run-session sway
fi
EOF
chown "$USER_NAME:" "/home/$USER_NAME/.bash_profile"

# ── 7. Минимальный конфиг sway ───────────────────────────────
mkdir -p "/home/$USER_NAME/.config/sway"
cat > "/home/$USER_NAME/.config/sway/config" <<'EOF'
set $mod  Mod4

font pango:DejaVu Sans 10
output * bg #1f2335 solid_color

# Фоновые службы
exec pipewire
exec pipewire-pulse
exec wireplumber
exec mako
exec /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1

# Горячие клавиши
bindsym $mod+Shift+q    kill
bindsym $mod+Shift+c    reload
bindsym $mod+Shift+e    exec swaymsg exit
bindsym $mod+Left       focus left
bindsym $mod+Down       focus down
bindsym $mod+Up         focus up
bindsym $mod+Right      focus right
bindsym $mod+Shift+Left  move left
bindsym $mod+Shift+Down  move down
bindsym $mod+Shift+Up    move up
bindsym $mod+Shift+Right move right

# Русская раскладка (переключение: Alt+Shift)
input * {
xkb_layout   us,ru
xkb_options  grp:alt_shift_toggle
}
EOF
chown -R "$USER_NAME:" "/home/$USER_NAME/.config"

echo "Готово. Перезагрузи систему и просто залогинься на tty1 — sway запустится сам."
