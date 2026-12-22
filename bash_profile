#
# ~/.bash_profile
#

[[ -f ~/.bashrc ]] && . ~/.bashrc

if [ "$(tty)" = "/dev/tty1" ]; then
       fastfetch
       export XDG_SESSION_TYPE=wayland
       export XDG_CURRENT_DESKTOP=sway
       read -p "Start_Sway_Kolombur? [y]es or [n]o: " -n 1 -r
       echo
       if [[ $REPLY =~ ^[Yy]$ ]]; then
       sway --unsupported-gpu
    fi
fi

if [ "$(tty)" = "/dev/tty2" ]; then
    export XDG_SESSION_TYPE=wayland
    export XDG_CURRENT_DESKTOP=sway
    fastfetch

    read -p "Start_Crypt? [y]es or [n]o: " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        # открыть, если ещё не открыт
        [ -e /dev/mapper/crypt ] || sudo cryptsetup open /dev/sda7 crypt

        if [ -e /dev/mapper/crypt ]; then
            sudo mkdir -p /mnt/crypt
            mountpoint -q /mnt/crypt || sudo mount /dev/mapper/crypt /mnt/crypt
            echo "Смонтировано в /mnt/crypt"

            sway --unsupported-gpu

            # выход из sway — зачищаем
            sudo umount /mnt/crypt && \
            sudo cryptsetup close crypt && \
            echo "Контейнер закрыт"
        else
            echo "Не удалось открыть контейнер"
        fi
    fi
fi


