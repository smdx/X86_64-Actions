#!/bin/bash

echo "开始执行固件信息输出操作……"
echo "==========================="

# OpenWrt Source Information
if [[ $REPO_URL == *"lede"* ]]; then
    echo "Openwrt Lean-x86" >> release.txt
elif [[ $REPO_URL == *"immortalwrt"* ]]; then
    echo "ImmortalWrt-x86" >> release.txt
fi

# 输出 REPO_BRANCH 信息，首字母大写
if [ -n "$REPO_BRANCH" ]; then
    # 将首字母转换为大写
    capitalized_branch="${REPO_BRANCH^}"
    echo "Branch: $capitalized_branch" >> release.txt
fi

# 获取内核版本信息，兼容 24.10（include/kernel-*）和 25.12（target/linux/generic/kernel-*）
KERNEL_MAKEFILE="openwrt/target/linux/x86/Makefile"
KERNEL_PATCHVER=""

read_make_var() {
    local var_name="$1"
    local makefile="$2"
    sed -nE "s/^[[:space:]]*${var_name}[[:space:]]*:?=[[:space:]]*([^[:space:]#]+).*/\\1/p" "$makefile" | head -n1
}

if [ -f openwrt/.config ] && grep -q '^CONFIG_TESTING_KERNEL=y' openwrt/.config; then
    KERNEL_PATCHVER=$(read_make_var KERNEL_TESTING_PATCHVER "$KERNEL_MAKEFILE")
fi

# 测试内核版本未设置时，回退到默认内核版本
if [ -z "$KERNEL_PATCHVER" ]; then
    KERNEL_PATCHVER=$(read_make_var KERNEL_PATCHVER "$KERNEL_MAKEFILE")
fi

