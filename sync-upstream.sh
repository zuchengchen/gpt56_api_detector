#!/usr/bin/env bash
# 同步上游 chen-006/gpt56_api_detector 的更新到本地 dev 分支。
#
#   ./sync-upstream.sh            查看上游有什么新东西（不改动任何文件）
#   ./sync-upstream.sh --merge    真正执行合并
#
# 为什么用 merge 而不是 rebase：
#   上游用 "Add files via upload" 整文件覆盖式提交，rebase 会让你的每个
#   提交都跟整文件重写正面冲突一次。merge 只需处理一次。

set -euo pipefail

UPSTREAM_REMOTE=upstream
UPSTREAM_BRANCH=main
DEV_BRANCH=dev

info() { printf '\033[36m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }
die()  { printf '\033[31m错误: %s\033[0m\n' "$*" >&2; exit 1; }

cd "$(git rev-parse --show-toplevel)"

git remote get-url "$UPSTREAM_REMOTE" >/dev/null 2>&1 \
  || die "没有名为 $UPSTREAM_REMOTE 的 remote。先运行：
  git remote add upstream https://github.com/chen-006/gpt56_api_detector.git"

info "拉取上游..."
git fetch "$UPSTREAM_REMOTE" --prune

UP="$UPSTREAM_REMOTE/$UPSTREAM_BRANCH"
behind=$(git rev-list --count "HEAD..$UP")
ahead=$(git rev-list --count "$UP..HEAD")

if [[ "$behind" == "0" ]]; then
  info "已是最新：上游没有新提交（本地领先 $ahead 个提交）。"
  exit 0
fi

echo
info "上游有 $behind 个新提交（你本地有 $ahead 个自己的提交）："
git --no-pager log --oneline --no-decorate "HEAD..$UP"

echo
info "上游改了这些文件："
git --no-pager diff --stat "HEAD...$UP"

echo
info "其中会碰到你改过的文件（真正的冲突风险所在）："
mine=$(git diff --name-only "$(git merge-base HEAD "$UP")" HEAD)
theirs=$(git diff --name-only "HEAD...$UP")
overlap=$(comm -12 <(echo "$mine" | sort -u) <(echo "$theirs" | sort -u))
if [[ -z "$overlap" ]]; then
  echo "  （无重叠，合并应该很干净）"
else
  echo "$overlap" | sed 's/^/  /'
fi

if [[ "${1:-}" != "--merge" ]]; then
  echo
  warn "以上为预览，未做任何改动。确认后运行：./sync-upstream.sh --merge"
  exit 0
fi

# ---- 从这里开始才真正改动仓库 ----
echo
[[ -z "$(git status --porcelain)" ]] \
  || die "工作区有未提交的改动。先 commit 或 stash，否则冲突会和你的改动混在一起。"

current=$(git branch --show-current)
[[ "$current" == "$DEV_BRANCH" ]] \
  || die "当前在 '$current' 分支，请先切到 '$DEV_BRANCH'：git switch $DEV_BRANCH"

backup="backup/pre-sync-$(date +%Y%m%d-%H%M%S)"
git branch "$backup"
info "已创建回滚点：$backup"

info "合并 $UP ..."
if git -c merge.renormalize=true merge --no-edit "$UP"; then
  echo
  info "合并成功。下一步："
  echo "  1. 跑一次自检：python3 -m py_compile *.py"
  echo "  2. 确认功能正常后推送：git push origin $DEV_BRANCH"
  echo "  3. 不需要回滚点了就删掉：git branch -D $backup"
else
  echo
  warn "出现冲突，需要手工处理。冲突文件："
  git --no-pager diff --name-only --diff-filter=U | sed 's/^/  /'
  echo
  echo "处理办法："
  echo "  查看某个文件冲突处：   git diff <文件>"
  echo "  要上游版本：           git checkout --theirs <文件> && git add <文件>"
  echo "  要自己版本：           git checkout --ours   <文件> && git add <文件>"
  echo "  改完全部后：           git commit"
  echo
  echo "  想放弃这次合并：       git merge --abort"
  echo "  彻底回到合并前：       git reset --hard $backup"
  exit 1
fi
