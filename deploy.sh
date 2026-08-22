#!/usr/bin/env bash
#
# 老高身体主人打卡小站 - 一键发布脚本
# 用法: ./deploy.sh [源HTML]
# 从源文件中提取干净业务代码，扫描注入污染，校验通过后推送 GitHub Pages（原仓库/原URL）。
set -euo pipefail

# ---- 配置 ----
REPO="neck-care/checkin"
BRANCH="master"
# 源文件默认取当前部署基准 index.html；可传其他
SRC="${1:-index.html}"
PUB="/tmp/checkin_publish.html"
cd "$(dirname "$0")"

echo "== 1. 定位源文件: $SRC"
[ -f "$SRC" ] || { echo "✖ 找不到源文件 $SRC"; exit 1; }

# 若源文件带有 TRAE 预览注入标记，则用"头部+body"方式抽取干净业务代码
echo "== 2. 检查注入污染 =="
if grep -qE "@/vite/client|trae-browser-inspect|buttonsCard-|__ICUBE|icube-theme" "$SRC"; then
  echo "   ~ 检测到注入代码，自动抽取干净业务区（head前段 + body区）"
  head -99 "$SRC" > "$PUB"
  echo '</head>' >> "$PUB"
  tail -n +2005 "$SRC" | head -327 >> "$PUB"
  sed -i '' '/renderAll();[[:space:]]*$/a\
</body>\
</html>' "$PUB"
else
  echo "   ✓ 源文件干净，直接使用"
  cp "$SRC" "$PUB"
fi

echo "== 3. 扫描校验（必须为零残留）=="
INJ=$(grep -cE "@/vite/client|trae-browser-inspect|buttonsCard-|__ICUBE|icube-theme|--spacer-4|--vscode-" "$PUB" || true)
echo "   注入残留: ${INJ} 处"
if [ "${INJ:-0}" -ne 0 ]; then
  # 若带式头部抽取仍残留，执行二次裁剪（兜底）
  echo "   ~ 仍有残留，执行兜底清理"
  grep -vE "trae-browser-inspect|/@vite/client|buttonsCard-|__ICUBE|icube-theme" "$PUB" > "$PUB.tmp" && mv "$PUB.tmp" "$PUB"
  INJ=$(grep -cE "@/vite/client|trae-browser-inspect|buttonsCard-|__ICUBE|icube-theme" "$PUB" || true)
  echo "   兜底后残留: ${INJ} 处"
  [ "${INJ:-0}" -eq 0 ] || { echo "✖ 注入无法清除，中止发布"; exit 1; }
fi

echo "== 4. 校验应包含核心业务标记 =="
grep -q "swj_checkin_v3" "$PUB" || { echo "✖ 抽取结果丢失业务代码（缺少 swj_checkin_v3），中止"; exit 1; }

echo "== 5. diff 预览（相对当前 index.html）=="
if diff -q index.html "$PUB" >/dev/null 2>&1; then
  echo "   （无变化，跳过 push）"
  echo "✔ 已完成，无须发布。"
  exit 0
fi

echo "== 6. 写入 index.html 并推送 =="
cp "$PUB" index.html
git add index.html
git -c user.name="neck-care" -c user.email="neck-care@users.noreply.github.com" commit -m "Update: 打卡小站 $(date '+%Y-%m-%d %H:%M')" >/dev/null || echo "   （无提交内容）"
git push origin "$BRANCH" 2>&1 | tail -3

echo "=============================================="
echo "✔ 发布完成（约1-2分钟后生效）"
echo "  访问: https://neck-care.github.io/checkin/"