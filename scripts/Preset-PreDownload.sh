#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# 固件预置文件下载脚本（Preset-PreDownload）
#
# 条目格式（URL 始终放在最后，方便直接复制/粘贴链接）：
#   1) "目标相对路径|URL"          使用默认权限 0644
#   2) "目标相对路径|权限|URL"     自定义权限，如 0600、0755、600
# 示例：
#   "etc/nikki/run/geoip.dat|https://example.com/geoip.dat"
#   "usr/bin/AdGuardHome|0755|https://example.com/AdGuardHome"
#   - 目标相对路径：相对于根目录 ${TARGET_FILES}，可自带多层子目录（会自动创建）
#   - 下载URL：curl 支持的地址（http/https 等），URL 中不要出现 "|"
#   - 权限：可选，3~4 位八进制（如 0644、0755、600），省略默认 0644
#   - 支持以 # 开头的注释行和空行，条目中各字段之间不要加多余空格
#   - 末尾多写一个 "|" 不影响解析（如 "路径|URL|" 仍按默认权限处理）
#
# 另外提供 PERM_ONLY_LIST：用于给 files 中「非下载、但需要单独权限」的文件
# （如敏感配置）统一设置权限，格式 "目标相对路径|权限"，目标不存在时提示并跳过。
#
# 运行模式：
#   默认（无参数）  下载清单中的文件并设置权限
#   --chmod-only    不下载，仅按清单重新设置已存在文件的权限
#                   （用于在 chmod -R 755 files 之后重新应用单独权限）
# =============================================================================

# ---------- 0. 解析运行参数 ----------
MODE="download"
case "${1:-}" in
  --chmod-only) MODE="chmod-only" ;;
  "") ;;
  *)
    echo "用法: $0 [--chmod-only]" >&2
    exit 2
    ;;
esac

# ---------- 1. 解析并确定根目录 ----------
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