VERSION_NUMBER=""
if [ -n "$KERNEL_PATCHVER" ]; then
    # 不同源码分支的内核详情文件路径不同；按新路径优先、旧路径兼容的顺序查找
    for KERNEL_FILE in \
        "openwrt/target/linux/generic/kernel-${KERNEL_PATCHVER}" \
        "openwrt/include/kernel-${KERNEL_PATCHVER}"; do
        [ -r "$KERNEL_FILE" ] || continue

        # 例如：LINUX_VERSION-6.12 = .118，拼接为 6.12.118
        VERSION_SUFFIX=$(awk -v key="LINUX_VERSION-${KERNEL_PATCHVER}" '$1 == key && $2 == "=" { print $3; exit }' "$KERNEL_FILE")
        if [ -n "$VERSION_SUFFIX" ]; then
            case "$VERSION_SUFFIX" in
                "${KERNEL_PATCHVER}".*) VERSION_NUMBER="$VERSION_SUFFIX" ;;
                .*) VERSION_NUMBER="${KERNEL_PATCHVER}${VERSION_SUFFIX}" ;;
                *) VERSION_NUMBER="${KERNEL_PATCHVER}.${VERSION_SUFFIX}" ;;
            esac
            break
        fi

        # 兼容直接从 LINUX_KERNEL_HASH-完整版本号 识别版本的旧格式
        VERSION_NUMBER=$(awk -v prefix="LINUX_KERNEL_HASH-${KERNEL_PATCHVER}." '
            $1 ~ /^LINUX_KERNEL_HASH-/ {
                name = $1
                sub(/^LINUX_KERNEL_HASH-/, "", name)
                if (index(name, prefix) == 1) {
                    print name
                    exit
                }
            }
        ' "$KERNEL_FILE")
        [ -n "$VERSION_NUMBER" ] && break
    done
fi

if [ -n "$VERSION_NUMBER" ]; then
    echo "内核版本：$VERSION_NUMBER" >> release.txt
else
    echo "警告：无法获取内核详细版本号（KERNEL_PATCHVER=${KERNEL_PATCHVER:-未知}）" >&2
    echo "内核版本：未知" >> release.txt
fi

# 路由登录信息
echo "管理地址：10.0.0.1" >> release.txt
echo "默认密码：空" >> release.txt

# 定义插件顺序及包名映射
plugin_order=(
    "AdGuard Home"
    "MosDNS"
    "SmartDNS"
    "Passwall"
    "Passwall2"
    "OpenClash"
    "Mi Homo"
    "FC Homo"
    "Home Proxy"
    "Nikki Mihomo"
    "Store"
    "SQM"
    "EQoS"
    "WOL"
    "UPnP"
    "Socat"
    "DDNS"
    "Udpxy"
    "VNT"
    "xfrpc"
    "Lucky"
    "NatMap"
    "ZeroTier"
    "Watchat"
    "Rtp2HTTPd"
    "LuCI Bandix"
    "LuCI Bandix-Plus"
    "WireGuard"
    "MultiSD_Lite"
    "uHTTPd"
    "USB Printer"
    "KMS Services"
)

declare -A plugin_packages=(
    ["AdGuard Home"]="luci-app-adguardhome"
    ["MosDNS"]="luci-app-mosdns"
    ["SmartDNS"]="luci-app-smartdns"
    ["Passwall"]="luci-app-passwall"
    ["Passwall2"]="luci-app-passwall2"
    ["OpenClash"]="luci-app-openclash"
    ["Mi Homo"]="luci-app-mihomo"
    ["FC Homo"]="luci-app-fchomo"
    ["Home Proxy"]="luci-app-homeproxy"
    ["Nikki Mihomo"]="luci-app-nikki"
    ["SQM"]="luci-app-sqm"
    ["EQoS"]="luci-app-eqos"
    ["WOL"]="luci-app-wol"
    ["UPnP"]="luci-app-upnp"
    ["Store"]="luci-app-store"
    ["Socat"]="luci-app-socat"
    ["DDNS"]="luci-app-ddns"
    ["Udpxy"]="luci-app-udpxy"
    ["VNT"]="luci-app-vnt"
    ["xfrpc"]="luci-app-xfrpc"
    ["Lucky"]="luci-app-lucky"
    ["NatMap"]="luci-app-natmap"
    ["Watchat"]="luci-app-watchat"
    ["Rtp2HTTPd"]="luci-app-rtp2httpd"
    ["LuCI Bandix"]="luci-app-bandix"
    ["LuCI Bandix-Plus"]="luci-app-bandix-plus"
    ["ZeroTier"]="luci-app-zerotier"
    ["WireGuard"]="wireguard-tools"
    ["MultiSD_Lite"]="luci-app-msd_lite"
    ["uHTTPd"]="luci-app-uhttpd"
    ["USB Printer"]="luci-app-usb-printer"
    ["KMS Services"]="luci-app-vlmcsd"
)

# 按顺序检查并生成插件清单
selected_plugins=()
for plugin in "${plugin_order[@]}"; do
    package="${plugin_packages[$plugin]}"
    if grep -q "^CONFIG_PACKAGE_${package}=y" openwrt/.config; then
        selected_plugins+=("$plugin")
    fi
done

# 设置分隔符，输出插件清单到 release.txt
echo "插件清单：$(IFS='、'; echo "${selected_plugins[*]}")" >> release.txt
echo "---------------------------------------------" >> release.txt

# 按预定义顺序输出版本信息
for plugin in "${selected_plugins[@]}"; do
    case $plugin in
        "AdGuard Home") echo "Adguard Home Version: ${adguardhome}" >> release.txt ;;
        "Store") echo "Store Version: ${store}" >> release.txt ;;
        "MosDNS") echo "MosDNS Version: ${mosdns}" >> release.txt ;;
        "SmartDNS") echo "SmartDNS Version: ${smartdns}" >> release.txt ;;
        "Passwall") echo "Passwall Version: ${passwall}" >> release.txt ;;
        "Passwall2") echo "Passwall2 Version: ${passwall2}" >> release.txt ;;
        "OpenClash") echo "OpenClash Version: ${openclash}" >> release.txt ;;
        "Mi Homo") echo "Mi Homo Version: ${mihomo}" >> release.txt ;;
        "FC Homo") echo "FC Homo Version: ${fchomo}" >> release.txt ;;
        "Home Proxy") echo "Home Proxy Version: ${homeproxy}" >> release.txt ;;
        "Nikki Mihomo") echo "Nikki Mihomo Version: ${nikki}" >> release.txt ;;
        "VNT") echo "VNT Version: ${vnt}" >> release.txt ;;
        "Lucky") echo "Lucky Version: ${lucky}" >> release.txt ;;
        "Watchat") echo "Watchat Version: ${watchat}" >> release.txt ;;
        "Rtp2HTTPd") echo "Rtp2HTTPd Version: ${rtp2httpd}" >> release.txt ;;
        "LuCI Bandix") echo "LuCI Bandix Version: ${bandix}" >> release.txt ;;
        "LuCI Bandix-Plus") echo "LuCI Bandix-Plus Version: ${bandix_plus}" >> release.txt ;;
        "ZeroTier") echo "ZeroTier Version: ${zerotier}" >> release.txt ;;
        "WireGuard") echo "WireGuard Version: ${wireguard}" >> release.txt ;;
    esac
done

echo "==========================="
echo " 固件信息输出操作完成……"
