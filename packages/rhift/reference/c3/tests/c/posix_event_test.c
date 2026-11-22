/* M0 step 0.2c POSIX Event test: gcc C11 host linked to the no-stdlib PAL lib (rhift_nostd.a). The host owns the
   process state the PAL must survive: RLIMIT_NOFILE (forces eventfd failure → fd = -1 sentinel path) and SIGALRM
   (interrupts poll → EINTR retry with the remaining time). Exit = failed-check count. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <time.h>

int rhift_nostd_event_wait_timeout(uint64_t timeout_ns);
int rhift_nostd_event_failed_init_begin(void);
int rhift_nostd_event_failed_init_check(void);

static int g_run, g_failed;
static void check(int ok, const char *what)
{
    g_run++;
    if (ok) return;
    g_failed++;
    fprintf(stderr, "posix_event_test FAIL: %s\n", what);
}

static uint64_t now_ns(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000000u + (uint64_t)ts.tv_nsec;
}

static void test_failed_init(void)
{
    struct rlimit old, none;
    check(getrlimit(RLIMIT_NOFILE, &old) == 0, "getrlimit");
    none = old;
    none.rlim_cur = 0; /* every new fd → EMFILE */
    check(setrlimit(RLIMIT_NOFILE, &none) == 0, "setrlimit soft 0");
    int r = rhift_nostd_event_failed_init_begin();
    check(setrlimit(RLIMIT_NOFILE, &old) == 0, "restore RLIMIT_NOFILE");
    check(r == 0, "event init faults when no fd can be created");
    if (r == 0) {
        /* Limit restored first: poll refuses nfds > RLIMIT_NOFILE (EINVAL), which would hide a missing guard. */
        r = rhift_nostd_event_failed_init_check();
        if (r) fprintf(stderr, "posix_event_test: event_failed_init_check code %d\n", r);
        check(r == 0, "failed init leaves fd = -1: native null, waits + signal fault, destroy closes nothing");
    }
    check(fcntl(0, F_GETFD) != -1, "fd 0 still open after failed init + destroy (sentinel never 0)");
    check(rhift_nostd_event_wait_timeout(0) == 0, "event works again once fds are available");
}

static volatile sig_atomic_t g_alarms;
static void on_alarm(int sig) { (void)sig; g_alarms++; }

static void test_eintr(void)
{
    struct sigaction sa, old_sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = on_alarm; /* no SA_RESTART (poll never restarts anyway): poll returns EINTR */
    sigemptyset(&sa.sa_mask);
    check(sigaction(SIGALRM, &sa, &old_sa) == 0, "sigaction SIGALRM");
    struct itimerval every = { { 0, 5000 }, { 0, 5000 } }, off = { { 0, 0 }, { 0, 0 } };
    check(setitimer(ITIMER_REAL, &every, NULL) == 0, "setitimer 5 ms");
    const uint64_t timeout = 60000000u; /* 60 ms → ~12 interrupts */
    uint64_t t0 = now_ns();
    int r = rhift_nostd_event_wait_timeout(timeout);
    uint64_t spent = now_ns() - t0;
    setitimer(ITIMER_REAL, &off, NULL);
    sigaction(SIGALRM, &old_sa, NULL);
    if (r) fprintf(stderr, "posix_event_test: event_wait_timeout code %d\n", r);
    check(r == 0, "interrupted wait still ends TIMEOUT (EINTR retried, not OS_ERROR)");
    check(g_alarms >= 2, "SIGALRM interrupted the wait");
    check(spent >= timeout, "interrupted wait lasts the full timeout");
    check(spent < 20 * timeout, "interrupted wait uses the remaining time (no restart of the full timeout)");
    printf("posix_event_test: %d alarms in a %llu ms wait\n", (int)g_alarms, (unsigned long long)(spent / 1000000u));
}

int main(void)
{
    test_failed_init();
    test_eintr();
    printf("posix_event_test: %d checks, %d failed\n", g_run, g_failed);
    return g_failed > 99 ? 99 : g_failed;
}
