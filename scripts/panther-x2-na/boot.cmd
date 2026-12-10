# Panther X2 NA default-function boot script; kernel and DTB are loaded from TF.
setenv bootargs 'console=ttyS2,1500000n8 root=PARTLABEL=PANTHER_ROOT rootfstype=ext3 rootwait rw'
echo "Panther X2 NA: booting installed Linux system"
if mmc dev 1; then
  if load mmc 1:1 0x00280000 /Image; then
    if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
      booti 0x00280000 - 0x0a100000
      echo "ERROR: booti returned"
    else
      echo "ERROR: Panther X2 DTB load failed"
    fi
  else
    echo "ERROR: kernel Image load failed"
  fi
else
  echo "ERROR: U-Boot mmc dev 1 failed"
fi
