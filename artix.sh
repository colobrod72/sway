#!/usr/bin/env bash
# install-alpha-utilz.sh
# Установка α-utilz и всех зависимостей в Artix Linux
# Запускать от имени пользователя с правами sudo

set -euo pipefail

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# --- 1. Проверка, что мы в Artix Linux ---
if ! grep -qi "artix" /etc/os-release; then
    warn "Этот скрипт предназначен для Artix Linux. Продолжение может быть небезопасным."
    read -rp "Продолжить? (y/N): " ans
    [[ $ans =~ ^[Yy]$ ]] || exit 1
fi

# --- 2. Обновление системы (рекомендуется) ---
info "Синхронизация репозиториев и обновление системы..."
sudo pacman -Syu --noconfirm

# --- 3. Установка зависимостей ---
# Список собран на основе зависимостей artools (инструментов Artix)[reference:2]
# и требований, упомянутых в обсуждениях α-utilz[reference:3].
DEPS=(
    base-devel          # компиляторы и базовые утилиты
    git                 # для клонирования репозитория
    rsync               # копирование файлов
    squashfs-tools      # создание squashfs-образов
    libisoburn          # xorriso для работы с ISO
    syslinux            # загрузчик для ISO
    dracut              # генерация initramfs (альтернатива live-boot)
    qemu                # тестирование ISO в виртуальной машине
    mtools              # работа с FAT-разделами
    dosfstools          # создание FAT-файловых систем
    grub                # загрузчик GRUB
    efibootmgr          # управление EFI-загрузкой
    cpio                # упаковка initramfs
    gzip                # сжатие
    gawk                # awk, требуется для меню α-utilz[reference:5]
    findutils           # find, xargs
    e2fsprogs           # работа с ext-файловыми системами
    libarchive          # архивирование
)

info "Установка зависимостей: ${DEPS[*]}"
sudo pacman -S --needed --noconfirm "${DEPS[@]}"

# --- 4. Клонирование α-utilz ---
INSTALL_DIR="$HOME/alpha-utilz"
if [[ -d "$INSTALL_DIR" ]]; then
    warn "Каталог $INSTALL_DIR уже существует. Пропускаем клонирование."
else
    info "Клонирование α-utilz в $INSTALL_DIR..."
    git clone https://gitlab.com/_alphalpha_/utilz.git "$INSTALL_DIR"
fi

# --- 5. Подготовка скрипта к запуску ---
UTILZ_SCRIPT="$INSTALL_DIR/utilz.sh"
if [[ -f "$UTILZ_SCRIPT" ]]; then
    chmod +x "$UTILZ_SCRIPT"
    info "Скрипт α-utilz готов: $UTILZ_SCRIPT"
else
    error "Не найден utilz.sh в $INSTALL_DIR. Проверьте содержимое репозитория."
    exit 1
fi

# --- 6. (Опционально) Создание символической ссылки в /usr/local/bin ---
read -rp "Создать символическую ссылку /usr/local/bin/alpha-utilz? (y/N): " symlink_ans
if [[ $symlink_ans =~ ^[Yy]$ ]]; then
    sudo ln -sf "$UTILZ_SCRIPT" /usr/local/bin/alpha-utilz
    info "Теперь можно запускать: sudo alpha-utilz"
fi

info "Установка завершена."
info "Запускайте α-utilz от имени root (или через sudo), так как ему нужны права для монтирования и изменения системы:"
info "  sudo $UTILZ_SCRIPT"