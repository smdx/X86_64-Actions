#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#
echo "开始 DIY2 配置……"
echo "========================="

chmod +x ${GITHUB_WORKSPACE}/scripts/function.sh
source ${GITHUB_WORKSPACE}/scripts/function.sh

# merge_folder 拉取指定文件夹操作 示例：
# 参数1是分支名，参数2是库地址，参数3是所有文件下载到指定路径，参数4是指定要下载的包文件夹。
# 同一个仓库下载多个文件夹直接在后面跟文件名或路径，空格分开。
# 示例:
# merge_folder master https://github.com/WYC-2020/openwrt-packages package/openwrt-packages luci-app-eqos luci-app-openclash luci-app-ddnsto ddnsto 
# merge_folder master https://github.com/lisaac/luci-app-dockerman package/lean applications/luci-app-dockerman

# merge_commits 拉取指定commits操作 示例：
#参数1是分支名，参数2是库地址，参数3是指定commits，参数4是下载到指定路径，参数5是目标包文件夹。
#merge_commits master https://github.com/kenzok8/openwrt-packages 114ee35443ccb8e0fbb92027134c3887feec9b37 feeds/kenzo adguardhome

# 使用测试版内核
# echo "CONFIG_TESTING_KERNEL=y" >> .config
# 清理原因：25.12 master 的 x86 仅定义 KERNEL_PATCHVER:=6.18，没有 KERNEL_TESTING_PATCHVER，该配置无实际作用

# Modify default IP
sed -i 's/192.168.1.1/10.0.0.1/g' package/base-files/files/bin/config_generate

# x86 型号只显示 CPU 型号 for Lede
# sed -i 's/${g}.*/${a}${b}${c}${d}${e}${f}${hydrid}/g' package/emortal/autocore/files/x86/autocore

#修正连接数（by ベ七秒鱼ベ）
# sed -i '/customized in this file/a net.netfilter.nf_conntrack_max=165535' package/base-files/files/etc/sysctl.conf
# 清理原因：网络与 conntrack 参数统一改为 sysctl.patch 管理（含 nf_conntrack_max 及超时/socket 参数），避免重复配置

#修复NAT回流
#sed -i '/customized in this file/a net.bridge.bridge-nf-call-arptables=0' package/base-files/files/etc/sysctl.conf
#sed -i '/customized in this file/a net.bridge.bridge-nf-call-ip6tables=0' package/base-files/files/etc/sysctl.conf
#sed -i '/customized in this file/a net.bridge.bridge-nf-call-iptables=0' package/base-files/files/etc/sysctl.conf

#PVE VirtIO半虚拟网卡状态页显示半双工修改
sed -i '/exit 0/i ethtool -s eth0 speed 2500 duplex full\nethtool -s eth1 speed 2500 duplex full' package/base-files/files/etc/rc.local

# 修复procps-ng-top导致首页cpu使用率无法获取
sed -i 's#top -n1#\/bin\/busybox top -n1#g' feeds/luci/modules/luci-base/root/usr/share/rpcd/ucode/luci

# 设置ttyd免帐号登录
#uci set ttyd.@ttyd[0].command='/bin/login -f root'
#uci commit ttyd

# MSD组播转换luci
#rm -rf feeds/luci/applications/luci-app-msd_lite
#git clone https://github.com/lwb1978/luci-app-msd_lite package/luci-app-msd_lite

# 替换udpxy为修改版，解决组播源数据有重复数据包导致的花屏和马赛克问题
#rm -rf feeds/packages/net/udpxy/Makefile
#cp -f ${GITHUB_WORKSPACE}/patches/25.12/udpxy/Makefile feeds/packages/net/udpxy/
# 修改 udpxy 菜单名称为大写
#sed -i 's#_(\"udpxy\")#_(\"UDPXY\")#g' feeds/luci/applications/luci-app-udpxy/luasrc/controller/udpxy.lua

