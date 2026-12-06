#
# Motorola Xoom Wi-Fi (wingray, MZ604; also MZ605 on MZ604 software), Tegra 2, mainline kernel
#
# Android Go, 32-bit only, Wi-Fi-only tablet.
PRODUCT_TYPE := go
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/go_defaults.mk)
$(call inherit-product, vendor/lineage/config/common_mini_tablet_wifionly.mk)

$(call inherit-product, device/motorola/wingray/device.mk)

PRODUCT_DEVICE := wingray
PRODUCT_NAME := lineage_wingray
PRODUCT_BRAND := motorola
PRODUCT_MANUFACTURER := motorola
PRODUCT_MODEL := Xoom

TARGET_SCREEN_HEIGHT := 800
TARGET_SCREEN_WIDTH := 1280
TARGET_BOOTANIMATION_HALF_RES := true
