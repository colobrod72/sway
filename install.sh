# Основные компоненты
sudo apt install sway swaybg swayidle swaylock xdg-desktop-portal-wlr

# Для демонстрации экрана (PipeWire и менеджер сессий)
sudo apt install pipewire pipewire-pulse wireplumber

# Менеджер сессий (выберите один вариант)
# Вариант А: seatd (рекомендуется для Devuan без elogind)
sudo apt install seatd libpam-ck-connector
sudo adduser $USER video   # Пользователь должен быть в группе video
# Вариант Б: elogind (если он используется в вашей системе)
# sudo apt install elogind libpam-elogind

# Пакет wayland-protocols (обычно уже является зависимостью, но для полноты)
sudo apt install wayland-protocols