# 添加rtp2httpd
rm -rf feeds/packages/net/rtp2httpd
rm -rf feeds/luci/applications/luci-app-rtp2httpd
git clone --depth=1 -b main https://github.com/stackia/rtp2httpd rtp2httpd_tmp
rm -rf package/rtp2httpd-openwrt
mv rtp2httpd_tmp/openwrt-support package/rtp2httpd-openwrt
rm -rf rtp2httpd_tmp
mv package/rtp2httpd-openwrt/rtp2httpd/Makefile.versioned package/rtp2httpd-openwrt/rtp2httpd/Makefile
mv package/rtp2httpd-openwrt/luci-app-rtp2httpd/Makefile.versioned package/rtp2httpd-openwrt/luci-app-rtp2httpd/Makefile
echo "" >> .config  # 添加一个空行(确保正确换行)
echo "CONFIG_PACKAGE_luci-app-rtp2httpd=y" >> .config
echo "CONFIG_PACKAGE_rtp2httpd=y" >> .config
echo "添加 rtp2httpd 流媒体转发服务器"

# uwsgi - fix timeout
sed -i '$a cgi-timeout = 600' feeds/packages/net/uwsgi/files-luci-support/luci-*.ini
sed -i '/limit-as/c\limit-as = 5000' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
# disable error log
sed -i "s/procd_set_param stderr 1/procd_set_param stderr 0/g" feeds/packages/net/uwsgi/files/uwsgi.init

# uwsgi - performance
sed -i 's/threads = 1/threads = 2/g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
sed -i 's/processes = 3/processes = 4/g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
sed -i 's/cheaper = 1/cheaper = 2/g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini

# rpcd - fix timeout
sed -i 's/option timeout 30/option timeout 60/g' package/system/rpcd/files/rpcd.config
sed -i 's#20) \* 1000#60) \* 1000#g' feeds/luci/modules/luci-base/htdocs/luci-static/resources/rpc.js

### 插件切换到指定版本
echo "开始执行切换插件到指定版本"

# 移除要替换的包
rm -rf feeds/luci/applications/luci-app-mosdns
rm -rf feeds/packages/net/{alist,adguardhome,mosdns,xray*,v2ray*,sing-box,smartdns}
rm -rf feeds/packages/utils/v2dat

# Golang 1.27
rm -rf feeds/packages/lang/golang
git clone --depth=1 https://github.com/sbwml/packages_lang_golang -b 27.x feeds/packages/lang/golang

# Rust
rm -rf feeds/packages/lang/rust
git clone https://github.com/sbwml/packages_lang_rust feeds/packages/lang/rust

# Node - prebuilt
rm -rf feeds/packages/lang/node
git clone https://github.com/sbwml/feeds_packages_lang_node feeds/packages/lang/node -b packages-25.12

# VNT 简便高效的异地组网、内网穿透工具
merge_folder main https://github.com/lmq8267/luci-app-vnt package/new luci-app-vnt vnt vnts

# MosDNS
rm -rf feeds/small/mosdns
rm -rf feeds/small/luci-app-mosdns
git clone https://github.com/sbwml/luci-app-mosdns -b v5 package/new/mosdns
echo "MosDNS 插件切换完成"

# SmartDNS
rm -rf feeds/luci/applications/luci-app-smartdns
rm -rf feeds/kenzo/luci-app-smartdns
git clone https://github.com/lwb1978/luci-app-smartdns package/luci-app-smartdns
# 替换immortalwrt 软件仓库smartdns版本为官方最新版
rm -rf feeds/packages/net/smartdns
rm -rf feeds/kenzo/smartdns
# cp -rf ${GITHUB_WORKSPACE}/patch/smartdns package/
git clone https://github.com/smdx/openwrt-smartdns package/smartdns
#修复 smartdns 依赖：添加 +zlib
#sed -i 's/DEPENDS:=+libpthread +libopenssl +libatomic/DEPENDS:=+libpthread +libopenssl +libatomic +zlib/' package/smartdns/Makefile
# 添加 smartdns-ui
# echo "CONFIG_PACKAGE_luci-app-smartdns_INCLUDE_smartdns_ui=y" >> .config
# echo "CONFIG_PACKAGE_smartdns-ui=y" >> .config

# openssl Enable QUIC and KTLS support
# echo "CONFIG_OPENSSL_WITH_QUIC=y" >> .config
# echo "CONFIG_OPENSSL_WITH_KTLS=y" >> .config
echo "SmartDNS 插件切换完成"

