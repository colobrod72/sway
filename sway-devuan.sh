
#!/usr/bin/env bash
# =============================================================================
# install-sway-devuan.sh
# Установка Sway на Devuan Linux (метод без elogind, через seatd)
# =============================================================================

set -euo pipefail

# --- Цвета для вывода --------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# --- 1. Проверка прав root ---------------------------------------------------
if [[ $EUID -ne 0 ]]; then
    error "Скрипт должен выполняться от имени root (используйте sudo)."
    exit 1
fi

# --- 2. Определение целевого пользователя ------------------------------------
# Если скрипт запущен через sudo, берём имя реального пользователя.
# Иначе (запуск от root напрямую) потребуется указать пользователя вручную.
if [[ -n "${SUDO_USER:-}" ]]; then
    TARGET_USER="$SUDO_USER"
elif [[ -n "${1:-}" ]]; then
    TARGET_USER="$1"
else
    error "Не удалось определить пользователя. Запустите скрипт через 'sudo' или укажите имя пользователя первым аргументом:"
    error "  sudo $0 <username>"
    exit 1
fi

info "Целевой пользователь: $TARGET_USER"

# --- 3. Проверка, что это действительно Devuan ------------------------------
if ! grep -qi 'devuan' /etc/os-release 2>/dev/null; then
    warn "Система не определяется как Devuan. Скрипт может не работать корректно."
    read -rp "Продолжить? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || exit 1
fi

# --- 4. Обновление списка пакетов -------------------------------------------
info "Обновление списка пакетов..."
apt update

# --- 5. Установка необходимых пакетов ----------------------------------------
info "Установка sway, seatd и libpam-ck-connector..."
apt install -y sway seatd libpam-ck-connector

# --- 6. Добавление пользователя в группу video -------------------------------
info "Добавление пользователя '$TARGET_USER' в группу 'video'..."
if id -nG "$TARGET_USER" | grep -qw video; then
    info "Пользователь уже состоит в группе video."
else
    usermod -aG video "$TARGET_USER"
    warn "Пользователь добавлен в группу video. Изменения вступят в силу после полного выхода из системы и повторного входа."
fi

# --- 7. Настройка XDG_RUNTIME_DIR в профиле пользователя --------------------
# Wayland-композиторам (включая Sway) требуется переменная XDG_RUNTIME_DIR.
# seatd не устанавливает её автоматически, поэтому добавляем в ~/.profile.
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
PROFILE_FILE="${USER_HOME}/.profile"

if [[ -f "$PROFILE_FILE" ]] && grep -q 'XDG_RUNTIME_DIR' "$PROFILE_FILE"; then
    info "XDG_RUNTIME_DIR уже настроен в $PROFILE_FILE"
else
    info "Добавление настройки XDG_RUNTIME_DIR в $PROFILE_FILE..."
    cat >> "$PROFILE_FILE" <<'EOF'

# --- Настройка для Wayland/Sway (добавлено скриптом install-sway-devuan.sh) ---
if [ -z "$XDG_RUNTIME_DIR" ]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
    if [ ! -d "$XDG_RUNTIME_DIR" ]; then
        mkdir -p "$XDG_RUNTIME_DIR"
        chmod 0700 "$XDG_RUNTIME_DIR"
    fi
fi
EOF
    chown "$TARGET_USER:$TARGET_USER" "$PROFILE_FILE"
fi

# --- 8. Создание удобного скрипта запуска Sway --------------------------------
LAUNCH_SCRIPT="${USER_HOME}/start-sway.sh"
info "Создание скрипта запуска: $LAUNCH_SCRIPT"
cat > "$LAUNCH_SCRIPT" <<'EOF'
#!/bin/sh
# Запуск Sway с корректным окружением для Devuan + seatd
if [ -z "$XDG_RUNTIME_DIR" ]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
    [ -d "$XDG_RUNTIME_DIR" ] || mkdir -p "$XDG_RUNTIME_DIR"
    chmod 0700 "$XDG_RUNTIME_DIR"
fi

export XDG_CURRENT_DESKTOP=sway
exec dbus-run-session sway "$@"
EOF
chmod +x "$LAUNCH_SCRIPT"
chown "$TARGET_USER:$TARGET_USER" "$LAUNCH_SCRIPT"

# --- 9. Финальные инструкции -------------------------------------------------
echo
info "Установка завершена."
echo
echo "Что делать дальше:"
echo "1. Полностью выйдите из системы и войдите снова (чтобы применилось членство в группе video)."
echo "2. Запустите Sway одной из команд:"
echo "     sway"
echo "   или, если возникнут проблемы с окружением:"
echo "     ~/start-sway.sh"
echo
echo "Примечание: без elogind могут не работать автоматическое монтирование"
echo "(udisks2/gvfs) и NetworkManager. Если они нужны, рассмотрите вариант"
echo "установки с elogind (см. комментарии в скрипте)."
