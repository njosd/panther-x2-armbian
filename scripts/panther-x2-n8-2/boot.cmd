# Panther X2 N8-2 MAC loopback diagnostic.
# Existing eMMC SPL -> JP-TvBox U-Boot proper from TF -> Linux files from TF.
setenv bootargs 'console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init'
echo "Panther X2 N8-2 MAC loopback diagnostic (PREPARE-ONLY)"
if mmc dev 1; then
  if load mmc 1:1 0x00280000 /Image; then
    if load mmc 1:1 0x0a200000 /uInitrd; then
      if load mmc 1:1 0x0a100000 /dtb/rockchip/rk3566-panther-x2.dtb; then
        echo "Starting N8-2 diagnostic kernel with G5-A2 GMAC/PHY DTB."
        booti 0x00280000 0x0a200000 0x0a100000
        echo "ERROR: booti returned; automatic fallback blocked."
      else
        echo "ERROR: DTB load failed; automatic fallback blocked."
      fi
    else
      echo "ERROR: uInitrd load failed; automatic fallback blocked."
    fi
  else
    echo "ERROR: Image load failed; automatic fallback blocked."
  fi
else
  echo "ERROR: mmc dev 1 failed; automatic fallback blocked."
fi
while true; do sleep 10; done
