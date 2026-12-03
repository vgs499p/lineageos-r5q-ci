# Flashing LineageOS 23.2 on the Galaxy S10 Lite (r5q, SM-G770F)

> **Unofficial, untested build.** It has never booted on real hardware. Expect bugs
> (camera, fingerprint, NFC and display are the most likely), and be ready to go back
> to stock. Unlocking the bootloader **permanently trips Knox**: Samsung Pay, Secure
> Folder and Samsung Health may stop working for good, even after going back to stock.

Release: <https://github.com/vgs499p/lineageos-r5q-ci/releases/tag/lineage-r5q-20261203-0407>

## What you need

- A PC. On Windows: [Samsung USB drivers](https://developer.samsung.com/android-usb-driver) and Odin 3.14+.
  On Linux or macOS: [Heimdall](https://git.sr.ht/~grimler/Heimdall) 2.0+.
- [Android platform-tools](https://developer.android.com/tools/releases/platform-tools) (`adb`).
- A good USB-C cable, and the phone charged above 50 %.
- From the release: the `lineage-…-r5q.zip`, `recovery.img`, `vbmeta.img`, `dtbo.img`,
  `boot.img` (kept as a spare), and `SHA256SUMS`.
- The stock firmware **G770FXXS9HXA1** for your region, from SamFw, Frija or Bifrost.
  The vendor blobs in this build come from that version. Keep it: it's your way back.

Check the downloads first:

```sh
sha256sum -c SHA256SUMS
```

## 1. Back up

Everything on the phone is erased **twice**: once by the bootloader unlock and once by
the format in recovery. Copy off your photos, WhatsApp backup, 2FA codes and so on.

## 2. Get onto the matching stock firmware

If the phone isn't already on `G770FXXS9HXA1` (Settings → About phone → Software
information → Baseband version), flash that firmware with Odin first: BL, AP, CP and
`HOME_CSC` to keep data, or `CSC` for a clean start. Boot it once.

## 3. Unlock the bootloader

1. Settings → About phone → Software information → tap **Build number** 7 times.
2. Settings → Developer options → turn on **OEM unlocking**. If the toggle is missing,
   connect to Wi-Fi, check for updates once, set the date back to automatic, and wait.
   Some units only show it after a few days online.
3. Power off. Hold **Volume Up + Volume Down** and plug in the USB cable connected to the
   PC. In the warning screen, **long-press Volume Up** to open the unlock screen, then
   confirm with Volume Up. The phone wipes itself and reboots.
4. Go through setup **with Wi-Fi on**. Skip the Google account. Enable Developer options
   again and make sure **OEM unlocking is on and greyed out**. If it isn't, the bootloader
   (KG/RMM state) will reject custom images. Stay online for a while and check again.

## 4. Flash recovery, vbmeta and dtbo

The phone has to be in **Download mode**: power off, then hold Volume Up + Volume Down
while you plug in the cable, then short-press Volume Up.

**Odin (Windows):** pack the images into one tar. Git Bash, WSL or 7-Zip can do it:

```sh
tar --format=ustar -cf r5q-lineage-recovery.tar recovery.img vbmeta.img dtbo.img
```

Load the tar in the **AP** slot. In Options, **untick Auto Reboot**. Click Start and wait
for PASS.

**Heimdall (Linux/macOS):**

```sh
heimdall flash --RECOVERY recovery.img --VBMETA vbmeta.img --DTBO dtbo.img --no-reboot
```

## 5. Boot straight into Lineage recovery

Do this **without letting stock Android boot**, or it may restore the stock recovery:

1. Hold **Volume Down + Power** until the screen goes black (about 7 s).
2. Right away, switch to **Volume Up + Power**, with the USB cable still connected to the
   PC, and hold until the LineageOS recovery appears.

If stock Android boots instead, go back to step 4.

## 6. Install LineageOS

In Lineage recovery (Volume keys move, Power selects):

1. **Factory reset → Format data / factory reset** → confirm. This removes Samsung's
   encryption, and Lineage can't boot without it.
2. Go back, then **Apply update → Apply from ADB**. On the PC:
   ```sh
   adb sideload lineage-23.2-20261203-UNOFFICIAL-r5q.zip
   ```
   The build is signed with test keys, so recovery warns about the signature. Choose
   **Yes** to continue. `adb` stopping at about 47 % (or reporting "Total xfer: 1.00x")
   is normal.
3. **Optional, Google apps:** before the first boot, choose **Advanced → Reboot to
   recovery**, then sideload a GApps package for **Android 16 / arm64**, such as
   MindTheGapps 16. Do it now: adding GApps after the first boot needs another data format.
4. **Reboot system now.** The first boot can take 5–10 minutes.

## If it doesn't boot

This is the part I can fix, but I need logs. Without them it's guesswork.

- **Bootloop or stuck at the logo for more than 15 min:** force it back into recovery
  (step 5). In Lineage recovery, turn on **Advanced → Enable ADB**, then on the PC:
  ```sh
  adb shell ls /sys/fs/pstore/
  adb pull /sys/fs/pstore/ pstore/
  adb shell dmesg > dmesg-recovery.txt
  ```
  `console-ramoops*` in `pstore/` is the kernel log of the boot that failed.
- **Boots, but something is broken:** turn on Developer options → USB debugging, then:
  ```sh
  adb logcat -b all -d > logcat.txt
  adb shell dmesg > dmesg.txt      # may need: adb root first (userdebug build)
  ```
- **Recovery won't flash or start:** note the exact red text on the Download-mode screen,
  for example `Only official released binaries are allowed`. That means the KG state
  from step 3.4.

Send the files, plus a note on what you saw, and I'll trace the cause.

## Going back to stock

Download mode → Odin → flash the full `G770FXXS9HXA1` firmware with BL, AP, CP and
**CSC** (not HOME_CSC, because the data partition format has changed). The bootloader
stays unlocked, and Knox stays tripped.

## Updating to a newer build later

Lineage recovery → Apply update → Apply from ADB → sideload the new zip. No format is
needed unless the release notes say so. If a release ships a new `recovery.img`, flash it
first (step 4).
