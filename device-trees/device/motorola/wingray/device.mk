# Xoom shipped Android 3.0; this port starts at API 35 for the purposes of the build checks.
PRODUCT_SHIPPING_API_LEVEL := 35

PRODUCT_CHARACTERISTICS := tablet
PRODUCT_AAPT_CONFIG := normal large xlarge mdpi hdpi
PRODUCT_AAPT_PREF_CONFIG := mdpi

PRODUCT_COPY_FILES += \
    device/motorola/wingray/rootdir/fstab.wingray:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.wingray \
    device/motorola/wingray/rootdir/fstab.wingray:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.wingray
