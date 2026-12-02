# Panther X2 Project A — 3E G5-A2 patched-kernel diagnostic boot.
# G5-A2 Linux 6.18.63 Image + G5-A2 Panther X2 DTB + G6-A automatic 3E initramfs.
# Load from the verified SU08G TF device mmc 1; never save U-Boot environment.
# The script explicitly loads the DTB; it does not depend on U-Boot auto-DTB lookup.
# G6-A /init mounts SU08G 3E_DATA, enters 3E and reaches BL-01; no test frames are sent.

setenv bootargs 'console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init'

echo "Panther X2 Project-A 3E G5-A2 patched-kernel test boot (PREPARE-ONLY)"
echo "Payload: Linux 6.18.63 + G5-A2 DTB + automatic G6-A 3E initramfs."
echo "Green path: GMAC1, MDIO and RTL8211F PHY are enabled in the G5-A2 DTB."
echo "Selecting verified SU08G TF device: mmc 1"

if mmc dev 1; then
    if load mmc 1:1 0x00280000 /Image; then
        echo "Linux Image loaded at 0x00280000."
        if load mmc 1:1 0x0a200000 /uInitrd; then
            echo "Automatic G6-A 3E initramfs loaded at 0x0a200000."
            if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
                echo "G5-A2 Panther X2 DTB loaded at 0x0a100000."
                echo "Starting Linux; /init will automatically enter 3E and run BL-01."
                booti 0x00280000 0x0a200000 0x0a100000
                echo "ERROR: booti returned; automatic fallback is blocked."
            else
                echo "ERROR: G5-A2 Panther X2 DTB load failed; automatic fallback is blocked."
            fi
        else
            echo "ERROR: automatic G6-A 3E uInitrd load failed; automatic fallback is blocked."
        fi
    else
        echo "ERROR: Kernel Image load failed; automatic fallback is blocked."
    fi
else
    echo "ERROR: mmc dev 1 failed; automatic fallback is blocked."
fi

while true; do
    sleep 10
done
