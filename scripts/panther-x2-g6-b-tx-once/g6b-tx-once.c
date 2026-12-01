/*
 * Panther X2 Project-A G6-B: one-shot raw Ethernet TX probe.
 *
 * Sends exactly one 60-byte Ethernet frame on eth0:
 *   destination: ff:ff:ff:ff:ff:ff (broadcast)
 *   EtherType:   0x88b5 (local experimental use)
 *   payload:     PANTHER-X2-G6B-TX-ONCE followed by zero padding
 *
 * No IP configuration, ARP, DHCP, ICMP, retries, or receive loop.
 * --self-test is a non-transmitting build check for CI/QEMU.
 */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <linux/if_ether.h>
#include <linux/if_packet.h>
#include <net/if.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>

#define IFNAME "eth0"
#define EXPERIMENTAL_ETHERTYPE 0x88b5
#define FRAME_LEN 60
#define MARKER "PANTHER-X2-G6B-TX-ONCE"

static int self_test(void)
{
    printf("G6-B one-shot TX probe: AArch64 build self-test only\n");
    printf("interface=%s\n", IFNAME);
    printf("destination=ff:ff:ff:ff:ff:ff\n");
    printf("ethertype=0x%04x\n", EXPERIMENTAL_ETHERTYPE);
    printf("frame_length=%d\n", FRAME_LEN);
    printf("marker=%s\n", MARKER);
    printf("send_calls=1; retries=0; self_test_transmits=0\n");
    return 0;
}

int main(int argc, char **argv)
{
    int fd = -1;
    int ctl = -1;
    int ifindex;
    struct ifreq ifr;
    struct sockaddr_ll target;
    unsigned char frame[FRAME_LEN];
    ssize_t sent;

    if (argc == 2 && strcmp(argv[1], "--self-test") == 0)
        return self_test();
    if (argc != 1) {
        fprintf(stderr, "usage: %s [--self-test]\n", argv[0]);
        return 2;
    }

    /*
     * Resolve the interface index through SIOCGIFINDEX on the same
     * ioctl control socket used for flags and hardware-address checks.
     * This avoids depending on libc if_nametoindex() lookup behavior in
     * the minimal RAM initramfs environment.
     */
    ctl = socket(AF_INET, SOCK_DGRAM, 0);
    if (ctl < 0) {
        perror("socket(AF_INET, SOCK_DGRAM)");
        return 1;
    }

    memset(&ifr, 0, sizeof(ifr));
    (void)snprintf(ifr.ifr_name, sizeof(ifr.ifr_name), "%s", IFNAME);
    if (ioctl(ctl, SIOCGIFINDEX, &ifr) < 0) {
        perror("ioctl(SIOCGIFINDEX)");
        close(ctl);
        return 1;
    }
    ifindex = ifr.ifr_ifindex;
    if (ifindex <= 0) {
        fprintf(stderr, "%s returned invalid interface index %d; refusing to transmit\\n",
                IFNAME, ifindex);
        close(ctl);
        return 1;
    }
    if (ioctl(ctl, SIOCGIFFLAGS, &ifr) < 0) {
        perror("ioctl(SIOCGIFFLAGS)");
        close(ctl);
        return 1;
    }
    if ((ifr.ifr_flags & IFF_UP) == 0 ||
        (ifr.ifr_flags & IFF_RUNNING) == 0) {
        fprintf(stderr, "%s is not UP and RUNNING; refusing to transmit\n", IFNAME);
        close(ctl);
        return 1;
    }

    if (ioctl(ctl, SIOCGIFHWADDR, &ifr) < 0) {
        perror("ioctl(SIOCGIFHWADDR)");
        close(ctl);
        return 1;
    }
    close(ctl);
    ctl = -1;

    memset(frame, 0, sizeof(frame));
    memset(frame, 0xff, ETH_ALEN);
    memcpy(frame + ETH_ALEN, ifr.ifr_hwaddr.sa_data, ETH_ALEN);
    frame[12] = (unsigned char)(EXPERIMENTAL_ETHERTYPE >> 8);
    frame[13] = (unsigned char)(EXPERIMENTAL_ETHERTYPE & 0xff);
    memcpy(frame + ETH_HLEN, MARKER, sizeof(MARKER) - 1);

    fd = socket(AF_PACKET, SOCK_RAW, htons(EXPERIMENTAL_ETHERTYPE));
    if (fd < 0) {
        perror("socket(AF_PACKET, SOCK_RAW)");
        return 1;
    }

    memset(&target, 0, sizeof(target));
    target.sll_family = AF_PACKET;
    target.sll_protocol = htons(EXPERIMENTAL_ETHERTYPE);
    target.sll_ifindex = (int)ifindex;
    target.sll_halen = ETH_ALEN;
    memset(target.sll_addr, 0xff, ETH_ALEN);

    printf("G6-B: sending exactly one Ethernet frame on %s\n", IFNAME);
    printf("source=%02x:%02x:%02x:%02x:%02x:%02x\n",
           frame[6], frame[7], frame[8], frame[9], frame[10], frame[11]);
    printf("destination=ff:ff:ff:ff:ff:ff ethertype=0x%04x length=%d\n",
           EXPERIMENTAL_ETHERTYPE, FRAME_LEN);
    printf("payload_marker=%s\n", MARKER);
    fflush(stdout);

    /* Deliberately exactly one sendto call; no retry path. */
    sent = sendto(fd, frame, sizeof(frame), 0,
                  (const struct sockaddr *)&target, sizeof(target));
    if (sent < 0) {
        perror("sendto");
        close(fd);
        return 1;
    }
    if (sent != (ssize_t)sizeof(frame)) {
        fprintf(stderr, "short send: %ld of %zu bytes; no retry\n",
                (long)sent, sizeof(frame));
        close(fd);
        return 1;
    }

    printf("sendto accepted %ld bytes; one send call completed\n", (long)sent);
    close(fd);
    return 0;
}
