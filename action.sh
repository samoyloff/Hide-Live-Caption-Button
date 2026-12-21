#!/system/bin/sh
case "$0" in */*) cd "${0%/*}" || exit 1 ;; esac
. ./runtime.sh || exit 1
echo 'Hide Live Caption Button 1.3.0'
if ! cw_enabled; then
    echo 'Модуль выключен или обновляется. После изменения состояния перезагрузите телефон.'
    exit 0
fi
if ! cw_verified; then
    case "$cw_error" in
        PACKAGE_SERVICE) echo 'Служба пакетов Android ещё не готова. Повторите после разблокировки.' ;;
        PACKAGE_DENIED) echo 'Android отклонил запрос к службе пакетов.' ;;
        APK_DIFF) echo 'APK отличается от проверенной версии или недоступен. Запуск отменён.' ;;
        *) echo 'CaptionWatch не найден в основном профиле. Установите ZIP повторно.' ;;
    esac
    echo "$cw_error"
    exit 1
fi

report() {
    echo "С момента запуска службы событий — $cw_events, исправлений — $cw_fixes, ошибок — $cw_errors."
    case "$cw_state" in
        READY) ;;
        COOLDOWN) echo 'COOLDOWN • Система часто возвращает кнопку. Повторная проверка отложена максимум на 30 секунд.'; return 0 ;;
        NO_PERMISSION) echo 'NO_PERMISSION • У CaptionWatch нет WRITE_SECURE_SETTINGS.'; return 1 ;;
        *) echo "$cw_state • Службе не удалось проверить или изменить настройку."; return 1 ;;
    esac
    case "$1" in
        0) echo 'READY • Наблюдатель работает. Показ кнопки выключен (0).' ;;
        null) echo 'READY • Наблюдатель работает. Параметр пока не задан (null).' ;;
        1) echo 'STILL_ON • Значение 1. Повторите через 30 секунд. Если не помогло, вернитесь к 1.2.1.'; return 1 ;;
        *) echo 'READ_ERROR • Не удалось проверить настройку через Android.'; return 1 ;;
    esac
}

if cw_status; then
    value=$(cw_key_value)
    if { [ "$cw_state" = READY ] && [ "$value" != 1 ]; } || [ "$cw_state" = COOLDOWN ]; then
        report "$value"
        exit $?
    fi
fi
echo 'Проверяю запуск службы…'
if ! cw_start; then
    echo "$cw_error • Android отклонил запуск CaptionWatch."
    printf '%s\n' "$cw_reply" | head -n 2 | cut -c 1-190
    exit 1
fi
for delay in 1 2 3 6 9; do
    sleep "$delay"
    if cw_status && [ "$cw_state" != STARTING ]; then
        report "$(cw_key_value)"
        exit $?
    fi
    # Only for a slow manual launch. A revoked development permission can
    # disappear from the grant list while still listed as requested.
    if [ "$delay" = 3 ] && /system/bin/dumpsys -t 5 package "$cw_pkg" </dev/null 2>&1 |
        awk '/android[.]permission[.]WRITE_SECURE_SETTINGS/ {
             requested=1
             if (/granted=true/) granted=1
             if (/granted=false/) denied=1
        }
        /android[.]permission[.]FOREGROUND_SERVICE: granted=true/ {known=1}
        END {exit !(denied || (known && requested && !granted))}'; then
        echo 'NO_PERMISSION • Android не выдал разрешение или оно было отозвано.'
        exit 1
    fi
done
echo 'NO_READY • Служба ещё не ответила. Повторите через 30 секунд. Проверьте разрешение на работу в фоне.'
exit 1
