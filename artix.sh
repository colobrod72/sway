#!/bin/bash
# Скрипт настройки Artix Linux (OpenRC) для сборки ISO-образов
# Устанавливает и настраивает: artools, archiso, mkinitcpio-archiso,
# iso-profiles, gptfdisk, lzop, syslinux, dracut, archiso_loop_mnt

set -euo pipefail

# --- Проверка прав root ---
if [[ $EUID -ne 0 ]]; then
   echo "Этот скрипт должен быть запущен с правами root (sudo)." >&2
   exit 1
fi

# --- Определение пользователя и его домашней директории ---
# Скрипт предполагает, что вы запускаете его через sudo из-под своего пользователя
REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)

if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
    echo "Не удалось определить домашнюю директорию пользователя $REAL_USER." >&2
    exit 1
fi

echo "==> Настройка для пользователя: $REAL_USER (домашняя директория: $REAL_HOME)"

# --- 1. Обновление системы и установка базовых зависимостей ---
echo "==> Обновление системы и установка базовых зависимостей..."
pacman -Syu --noconfirm --needed base-devel git wget curl

# --- 2. Установка пакетов из официальных репозиториев Artix ---
echo "==> Установка пакетов из официальных репозиториев Artix..."
# artools и iso-profiles являются группами/пакетами в Artix
# gptfdisk, lzop, syslinux, dracut, dosfstools, squashfs-tools, libisoburn, mtools - стандартные пакеты
pacman -S --noconfirm --needed \
    artools \
    iso-profiles \
    gptfdisk \
    lzop \
    syslinux \
    dracut \
    dosfstools \
    squashfs-tools \
    libisoburn \
    mtools \
    grub \
    e2fsprogs \
    rsync \
    openssh \
    haveged \
    os-prober \
    gnupg

# --- 3. Установка mkinitcpio-archiso (из AUR или вручную) ---
echo "==> Установка mkinitcpio-archiso..."
# Пакет mkinitcpio-archiso отсутствует в официальных репозиториях Artix.
# Пробуем установить через AUR-помощник, если он есть.
if command -v yay &>/dev/null; then
    echo "Найден yay. Установка mkinitcpio-archiso из AUR..."
    # Запускаем yay от имени реального пользователя, чтобы он не работал от root
    sudo -u "$REAL_USER" yay -S --noconfirm --needed mkinitcpio-archiso
elif command -v paru &>/dev/null; then
    echo "Найден paru. Установка mkinitcpio-archiso из AUR..."
    sudo -u "$REAL_USER" paru -S --noconfirm --needed mkinitcpio-archiso
else
    echo "AUR-помощник (yay/paru) не найден. Устанавливаем mkinitcpio-archiso вручную из исходников..."
    TMP_DIR=$(mktemp -d)
    git clone https://github.com/archlinux/mkinitcpio-archiso.git "$TMP_DIR/mkinitcpio-archiso"
    cd "$TMP_DIR/mkinitcpio-archiso"
    # Устанавливаем файлы хуков в системные директории
    make install PREFIX=/usr
    cd /
    rm -rf "$TMP_DIR"
    echo "mkinitcpio-archiso установлен вручную."
fi

# --- 4. Настройка хуков mkinitcpio для archiso ---
echo "==> Настройка хуков mkinitcpio для archiso..."
# Убедимся, что директории существуют
mkdir -p /etc/initcpio/hooks /etc/initcpio/install

# Создаем симлинки на хуки archiso и archiso_loop_mnt
# Исходные файлы должны появиться после установки mkinitcpio-archiso
if [[ -f /usr/lib/initcpio/hooks/archiso ]]; then
    ln -sf /usr/lib/initcpio/hooks/archiso /etc/initcpio/hooks/archiso
else
    echo "ВНИМАНИЕ: Файл /usr/lib/initcpio/hooks/archiso не найден." >&2
fi

