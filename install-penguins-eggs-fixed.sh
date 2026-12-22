#!/usr/bin/env bash
# ============================================================================
# install-penguins-eggs.sh
# Сборка penguins-eggs из исходников (github.com/pieroproietti/penguins-eggs)
# и установка на Artix Linux (OpenRC) — без AUR-хелперов (yay/paru не нужны).
#
# Использование:
#   sudo ./install-penguins-eggs.sh [-y] [--usr-bin] [флаги eggs-setup...]
#
# Все аргументы скрипта передаются eggs-setup как есть, например:
#   sudo ./install-penguins-eggs.sh -y           # без вопросов установить ISO-зависимости
#   sudo ./install-penguins-eggs.sh --usr-bin    # ставит бинарники в /usr/bin
#
# Переменные окружения (необязательные):
#   BUILD_DIR  — каталог сборки            (по умолчанию /opt/penguins-eggs)
#   EGGS_REF   — тег/ветка для checkout    (например EGGS_REF=v26.12.20)
#
# Результат: eggs, chef, wizard в /usr/local/bin (или /usr/bin при --usr-bin).
# ============================================================================

set -Eeuo pipefail
umask 077

readonly REPO_URL="https://github.com/pieroproietti/penguins-eggs.git"
readonly BUILD_DIR="${BUILD_DIR:-/opt/penguins-eggs}"
readonly GO_MIN_MAJOR=1
readonly GO_MIN_MINOR=24
readonly MIN_FREE_KB=2097152   # ~2 ГБ под исходники, кэш go и сборку

# Пакеты: сборка + типичные зависимости для построения Live-ISO на Arch-семействе.
# ВНИМАНИЕ (Artix): arch-install-scripts есть в репозиториях Arch/Manjaro, но НЕТ
# в репозиториях Artix (у Artix свои basestrap/fstabgen/artix-chroot). Пакет оставлен
# в списке — на Arch он установится, на Artix будет пропущен (см. фильтр ниже).
# Недостающие ISO-зависимости eggs-setup доберёт сам через 'eggs prerequisites'.
readonly -a BUILD_PKGS=(git go base-devel)
readonly -a ISO_PKGS=(squashfs-tools xorriso dosfstools grub efibootmgr arch-install-scripts rsync)

log()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m  %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m  %s\n' "$*" >&2; exit 1; }

trap 'die "Сбой на строке $LINENO. Установка не завершена — смотрите вывод выше."' ERR

# ----------------------------------------------------------------------------
# 1. Права и идентификация пользователя
# ----------------------------------------------------------------------------
if [[ ${EUID} -ne 0 ]]; then
    if command -v sudo >/dev/null 2>&1; then
        log "Требуются права root — перезапускаюсь через sudo"
        exec sudo -- "$0" "$@"
    fi
    die "Запустите скрипт с sudo или от root."
fi

REAL_USER="${SUDO_USER:-root}"
REAL_USER_HOME="$(getent passwd "${REAL_USER}" | cut -d: -f6)"
[[ -n "${REAL_USER_HOME}" ]] || REAL_USER_HOME="/root"

# Выполнить команду от имени обычного пользователя, если мы под sudo.
run_as_user() {
    if [[ ${EUID} -eq 0 && "${REAL_USER}" != "root" ]]; then
        sudo -u "${REAL_USER}" env HOME="${REAL_USER_HOME}" "$@"
    else
        "$@"
    fi
}

# ----------------------------------------------------------------------------
# 2. Проверка окружения: Artix, OpenRC, pacman
# ----------------------------------------------------------------------------
# shellcheck source=/dev/null
source /etc/os-release
case "${ID:-}" in
    artix) : ;;
    *)
        case "${ID_LIKE:-}" in
            *arch*) warn "${PRETTY_NAME:-?} — не Artix, но семейство Arch: продолжаю." ;;
            *) die "Скрипт рассчитан на Artix/Arch-семейство. Обнаружено: ${PRETTY_NAME:-неизвестно}." ;;
        esac
        ;;
esac

command -v pacman >/dev/null 2>&1 || die "pacman не найден."
if ! command -v rc-service >/dev/null 2>&1 && [[ ! -d /run/openrc ]]; then
    warn "OpenRC не обнаружен — продолжаю, но убедитесь, что это действительно Artix/OpenRC."
fi

# ----------------------------------------------------------------------------
# 3. Место на диске и зависимости
# ----------------------------------------------------------------------------
AVAIL_KB="$(df -Pk -- "$(dirname -- "${BUILD_DIR}")" | awk 'NR==2 {print $4}')"
if [[ "${AVAIL_KB:-0}" -lt "${MIN_FREE_KB}" ]]; then
    warn "Свободно меньше 2 ГБ рядом с ${BUILD_DIR} — сборка может упасть."
fi

# Фильтруем список по фактическому наличию в репозиториях: на Artix отсутствующие
# пакеты (например arch-install-scripts) пропускаем, а не роняем весь скрипт.
installable=()
for pkg in "${BUILD_PKGS[@]}" "${ISO_PKGS[@]}"; do
    if pacman -Si -- "${pkg}" >/dev/null 2>&1; then
        installable+=("${pkg}")
    else
        warn "${pkg} не найден в репозиториях — пропускаю."
        warn "Недостающие зависимости установит eggs-setup: sudo eggs prerequisites"
    fi
