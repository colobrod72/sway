# ~/.profile

# Запуск Sway только при входе в tty1
if [ "$(tty)" = "/dev/tty1" ]; then
    # Базовые переменные окружения для корректной работы Wayland
    export XDG_SESSION_TYPE=wayland
    export XDG_CURRENT_DESKTOP=sway

    # Если вы используете seatd (рекомендуется для Devuan без elogind),
    # раскомментируйте строку ниже. Она сообщает wlroots, что нужно
    # использовать seatd для управления устройствами ввода-вывода.
    # export LIBSEAT_BACKEND=seatd

    # Запуск Sway в сессии D-Bus с флагом --unsupported-gpu
    exec dbus-run-session sway --unsupported-gpu
fi