# ~/.config/sway/config

# ... (здесь могут быть ваши настройки клавиш, вывода и т.д.)

### Автозапуск служб (Autostart)

# 1. Обновление переменных окружения в D-Bus (важно для порталов)
#    Это позволяет xdg-desktop-portal и другим службам «увидеть» переменные Wayland.
exec dbus-update-activation-environment DISPLAY I3SOCK SWAYSOCK WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=sway

# 2. Запуск PipeWire и WirePlumber (необходимы для захвата экрана)
exec pipewire
exec pipewire-pulse
exec wireplumber

# 3. Явный запуск бэкенда портала для wlroots (Sway)
#    В некоторых конфигурациях Devuan без systemd автоматическая активация D-Bus
#    может не срабатывать, поэтому этот демон стоит запустить напрямую.
exec /usr/libexec/xdg-desktop-portal-wlr

# 4. (Опционально) Запуск самого демона порталов, если он не стартует автоматически
# exec /usr/libexec/xdg-desktop-portal

# ... (остальная часть конфигурации Sway: назначение клавиш, правила окон и т.д.)