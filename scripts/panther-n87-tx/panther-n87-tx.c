/*
 * panther-n87-tx: send exactly one N87M raw Ethernet frame.
 *
 * This utility reads interface metadata only. It never changes interface
 * flags, addresses, routes, or services, and it never retries sendto().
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
#include <sys/socket.h>
#include <unistd.h>

#define N87_ETHERTYPE 0x88b5u
#define N87_FRAME_LEN 1514u
#define N87_HEADER_LEN 14u
#define N87_MARKER "N87M"
#define N87_SEQUENCE 1u

static int read_sysfs(const char *ifname, const char *leaf,
                      char *buf, size_t size)
{
    char path[256];
    FILE *fp;
    size_t n;

    if (snprintf(path, sizeof(path), "/sys/class/net/%s/%s", ifname, leaf)
        >= (int)sizeof(path)) {
        errno = ENAMETOOLONG;
        return -1;
    }
    fp = fopen(path, "r");
    if (!fp)
        return -1;
    n = fread(buf, 1, size - 1u, fp);
    if (ferror(fp)) {
        int saved = errno ? errno : EIO;
        fclose(fp);
        errno = saved;
        return -1;
    }
    if (fclose(fp) != 0)
        return -1;
    buf[n] = '\0';
    while (n && (buf[n - 1] == '\n' || buf[n - 1] == '\r'))
        buf[--n] = '\0';
    if (!n) {
        errno = EIO;
        return -1;
    }
    return 0;
}

static int parse_mac(const char *text, uint8_t mac[ETH_ALEN])
{
    unsigned int v[ETH_ALEN];
    char tail;

    if (sscanf(text, "%2x:%2x:%2x:%2x:%2x:%2x%c",
               &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &tail) != 6)
        return -1;
    for (unsigned int i = 0; i < ETH_ALEN; i++) {
        if (v[i] > 0xffu)
            return -1;
        mac[i] = (uint8_t)v[i];
    }
    return 0;
}

static void build_frame(uint8_t frame[N87_FRAME_LEN],
                        const uint8_t source[ETH_ALEN])
{
    memset(frame, 0, N87_FRAME_LEN);
    memset(frame, 0xff, ETH_ALEN);
    memcpy(frame + ETH_ALEN, source, ETH_ALEN);
    frame[12] = (uint8_t)(N87_ETHERTYPE >> 8);
    frame[13] = (uint8_t)N87_ETHERTYPE;
    memcpy(frame + N87_HEADER_LEN, N87_MARKER, 4);
    /* bytes 18..21 are reserved zeroes */
    /* bytes 22..25 are big-endian sequence 1 */
    frame[25] = N87_SEQUENCE;

    /* Deterministic filler: frame[i] = (i * 37 + 0xa5) mod 256. */
    for (size_t i = 26; i < N87_FRAME_LEN; i++)
        frame[i] = (uint8_t)((i * 37u + 0xa5u) & 0xffu);
}

static void print_hex(const char *label, const uint8_t *data, size_t len)
{
    printf("%s=", label);
    for (size_t i = 0; i < len; i++)
        printf("%02x", data[i]);
    putchar('\n');
}

static int self_test(void)
{
    const uint8_t source[ETH_ALEN] = { 0x02, 0x11, 0x22, 0x33, 0x44, 0x55 };
    uint8_t frame[N87_FRAME_LEN];

    build_frame(frame, source);
    if (sizeof(frame) != 1514u ||
        memcmp(frame, "\xff\xff\xff\xff\xff\xff", ETH_ALEN) != 0 ||
        memcmp(frame + ETH_ALEN, source, ETH_ALEN) != 0 ||
        frame[12] != 0x88 || frame[13] != 0xb5 ||
        memcmp(frame + 14, N87_MARKER, 4) != 0 ||
        frame[18] || frame[19] || frame[20] || frame[21] ||
        frame[22] || frame[23] || frame[24] || frame[25] != 1)
        return 1;

    for (size_t i = 26; i < N87_FRAME_LEN; i++) {
        if (frame[i] != (uint8_t)((i * 37u + 0xa5u) & 0xffu))
            return 1;
    }

    puts("frame_format_test=PASS");
    puts("frame_len=1514");
    puts("marker=N87M");
    puts("sequence=1");
    puts("filler=deterministic");
    puts("self_test=PASS");
    return 0;
}

static void usage(const char *name)
{
    fprintf(stderr, "usage: %s --interface IFACE\n"
                    "       %s --self-test\n", name, name);
}

