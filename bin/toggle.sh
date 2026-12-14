#!/system/bin/sh
# ============================================================
#  A/B 开关：在「原厂白名单」和「全局低音」之间切换
#  用法： su -c sh /data/adb/honor_bass/bin/toggle.sh
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

ab_restart() {
    echo "- 重启 audioserver ..."
    stop audioserver 2>/dev/null
    sleep 1
    start audioserver 2>/dev/null
    sleep 3
    echo "  audioserver = $(getprop init.svc.audioserver)"
}

if hb_is_mounted "$HNB_XML_TARGET"; then
    echo ">>> 当前是【全局低音】，切回原厂 ..."
    hb_unmount_whitelist_xml
    ab_restart
    echo
    echo "现在放首歌 —— 应该是原厂效果（名单外的应用没有低音加成）。"
else
    echo ">>> 当前是【原厂】，切到全局低音 ..."
    hb_build_whitelist_xml && hb_mount_whitelist_xml
    ab_restart
    echo
    echo "现在放同一首歌 —— 低音应该明显更猛、人声更靠前。"
fi

echo
hb_status_print
exit 0
