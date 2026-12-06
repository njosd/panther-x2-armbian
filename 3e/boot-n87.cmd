# Panther X2 Project A — N87 READY/WAIT boot.
# Frozen 6.18.63 kernel + audited G5-A2 Panther DTB + N87 RAM initramfs.
# No persistent U-Boot environment writes; load from verified SU08G TF mmc 1.

setenv bootargs 'console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init'

echo "Panther X2 Project-A N87 READY/WAIT (PREPARE-ONLY)"
echo "Payload: Linux 6.18.63 + G5-A2 DTB + N87 read-only RAM initramfs."
echo "Startup policy: eth0 administrative UP only inside Debian N87 checks; no IP/DHCP/ARP, no EEE/PHY/MMIO writes."
echo "No N8-7 one-shot probe and no test frame are started automatically."
echo "Selecting verified SU08G TF device: mmc 1"

if mmc dev 1; then
    if load mmc 1:1 0x00280000 /Image; then
        echo "Linux Image loaded at 0x00280000."
        if load mmc 1:1 0x0a200000 /uInitrd; then
            echo "N87 READY-WAIT initramfs loaded at 0x0a200000."
            if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
                echo "G5-A2 Panther X2 DTB loaded at 0x0a100000."
                echo "Starting Linux; /init will mount 3E_DATA read-only and enter N87 READY/WAIT."
                booti 0x00280000 0x0a200000 0x0a100000
                echo "ERROR: booti returned; automatic fallback is blocked."
            else
                echo "ERROR: G5-A2 Panther X2 DTB load failed; automatic fallback is blocked."
            fi
        else
            echo "ERROR: N87 uInitrd load failed; automatic fallback is blocked."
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