int main(int argc, char **argv)
{
    const char *ifname = NULL;
    char index_text[32], address_text[64], flags_text[32];
    char *end = NULL;
    unsigned long ifindex_value, flags_value;
    uint8_t source[ETH_ALEN], frame[N87_FRAME_LEN];
    struct sockaddr_ll address;
    ssize_t sent;
    int fd, saved_errno;

    if (argc == 2 && strcmp(argv[1], "--self-test") == 0)
        return self_test();

    if (argc == 3 && strcmp(argv[1], "--interface") == 0)
        ifname = argv[2];
    else {
        usage(argv[0]);
        return 2;
    }

    if (!ifname[0] || strlen(ifname) >= IFNAMSIZ ||
        strchr(ifname, '/') || !strcmp(ifname, ".") || !strcmp(ifname, "..")) {
        usage(argv[0]);
        return 2;
    }

    if (read_sysfs(ifname, "ifindex", index_text, sizeof(index_text)) ||
        read_sysfs(ifname, "address", address_text, sizeof(address_text)) ||
        read_sysfs(ifname, "flags", flags_text, sizeof(flags_text))) {
        fprintf(stderr, "interface_read_error=%s\n", strerror(errno));
        return 1;
    }

    errno = 0;
    ifindex_value = strtoul(index_text, &end, 10);
    if (errno || end == index_text || *end || !ifindex_value ||
        ifindex_value > 0x7fffffffUL || parse_mac(address_text, source)) {
        fprintf(stderr, "interface_metadata_error=invalid_sysfs_value\n");
        return 1;
    }

    errno = 0;
    flags_value = strtoul(flags_text, &end, 0);
    if (errno || end == flags_text || *end) {
        fprintf(stderr, "interface_flags_error=invalid_sysfs_value\n");
        return 1;
    }
    if (!(flags_value & 0x1UL)) {
        fprintf(stderr, "interface_state=DOWN\n");
        fprintf(stderr, "action=refuse_without_changing_interface\n");
        return 1;
    }
    if (flags_value & 0x8UL) {
        fprintf(stderr, "interface_type=LOOPBACK\n");
        fprintf(stderr, "action=refuse_loopback\n");
        return 1;
    }

    build_frame(frame, source);
    printf("tool=panther-n87-tx\n");
    printf("interface=%s\n", ifname);
    printf("ifindex=%lu\n", ifindex_value);
    printf("ifflags=0x%lx\n", flags_value);
    print_hex("source_mac", source, ETH_ALEN);
    puts("destination_mac=ffffffffffff");
    puts("ethertype=88b5");
    puts("marker=N87M");
    puts("reserved=00000000");
    puts("sequence=1");
    printf("frame_len=%u\n", N87_FRAME_LEN);
    print_hex("frame_prefix", frame, 26);

    fd = socket(AF_PACKET, SOCK_RAW, htons(N87_ETHERTYPE));
    if (fd < 0) {
        saved_errno = errno;
        fprintf(stderr, "socket_rc=-1\nsocket_errno=%d\nsocket_error=%s\n",
                saved_errno, strerror(saved_errno));
        return 1;
    }

    memset(&address, 0, sizeof(address));
    address.sll_family = AF_PACKET;
    address.sll_protocol = htons(N87_ETHERTYPE);
    address.sll_ifindex = (int)ifindex_value;
    address.sll_halen = ETH_ALEN;
    memset(address.sll_addr, 0xff, ETH_ALEN);

    if (bind(fd, (struct sockaddr *)&address, sizeof(address)) < 0) {
        saved_errno = errno;
        fprintf(stderr, "bind_rc=-1\nbind_errno=%d\nbind_error=%s\n",
                saved_errno, strerror(saved_errno));
        close(fd);
        return 1;
    }

    /* Exactly one sendto() call. No loop and no retry. */
    sent = sendto(fd, frame, sizeof(frame), 0,
                  (struct sockaddr *)&address, sizeof(address));
    saved_errno = sent < 0 ? errno : 0;
    printf("sendto_rc=%ld\n", (long)sent);
    printf("sendto_errno=%d\n", saved_errno);
    if (saved_errno)
        printf("sendto_error=%s\n", strerror(saved_errno));
    close(fd);

    if (sent != (ssize_t)sizeof(frame)) {
        puts("boundary_A=FAIL");
        return 1;
    }
    puts("boundary_A=PASS");
    puts("wire_delivery=NOT_VERIFIED");
    return 0;
}
