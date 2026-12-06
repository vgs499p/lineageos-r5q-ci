#
# Motorola Xoom Wi-Fi (wingray), NVIDIA Tegra 2 (T20), mainline kernel
#
# Minimal tree for the first CI runs. Partition sizes come from the owner's tablet (32 GB
# MZ605, bootloader 1049); graphics, HALs and sepolicy come later.
# Layout follows the Galaxy Note II mainline port (schlosserleo/n7100-los24).

DEVICE_PATH := device/motorola/wingray

# Architecture. Tegra 2 has no NEON: this becomes armv7-a (vfpv3-d16) once the Soong patch
# that brings the non-NEON variant back is in place.
TARGET_ARCH := arm
TARGET_ARCH_VARIANT := armv7-a-neon
TARGET_CPU_ABI := armeabi-v7a
TARGET_CPU_ABI2 := armeabi
TARGET_CPU_VARIANT := cortex-a9
TARGET_CPU_SMP := true

# Platform
TARGET_BOARD_PLATFORM := tegra
TARGET_BOOTLOADER_BOARD_NAME := wingray
TARGET_NO_BOOTLOADER := true
TARGET_NO_RADIOIMAGE := true

# Kernel: xoom-linux mainline, built outside the tree, zImage (xz) with the DTB appended.
# The placeholder is replaced by the real kernel later.
TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/kernel/zImage-dtb
BOARD_KERNEL_BASE := 0x10000000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_KERNEL_IMAGE_NAME := zImage
BOARD_BOOT_HEADER_VERSION := 0
BOARD_MKBOOTIMG_ARGS := --header_version $(BOARD_BOOT_HEADER_VERSION)

# Partition layout. The Tegra partition table (at the end of the eMMC, found through the
# bootloader's gpt_sector= argument) is never rewritten. Instead the kernel takes the layout from
# blkdevparts= (CONFIG_CMDLINE_PARTITION=y): p1-p9 at their stock offsets, then the stock
# userdata area (p10, 28.2 GiB) split into super, metadata and a new userdata. Partition numbers
# p1-p9 stay the same, so the bootloader still finds boot and recovery. Flashing the stock
# userdata image restores the original layout. eMMC = mmc0 (sdmmc4, c8000600.mmc).
# Offsets were read from /sys/block/mmcblk0/mmcblk0p*/start in TWRP.
WINGRAY_BLKDEVPARTS := mmcblk0:3M@27M(ebb),2M@30M(pdsb),2M@32M(misc),4M@34M(logo.bin),2M@38M(kpanic),12M@40M(recovery),8M@52M(boot),1024M@60M(system_stock),512M@1084M(cache),3072M@1596M(super),16M@4668M(metadata),26363392K@4684M(userdata)
BOARD_KERNEL_CMDLINE := blkdevparts=$(WINGRAY_BLKDEVPARTS) androidboot.boot_devices=c8000600.mmc
BOARD_RAMDISK_USE_XZ := true

# Recovery
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/fstab.wingray
TARGET_RECOVERY_PIXEL_FORMAT := BGRX_8888

# Partitions (sizes in bytes)
BOARD_FLASH_BLOCK_SIZE := 4096
BOARD_BOOTIMAGE_PARTITION_SIZE := 8388608
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 12582912
BOARD_CACHEIMAGE_PARTITION_SIZE := 536870912
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_USERDATAIMAGE_PARTITION_SIZE := 26996113408
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_USES_METADATA_PARTITION := true
TARGET_USERIMAGES_USE_EXT4 := true

# Dynamic partitions: 3 GiB super, minus 4 MiB for its metadata
BOARD_SUPER_PARTITION_SIZE := 3221225472
BOARD_SUPER_PARTITION_GROUPS := wingray_dynamic_partitions
BOARD_WINGRAY_DYNAMIC_PARTITIONS_SIZE := 3217031168
BOARD_WINGRAY_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
TARGET_COPY_OUT_VENDOR := vendor

# VINTF
DEVICE_MANIFEST_FILE := $(DEVICE_PATH)/manifest.xml

BUILD_BROKEN_DUP_RULES := true
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