# ------------------PassWall 科学上网--------------------------
# 移除 openwrt feeds 自带的app
rm -rf feeds/luci/applications/luci-app-passwall
rm -rf feeds/small/luci-app-passwall
rm -rf feeds/small/luci-app-passwall2
# rm -rf feeds/helloworld/luci-app-passwall
# rm -rf feeds/helloworld/luci-app-passwall2
merge_folder main https://github.com/Openwrt-Passwall/openwrt-passwall package/new luci-app-passwall
merge_folder main https://github.com/Openwrt-Passwall/openwrt-passwall2 package/new luci-app-passwall2
# 修改源码DHCP缓存重置操作
sed -i 's/if not _flag and dnsmasq_noresolv == "1" then/if not _flag and dnsmasq_noresolv == "0" then/' package/new/luci-app-passwall/root/usr/share/passwall/helper_dnsmasq.lua
# PW New Dnsmasq 防火墙重定向修改为默认关闭
# sed -i 's/local RUN_NEW_DNSMASQ=1/local RUN_NEW_DNSMASQ=0/' feeds/small/luci-app-passwall/root/usr/share/passwall/app.sh
#
# git clone -b luci-smartdns-dev --single-branch https://github.com/lwb1978/openwrt-passwall package/passwall-luci
# git clone --depth=1 https://github.com/xiaorouji/openwrt-passwall package/luci-app-passwall
# git clone --depth=1 https://github.com/xiaorouji/openwrt-passwall2 package/luci-app-passwall2
# ------------------------------------------------------------
# sing-box-1.12.0 with_ech error fix
# sed -i '/config SING_BOX_WITH_ECH/,+3d' feeds/small/sing-box/Makefile
# sed -i '/CONFIG_SING_BOX_WITH_ECH/d' feeds/small/sing-box/Makefile
echo "PassWall 插件切换完成"

#Nikki Mihomo
rm -rf feeds/small/nikki
rm -rf feeds/small/luci-app-nikki
# rm -rf feeds/helloworld/mihomo-alpha
# rm -rf feeds/helloworld/mihomo-meta
# rm -rf feeds/helloworld/nikki
# rm -rf feeds/helloworld/luci-app-nikki
merge_folder main https://github.com/nikkinikki-org/OpenWrt-nikki package/new mihomo-alpha nikki luci-app-nikki
echo "" >> .config  # 添加一个空行(确保正确换行)
echo "CONFIG_PACKAGE_nikki=y" >> .config
echo "CONFIG_PACKAGE_luci-app-nikki=y" >> .config
bash "${GITHUB_WORKSPACE}/scripts/update_mihomo_alpha.sh"  #Update mihomo-alpha to latest Alpha commit
echo "Nikki Mihomo 插件操作完成"

#Nikki-rs Mihomo
# merge_folder main https://github.com/CHKayanami/OpenWrt-nikki-rs package/new nikki-rs luci-app-nikki-rs
# echo "" >> .config  # 添加一个空行(确保正确换行)
# echo "CONFIG_PACKAGE_nikki-rs=y" >> .config
# echo "CONFIG_PACKAGE_luci-app-nikki-rs=y" >> .config
# echo "Nikki-rs Mihomo 插件操作完成"

# Fixed gcc15 build failure of shadowsocksr-libev plugin in the small repo.
diy_p1_sh="${GITHUB_WORKSPACE:-.}/${DIY_P1_SH:?DIY_P1_SH 未设置}"
src_dir="${GITHUB_WORKSPACE:-.}/openwrt/feeds/small/shadowsocksr-libev/src"
check_c="${src_dir}/server/check.c"
patch_file="${RUNNER_TEMP:-/tmp}/shadowsocksr-fix-signal.patch"

if grep -Eq "^[[:space:]]*sed[[:space:]]+-i[[:space:]]+'2isrc-git small https://github\.com/kenzok8/small'[[:space:]]+feeds\.conf\.default([[:space:]]|$)" "$diy_p1_sh"; then
  cat > "$patch_file" <<'PATCH'
