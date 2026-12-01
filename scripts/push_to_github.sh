#!/usr/bin/env bash
# 用 Personal Access Token 把当前工作区推送到 GitHub。
# 用法：GITHUB_TOKEN=xxx GITHUB_USER=你的用户名 REPO=tracker-app bash scripts/push_to_github.sh
# 安全：Token 只通过环境变量传递，不写入任何文件、不打印到日志。
set -euo pipefail

: "${GITHUB_TOKEN:?请先设置 GITHUB_TOKEN 环境变量}"
: "${GITHUB_USER:?请先设置 GITHUB_USER 环境变量}"
REPO="${REPO:-tracker-app}"
VISIBILITY="${VISIBILITY:-private}"   # private / public

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "[1/5] 检查/创建仓库 $GITHUB_USER/$REPO ($VISIBILITY)"
HTTP=$(curl -s -o /tmp/gh_repo_resp.json -w "%{http_code}" \
  -X POST \
  -H "Authorization: Bearer ${GITHUB_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/user/repos \
  -d "{\"name\":\"${REPO}\",\"private\":$([ "$VISIBILITY" = "private" ] && echo true || echo false),\"description\":\"iOS 事项追踪器与彩票开奖云端监控\"}")
if [ "$HTTP" = "201" ]; then
  echo "      仓库创建成功"
elif [ "$HTTP" = "422" ]; then
  echo "      仓库已存在，将直接使用"
else
  echo "      创建仓库失败 (HTTP $HTTP)："
  cat /tmp/gh_repo_resp.json
  exit 1
fi

echo "[2/5] 初始化 git 仓库"
if [ ! -d .git ]; then
  git init -q
fi
git config user.name "${GITHUB_USER}"
git config user.email "${GITHUB_USER}@users.noreply.github.com"

echo "[3/5] 暂存并提交文件"
cat > .gitignore <<'EOF'
.codebuddy/
__pycache__/
*.pyc
preview-*.png
iOS事项追踪器-完整源码.zip
EOF
git add -A
if git diff --cached --quiet; then
  echo "      无新改动，跳过提交"
else
  git commit -q -m "feat: 事项追踪器 iOS/PWA + 彩票开奖 GitHub Actions 云端监控"
  echo "      已提交"
fi

echo "[4/5] 配置远程并推送"
git branch -M main
git remote remove origin 2>/dev/null || true
# Token 只放在 URL 中，不落盘到仓库文件（仅存在于 .git/config，推送后可移除）
git remote add origin "https://${GITHUB_USER}:${GITHUB_TOKEN}@github.com/${GITHUB_USER}/${REPO}.git"
git push -q -u origin main
# 推送后把 origin 改回不含 Token 的地址，避免明文残留
git remote set-url origin "https://github.com/${GITHUB_USER}/${REPO}.git"
echo "      推送完成"

echo "[5/5] 完成"
echo "      仓库地址: https://github.com/${GITHUB_USER}/${REPO}"
echo "      下一步: 在仓库 Settings → Secrets and variables → Actions 配置推送渠道（见 GITHUB-SETUP.md）"
