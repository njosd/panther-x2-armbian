/*
 * Panther X2 Project-A N8-5: one-frame AF_PACKET sender.
 *
 * Frame contract matches stmmac_n85_match() in the N8-5 kernel patch:
 *   length       64 bytes
 *   EtherType    0x88b5
 *   bytes 14-17  "N85T"
 *   bytes 22-25  00 00 00 01
 *
 * Default invocation is refused. --self-test never opens a socket.
 * --check-only performs AF_PACKET/interface checks but never sends.
 * --send-once performs exactly one sendto() after all guards pass.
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
#define N85_ETHERTYPE 0x88b5
#define N85_FRAME_LEN 64
#define N85_MARKER "N85T"
#define N85_SEQUENCE 1U

static int self_test(void)
{
    unsigned char frame[N85_FRAME_LEN] = {0};
    frame[12] = (unsigned char)(N85_ETHERTYPE >> 8);
    frame[13] = (unsigned char)(N85_ETHERTYPE & 0xff);
    memcpy(frame + 14, N85_MARKER, 4);
    frame[22] = 0;
    frame[23] = 0;
    frame[24] = 0;
    frame[25] = (unsigned char)N85_SEQUENCE;

    if (sizeof(frame) != 64 ||
        frame[12] != 0x88 || frame[13] != 0xb5 ||
        memcmp(frame + 14, "N85T", 4) != 0 ||
        frame[22] != 0 || frame[23] != 0 ||
        frame[24] != 0 || frame[25] != 1) {
        fprintf(stderr, "N8-5 frame contract self-test failed\n");
        return 1;
    }
    printf("N8-5 frame contract self-test: PASS\n");
    printf("length=64 ethertype=0x88b5 marker=N85T sequence=00000001\n");
    printf("offsets: ethertype=12 marker=14 sequence=22\n");
    printf("socket_calls=0 sendto_calls=0 packets_transmitted=0\n");
    return 0;
}

int main(int argc, char **argv)
{
    int fd;
    int ifindex;
    int send_once = 0;
    short ifflags;
    struct ifreq ifr;
    struct sockaddr_ll target;
    unsigned char frame[N85_FRAME_LEN];
    ssize_t sent;

    if (argc == 2 && strcmp(argv[1], "--self-test") == 0)
        return self_test();
    if (argc == 2 && strcmp(argv[1], "--check-only") == 0)
        send_once = 0;
    else if (argc == 2 && strcmp(argv[1], "--send-once") == 0)
        send_once = 1;
    else {
        fprintf(stderr, "usage: %s --self-test|--check-only|--send-once\n", argv[0]);
        return 2;
    }

    fd = socket(AF_PACKET, SOCK_RAW, htons(N85_ETHERTYPE));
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
        fprintf(stderr, "invalid %s interface index; refusing\n", IFNAME);
        close(fd);
        return 1;
    }

    if (ioctl(fd, SIOCGIFFLAGS, &ifr) < 0) {
        perror("ioctl(SIOCGIFFLAGS)");
        close(fd);
        return 1;
    }
    ifflags = ifr.ifr_flags;
    if ((ifflags & IFF_UP) == 0 || (ifflags & IFF_RUNNING) == 0) {
        fprintf(stderr, "%s is not UP and RUNNING; refusing\n", IFNAME);
        close(fd);
        return 1;
    }

    if (ioctl(fd, SIOCGIFHWADDR, &ifr) < 0) {
        perror("ioctl(SIOCGIFHWADDR)");
        close(fd);
        return 1;
    }

    if (!send_once) {
        printf("N8-5 check-only PASS: AF_PACKET socket and interface ioctls succeeded\n");
        printf("interface=%s ifindex=%d flags=0x%04x\n",
               IFNAME, ifindex, (unsigned int)ifflags);
        printf("sendto_calls=0 packets_transmitted=0\n");
        close(fd);
        return 0;
    }

    memset(frame, 0, sizeof(frame));
    memset(frame, 0xff, ETH_ALEN);
    memcpy(frame + ETH_ALEN, ifr.ifr_hwaddr.sa_data, ETH_ALEN);
    frame[12] = (unsigned char)(N85_ETHERTYPE >> 8);
    frame[13] = (unsigned char)(N85_ETHERTYPE & 0xff);
    memcpy(frame + 14, N85_MARKER, 4);
    frame[22] = 0;
    frame[23] = 0;
    frame[24] = 0;
    frame[25] = (unsigned char)N85_SEQUENCE;

    memset(&target, 0, sizeof(target));
    target.sll_family = AF_PACKET;
    target.sll_protocol = htons(N85_ETHERTYPE);
    target.sll_ifindex = ifindex;
    target.sll_halen = ETH_ALEN;
    memset(target.sll_addr, 0xff, ETH_ALEN);

    printf("N8-5: sending exactly one 64-byte frame on %s\n", IFNAME);
    printf("destination=ff:ff:ff:ff:ff:ff ethertype=0x%04x marker=N85T sequence=00000001\n",
           N85_ETHERTYPE);
    fflush(stdout);

    /* Exactly one send call. No retry or fallback path. */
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
