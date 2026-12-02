3E profiles
============

The only implemented manual profile in this package is:
- platform-readonly.sh: read-only boot-warning, DTB, DRM, USB and platform inventory.

The orange-phy, orange-eee, orange-mac-state and orange-timeline profiles are
not present as executable scripts in this package and are intentionally not
advertised as available.

3E-BL-01 is not a manual profile. It runs automatically during startup after
the SU08G 3E_DATA partition is identified and mounted. It opens eth0 for PHY
negotiation, checks the RTL8211F association, 1Gbps/Full link and EEE
enabled/active state, and writes a timestamped report under
/evidence/baseline/. It does not configure IP, start DHCP, send ARP or
transmit test frames.
