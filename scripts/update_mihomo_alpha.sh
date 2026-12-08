#!/usr/bin/env bash
set -euo pipefail

# 配置路径（可根据你的 OpenWrt 源码目录调整）
OPENWRT_DIR="${OPENWRT_DIR:-${GITHUB_WORKSPACE:-$(pwd)}/openwrt}"
MIHOMO_MK="${OPENWRT_DIR}/package/new/mihomo-alpha/Makefile"
NIKKI_MK="${OPENWRT_DIR}/package/new/nikki/Makefile"

# 若默认路径不存在，自动查找对应 Makefile
if [ ! -f "$MIHOMO_MK" ]; then
  FOUND_MIHOMO="$(find "${OPENWRT_DIR}" -path "*/mihomo-alpha/Makefile" -print -quit 2>/dev/null || true)"
  if [ -n "$FOUND_MIHOMO" ]; then
    MIHOMO_MK="$FOUND_MIHOMO"
  fi
fi

if [ ! -f "$NIKKI_MK" ]; then
  FOUND_NIKKI="$(find "${OPENWRT_DIR}" -path "*/nikki/Makefile" -print -quit 2>/dev/null || true)"
  if [ -n "$FOUND_NIKKI" ]; then
    NIKKI_MK="$FOUND_NIKKI"
  fi
fi

if [ ! -f "$MIHOMO_MK" ]; then
  echo "错误：未找到目标文件 $MIHOMO_MK" >&2
  exit 1
fi

API_URL="https://api.github.com/repos/MetaCubeX/mihomo/commits/Alpha"
REPO_URL="https://github.com/MetaCubeX/mihomo.git"
AUTH_HEADER=()
if [ -n "${GITHUB_TOKEN:-}" ]; then
  AUTH_HEADER=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
fi

fetch_commit_json() {
  local attempt=1 max_attempts=3 sleep_sec=2
  while [ "$attempt" -le "$max_attempts" ]; do
    if curl -fsSL --retry 2 --retry-delay 2 \
      "${AUTH_HEADER[@]}" \
      -H "Accept: application/vnd.github+json" \
      -H "X-GitHub-Api-Version: 2022-11-28" \
      -A "openwrt-mihomo-updater" \
      "$API_URL"; then
      return 0
    fi
    attempt=$((attempt + 1))
    sleep "$sleep_sec"
    sleep_sec=$((sleep_sec * 2))
  done
  return 1
}

echo "正在获取 MetaCubeX/mihomo Alpha 分支最新提交..."
FULL_SHA=""
COMMIT_DATE_RAW=""

if COMMIT_JSON="$(fetch_commit_json 2>/dev/null)"; then
  FULL_SHA="$(printf '%s' "$COMMIT_JSON" | grep -m1 '"sha":' | sed -E 's/.*"sha": "([0-9a-f]{40})".*/\1/')"
  COMMIT_DATE_RAW="$(printf '%s' "$COMMIT_JSON" | grep -m1 '"date":' | sed -E 's/.*"date": "([^"]+)".*/\1/')"
else
  echo "提示：GitHub API 请求受限或失败，尝试通过 git ls-remote 回退获取..." >&2
  FULL_SHA="$(git ls-remote "$REPO_URL" "refs/heads/Alpha" | awk '{print $1}' | head -n1 || true)"
fi

SHORT_SHA="${FULL_SHA:0:7}"

# 提取提交日期（UTC）并格式化为 YYYY.MM.DD；若走回退未拿到 commit 日期，则使用当前 UTC 日期
if [ -n "$COMMIT_DATE_RAW" ]; then
  if date -u -d "$COMMIT_DATE_RAW" "+%Y.%m.%d" >/dev/null 2>&1; then
    PKG_VER="$(date -u -d "$COMMIT_DATE_RAW" "+%Y.%m.%d")"
  else
    CLEAN_TS="$(printf '%s' "$COMMIT_DATE_RAW" | sed -E 's/Z$/+0000/')"
    PKG_VER="$(date -jf "%Y-%m-%dT%H:%M:%S%z" "$CLEAN_TS" "+%Y.%m.%d")"
  fi
else
  PKG_VER="$(date -u "+%Y.%m.%d")"
fi

PKG_BUILD_VER="alpha-${SHORT_SHA}"

if [ -z "$FULL_SHA" ] || [ -z "$PKG_VER" ]; then
  echo "错误：解析 GitHub Commit 信息失败" >&2
  exit 1
fi

MIRROR_HASH="skip"

echo "最新 SHA:        $FULL_SHA"
echo "短 SHA:          $SHORT_SHA"
echo "内核版本:        $PKG_VER"
echo "构建版本:        $PKG_BUILD_VER"
echo "PKG_MIRROR_HASH: $MIRROR_HASH"

# 替换 mihomo-alpha/Makefile 中的关键字段
sed -i -E \
  -e "s|^(PKG_NAME:=).*|\1mihomo-alpha|" \
  -e "s|^(PKG_VERSION:=).*|\1${PKG_VER}|" \
  -e "s|^(PKG_SOURCE_VERSION:=).*|\1${FULL_SHA}|" \
  -e "s|^(PKG_MIRROR_HASH:=).*|\1${MIRROR_HASH}|" \
  -e "s|^(PKG_BUILD_VERSION:=).*|\1${PKG_BUILD_VER}|" \
  "$MIHOMO_MK"

# 清理可能残留的旧归档与临时检出目录，避免旧缓存校验失败
rm -rf "${OPENWRT_DIR}/dl/mihomo-alpha-"*.tar.gz "${OPENWRT_DIR}/tmp/dl/mihomo-alpha-"*

# 同步修改 nikki/Makefile 依赖为 +mihomo-alpha（避免与 +mihomo 冲突）
if [ -f "$NIKKI_MK" ]; then
  sed -i -E 's/(\+mihomo)([^a-zA-Z0-9_-]|$)/+mihomo-alpha\2/g' "$NIKKI_MK"
  echo "已更新 $NIKKI_MK 中的内核依赖为 +mihomo-alpha"
else
  echo "提示：未找到 nikki/Makefile，请确认 DEPENDS 中包含 +mihomo-alpha"
fi

echo "mihomo-alpha Makefile 更新完成：$MIHOMO_MK"