# 相对路径补全为绝对路径，避免切换目录后找错位置
if [[ "${DEST_FILES}" != /* ]]; then
  DEST_FILES="${GITHUB_WORKSPACE:-$(pwd)}/${DEST_FILES}"
fi
# 规范化连续的斜杠与末尾斜杠
while [[ "${DEST_FILES}" == *//* ]]; do
  DEST_FILES="${DEST_FILES//\/\//\/}"
done
DEST_FILES="${DEST_FILES%/}"

echo "目标根目录: ${DEST_FILES}"

# ---------- 2. 下载清单 ----------
# 格式: 目标相对路径|URL               （默认权限 0644）
#       目标相对路径|权限|URL          （自定义权限）
# 新增目标只需在数组里追加一行，路径相对于 ${DEST_FILES}（即 ${TARGET_FILES}）
DEFAULT_MODE="0644"

TARGET_LIST=(
  "etc/nikki/run/geoip.dat|https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
  "etc/nikki/run/geosite.dat|https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
  "etc/nikki/run/country.mmdb|https://github.com/Loyalsoldier/geoip/releases/latest/download/Country.mmdb"
  "etc/AdGuardHome/data/filters/1717366244.txt|https://raw.githubusercontent.com/Goooler/1024_hosts/master/hosts"
  "etc/AdGuardHome/data/filters/1760784012.txt|https://raw.githubusercontent.com/4fuu/AdGuard-Home-PCDN/refs/heads/main/ban.txt"
  "etc/AdGuardHome/data/filters/1748754069.txt|https://raw.githubusercontent.com/smdx/AdGHome_Filter_List/refs/heads/main/AdGHome-PCDN.txt"
  "etc/AdGuardHome/data/filters/1717366234.txt|https://anti-ad.net/easylist.txt"
  "etc/AdGuardHome/data/filters/1797803763.txt|https://raw.githubusercontent.com/lisrain/AdGuard-Home-config/refs/heads/master/output/filters.txt"
  "etc/AdGuardHome/data/filters/1717366236.txt|https://gist.githubusercontent.com/Ewpratten/a25ae63a7200c02c850fede2f32453cf/raw/b9318009399b99e822515d388b8458557d828c37/hosts-yt-ads"
  "etc/AdGuardHome/data/filters/1728377407.txt|https://raw.githubusercontent.com/xinggsf/Adblock-Plus-Rule/master/rule.txt"
  "etc/AdGuardHome/data/filters/1717366238.txt|https://raw.githubusercontent.com/xinggsf/Adblock-Plus-Rule/master/mv.txt"
  "etc/AdGuardHome/data/filters/1717366237.txt|https://cdn.jsdelivr.net/gh/jdlingyu/ad-wars@master/hosts"
  "etc/AdGuardHome/data/filters/1710280261.txt|https://raw.githubusercontent.com/liwenjie119/adg-rules/master/white.txt"
  "etc/AdGuardHome/data/filters/1754258172.txt|https://raw.githubusercontent.com/smdx/AdGHome_Filter_List/refs/heads/main/White-List.txt"
)

# ---------- 2.1 仅设权限清单（不下载，用于 files 中自带的敏感配置等） ----------
# 格式: 目标相对路径|权限   （权限可省略，默认 0644）
# 新增一个目标只需在此数组追加一行；目标不存在时给出提示并跳过，不会中断构建
PERM_ONLY_LIST=(
  "etc/config/ttyd|0600"
)

# 解析仅设权限条目："路径|权限"，输出 ENTRY_PATH / ENTRY_MODE
parse_perm_entry() {
  local entry="$1"
  IFS='|' read -r ENTRY_PATH ENTRY_MODE _ <<< "${entry}"
  ENTRY_MODE="${ENTRY_MODE:-$DEFAULT_MODE}"
}

# 解析单条清单：支持 "路径|URL" 与 "路径|权限|URL" 两种写法
# 输出全局变量 ENTRY_PATH / ENTRY_URL / ENTRY_MODE
parse_entry() {
  local entry="$1"
  local second third

  IFS='|' read -r ENTRY_PATH second third <<< "${entry}"

  if [ -n "${third:-}" ]; then
    # 路径|权限|URL
    ENTRY_MODE="${second}"
    ENTRY_URL="${third}"
  else
    # 路径|URL（权限使用默认值）
    ENTRY_MODE="${DEFAULT_MODE}"
    ENTRY_URL="${second}"
  fi
}

# ---------- 3. 通用校验与权限应用 ----------
# 目标路径安全校验：必须是根目录内的相对路径，禁止绝对路径与 ".." 越界
validate_rel_path() {
  local rel_path="$1"
  if [[ -z "${rel_path}" || "${rel_path}" == /* || "/${rel_path}/" == *"/../"* ]]; then
    echo "错误：非法的目标路径: ${rel_path}" >&2
    return 1
  fi
}

# 权限格式校验：3~4 位八进制
validate_mode() {
  local mode="$1"
  if ! [[ "${mode}" =~ ^[0-7]{3,4}$ ]]; then
    echo "错误：非法的权限值: ${mode}（应为 3~4 位八进制，如 0644）" >&2
    return 1
  fi
}

# 仅设置已存在目标的权限（PERM_ONLY_LIST 使用；缺失时提示并跳过）
apply_perm_optional() {
  local rel_path="$1"
  local mode="${2:-$DEFAULT_MODE}"
  local target="${DEST_FILES}/${rel_path}"

  validate_rel_path "${rel_path}"
  validate_mode "${mode}"

  if [ ! -e "${target}" ]; then
    echo "提示：${target} 不存在，跳过权限设置 (${mode})"
    return 0
  fi

  chmod "${mode}" "${target}"
  echo "✓ 权限已更新 (${mode}): ${rel_path}"
}

# 仅设置已存在目标的权限（--chmod-only 模式使用）
apply_perm_one() {
  local rel_path="$1"
  local mode="${2:-$DEFAULT_MODE}"
  local target="${DEST_FILES}/${rel_path}"

  validate_rel_path "${rel_path}"
  validate_mode "${mode}"

  if [ ! -e "${target}" ]; then
    echo "错误：${target} 不存在，无法设置权限" >&2
    return 1
  fi

  chmod "${mode}" "${target}"
  echo "✓ 权限已更新 (${mode}): ${rel_path}"
}

# ---------- 4. 单文件下载函数 ----------
download_one() {
  local rel_path="$1"
  local url="$2"
  local mode="${3:-$DEFAULT_MODE}"
  local target="${DEST_FILES}/${rel_path}"
  local target_dir
  target_dir="$(dirname "${target}")"
  local tmp_file="${target}.part.$$"

  validate_rel_path "${rel_path}"
  validate_mode "${mode}"
  if [ -z "${url}" ]; then
    echo "错误：${rel_path} 缺少下载 URL" >&2
    return 1
  fi

  mkdir -p "${target_dir}"
  # 先下载到同目录临时文件，校验通过后再原子替换，避免失败时留下残缺文件
  rm -f "${tmp_file}"

  echo "正在下载 ${rel_path}"
  echo "  URL : ${url}"
  if ! curl -fsSL --retry 3 --retry-delay 5 --connect-timeout 30 --max-time 180 \
        -o "${tmp_file}" "${url}"; then
    rm -f "${tmp_file}"
    echo "错误：下载 ${rel_path} 失败" >&2
    return 1
  fi

  if [ ! -s "${tmp_file}" ]; then
    rm -f "${tmp_file}"
    echo "错误：${rel_path} 下载后为空或不存在，终止构建" >&2
    return 1
  fi

  mv -f "${tmp_file}" "${target}"
  chmod "${mode}" "${target}"

  local file_size
  file_size=$(stat -c%s "${target}" 2>/dev/null || stat -f%z "${target}" 2>/dev/null || echo 'unknown')
  echo "✓ ${rel_path} 已就绪 (权限: ${mode}, 大小: ${file_size} 字节)"
  echo "  保存位置: ${target}"
}

# ---------- 5. 执行（下载 或 仅设权限） ----------
TARGET_DIRS=()
for entry in "${TARGET_LIST[@]}"; do
  # 跳过空行与注释行
  if [[ -z "${entry}" || "${entry}" == \#* ]]; then
    continue
  fi

  parse_entry "${entry}"

  if [ "${MODE}" = "chmod-only" ]; then
    apply_perm_one "${ENTRY_PATH}" "${ENTRY_MODE}"
  else
    download_one "${ENTRY_PATH}" "${ENTRY_URL}" "${ENTRY_MODE}"
    TARGET_DIRS+=("${DEST_FILES}/$(dirname "${ENTRY_PATH}")")
  fi
done

# 应用「仅设权限」清单（两种模式都会生效，缺失不报错）
for entry in "${PERM_ONLY_LIST[@]:-}"; do
  if [[ -z "${entry}" || "${entry}" == \#* ]]; then
    continue
  fi
  parse_perm_entry "${entry}"
  apply_perm_optional "${ENTRY_PATH}" "${ENTRY_MODE}"
done

# ---------- 6. 汇总展示（按目录去重后列出） ----------
if [ "${MODE}" = "chmod-only" ]; then
  echo "清单内文件权限已全部重新应用。"
elif [ "${#TARGET_DIRS[@]}" -gt 0 ]; then
  echo "预置文件下载完成，目录清单："
  mapfile -t unique_dirs < <(printf '%s\n' "${TARGET_DIRS[@]}" | sort -u)
  for dir in "${unique_dirs[@]}"; do
    echo "--- ${dir} ---"
    ls -lah "${dir}"
  done
fi
