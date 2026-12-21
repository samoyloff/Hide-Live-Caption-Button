#!/system/bin/sh
# Снимки в начале и конце интервала. Настройки телефона и модуля не меняются.
# Из модуля в Termux — su -c 'sh /data/adb/modules/hide_caption_shortcut/extras/CaptionBattery.sh'
# Для отмены начатого замера добавьте cancel после имени файла внутри кавычек.
set -uf
umask 077
export PATH=/system/bin:/system/xbin
fail() { echo "$1" >&2; exit 1; }
[ "$(id -u)" = 0 ] || fail 'Запусти скрипт через su -c из Termux.'
D=/data/adb/caption-battery
M=/data/adb/modules/hide_caption_shortcut
mkdir -p "$D" || fail 'Нет доступа к /data/adb.'
cd "$D" || exit 1
case "${1:-}" in
  cancel) rm -f pending; echo 'Незавершённый замер отменён.'; exit 0 ;;
  history) if [ -f history.txt ]; then cat history.txt; else echo 'История пока пуста.'; fi; exit 0 ;;
  '') ;;
  *) fail 'Допустимые параметры: cancel, history или запуск без параметров.' ;;
esac
[ -f "$M/module.prop" ] && [ ! -e "$M/disable" ] && [ ! -e "$M/remove" ] &&
  [ ! -e "$M/update" ] || fail 'Нужен включённый модуль HideCaption после перезагрузки.'
ver=$(sed -n 's/^version=//p' "$M/module.prop")
read -r boot </proc/sys/kernel/random/boot_id || fail 'Не удалось определить сеанс загрузки.'
if [ -s pending ]; then
  read -r oldboot last start percent charge temp onbat awake screen oldproc oldticks oldfix <pending ||
    fail 'Файл старта повреждён. Запусти скрипт с параметром cancel.'
  if [ "$boot" != "$oldboot" ] || [ "$ver" != "$last" ]; then
    echo 'С момента старта менялась версия или была перезагрузка. Начинаю новый замер.'
    rm -f pending
  fi
fi
fix=-1
case "$ver" in
  v1.3.0|v3.0.0)
    pids=$(pidof local.captionwatch.volume)
    [ -n "$pids" ] || fail 'CaptionWatch остановлен. Нажми «Действие» в KernelSU Next.'
    snap=$(dumpsys -t 5 activity --user 0 service local.captionwatch.volume/.WatchService |
      awk '$1=="CW3" && $2=="READY" && $4~/^[0-9]+$/ {print $4;exit}')
    case "$snap" in ''|*[!0-9]*) fail 'Нет подтверждения READY. Проверь «Действие» в KernelSU Next.' ;; esac
    fix=$snap
    ;;
  v1.1.1|v1.2.0|v1.2.1|v2.1|v2.2|v2.2.1)
    [ -s "$M/observer.state" ] && [ -s "$M/listener.pid" ] || fail 'Наблюдатель ещё не запущен.'
    read -r state _ fix <"$M/observer.state"
    read -r watcher <"$M/listener.pid"
    case "$watcher" in ''|*[!0-9]*) fail 'Неизвестный PID наблюдателя.' ;; esac
    app=$(pidof local.captionwatch.volume)
    [ "$state" = READY ] && [ -n "$app" ] && [ -r /proc/"$watcher"/stat ] &&
      tr '\000' '\n' </proc/"$watcher"/cmdline | grep -qx inotifyd ||
        fail 'Нет работающего CaptionWatch. Проверь «Действие» в KernelSU Next.'
    parent=$(awk '{print $4}' /proc/"$watcher"/stat)
    pids="$app $watcher"
    if [ "$parent" != 1 ] && tr '\000' '\n' </proc/"$parent"/cmdline | grep -q 'boot-completed.sh$'; then
        pids="$pids $parent"
    fi
    ;;
  v1.0)
    pids=$(ps -A -w -o PID,ARGS | awk -v file="$M/service.sh" '$NF==file {print $1;exit}')
    [ -n "$pids" ] || fail 'Не найден работающий service.sh версии 1.0.'
    ;;
  *) fail "Эта версия не поддерживается. Сейчас $ver." ;;
esac
hz=$(getconf CLK_TCK) || hz=100
ticks=0; proc=''
for pid in $pids; do
    case "$pid" in ''|*[!0-9]*) fail 'Ошибка чтения PID.' ;; esac
    # shellcheck disable=SC2046  # Two numeric fields, globbing is disabled.
    set -- $(awk '{print ($14+$15+$16+$17),$22}' /proc/"$pid"/stat)
    [ "$#" -eq 2 ] || fail 'Процесс остановился. Проверь модуль.'
    ticks=$((ticks+$1)); proc="$proc.$pid.$2"
done
bat=$(dumpsys battery)
if echo "$bat" | grep -qiE 'powered: *true|UPDATES STOPPED'; then
    fail 'Отключи зарядку. Если телефон заряжался во время теста, отмени замер параметром cancel.'
