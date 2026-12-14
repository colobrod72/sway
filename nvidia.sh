#!/bin/bash

# Скрипт для установки драйверов NVIDIA в Artix Linux (OpenRC)
# Запускать с правами root: sudo ./install_nvidia_artix.sh

set -e # Останавливать скрипт при любой ошибке

echo "=== Начинаю установку драйверов NVIDIA для Artix Linux (OpenRC) ==="

# 1. Обновление базы пакетов
echo ">>> Обновление списка пакетов..."
pacman -Syy

# 2. Определение установленного ядра для выбора правильного пакета драйвера
KERNEL_PKG=""
if pacman -Q linux &>/dev/null; then
    KERNEL_PKG="linux"
    DRIVER_PKG="nvidia"
elif pacman -Q linux-lts &>/dev/null; then
    KERNEL_PKG="linux-lts"
    DRIVER_PKG="nvidia-lts"
else
    echo "Не удалось определить установленное ядро (linux или linux-lts)."
    echo "Пожалуйста, установите драйвер вручную: nvidia или nvidia-lts."
    exit 1
fi
echo ">>> Обнаружено ядро: $KERNEL_PKG. Будет установлен пакет: $DRIVER_PKG"

# 3. Установка пакетов драйвера, утилит и скрипта OpenRC
echo ">>> Установка $DRIVER_PKG, nvidia-utils и nvidia-utils-openrc..."
pacman -S --needed --noconfirm "$DRIVER_PKG" nvidia-utils nvidia-utils-openrc

# 4. Добавление службы nvidia-persistenced в автозагрузку OpenRC
echo ">>> Добавление службы nvidia-persistenced в автозагрузку..."
rc-update add nvidia-persistenced default

# 5. Запуск службы (если она еще не запущена)
echo ">>> Запуск службы nvidia-persistenced..."
rc-service nvidia-persistenced start || true

# 6. Обновление initramfs (обязательный шаг для загрузки модулей ядра)
echo ">>> Обновление initramfs для ядра $KERNEL_PKG..."
mkinitcpio -p "$KERNEL_PKG"

echo "=== Установка драйверов NVIDIA завершена! ==="
echo "Пожалуйста, перезагрузите систему для применения изменений."