done
[[ ${#installable[@]} -gt 0 ]] || die "Ни один пакет не найден в репозиториях — проверьте /etc/pacman.conf."

log "Обновление баз pacman и установка: ${installable[*]}"
# ВНИМАНИЕ: -Sy без -u — частичное обновление баз. Перед этой строкой желательно
# сделать полный pacman -Syu. Здесь -Sy нужен, чтобы не обновлять всю систему.
pacman -Sy --needed --noconfirm "${installable[@]}"

# ----------------------------------------------------------------------------
# 4. Проверка версии Go (нужно >= 1.24)
# ----------------------------------------------------------------------------
GO_VER="$(go version 2>/dev/null | sed -n 's/^go version go\([0-9]\+\)\.\([0-9]\+\).*/\1 \2/p')" \
    || die "Не удалось определить версию Go."
# Разбор "1 27" без зависимости от IFS: подстроки до и после пробела.
GO_MAJOR="${GO_VER%% *}"
GO_MINOR="${GO_VER##* }"
if [[ "${GO_MAJOR:-0}" -lt "${GO_MIN_MAJOR}" ]] || \
   [[ "${GO_MAJOR:-0}" -eq "${GO_MIN_MAJOR}" && "${GO_MINOR:-0}" -lt "${GO_MIN_MINOR}" ]]; then
    die "Требуется Go >= ${GO_MIN_MAJOR}.${GO_MIN_MINOR}, найдено: ${GO_MAJOR:-?}.${GO_MINOR:-?}. Обновите пакет go."
fi
log "Go: $(go version)"

# ----------------------------------------------------------------------------
# 5. Исходники
# ----------------------------------------------------------------------------
# Сборка ведётся от обычного пользователя, поэтому права выставляем заранее.
if [[ ${EUID} -eq 0 && "${REAL_USER}" != "root" && -d "${BUILD_DIR}" ]]; then
    chown -R -- "${REAL_USER}:" "${BUILD_DIR}"
fi

if [[ -d "${BUILD_DIR}/.git" ]]; then
    log "Каталог сборки уже существует — обновляю репозиторий"
    run_as_user git -C "${BUILD_DIR}" pull --ff-only
else
    if [[ -e "${BUILD_DIR}" ]]; then
        die "Путь ${BUILD_DIR} занят и не является git-репозиторием. Задайте BUILD_DIR=... или удалите его."
    fi
    if [[ ${EUID} -eq 0 && "${REAL_USER}" != "root" ]]; then
        # Каталог под клон создаём заранее и отдаём обычному пользователю:
        # иначе git clone от его имени не сможет писать в /opt.
        install -d -m 0755 -o "${REAL_USER}" -g "$(id -gn "${REAL_USER}")" "${BUILD_DIR}"
        log "Клонирование ${REPO_URL} в ${BUILD_DIR} (от имени ${REAL_USER})"
    else
        mkdir -p -- "${BUILD_DIR}"
        log "Клонирование ${REPO_URL} в ${BUILD_DIR}"
    fi
    run_as_user git clone "${REPO_URL}" "${BUILD_DIR}"
fi

# Опциональный checkout по тегу/ветке: защита от инъекции опций git.
if [[ -n "${EGGS_REF:-}" ]]; then
    if [[ ! "${EGGS_REF}" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]]; then
        die "EGGS_REF допускает только буквы, цифры, '.', '_', '-', '/'. Получено: ${EGGS_REF}"
    fi
    log "Checkout ref: ${EGGS_REF}"
    run_as_user git -C "${BUILD_DIR}" checkout -- "${EGGS_REF}"
fi

# ----------------------------------------------------------------------------
# 6. Сборка (от обычного пользователя)
# ----------------------------------------------------------------------------
log "Сборка make setup в ${BUILD_DIR}"
run_as_user sh -c 'cd "$1" && make setup' sh "${BUILD_DIR}"

SETUP_BIN="${BUILD_DIR}/eggs-setup"
[[ -x "${SETUP_BIN}" ]] || die "После make setup не найден ${SETUP_BIN}."

# ----------------------------------------------------------------------------
# 7. Установка бинарников (от root)
# ----------------------------------------------------------------------------
log "Установка: ./eggs-setup $*"
"${SETUP_BIN}" "$@"

# ----------------------------------------------------------------------------
# 8. Проверка результата
# ----------------------------------------------------------------------------
if command -v eggs >/dev/null 2>&1; then
    log "Готово. eggs: $(command -v eggs)"
    command -v chef >/dev/null 2>&1 || warn "chef не найден в PATH."
    command -v wizard >/dev/null 2>&1 || warn "wizard не найден в PATH."
    warn "Дальше: sudo eggs prerequisites — проверит и предложит недостающие ISO-зависимости."
    warn "Затем:  sudo eggs produce — сборка Live-ISO вашей системы."
else
    die "eggs не появился в PATH. Проверьте вывод eggs-setup."
fi
