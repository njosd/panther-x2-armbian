# Panther X2 general Linux 6.18.67 Ethernet validation boot script.
# Mixed boot chain: existing eMMC SPL prerequisite -> TF U-Boot proper ->
# kernel Image, initramfs and native Panther X2 DTB from TF PANTHER_BOOT.
# This script only loads the payload and starts Linux. It does not save or
# modify U-Boot environment, mount eMMC, or configure/transmit network traffic.

setenv bootargs 'console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init'

echo "Panther X2 general Linux 6.18.67 Ethernet validation (PREPARE-ONLY)"
echo "Loading kernel, initramfs and native Panther X2 DTB from TF boot partition."
echo "No automatic eth0-up, EEE change, DHCP, ARP, ping or test-frame transmission."

if mmc dev 1; then
    if load mmc 1:1 0x00280000 /Image; then
        echo "Linux Image loaded at 0x00280000."
        if load mmc 1:1 0x0a200000 /uInitrd; then
            echo "Interactive initramfs loaded at 0x0a200000."
            if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
                echo "Native Panther X2 DTB loaded at 0x0a100000."
                echo "Starting Linux; /init will identify SU08G by MMC product name."
                booti 0x00280000 0x0a200000 0x0a100000
                echo "ERROR: booti returned; automatic fallback is blocked."
            else
                echo "ERROR: Panther X2 DTB load failed; automatic fallback is blocked."
            fi
        else
            echo "ERROR: interactive initramfs load failed; automatic fallback is blocked."
        fi
    else
        echo "ERROR: Linux Image load failed; automatic fallback is blocked."
    fi
else
    echo "ERROR: U-Boot mmc dev 1 failed; automatic fallback is blocked."
fi

while true; do
    sleep 10
done