if [[ -f /usr/lib/initcpio/hooks/archiso_loop_mnt ]]; then
    ln -sf /usr/lib/initcpio/hooks/archiso_loop_mnt /etc/initcpio/hooks/archiso_loop_mnt
else
    echo "ВНИМАНИЕ: Файл /usr/lib/initcpio/hooks/archiso_loop_mnt не найден." >&2
fi

if [[ -f /usr/lib/initcpio/install/archiso ]]; then
    ln -sf /usr/lib/initcpio/install/archiso /etc/initcpio/install/archiso
fi

if [[ -f /usr/lib/initcpio/install/archiso_loop_mnt ]]; then
    ln -sf /usr/lib/initcpio/install/archiso_loop_mnt /etc/initcpio/install/archiso_loop_mnt
fi

# --- 5. Настройка рабочего пространства artools для пользователя ---
echo "==> Настройка рабочего пространства artools для пользователя $REAL_USER..."
WORKSPACE_DIR="$REAL_HOME/artools-workspace"
mkdir -p "$WORKSPACE_DIR"
chown "$REAL_USER":"$REAL_USER" "$WORKSPACE_DIR"

# Копируем конфигурационные файлы artools в домашнюю директорию пользователя
# чтобы избежать изменения системных файлов
USER_CONFIG_DIR="$REAL_HOME/.config/artools"
mkdir -p "$USER_CONFIG_DIR"
if [[ -f /etc/artools/artools-base.conf ]]; then
    cp -n /etc/artools/artools-base.conf "$USER_CONFIG_DIR/" 2>/dev/null || true
fi
if [[ -f /etc/artools/artools-iso.conf ]]; then
    cp -n /etc/artools/artools-iso.conf "$USER_CONFIG_DIR/" 2>/dev/null || true
fi
if [[ -f /etc/artools/artools-pkg.conf ]]; then
    cp -n /etc/artools/artools-pkg.conf "$USER_CONFIG_DIR/" 2>/dev/null || true
fi
chown -R "$REAL_USER":"$REAL_USER" "$USER_CONFIG_DIR"

# Клонируем актуальные профили ISO (рекомендуемый способ)
if [[ ! -d "$WORKSPACE_DIR/iso-profiles" ]]; then
    echo "Клонирование репозитория iso-profiles..."
    sudo -u "$REAL_USER" git clone https://gitea.artixlinux.org/artix/iso-profiles.git "$WORKSPACE_DIR/iso-profiles"
    cd "$WORKSPACE_DIR/iso-profiles"
    sudo -u "$REAL_USER" git checkout wip
    cd - >/dev/null
else
    echo "Директория $WORKSPACE_DIR/iso-profiles уже существует. Пропускаем клонирование."
fi

# --- 6. Финальные штрихи и проверка ---
echo "==> Проверка установки..."
if command -v buildiso &>/dev/null; then
    echo "✅ buildiso (artools) доступен."
else
    echo "❌ buildiso не найден. Возможно, artools установлен некорректно." >&2
fi

if [[ -f /etc/initcpio/hooks/archiso && -f /etc/initcpio/hooks/archiso_loop_mnt ]]; then
    echo "✅ Хуки archiso и archiso_loop_mnt на месте."
else
    echo "❌ Хуки archiso не найдены. Проверьте установку mkinitcpio-archiso." >&2
fi

if command -v dracut &>/dev/null; then
    echo "✅ dracut доступен."
else
    echo "❌ dracut не найден." >&2
fi

echo ""
echo "======================================================"
echo "Настройка завершена!"
echo ""
echo "Для сборки ISO-образа с помощью artools (buildiso):"
echo "  cd $WORKSPACE_DIR"
echo "  buildiso -p <profile> -i openrc"
echo ""
echo "Для создания снимка системы с помощью alpha-utilz (если используете):"
echo "  Убедитесь, что alpha-utilz может найти хуки archiso."
echo ""
echo "Рекомендуется перезагрузиться или выполнить 'sudo mkinitcpio -P',"
echo "если вы планируете изменять основную конфигурацию initramfs."
echo "======================================================"