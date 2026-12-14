#!/system/bin/sh
# ============================================================
#  查看状态 + 最近日志
#  用法： su -c sh .../bin/status.sh
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

hb_status_print
echo
echo "========== 最近日志（20 行）=========="
if [ -f "$HNB_LOG" ]; then
    tail -n 20 "$HNB_LOG" 2>/dev/null
else
    echo "（还没有日志，重启一次或执行 apply.sh）"
fi
exit 0
