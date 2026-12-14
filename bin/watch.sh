#!/system/bin/sh
# ============================================================
#  应用监视：新装的应用自动纳入尊享低音白名单
#  由 service.sh 在开机后自动拉起，也可以手动跑：
#    su -c sh /data/adb/honor_bass/bin/watch.sh
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

echo $$ > "$HNB_DIR/watch.pid" 2>/dev/null
trap 'rm -f "$HNB_DIR/watch.pid"' EXIT INT TERM HUP

hb_watch_packages
