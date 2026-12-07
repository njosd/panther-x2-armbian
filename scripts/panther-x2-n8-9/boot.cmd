# Panther X2 Project A — N8-9 general/BSP kernel comparison boot.
# N8-9 Linux 6.1.134 general or 6.1.99 RK35xx BSP Image + matching Panther X2 DTB + interactive 3E initramfs.
# Load from the verified SU08G TF device mmc 1; never save U-Boot environment.
# The script explicitly loads the matching DTB; it does not depend on U-Boot auto-DTB lookup.
# N8-9 /init mounts SU08G 3E_DATA and enters the interactive shell; no automatic network setup or test frames.

setenv bootargs 'console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init'

echo "Panther X2 Project-A N8-9 A/B kernel test boot (PREPARE-ONLY)"
echo "Payload: selected N8-9 kernel Image + matching Panther X2 DTB + interactive 3E initramfs."
echo "Hardware: Panther X2 onboard GMAC1, MDIO and RTL8211F PHY; no automatic DHCP or packet test."
echo "Selecting verified SU08G TF device: mmc 1"

if mmc dev 1; then
    if load mmc 1:1 0x00280000 /Image; then
        echo "Linux Image loaded at 0x00280000."
        if load mmc 1:1 0x0a200000 /uInitrd; then
            echo "Interactive N8-9 initramfs loaded at 0x0a200000."
            if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
                echo "Matching N8-9 Panther X2 DTB loaded at 0x0a100000."
                echo "Starting Linux; /init will enter the interactive 3E shell without changing network state."
                booti 0x00280000 0x0a200000 0x0a100000
                echo "ERROR: booti returned; automatic fallback is blocked."
            else
                echo "ERROR: G5-A2 Panther X2 DTB load failed; automatic fallback is blocked."
            fi
        else
            echo "ERROR: N8-9 interactive uInitrd load failed; automatic fallback is blocked."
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
