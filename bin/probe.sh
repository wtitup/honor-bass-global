#!/system/bin/sh
# ============================================================
#  探针：一次性收集判断「尊享低音」落点所需的全部信息
#  用法： su -c sh /data/adb/honor_bass/bin/probe.sh
#  输出： /sdcard/Download/honor_bass/probe-<时间>.txt
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

STAMP=$(date '+%Y%m%d-%H%M%S')
OUTDIR=/sdcard/Download/honor_bass
mkdir -p "$OUTDIR" 2>/dev/null
if [ -d /sdcard ]; then
    OUT=$OUTDIR/probe-$STAMP.txt
else
    mkdir -p /data/local/tmp 2>/dev/null
    OUT=/data/local/tmp/probe-$STAMP.txt
fi

report() {
    sec() {
        echo
        echo "===== $* ====="
    }

    sec "基本信息"
    echo "机型      : $(getprop ro.product.model)"
    echo "品牌      : $(getprop ro.product.brand) / $(getprop ro.product.manufacturer)"
    echo "代号      : $(getprop ro.product.device) / $(getprop ro.product.name)"
    echo "系统版本  : $(getprop ro.build.display.id)"
    echo "Android   : $(getprop ro.build.version.release) (SDK $(getprop ro.build.version.sdk))"
    echo "EMUI/Magic: $(getprop ro.build.version.emui) $(getprop ro.build.version.magic)"
    echo "安全补丁  : $(getprop ro.build.version.security_patch)"
    echo "内核      : $(uname -a 2>/dev/null)"
    echo "Root      : $(hb_root_type)"
    echo "时间      : $(date)"

    sec "音频 / 音效相关属性"
    getprop 2>/dev/null | grep -iE 'honor|hihonor|audio|histen|hna|dts|bass|effect|sound|speaker|magic'

    sec "音效相关应用"
    pm list packages -f 2>/dev/null | grep -iE 'hnaudio|hn_audio|histen|dts|audio|sound|effect|honor' | sed 's/^package://'

    sec "dumpsys audio（前 150 行）"
    dumpsys audio 2>/dev/null | head -n 150

    sec "dumpsys media.audio_policy（前 80 行）"
    dumpsys media.audio_policy 2>/dev/null | head -n 80

    sec "dumpsys media.audio_flinger（前 120 行）"
    dumpsys media.audio_flinger 2>/dev/null | head -n 120

    sec "Settings 里与音效有关的键"
    for ns in global system secure; do
        echo "--- $ns ---"
        settings list "$ns" 2>/dev/null | grep -iE 'audio|sound|effect|honor|bass|hna|dts|speaker|applist|app_list|white'
    done

    sec "音效配置文件"
    for f in /vendor/etc/audio_effects.xml \
             /vendor/etc/audio_effects.conf \
             /vendor/etc/audio_policy_configuration.xml \
             /odm/etc/audio_effects.xml \
             /system/etc/audio_effects.xml \
             /product/etc/audio_effects.xml; do
        if [ -f "$f" ]; then
            echo "--- $f ---"
            head -n 60 "$f"
        fi
    done

    sec "soundfx 音效库"
    ls -l /vendor/lib64/soundfx 2>/dev/null
    ls -l /vendor/lib/soundfx 2>/dev/null

    sec "疑似音效资源（hna / histen / honor sound）"
    for d in /vendor /system /product /odm /my_product /my_heytap /my_stock; do
        [ -d "$d" ] || continue
        find "$d" -maxdepth 6 \( -iname '*hna*' -o -iname '*histen*' -o -iname '*honor*sound*' \) 2>/dev/null | head -n 40
    done

    sec "音效引擎数据目录"
    ls -l /data/data 2>/dev/null | grep -iE 'hn|dts|audio|sound|effect'
    echo
    ls -l /data/user_de/0 2>/dev/null | grep -iE 'hn|dts|audio|sound|effect'

    sec "配置里提到 bass / MagicBass 的文件（白名单可能就在这里）"
    for d in /system/etc /system_ext/etc /product/etc /vendor/etc /odm/etc /my_product/etc /my_heytap/etc; do
        [ -d "$d" ] || continue
        grep -rli 'magicbass\|honor.*bass\|bass_effect\|bass_app' "$d" 2>/dev/null | head -n 15
    done

    sec "尊享低音白名单 XML（核心）"
    echo "目标: $HNB_XML_TARGET"
    if [ -f "$HNB_XML_TARGET" ]; then
        ls -lZ "$HNB_XML_TARGET"
        echo "whiteapp 条目: $(grep -c '<whiteapp' "$HNB_XML_TARGET" 2>/dev/null)"
        echo "open_base_sound=1: $(grep -c 'open_base_sound="1"' "$HNB_XML_TARGET" 2>/dev/null)"
        echo "open_base_sound=0: $(grep -c 'open_base_sound="0"' "$HNB_XML_TARGET" 2>/dev/null)"
        echo "-- 前 5 条 --"
        grep -A3 '<whiteapp' "$HNB_XML_TARGET" 2>/dev/null | head -n 15
    else
        echo "（不存在，本机可能不是这套实现）"
    fi
    echo
    echo "-- AudioFlinger 扩展库 --"
    ls -l /system/lib64/libaudioflinger.honor.so 2>/dev/null
    echo
    echo "-- 音效主控 App（SWS = Honor Sound）--"
    pm list packages -f 2>/dev/null | grep -iE 'imedia\.sws|SWSHeadphone' | sed 's/^package://'
    echo
    echo "-- 相关属性 --"
    getprop 2>/dev/null | grep -iE 'honorsound|soundeffect|dts' 

    sec "模块状态"
    hb_status_print
}

report > "$OUT" 2>&1

echo "探针完成：$OUT"
echo "文件大小：$(wc -c < "$OUT" 2>/dev/null) 字节"
echo
echo "把整个文件发出来，就能定位你机器上「尊享低音」的真实落点。"
echo "需要快速自查时，重点看这几节："
echo "  - Settings 里与音效有关的键   （白名单键通常在这里）"
echo "  - 音效相关应用                （找到 HnAudioEngine / DTS）"
echo "  - 疑似音效资源                （.hna 等音效包文件）"
exit 0
