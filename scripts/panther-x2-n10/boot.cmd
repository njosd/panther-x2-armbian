# Panther X2 N10 6.1.142 single-version screening image.
# Existing eMMC SPL prerequisite -> TF U-Boot proper -> TF kernel/initramfs/DTB.
setenv bootargs 'console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init'
echo "Panther X2 N10 PREPARE-ONLY: kernel boot, TF, Ethernet enumeration and DHCP"
if mmc dev 1; then
  if load mmc 1:1 0x00280000 /Image; then
    if load mmc 1:1 0x0a200000 /uInitrd; then
      if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
        booti 0x00280000 0x0a200000 0x0a100000
        echo "ERROR: booti returned; fallback blocked"
      else
        echo "ERROR: Panther X2 DTB load failed"
      fi
    else
      echo "ERROR: initramfs load failed"
    fi
  else
    echo "ERROR: kernel Image load failed"
  fi
else
  echo "ERROR: U-Boot mmc dev 1 failed"
fi
while true; do sleep 10; done
