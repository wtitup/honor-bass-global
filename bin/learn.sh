#!/system/bin/sh
# ============================================================
#  校准：找出「尊享低音」应用白名单到底存在哪
#
#  用法：
#    su -c sh .../bin/learn.sh start
#      -> 去 设置 > 声音和振动 > 音质和音效 > 尊享低音
#         把某个应用的开关切换一次
#    su -c sh .../bin/learn.sh stop
#      -> 对比，列出变化的设置键 / 属性 / 被改写的文件
#    su -c sh .../bin/learn.sh set <ns> <key> [分隔符]
#      -> 把键写进模块配置，然后重启或 apply.sh settings
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"
SELF=$0

hb_init
hb_load_config

LRN=$HNB_DIR/learn
A=$LRN/A
B=$LRN/B

usage() {
    echo "用法:"
    echo "  learn.sh start                   记录基线"
    echo "  learn.sh stop                    对比，找出被改动的键"
    echo "  learn.sh set <ns> <key> [分隔符]  写入模块配置"
    echo "  learn.sh guess                   只列出可疑的键"
    echo ""
    echo "ns 取 global / system / secure"
}

cmd=$1

case "$cmd" in
    start)
        rm -rf "$A"
        mkdir -p "$A"
        touch "$LRN/stamp"
        for ns in global system secure; do
            settings list "$ns" > "$A/$ns.txt" 2>/dev/null
        done
        getprop > "$A/props.txt" 2>/dev/null
        date '+%s' > "$LRN/start.time" 2>/dev/null
        echo "已记录基线：$A"
        echo
        echo "现在去： 设置 > 声音和振动（触感） > 音质和音效 > 尊享低音"
        echo "把某个应用（例如抖音、酷狗、QQ 音乐）后面的开关切换一次。"
        echo "如果页面有总开关，也可以切换一次。"
        echo "然后回到命令行执行："
        echo "  su -c sh $SELF stop"
        ;;

    stop)
        [ -d "$A" ] || { echo "请先执行 learn.sh start"; exit 1; }
        mkdir -p "$B"
        for ns in global system secure; do
            settings list "$ns" > "$B/$ns.txt" 2>/dev/null
        done
        getprop > "$B/props.txt" 2>/dev/null

        echo "========== Settings 变化 =========="
        ANY=0
        for ns in global system secure; do
            awk 'NR==FNR { a[$0] = 1; next } !($0 in a) { print }' \
                "$A/$ns.txt" "$B/$ns.txt" > "$LRN/diff.$ns.txt" 2>/dev/null
            if [ -s "$LRN/diff.$ns.txt" ]; then
                ANY=1
                echo "--- $ns ---"
                grep -iE 'audio|sound|effect|honor|bass|hna|dts|speaker|app|list|white' \
                    "$LRN/diff.$ns.txt" | sed 's/^/  * /'
                grep -ivE 'audio|sound|effect|honor|bass|hna|dts|speaker|app|list|white' \
                    "$LRN/diff.$ns.txt" | sed 's/^/    /'
            fi
        done
        [ "$ANY" = "0" ] && echo "  （没有任何设置项变化）"

        echo
        echo "========== 属性变化 =========="
        awk 'NR==FNR { a[$0] = 1; next } !($0 in a) { print }' \
            "$A/props.txt" "$B/props.txt" 2>/dev/null | head -n 40

        echo
        echo "========== 学习窗口内被写过的文件 =========="
        if [ -f "$LRN/stamp" ]; then
            find /data/data /data/user_de/0 /data/system /data/misc \
                 -newer "$LRN/stamp" -type f 2>/dev/null \
                | grep -vE '/(cache|code_cache|no_backup|files/log)/' \
                | grep -v "$HNB_DIR" \
                | head -n 60
        fi

        echo
        echo "========== 下一步 =========="
        echo "带 * 的行最可能是白名单键。确认后执行："
        echo "  su -c sh $SELF set global <键名> ,"
        echo "然后立即生效："
        echo "  su -c sh ${0%/*}/apply.sh settings"
        ;;

    set)
        ns=$2
        key=$3
        sep=$4
        if [ -z "$ns" ] || [ -z "$key" ]; then
            usage
            exit 1
        fi
        v=$(settings get "$ns" "$key" 2>/dev/null)
        if [ "$v" = "null" ]; then
            echo "警告：$ns/$key 现在没有值（可能名字写错），仍会写入配置。"
            v=""
        fi
        [ -n "$sep" ] || sep=$(hb_guess_sep "$v")
        CONF=$HNB_DIR/config.conf
        [ -f "$CONF" ] || : > "$CONF"
        sed -i '/^SETTINGS_NS=/d; /^SETTINGS_KEY=/d; /^PKG_SEP=/d' "$CONF" 2>/dev/null
        printf '\n' >> "$CONF"
        {
            echo "SETTINGS_NS=$ns"
            echo "SETTINGS_KEY=$key"
            echo "PKG_SEP=$sep"
        } >> "$CONF"
        echo "已写入 $CONF:"
        echo "  SETTINGS_NS=$ns"
        echo "  SETTINGS_KEY=$key"
        echo "  PKG_SEP=$sep"
        echo
        echo "当前原值：$v"
        echo "执行下面命令立即扩表（重启后也会自动扩）："
        echo "  su -c sh ${0%/*}/apply.sh settings"
        ;;

    guess)
        echo "========== 可疑的键 =========="
        for ns in global system secure; do
            echo "--- $ns ---"
            settings list "$ns" 2>/dev/null \
                | grep -iE 'audio|sound|effect|honor|bass|hna|dts|speaker|applist|app_list|white|support' \
                | head -n 60
        done
        ;;

    *)
        usage
        exit 1
        ;;
esac

exit 0
