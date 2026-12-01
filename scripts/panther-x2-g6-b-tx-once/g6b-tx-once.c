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
    printf("socket_family=AF_PACKET\n");
    printf("interface_lookup=SIOCGIFINDEX_on_same_AF_PACKET_socket\n");
    printf("check_only=AF_PACKET_socket_and_interface_ioctls_without_sendto\n");
    printf("send_calls=1; retries=0; self_test_transmits=0\n");
    return 0;
}

int main(int argc, char **argv)
{
    int fd = -1;
    int ifindex;
    int check_only = 0;
    short ifflags = 0;
    struct ifreq ifr;
    struct sockaddr_ll target;
    unsigned char frame[FRAME_LEN];
    ssize_t sent;

    if (argc == 2 && strcmp(argv[1], "--self-test") == 0)
        return self_test();
    if (argc == 2 && strcmp(argv[1], "--check-only") == 0)
        check_only = 1;
    else if (argc != 1) {
        fprintf(stderr, "usage: %s [--self-test|--check-only]\n", argv[0]);
        return 2;
    }

    /*
     * Open the AF_PACKET socket first, then use this same socket for
     * SIOCGIFINDEX, flags, hardware-address checks, and the one sendto().
     * The minimal test kernel does not provide IPv4 datagram sockets.
     */
    fd = socket(AF_PACKET, SOCK_RAW, htons(EXPERIMENTAL_ETHERTYPE));
    if (fd < 0) {
        perror("socket(AF_PACKET, SOCK_RAW)");
        return 1;
    }

    memset(&ifr, 0, sizeof(ifr));
    (void)snprintf(ifr.ifr_name, sizeof(ifr.ifr_name), "%s", IFNAME);
    if (ioctl(fd, SIOCGIFINDEX, &ifr) < 0) {
        perror("ioctl(SIOCGIFINDEX)");
        close(fd);
        return 1;
    }
    ifindex = ifr.ifr_ifindex;
    if (ifindex <= 0) {
        fprintf(stderr, "%s returned invalid interface index %d; refusing to transmit\n",
                IFNAME, ifindex);
        close(fd);
        return 1;
    }
    if (ioctl(fd, SIOCGIFFLAGS, &ifr) < 0) {
        perror("ioctl(SIOCGIFFLAGS)");
        close(fd);
        return 1;
    }
    ifflags = ifr.ifr_flags;
    if ((ifflags & IFF_UP) == 0 ||
        (ifflags & IFF_RUNNING) == 0) {
        fprintf(stderr, "%s is not UP and RUNNING; refusing to transmit\n", IFNAME);
        close(fd);
        return 1;
    }

    if (ioctl(fd, SIOCGIFHWADDR, &ifr) < 0) {
        perror("ioctl(SIOCGIFHWADDR)");
        close(fd);
        return 1;
    }

    if (check_only) {
        printf("G6-B check-only PASS: AF_PACKET socket and interface ioctls succeeded\\n");
        printf("interface=%s ifindex=%d flags=0x%04x\\n",
               IFNAME, ifindex, (unsigned int)ifflags);
        printf("mac=%02x:%02x:%02x:%02x:%02x:%02x\\n",
               (unsigned char)ifr.ifr_hwaddr.sa_data[0],
               (unsigned char)ifr.ifr_hwaddr.sa_data[1],
               (unsigned char)ifr.ifr_hwaddr.sa_data[2],
               (unsigned char)ifr.ifr_hwaddr.sa_data[3],
               (unsigned char)ifr.ifr_hwaddr.sa_data[4],
               (unsigned char)ifr.ifr_hwaddr.sa_data[5]);
        printf("sendto_calls=0; packet_transmitted=0\\n");
        close(fd);
        return 0;
    }
    memset(frame, 0, sizeof(frame));
    memset(frame, 0xff, ETH_ALEN);
    memcpy(frame + ETH_ALEN, ifr.ifr_hwaddr.sa_data, ETH_ALEN);
    frame[12] = (unsigned char)(EXPERIMENTAL_ETHERTYPE >> 8);
    frame[13] = (unsigned char)(EXPERIMENTAL_ETHERTYPE & 0xff);
    memcpy(frame + ETH_HLEN, MARKER, sizeof(MARKER) - 1);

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
