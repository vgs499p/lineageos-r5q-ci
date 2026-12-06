PRODUCT_CHARACTERISTICS := tablet
PRODUCT_USE_DYNAMIC_PARTITIONS := true
PRODUCT_AAPT_CONFIG := normal large xlarge mdpi hdpi
PRODUCT_AAPT_PREF_CONFIG := mdpi

PRODUCT_COPY_FILES += \
    device/motorola/wingray/rootdir/fstab.wingray:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.wingray \
    device/motorola/wingray/rootdir/fstab.wingray:$(TARGET_COPY_OUT_RAMDISK)/fstab.wingray
