#!/system/bin/sh
case "$0" in */*) cd "${0%/*}" || exit 1 ;; esac
echo 'Hide Live Caption Button 1.2.1'
. ./launch.sh || exit 1
if ! enabled; then
    echo 'Модуль выключен или ожидает применения изменений. Проверьте его состояние и перезагрузите телефон.'
    exit 0
fi
if ! healthy; then
    case "$state" in
        READY) echo 'Один из процессов не найден. Повторяю запуск…' ;;
        OFF) echo 'Запускаю наблюдатель…' ;;
        *) echo "Предыдущее состояние — $state. Проверяю запуск…" ;;
    esac
fi
attempt manual
rc=$?
case "$rc" in
    2) echo 'Уже идёт запуск. Повторите «Действие» через 15 секунд.'; exit 0 ;;
    3|4) exit "$rc" ;;
esac
if healthy; then
    echo 'READY • Наблюдатель запущен.'
    echo "Событий после загрузки — $events. Исправлений — $fixes."
    case "$(key_value)" in
        0) echo 'Показ кнопки выключен (0).' ;;
        1) echo 'Показ кнопки включён (1). Проверьте ещё раз через 15 секунд.' ;;
        null) echo 'Значение ещё не задано. Включите показ кнопки в настройках для теста.' ;;
        *) echo 'Не удалось прочитать значение настройки.' ;;
    esac
    exit 0
fi
echo "Нет подтверждения работы • $state"
case "$state" in
    PACKAGE_SERVICE) echo 'Дождитесь загрузки телефона, разблокируйте его и повторите «Действие».' ;;
    PACKAGE_DENIED) echo 'Сохраните текст ошибки ниже. Отключать SELinux не нужно.' ;;
    NO_PACKAGE) echo 'Проверьте наличие CaptionWatch в приложениях основного профиля.' ;;
    APK_DIFF) echo 'Проверка APK не пройдена. Запуск отменён.' ;;
    APK_PATH|APK_READ|NO_DATA) echo 'Разблокируйте основной профиль и повторите «Действие».' ;;
    LISTENER_ERROR|NO_READY)
        if [ -s listener.log ]; then tail -n 3 listener.log | cut -c 1-160; fi ;;
    SERVICE_ERROR|PROCESS_LOST) echo 'Проверьте, разрешена ли фоновая работа CaptionWatch.' ;;
    STOPPED) echo 'Служба остановлена.' ;;
    REGISTER_ERROR) echo 'Приложение сообщило об ошибке регистрации ContentObserver.' ;;
    READ_ERROR) echo 'Не удалось прочитать настройку кнопки.' ;;
    WRITE_ERROR) echo 'Не удалось записать или подтвердить значение 0.' ;;
esac
if [ -s observer.log ]; then tail -n 6 observer.log; fi
exit 1
