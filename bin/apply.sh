#!/system/bin/sh
# ============================================================
#  手动应用
#  用法： su -c sh .../bin/apply.sh [all|props|overlay|settings|pkgs]
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

what=${1:-all}

echo ">>> 应用: $what"
case "$what" in
    all)
        hb_apply_props
        hb_apply_overlay
        hb_install_pkgs
        hb_apply_settings
        ;;
    props)    hb_apply_props ;;
    overlay)  hb_apply_overlay ;;
    settings) hb_apply_settings ;;
    pkgs)     hb_install_pkgs ;;
    *)
        echo "用法: apply.sh [all|props|overlay|settings|pkgs]"
        exit 1
        ;;
esac

hb_watch_ensure
hb_status_write
echo
hb_status_print
echo
echo ">>> 完成。日志: $HNB_LOG"
exit 0
