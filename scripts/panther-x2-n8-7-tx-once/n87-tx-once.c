/*
 * Panther X2 Project A — N8-7 one-shot Ethernet sender.
 *
 * Frame contract:
 *   Ethernet frame length: 1514 bytes (no FCS)
 *   Destination: broadcast
 *   EtherType: 0x88b5
 *   Payload bytes 14..17: "N87M"
 *   Payload bytes 18..21: sequence 0x00000001 (network byte order)
 *
 * Default: refuse. --self-test does not open a socket.
 * --check-only validates eth0 carrier/speed/duplex and AF_PACKET setup,
 * but does not transmit. --send-once performs exactly one sendto().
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
#define ETHERTYPE 0x88b5
#define FRAME_LEN 1514
#define MARKER "N87M"
#define SEQUENCE 1U

static int read_int(const char *path, int *value)
{
    FILE *f = fopen(path, "r");
    int rc;
    if (!f) return -1;
    rc = fscanf(f, "%d", value);
    fclose(f);
    return rc == 1 ? 0 : -1;
}

static int link_check(void)
{
    int carrier, speed, duplex;
    if (read_int("/sys/class/net/eth0/carrier", &carrier) ||
        read_int("/sys/class/net/eth0/speed", &speed))
        return -1;
    {
        FILE *f = fopen("/sys/class/net/eth0/duplex", "r");
        char text[16] = {0};
        if (!f) return -1;
        if (!fgets(text, sizeof(text), f)) { fclose(f); return -1; }
        fclose(f);
        duplex = strcmp(text, "full\n") == 0 || strcmp(text, "full") == 0;
    }
    if (carrier != 1 || speed != 1000 || !duplex) {
        fprintf(stderr, "link gate failed: carrier=%d speed=%d duplex_full=%d\n",
                carrier, speed, duplex);
        return -1;
    }
    printf("link gate PASS: carrier=1 speed=1000Mbps duplex=Full\n");
    return 0;
}

static void build_frame(unsigned char *frame, const unsigned char *src)
{
    memset(frame, 0, FRAME_LEN);
    memset(frame, 0xff, ETH_ALEN);
    memcpy(frame + ETH_ALEN, src, ETH_ALEN);
    frame[12] = (unsigned char)(ETHERTYPE >> 8);
    frame[13] = (unsigned char)(ETHERTYPE & 0xff);
    memcpy(frame + 14, MARKER, 4);
    frame[18] = 0; frame[19] = 0; frame[20] = 0; frame[21] = SEQUENCE;
    /* Remaining payload is deterministic and identifies this test frame. */
    for (size_t i = 22; i < FRAME_LEN; i++)
        frame[i] = (unsigned char)(i ^ 0x87);
}

static int self_test(void)
{
    unsigned char frame[FRAME_LEN], src[ETH_ALEN] = {0x02,0,0,0,0,1};
    build_frame(frame, src);
    if (frame[12] != 0x88 || frame[13] != 0xb5 ||
        memcmp(frame + 14, MARKER, 4) ||
        frame[18] || frame[19] || frame[20] || frame[21] != 1 ||
        memcmp(frame, "\xff\xff\xff\xff\xff\xff", ETH_ALEN))
        return 1;
    puts("N8-7 frame contract self-test: PASS");
    puts("length=1514 ethertype=0x88b5 marker=N87M sequence=00000001");
    puts("offsets: ethertype=12 marker=14 sequence=18");
    puts("socket_calls=0 sendto_calls=0 packets_transmitted=0");
    return 0;
}

int main(int argc, char **argv)
{
    int send_once;
    int fd, ifindex;
    struct ifreq ifr;
    struct sockaddr_ll target;
    unsigned char frame[FRAME_LEN];
    ssize_t sent;

    if (argc == 2 && !strcmp(argv[1], "--self-test")) return self_test();
    if (argc == 2 && !strcmp(argv[1], "--check-only")) send_once = 0;
    else if (argc == 2 && !strcmp(argv[1], "--send-once")) send_once = 1;
    else {
        fprintf(stderr, "usage: %s --self-test|--check-only|--send-once\n", argv[0]);
        return 2;
    }

    if (link_check()) return 1;
    fd = socket(AF_PACKET, SOCK_RAW, htons(ETHERTYPE));
    if (fd < 0) { perror("socket(AF_PACKET)"); return 1; }

    memset(&ifr, 0, sizeof(ifr));
    snprintf(ifr.ifr_name, sizeof(ifr.ifr_name), "%s", IFNAME);
    if (ioctl(fd, SIOCGIFINDEX, &ifr) < 0) {
        perror("SIOCGIFINDEX"); close(fd); return 1;
    }
    ifindex = ifr.ifr_ifindex;
    if (ioctl(fd, SIOCGIFHWADDR, &ifr) < 0) {
        perror("SIOCGIFHWADDR"); close(fd); return 1;
    }
    if (!send_once) {
        printf("N8-7 check-only PASS: interface=%s ifindex=%d; no frame sent\n",
               IFNAME, ifindex);
        close(fd);
        return 0;
    }

    build_frame(frame, (const unsigned char *)ifr.ifr_hwaddr.sa_data);
    memset(&target, 0, sizeof(target));
    target.sll_family = AF_PACKET;
    target.sll_protocol = htons(ETHERTYPE);
    target.sll_ifindex = ifindex;
    target.sll_halen = ETH_ALEN;
    memset(target.sll_addr, 0xff, ETH_ALEN);

    printf("N8-7: exactly one frame; interface=%s length=%d marker=N87M sequence=00000001\n",
           IFNAME, FRAME_LEN);
    fflush(stdout);
    sent = sendto(fd, frame, sizeof(frame), 0,
                  (const struct sockaddr *)&target, sizeof(target));
    if (sent < 0) { perror("sendto"); close(fd); return 1; }
    if (sent != FRAME_LEN) {
        fprintf(stderr, "short send=%ld; no retry\n", (long)sent);
        close(fd); return 1;
    }
    printf("sendto accepted %ld bytes; exactly one send call\n", (long)sent);
    close(fd);
    return 0;
}
