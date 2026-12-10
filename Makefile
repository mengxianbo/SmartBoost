include $(TOPDIR)/rules.mk

LUCI_TITLE:=LuCI support for SmartBoost adaptive system tuning
LUCI_DEPENDS:=+luci-base +uci +jsonfilter
LUCI_PKGARCH:=all

PKG_NAME:=luci-app-smartboost
PKG_VERSION:=0.1.0
PKG_RELEASE:=6
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-smartboost
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=$(LUCI_TITLE)
  DEPENDS:=$(LUCI_DEPENDS)
  PKGARCH:=all
endef

define Package/luci-app-smartboost/description
 Adaptive OpenWrt system detection and reversible performance tuning.
endef

define Build/Compile
endef

define Package/luci-app-smartboost/install
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/view/smartboost
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_DIR) $(1)/usr/lib/smartboost
	$(INSTALL_DATA) ./luasrc/controller/smartboost.lua $(1)/usr/lib/lua/luci/controller/smartboost.lua
	$(INSTALL_DATA) ./luasrc/view/smartboost/status.htm $(1)/usr/lib/lua/luci/view/smartboost/status.htm
	$(INSTALL_CONF) ./root/etc/config/smartboost $(1)/etc/config/smartboost
	$(INSTALL_BIN) ./root/etc/init.d/smartboost $(1)/etc/init.d/smartboost
	$(INSTALL_BIN) ./root/etc/uci-defaults/90-smartboost $(1)/etc/uci-defaults/90-smartboost
	$(INSTALL_BIN) ./root/usr/sbin/smartboost $(1)/usr/sbin/smartboost
	$(INSTALL_DATA) ./root/usr/lib/smartboost/detect.sh $(1)/usr/lib/smartboost/detect.sh
	$(INSTALL_DATA) ./root/usr/lib/smartboost/optimizer.sh $(1)/usr/lib/smartboost/optimizer.sh
	$(INSTALL_DATA) ./root/usr/lib/smartboost/rollback.sh $(1)/usr/lib/smartboost/rollback.sh
	$(INSTALL_DATA) ./root/usr/lib/smartboost/performance.sh $(1)/usr/lib/smartboost/performance.sh
	$(INSTALL_DATA) ./root/usr/lib/smartboost/benchmark.sh $(1)/usr/lib/smartboost/benchmark.sh
endef

$(eval $(call BuildPackage,luci-app-smartboost))
