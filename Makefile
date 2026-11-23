include $(TOPDIR)/rules.mk

PKG_NAME:=server-monitor
PKG_VERSION:=1.0
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/server-monitor
        DEPENDS:=+lua +libubus-lua +libuci-lua +luasocket
        SECTION:=utils
        CATEGORY:=Utilities
        TITLE:=OpenVPN server monitor
endef

define Build/Compile
endef

define Package/server-monitor/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./files/server-monitor.lua $(1)/usr/bin/server-monitor
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/server-monitor.init $(1)/etc/init.d/server-monitor

endef

$(eval $(call BuildPackage,server-monitor))