fi
# shellcheck disable=SC2046  # The AWK programs below return a fixed count of numbers.
set -- $(echo "$bat" | awk '
BEGIN {q=-1;t=-9999;lv=-1;scale=100;s=-1}
$1=="Charge" && $2=="counter:" {q=$3}
$1=="level:" {lv=$2}
$1=="scale:" {scale=$2}
$1=="temperature:" {t=$2}
$1=="status:" {s=$2}
END {if(lv>=0 && scale>0 && lv<=scale)printf "%.3f %.0f %d %d\n",100*lv/scale,q,t,s}')
[ "$#" -eq 4 ] || fail 'Android не вернул уровень заряда.'
level=$1; counter=$2; temperature=$3
[ "$4" = 3 ] || [ "$4" = 4 ] || fail 'Не удалось подтвердить работу от батареи.'
read -r uptime _ </proc/uptime
echo 'Считываю статистику Android…'
# Только агрегаты с последней зарядки, без сброса статистики.
# shellcheck disable=SC2046  # Three numeric fields, globbing is disabled.
set -- $(dumpsys -t 25 batterystats -c --charged 2>/dev/null | awk -F, '
BEGIN {b=-1;a=-1;s=-1}
$2==0 && $3=="l" && $4=="bt" {b=$6;a=$7}
$2==0 && $3=="l" && $4=="m" {s=$5}
END {printf "%.0f %.0f %.0f\n",b,a,s}')
[ "$#" -eq 3 ] || set -- -1 -1 -1
if [ ! -s pending ]; then
  echo "$boot $ver $uptime $level $counter $temperature $1 $2 $3 $proc $ticks $fix" >pending || exit 1
  echo "Старт $ver • $(date '+%d.%m %H:%M') • ${level%.*}%"
  echo 'Терминал можно закрыть. Повтори команду утром до подключения зарядки.'
  echo 'Не меняй версию, не перезагружай и не заряжай телефон во время замера.'
  exit 0
fi
# Reject clear counter resets, a charger interval, or a battery increase.
out=$(awk -v v="$ver" -v start="$start" -v stop="$uptime" -v l="$percent" -v r="$level" \
 -v q="$charge" -v q2="$counter" -v t="$temp" -v t2="$temperature" \
 -v b="$onbat" -v b2="$1" -v awake="$awake" -v a2="$2" -v sc="$screen" -v s2="$3" \
 -v past="$oldproc" -v now="$proc" -v hz="$hz" -v ticks="$ticks" -v last="$oldticks" \
 -v f="$oldfix" -v f2="$fix" 'BEGIN{
    dt=stop-start; hours=dt/3600
    if(dt<60){print "Прошла меньше минуты. Замер продолжается."; exit 2}
    printf "%s • %.2f ч • %.0f%% → %.0f%%\n",v,hours,l,r
    db=(b2-b)/1000
    if(r>l || (q>0 && q2>q) || (b>=0 && b2>=0 && (db<0 || (dt-db)>60 || (db-dt)>60))){
       print "Похоже на зарядку, сброс статистики или скачок счётчика. Результат непригоден для сравнения.";exit
    }
    if(dt<14400)print "Короткий тест. Для сравнения лучше 6–8 часов."
    if(q>0 && q2>0 && q>q2){
       printf "Весь телефон: %.1f мА·ч, в среднем %.2f мА·ч/ч.\n",(q-q2)/1000,(q-q2)/1000/hours
    }else print "Счётчик заряда недоступен или не изменился. Точных мА·ч нет."
    if(l>r) printf "Потеря заряда: %.2f п. п./ч.\n",(l-r)/hours
    if(sc>=0 && s2>=sc)printf "Экран включён %.1f мин.\n",(s2-sc)/60000
    if(b>=0 && db>0 && awake>=0 && a2>=awake && (a2-awake)<=db*1000)
       printf "Время бодрствования системы: %.1f%%.\n",(a2-awake)/10/db
    if(b<0 || b2<0) print "Время на батарее между снимками не подтверждено статистикой Android."
    if(t!=-9999 && t2!=-9999)printf "Батарея: %.1f → %.1f °C.\n",t/10,t2/10
    if(past==now && ticks>=last && hz>0){
      printf "CPU процессов модуля: %.2f с за интервал, %.2f с/ч.\n",(ticks-last)/hz,(ticks-last)/hz/hours
      if(f>=0 && f2>=f) printf "Исправлений: %d.\n",f2-f
    }else print "Процесс перезапускался. Время CPU не сравнивай."
    print "Это расход всего телефона. Условия двух ночей могут различаться."
}') || { echo "$out"; exit 1; }
echo "$out"
{ date '+%Y-%m-%d %H:%M'; echo "$out"; echo; } >>history.txt || exit 1
rm -f pending
