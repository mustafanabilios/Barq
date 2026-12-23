// Does to a simulated iPhone's app what iOS does to a suspended one: takes its sockets away without
// telling it. Needs root. Usage: reclaim <pid>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern int pid_shutdown_sockets(int pid, int level);

int main(int argc, char **argv) {
    int pid = argc > 1 ? atoi(argv[1]) : 0;
    int result = pid > 0 ? pid_shutdown_sockets(pid, 2) : -1;   // 2: every socket
    printf("sockets of %d taken away: %s\n", pid, result == 0 ? "yes" : strerror(errno));
    return result != 0;
}
