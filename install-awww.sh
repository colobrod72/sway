
#!/usr/bin/env bash
# =============================================================================
# Установка awww (animated wallpaper daemon) на Devuan Linux из исходников.
# Скрипт устанавливает зависимости, актуальный Rust (при необходимости)
# и собирает awww с помощью Cargo.
# =============================================================================
set -euo pipefail  # Останавливаться при ошибках

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

# --- 1. Проверка прав root -------------------------------------------------
if [[ $EUID -ne 0 ]]; then
    error "Скрипт должен запускаться с правами root (sudo)."
fi

# --- 2. Обновление списка пакетов ------------------------------------------
info "Обновление списка пакетов..."
apt update

# --- 3. Установка системных зависимостей -----------------------------------
# Основные библиотеки и инструменты сборки
info "Установка зависимостей сборки (Wayland, LZ4, компиляторы и т.д.)..."
apt install -y \
    build-essential \
    pkg-config \
    git \
    curl \
    liblz4-dev \
    libwayland-dev \
    wayland-protocols \
    libxkbcommon-dev \
    scdoc  # Опционально: для сборки man-страниц

# --- 4. Проверка и установка актуального Rust (при необходимости) ----------
# awww требует Rust >= 1.87.0 (MSRV). В стабильных репозиториях Devuan
# версия Rust может быть старше, поэтому при необходимости используем rustup.
RUST_MIN_VERSION="1.87.0"

if command -v rustc &>/dev/null; then
    RUST_VER=$(rustc --version | awk '{print $2}')
    # Сравнение версий (bash не умеет semver, используем sort -V)
    if printf '%s\n' "$RUST_MIN_VERSION" "$RUST_VER" | sort -V -C; then
        info "Найден rustc $RUST_VER (>= $RUST_MIN_VERSION). Пропускаем установку rustup."
    else
        warn "Версия rustc $RUST_VER устарела (требуется >= $RUST_MIN_VERSION). Устанавливаем rustup..."
        INSTALL_RUSTUP=1
    fi
else
    warn "rustc не найден. Устанавливаем rustup..."
    INSTALL_RUSTUP=1
fi

if [[ "${INSTALL_RUSTUP:-0}" -eq 1 ]]; then
    # Установка rustup в домашнюю директорию пользователя, вызвавшего sudo
    # (обычно это ваш пользователь, а не root). Если скрипт запущен от root напрямую,
    # переменная SUDO_USER будет пуста, и rustup установится в /root.
    TARGET_USER="${SUDO_USER:-root}"
    TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
    
    info "Установка rustup для пользователя $TARGET_USER в $TARGET_HOME..."
    # Загружаем и запускаем установщик rustup от имени целевого пользователя
    sudo -u "$TARGET_USER" bash -c '
        curl --proto "=https" --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
    '
    # Активируем окружение Rust для текущей сессии скрипта
    export PATH="$TARGET_HOME/.cargo/bin:$PATH"
    info "Rust установлен. Версия: $(rustc --version)"
fi

# --- 5. Клонирование и сборка awww ------------------------------------------
BUILD_DIR=$(mktemp -d /tmp/awww-build-XXXXXX)
info "Клонирование репозитория awww в $BUILD_DIR..."
git clone https://codeberg.org/LGFae/awww.git "$BUILD_DIR"
cd "$BUILD_DIR"

# Определяем последний тег (релиз) для стабильной сборки
LATEST_TAG=$(git describe --tags $(git rev-list --tags --max-count=1) 2>/dev/null || echo "")
if [[ -n "$LATEST_TAG" ]]; then
    info "Переключение на последний релиз: $LATEST_TAG"
    git checkout "$LATEST_TAG"
else
    warn "Теги не найдены, собираем из основной ветки."
fi

# Сборка релизной версии
info "Сборка awww (cargo build --release)..."
cargo build --release

# --- 6. Установка бинарников ------------------------------------------------
info "Установка awww и awww-daemon в /usr/local/bin..."
# Копируем бинарники из target/release. В репозитории awww бинарники
# могут называться awww и awww-daemon (ранее swww и swww-daemon).
# Проверяем наличие обоих возможных вариантов.
for bin in awww awww-daemon swww swww-daemon; do
    if [[ -f "target/release/$bin" ]]; then
        install -Dm755 "target/release/$bin" "/usr/local/bin/$bin"
        info "Установлен /usr/local/bin/$bin"
    fi
done

# --- 7. (Опционально) Установка man-страниц ---------------------------------
if command -v scdoc &>/dev/null && [[ -f "doc/gen.sh" ]]; then
    info "Генерация и установка man-страниц..."
    ./doc/gen.sh >/dev/null 2>&1 || true
    if [[ -d "doc/generated" ]]; then
        install -d /usr/local/share/man/man1
        install -m644 doc/generated/*.1 /usr/local/share/man/man1/ 2>/dev/null || true
        info "Man-страницы установлены (если были сгенерированы)."
    fi
fi

# --- 8. Очистка -------------------------------------------------------------
info "Очистка временной директории сборки..."
rm -rf "$BUILD_DIR"

info "Установка awww успешно завершена!"
info "Не забудьте запустить демон в вашем Wayland-композиторе: awww-daemon &"
info "Пример установки обоев: awww img /путь/к/изображению.png"
