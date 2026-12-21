#!/system/bin/sh
# Sourced by boot-completed.sh and action.sh in the trusted module directory.
. ./runtime.sh || exit 1

listener_alive() {
    [ -s listener.pid ] && read -r listener <listener.pid || return 1
    case "$listener" in ''|*[!0-9]*) return 1 ;; esac
    [ -r "/proc/$listener/cmdline" ] || return 1
    # Toybox replaces the colon in DIR:w with NUL.
    tr '\000' '\n' <"/proc/$listener/cmdline" 2>/dev/null |
        awk -v handler="$PWD/on-event.sh" -v d="$cw_dir" '
            $0=="inotifyd" {a=1}
            $0==handler {b=1}
            $0==d || $0==d":w" {c=1}
            END{exit !(a&&b&&c)}'
}

healthy() {
    read_state
    [ "$state" = READY ] && listener_alive &&
        /system/bin/pidof "$cw_pkg" >/dev/null 2>&1
}

note() { printf '%s\n' "$*" >>observer.log; }

fail_state() {
    reason=$1
    shift
    note "$*"
    read_state
    write_state "$reason"
    return 1
}

# Android can return several split APKs. Prefer base.apk, ignore warnings,
# and remove only the exact package suffix in list packages -f output.
parse_path() {
    printf '%s\n' "$1" | tr -d '\r' | awk '
        {sub(/^[ \t]+/, ""); sub(/[ \t]+$/, "")}
        /^package:\// {
            sub(/^package:/,"")
            sub(/=local[.]captionwatch[.]volume$/, "")
            if ($0 ~ /\/base[.]apk$/) {print; exit}
        }'
}

check_package() {
    info=$(android_cmd package path --user 0 "$cw_pkg")
    base=$(parse_path "$info")
    method='cmd package path'
    if [ ! -f "$base" ]; then
        more=$(/system/bin/pm path --user 0 "$cw_pkg" </dev/null 2>&1)
        candidate=$(parse_path "$more")
        if [ -n "$candidate" ]; then base=$candidate; method='pm path'; fi
    fi
    if [ ! -f "$base" ]; then
        more=$(android_cmd package list packages -f --user 0 "$cw_pkg")
        candidate=$(printf '%s\n' "$more" | tr -d '\r' |
            grep '=local[.]captionwatch[.]volume[[:space:]]*$')
        candidate=$(parse_path "$candidate")
        if [ -n "$candidate" ]; then base=$candidate; method='list packages'; fi
    fi
    if [ -z "$base" ]; then
        if [ -n "$info" ]; then
            printf '%s\n' "$info" | head -n 2 | cut -c 1-160 >>observer.log
        fi
        case "$info $more" in
            *'Broken pipe'*|*'Failure calling service'*|*'find service'*|*'DeadObjectException'*)
                fail_state PACKAGE_SERVICE 'Служба пакетов Android не отвечает.' ;;
            *'Permission denied'*|*'Permission Denial'*|*'SecurityException'*)
                fail_state PACKAGE_DENIED 'Android отклонил запрос к службе пакетов.' ;;
            *)
                fail_state NO_PACKAGE 'Android не вернул путь к CaptionWatch для профиля 0.' ;;
        esac
        return 1
    fi
    [ -f "$base" ] || {
        fail_state APK_PATH 'Android указал путь к base.apk, но файл недоступен.'
        return 1
    }
    # The reference digest is pinned. The installer's copy is not needed at boot.
    digest=$(sha256sum "$base" 2>/dev/null) || {
        fail_state APK_READ 'Не удалось прочитать APK или вычислить SHA-256.'
        return 1
    }
    digest=${digest%% *}
    [ "$digest" = "$cw_want" ] || {
        short=$(printf '%s' "$digest" | cut -c1-12)
        fail_state APK_DIFF "Установленный APK отличается. SHA-256 начинается с $short, ожидалось fb6e9b209327."
        return 1
    }
    note "APK проверен ($method)."
}

start_app() {
    enabled || return 1
    reply=$(android_cmd activity start-foreground-service --user 0 -n "$cw_pkg/.WatchService")
    rc=$?
    printf '%s\n' "$reply" | head -n 4 | cut -c 1-220 >>observer.log
    case "$reply" in
        *'Error:'*|*'Exception'*|*'Permission Denial'*|*'not allowed'*) rc=1 ;;
    esac
    [ "$rc" = 0 ] || {
        fail_state SERVICE_ERROR 'Android отклонил запуск службы CaptionWatch.'
        return 1
    }
}

arm_listener() {
    listener_alive && return 0
    [ -x ./on-event.sh ] || {
        fail_state NO_HANDLER 'Нет права на запуск обработчика событий.'
        return 1
    }
    # Close all manager streams and the launch lock in the long-lived process.
    # No parent shell needs to stay resident or hold the Action screen open.
    (
        exec 9>&-
        trap '' HUP
        exec setsid /system/bin/toybox inotifyd "$PWD/on-event.sh" "$cw_dir:w"
    ) </dev/null >/dev/null 2>listener.log &
    listener=$!
    echo "$listener" >listener.pid
    sleep 1
    listener_alive || {
        fail_state LISTENER_ERROR 'Не удалось запустить или подтвердить inotifyd.'
        return 1
    }
}

# One attempt. KernelSU Next runs these scripts using BusyBox ash.
# The separate lock is automatically released on any exit or crash.
attempt() (
    enabled || exit 3
    if ! command -v flock >/dev/null 2>&1; then
        echo 'Нет flock. Запустите «Действие» из KernelSU Next.'
        exit 4
    fi
    # Android mksh closes shell-private fd 9 on exec. Use the same open
    # file description on stdin for flock in both mksh and BusyBox ash.
    exec 9<>start.lock
    flock -n 0 <&9 || exit 2
    boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    previous=''
    [ ! -s boot.id ] || read -r previous <boot.id
    if [ -n "$boot_id" ] && [ "$boot_id" != "$previous" ]; then
        echo "$boot_id" >boot.id
        events=0 fixes=0
        write_state OFF
        rm -f listener.pid listener.log
    fi
    if healthy; then
        # A manual check can also repair a missed event.
        [ "$1" = manual ] && [ "$(key_value)" = 1 ] || exit 0
    fi
    : >observer.log
    write_state CHECK_APK
    check_package || exit 1

    # Android owns the DE data directory. If missing, allow Android to create
    # it first, then arm inotify and ask again for a *fresh* ready signal.
    if [ ! -d "$cw_dir" ]; then
        write_state WAIT_DATA
        note 'Ожидание папки приложения после запуска службы.'
        start_app || exit 1
        for _ in 1 2 3 4; do
            [ ! -d "$cw_dir" ] || break
            sleep 1
        done
        [ -d "$cw_dir" ] || {
            fail_state NO_DATA 'Недоступна папка /data/user_de/0/local.captionwatch.volume.'
            exit 1
        }
    fi

    enabled || exit 3
    write_state LISTEN
    arm_listener || exit 1
    read_state
    write_state WAIT_READY
    start_app || exit 1
    for _ in 1 2 3 4 5 6 7 8; do
        read_state
        case "$state" in
            READY) healthy && exit 0 ;;
            REGISTER_ERROR|STOPPED|READ_ERROR|WRITE_ERROR) exit 1 ;;
        esac
        sleep 1
    done
    healthy && exit 0
    case "$state" in
        WAIT_READY) fail_state NO_READY 'Служба не передала подтверждение регистрации за 8 секунд.' ;;
        READY) fail_state PROCESS_LOST 'После регистрации не удалось подтвердить оба процесса.' ;;
    esac
    exit 1
)
