#!/usr/bin/env bash
set -euo pipefail

# 优先级：1. 手动传入的 TARGET_FILES -> 2. 工作流环境变量 FILES -> 3. 自动探测
if [ -n "${TARGET_FILES:-}" ]; then
  DEST_FILES="${TARGET_FILES}"
elif [ -n "${FILES:-}" ]; then
  DEST_FILES="${FILES}"
elif [ -d "${GITHUB_WORKSPACE:-.}/Lean" ]; then
  DEST_FILES="${GITHUB_WORKSPACE:-.}/Lean/files"
else
  DEST_FILES="${GITHUB_WORKSPACE:-.}/ImmortalWRT/files"
fi

# 如果是相对路径（例如 env 中的 "ImmortalWRT/files"），补全为绝对路径防止切换目录后找错位置
if [[ "${DEST_FILES}" != /* ]]; then
  DEST_FILES="${GITHUB_WORKSPACE:-$(pwd)}/${DEST_FILES}"
fi

NIKKI_RUN_DIR="${DEST_FILES}/etc/nikki/run"
mkdir -p "${NIKKI_RUN_DIR}"

echo "目标 Nikki 运行目录: ${NIKKI_RUN_DIR}"

GEOX_FILES=(
  "geoip.dat|https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
  "geosite.dat|https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
  "country.mmdb|https://github.com/Loyalsoldier/geoip/releases/latest/download/Country.mmdb"
)

for item in "${GEOX_FILES[@]}"; do
  filename="${item%%|*}"
  url="${item#*|}"
  target_path="${NIKKI_RUN_DIR}/${filename}"

  if [ -e "${target_path}" ]; then
    echo "删除已存在的旧文件: ${target_path}"
    rm -rf "${target_path}"
  fi

  echo "正在下载 ${filename} (${url})..."
  if ! curl -fsSL --retry 3 --retry-delay 5 --connect-timeout 30 --max-time 180 -o "${target_path}" "${url}"; then
    echo "错误：下载 ${filename} 失败"
    exit 1
  fi

  if [ ! -s "${target_path}" ]; then
    echo "错误：${filename} 下载后为空或不存在，终止构建"
    exit 1
  fi

  file_size=$(stat -c%s "${target_path}" 2>/dev/null || stat -f%z "${target_path}" 2>/dev/null || echo 'unknown')
  echo "✓ ${filename} 已成功放入 ${target_path} (大小: ${file_size} 字节)"
done

ls -lah "${NIKKI_RUN_DIR}"
