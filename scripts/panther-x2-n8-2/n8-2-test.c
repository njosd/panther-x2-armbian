#define _GNU_SOURCE
#include <errno.h>
#include <linux/ethtool.h>
#include <net/if.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>

static void usage(const char *name)
{
    printf("N8-2 one-shot STMMAC offline selftest runner\n");
    printf("Usage: %s [interface]\n", name);
    printf("Equivalent to: ethtool -t INTERFACE offline\n");
}

int main(int argc, char **argv)
{
    const char *ifname = argc > 1 ? argv[1] : "eth0";
    struct ifreq ifr;
    struct ethtool_sset_info *sets;
    struct ethtool_test *test;
    uint32_t count;
    int fd, rc, failed;

    if (argc > 2 || strcmp(ifname, "--help") == 0) {
        usage(argv[0]);
        return argc > 2 ? 2 : 0;
    }
    if (strlen(ifname) >= IFNAMSIZ) {
        fprintf(stderr, "Interface name too long: %s\n", ifname);
        return 2;
    }

    fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) {
        perror("socket");
        return 1;
    }

    memset(&ifr, 0, sizeof(ifr));
    memcpy(ifr.ifr_name, ifname, strlen(ifname) + 1);

    sets = calloc(1, sizeof(*sets) + sizeof(sets->data[0]));
    if (!sets) {
        perror("calloc");
        close(fd);
        return 1;
    }
    sets->cmd = ETHTOOL_GSSET_INFO;
    sets->sset_mask = 1ULL << ETH_SS_TEST;
    ifr.ifr_data = (void *)sets;
    rc = ioctl(fd, SIOCETHTOOL, &ifr);
    if (rc < 0 || !(sets->sset_mask & (1ULL << ETH_SS_TEST))) {
        fprintf(stderr, "Cannot query %s selftest count: %s\n",
                ifname, rc < 0 ? strerror(errno) : "ETH_SS_TEST unavailable");
        free(sets);
        close(fd);
        return 1;
    }

    count = sets->data[0];
    free(sets);
    if (count == 0 || count > 64) {
        fprintf(stderr, "Unexpected %s selftest count: %u\n", ifname, count);
        close(fd);
        return 1;
    }

    test = calloc(1, sizeof(*test) + count * sizeof(test->data[0]));
    if (!test) {
        perror("calloc");
        close(fd);
        return 1;
    }
    test->cmd = ETHTOOL_TEST;
    test->flags = ETH_TEST_FL_OFFLINE;
    test->len = count;
    ifr.ifr_data = (void *)test;

    printf("Running %u offline selftest(s) on %s; network traffic may pause.\n",
           count, ifname);
    rc = ioctl(fd, SIOCETHTOOL, &ifr);
    if (rc < 0) {
        fprintf(stderr, "ETHTOOL_TEST ioctl failed on %s: %s\n",
                ifname, strerror(errno));
        free(test);
        close(fd);
        return 1;
    }

    failed = !!(test->flags & ETH_TEST_FL_FAILED);
    for (uint32_t i = 0; i < count; i++)
        printf("test[%u]=%llu\n", i, (unsigned long long)test->data[i]);

    printf("N8-2 offline selftest: %s\n", failed ? "FAIL" : "PASS");
    free(test);
    close(fd);
    return failed ? 1 : 0;
}
