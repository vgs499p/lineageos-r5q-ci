#
# Motorola Xoom Wi-Fi (wingray), NVIDIA Tegra 2 (T20), mainline kernel
#
# Minimal tree for the first CI runs (Soong/Kati analysis memory). Partition sizes are
# placeholders until the tablet's real layout is read; graphics, HALs and sepolicy come later.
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
BOARD_RAMDISK_USE_XZ := true

# Recovery
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/fstab.wingray
TARGET_RECOVERY_PIXEL_FORMAT := BGRX_8888

# Partitions (placeholders)
BOARD_FLASH_BLOCK_SIZE := 4096
BOARD_BOOTIMAGE_PARTITION_SIZE := 8388608
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 8388608
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 2147483648
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_PARTITION_SIZE := 536870912
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_USERDATAIMAGE_PARTITION_SIZE := 8589934592
TARGET_COPY_OUT_VENDOR := vendor
TARGET_USERIMAGES_USE_EXT4 := true
BOARD_USES_METADATA_PARTITION := true

# VINTF
DEVICE_MANIFEST_FILE := $(DEVICE_PATH)/manifest.xml

BUILD_BROKEN_DUP_RULES := true
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
