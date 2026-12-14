#!/system/bin/sh
# ============================================================
#  自检：已安装应用是否 100% 进了白名单
#  用法： su -c sh /data/adb/honor_bass/bin/verify.sh
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

echo "=========================================="
echo "  荣耀尊享低音 · 全局   覆盖自检"
echo "=========================================="

if [ ! -f "$HNB_XML_BUILD" ]; then
    echo "白名单还没生成，先执行："
    echo "  su -c sh $HNB_DIR/bin/apply.sh"
    exit 1
fi

hb_coverage_check >/dev/null 2>&1

total=$(wc -l < "$HNB_DIR/build/.devpkg" 2>/dev/null | tr -d ' ')
listed=$(wc -l < "$HNB_DIR/build/.xmlpkg" 2>/dev/null | tr -d ' ')
echo "已安装应用 : ${total:-0}"
echo "表中收录   : ${listed:-0}（含原厂 174 条里未安装的应用）"
echo "白名单状态 : $(hb_whitelist_state)"
if hb_watch_alive; then
    echo "应用监视   : 运行中（新装应用会自动补进来）"
else
    echo "应用监视   : 未运行（重启或点「操作」按钮会拉起）"
fi

MISS=$(grep -vxF -f "$HNB_DIR/build/.xmlpkg" "$HNB_DIR/build/.devpkg" 2>/dev/null)
if [ -z "$MISS" ]; then
    echo
    echo "✔ 覆盖率 100%：所有已安装应用都在尊享低音白名单里"
else
    echo
    echo "✘ 有 $(printf '%s\n' "$MISS" | wc -l | tr -d ' ') 个应用没进去："
    printf '%s\n' "$MISS" | head -20
fi
exit 0