--- a/server/check.c
+++ b/server/check.c
@@ -24,2 +24,3 @@
-static void alarm_func()
+static void alarm_func(int signo)
 {
+    (void)signo;
PATCH

  if grep -Fq 'static void alarm_func(int signo)' "$check_c"; then
    echo "shadowsocksr signal handler 已修复，跳过"
  else
    patch --forward -p1 -d "$src_dir" < "$patch_file"
  fi
else
  echo "跳过：${DIY_P1_SH} 中对应 sed 行已注释或不存在"
fi

# ppp - 2.5.0
#rm -rf package/network/services/ppp
#git clone https://github.com/sbwml/package_network_services_ppp package/network/services/ppp
#echo "ppp 插件切换完成"


# Lukcy大吉 (kenzo rm命令行注释即使用kenzo feeds仓库源)
#rm -rf feeds/kenzo/luci-app-lucky
#merge_folder main https://github.com/sirpdboy/luci-app-lucky package/new lucky luci-app-lucky
#merge_folder main https://github.com/AspirantH/luci-app-lucky package/new lucky luci-app-lucky
### git clone https://github.com/gdy666/luci-app-lucky.git package/lucky-packages
echo "CONFIG_PACKAGE_luci-app-lucky=y" >> .config
echo "Lukcy 插件操作完成"

# 移动 WOL 到 “网络” 子菜单
sed -i 's/services/network/g' feeds/luci/applications/luci-app-wol/root/usr/share/luci/menu.d/luci-app-wol.json

# luci-app-wrtbwmon拉取插件
#merge_folder main https://github.com/kenzok8/jell package/new luci-app-wrtbwmon wrtbwmon
#sed -i 's/network/status/g' package/new/luci-app-wrtbwmon/root/usr/share/luci/menu.d/luci-app-wrtbwmon.json
#sed -i '1,$c\
#{\
#	"protocol": "ipv4",\
#	"interval": "2",\
#	"showColumns": [\
#		"thClient",\
#		"thDownload",\
#		"thUpload",\
#		"thTotalDown",\
#		"thTotalUp",\
#		"thTotal"\
#	],\
#	"showZero": true,\
#	"useBits": false,\
#	"useMultiple": "1000",\
#	"useDSL": false,\
#	"upstream": "100",\
#	"downstream": "100",\
#	"hideMACs": [\
#		"00:00:00:00:00:00"\
#	]\
#}' package/new/luci-app-wrtbwmon/root/etc/luci-wrtbwmon.conf

#echo "luci-app-wrtbwmon 插件拉取完成"

# LuCI Bandix流量监控
merge_folder main https://github.com/timsaya/openwrt-bandix package/new openwrt-bandix
merge_folder main https://github.com/timsaya/luci-app-bandix package/new luci-app-bandix
sed -i 's/network/status/g' package/new/luci-app-bandix/root/usr/share/luci/menu.d/luci-app-bandix.json
echo "" >> .config  # 添加一个空行(确保正确换行)
echo "CONFIG_PACKAGE_bandix=y" >> .config
echo "CONFIG_PACKAGE_luci-app-bandix=y" >> .config
echo "CONFIG_PACKAGE_luci-i18n-bandix-zh-cn=y" >> .config
#
# LuCI Bandix Plus流量监控
# merge_folder main https://github.com/timsaya/openwrt-bandix-plus package/new openwrt-bandix-plus
# merge_folder main https://github.com/timsaya/luci-app-bandix-plus package/new luci-app-bandix-plus
# sed -i 's/network/status/g' package/new/luci-app-bandix-plus/root/usr/share/luci/menu.d/luci-app-bandix-plus.json
# echo "" >> .config  # 添加一个空行(确保正确换行)
# echo "CONFIG_PACKAGE_bandix-plus=y" >> .config
# echo "CONFIG_PACKAGE_luci-app-bandix-plus=y" >> .config
echo "LuCI Bandix or Plus流量监控 插件拉取完成"


# vim - fix E1187: Failed to source defaults.vim
pushd feeds/packages
	vim_ver=$(cat utils/vim/Makefile | grep -i "PKG_VERSION:=" | awk 'BEGIN{FS="="};{print $2}' | awk 'BEGIN{FS=".";OFS="."};{print $1,$2}')
	[ "$vim_ver" = "9.1" ] && {
		echo "修复 vim E1187 的错误"
		# curl -s https://github.com/openwrt/packages/commit/699d3fbee266b676e21b7ed310471c0ed74012c9.patch | patch -p1
		patch -p1 < ${GITHUB_WORKSPACE}/patches/vim/0001-vim-fix-renamed-defaults-config-file.patch
	}
popd

# 修复编译时提示 freeswitch 缺少 libpcre 依赖
sed -i 's/+libpcre \\$/+libpcre2 \\/g' package/feeds/telephony/freeswitch/Makefile

# private gitea
export gitea=git.cooluc.com
# script url
export mirror=https://init.cooluc.com
# github mirror
export github="github.com"

# Patch FireWall 4
# Firewall4
# 防火墙4添加自定义nft命令支持
# curl -s https://$mirror/openwrt/patches/25.12/firewall4/100-openwrt-firewall4-add-custom-nft-command-support.patch | patch -p1
patch -p1 < ${GITHUB_WORKSPACE}/patches/25.12/firewall4/100-openwrt-firewall4-add-custom-nft-command-support.patch

pushd feeds/luci
	# 防火墙4添加自定义nft命令选项卡
	# curl -s https://$mirror/openwrt/patches/25.12/firewall4/luci-24.10/0004-luci-add-firewall-add-custom-nft-rule-support.patch | patch -p1
	patch -p1 < ${GITHUB_WORKSPACE}/patches/25.12/firewall4/0004-luci-add-firewall-add-custom-nft-rule-support.patch

	# 状态-防火墙页面去掉iptables警告，并添加nftables、iptables标签页
	# curl -s https://$mirror/openwrt/patch/luci/0004-luci-mod-status-firewall-disable-legacy-firewall-rul.patch | patch -p1
	patch -p1 < ${GITHUB_WORKSPACE}/patches/25.12/firewall4/0004-luci-mod-status-firewall-disable-legacy-firewall-rul.patch

	# luci-app-package-manager 支持安装上传的无签名APK
	patch -p1 < ${GITHUB_WORKSPACE}/patches/25.12/luci-app-package-manager/0001-luci-app-package-manager-support-installing-uploaded.patch
popd

# 补充 firewall4 luci 中文翻译
cat >> "feeds/luci/applications/luci-app-firewall/po/zh_Hans/firewall.po" <<-EOF
	
	msgid ""
	"Custom rules allow you to execute arbitrary nft commands which are not "
	"otherwise covered by the firewall framework. The rules are executed after "
	"each firewall restart, right after the default ruleset has been loaded."
	msgstr ""
	"自定义规则允许您执行不属于防火墙框架的任意 nft 命令。每次重启防火墙时，"
	"这些规则在默认规则运行后立即执行。"
	
	msgid ""
	"Applicable to internet environments where the router is not assigned an IPv6 prefix, "
	"such as when using an upstream optical modem for dial-up."
	msgstr ""
	"适用于路由器未分配 IPv6 前缀的情况，例如上游使用光猫拨号时。"
	
	msgid "NFtables Firewall"
	msgstr "NFtables 防火墙"
	
	msgid "IPtables Firewall"
	msgstr "IPtables 防火墙"
EOF

echo "Firewall4 防火墙操作完成"

# 精简 UPnP 菜单名称
sed -i 's#\"title\": \"UPnP IGD \& PCP\"#\"title\": \"UPnP\"#g' feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json
# 移动 UPnP 到 “网络” 子菜单
sed -i 's/services/network/g' feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json

## GCC Optimization level -O3
#curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/target-modify_for_x86_64.patch | patch -p1

## Patch Source
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0001-tools-add-upx-tools.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0002-rootfs-add-upx-compression-support.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0003-rootfs-add-r-w-permissions-for-UCI-configuration-fil.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0004-rootfs-Add-support-for-local-kmod-installation-sourc.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0005-kernel-Add-support-for-llvm-clang-compiler.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0006-build-kernel-add-out-of-tree-kernel-config.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0007-include-kernel-add-miss-config-for-linux-6.11.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0008-meson-add-platform-variable-to-cross-compilation-fil.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0009-tools-squashfs4-enable-lz4-zstd-compression-support.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0010-kernel-add-PREEMPT_RT-support-for-aarch64-x86_64.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0011-config-include-image-add-support-for-squashfs-zstd-c.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0012-include-kernel-Always-collect-module-symvers.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0013-toolchain-gcc-add-support-for-GCC-16.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0014-tools-mold-update-to-2.41.0.patch | patch -p1
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/generic-25.12/0015-tools-build-lz4-by-default.patch | patch -p1

## perf
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/openwrt-6.x/musl/990-add-typedefs-for-Elf64_Relr-and-Elf32_Relr.patch > toolchain/musl/patches/990-add-typedefs-for-Elf64_Relr-and-Elf32_Relr.patch
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/openwrt-6.x/perf/Makefile > package/devel/perf/Makefile

## libpfring
rm -rf feeds/packages/libs/libpfring
mkdir -p feeds/packages/libs/libpfring/patches
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/packages-patches/libpfring/Makefile > feeds/packages/libs/libpfring/Makefile
pushd feeds/packages/libs/libpfring/patches
  curl -Os https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/packages-patches/libpfring/patches/0001-fix-cross-compiling.patch
  curl -Os https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/packages-patches/libpfring/patches/100-fix-compilation-warning.patch
  curl -Os https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/packages-patches/libpfring/patches/900-fix-linux-6.6.patch
  curl -Os https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/packages-patches/libpfring/patches/901-fix-build-for-linux-6.17.patch
  curl -Os https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/packages-patches/libpfring/patches/902-fix-build-for-linux-6.18.patch
popd

# sqm-scripts
curl -s https://raw.githubusercontent.com/smdx/X86_64-Actions/refs/heads/main/patches/25.12/sqm-scripts/Makefile > feeds/packages/net/sqm-scripts/Makefile

# Realtek driver - R8168 & R8125 & R8126 & R8152 & R8101
# rm -rf package/kernel/{r8168,r8152,r8101,r8125,r8126}
# git clone https://$github/sbwml/package_kernel_r8168 package/kernel/r8168
# git clone https://$github/sbwml/package_kernel_r8152 package/kernel/r8152
# git clone https://$github/sbwml/package_kernel_r8101 package/kernel/r8101
# git clone https://$github/sbwml/package_kernel_r8125 package/kernel/r8125
# git clone https://$github/sbwml/package_kernel_r8126 package/kernel/r8126

echo "插件自定义操作执行完毕"

# 添加主题
# argon
rm -rf feeds/kenzo/luci-app-argon-config
rm -rf feeds/kenzo/luci-theme-argon
rm -rf feeds/luci/themes/luci-theme-argon
merge_folder openwrt-25.12 https://github.com/sbwml/luci-theme-argon package/new luci-app-argon-config luci-theme-argon
# argon登录框居中(4K屏)
sed -i '/\.login-page \.login-container/,/}/ s/margin-left: 5%;/margin-left: 40%;/' package/new/luci-theme-argon/htdocs/luci-static/argon/css/cascade.css
# 更换背景图
rm -rf package/new/luci-theme-argon/htdocs/luci-static/argon/img/bg.webp
cp -f ${GITHUB_WORKSPACE}/patches/theme/bg.webp package/new/luci-theme-argon/htdocs/luci-static/argon/img/
echo "添加主题操作完成"

# git clone https://github.com/xiaoqingfengATGH/luci-theme-infinityfreedom.git package/luci-theme-infinityfreedom
# git clone https://github.com/Leo-Jo-My/luci-theme-opentomcat.git package/luci-theme-opentomcat

# 取消自添加主题的默认设置
# find package/luci-theme-*/* -type f -name '*luci-theme-*' -print -exec sed -i '/set luci.main.mediaurlbase/d' {} \;

# 设置默认主题
# default_theme='Argon'
# sed -i "s/bootstrap/$default_theme/g" feeds/luci/modules/luci-base/root/etc/config/luci

# 修正部分从第三方仓库拉取的软件 Makefile 路径问题
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/luci.mk/$(TOPDIR)\/feeds\/luci\/luci.mk/g' {} \; 
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/lang\/golang\/golang-package.mk/$(TOPDIR)\/feeds\/packages\/lang\/golang\/golang-package.mk/g' {} \; 
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/lang\/rust\/rust-package.mk/$(TOPDIR)\/feeds\/packages\/lang\/rust\/rust-package.mk/g' {} \; 
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/PKG_SOURCE_URL:=@GHREPO/PKG_SOURCE_URL:=https:\/\/github.com/g' {} \; 
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/PKG_SOURCE_URL:=@GHCODELOAD/PKG_SOURCE_URL:=https:\/\/codeload.github.com/g' {} \; 

#echo 'refresh feeds'
#./scripts/feeds update -a
#./scripts/feeds install -a

echo "========================="
echo " DIY2 配置完成……"