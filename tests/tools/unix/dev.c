/* Loaded into the game by run_tests.py (LD_PRELOAD, DYLD_INSERT_LIBRARIES), so test runs only: what loopback_net does on
   Windows. The game stays on this computer, its messages can get lost, and two copies of an online game keep pace.
     SAMLP_LOSS=<percent>       that many datagrams are thrown away, from 12 s of game after the first one
     SAMLP_LATE=<tag>:<count>   the first sends of that one message are thrown away, so it comes late
     SAMLP_EAT=<text>           the message with that text in it is lost for good, every retry of it too
     SAMLP_PAIR=<file>:<0 host, 1 joiner>   neither copy gets more than two frames ahead of the other
     SAMLP_PIXEL=<hex>          Linux: where GO_GetPixelU32 is in the program. Then only what it draws, to find the thing
                                under the cursor, is really drawn: no graphics card, and nobody looks
     SAMLP_SLIDE=<hex>          the same for getFPSScale: windows slide in game time */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <dlfcn.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

static volatile long frames;
static struct Pair { volatile long at[2], open, knocked, gone[2]; } *pair;
static int me, asked;

static long now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000 + t.tv_nsec / 1000000; }
static long game_ms(void) { return frames ? frames * 1000 / 60 : 0; }
static void nap(void) { struct timespec t = { 0, 200000 }; nanosleep(&t, NULL); }
static void left(void) { if (pair) pair->gone[me] = 1; }
static void pairing(void) {
	char path[512]; const char* v = getenv("SAMLP_PAIR"); char* c; int f;
	if (asked) return;
	asked = 1;
	if (!v || strlen(v) >= sizeof path) return;
	strcpy(path, v); c = strrchr(path, ':'); if (!c) return;
	*c = 0; me = atoi(c + 1) != 0; f = open(path, O_RDWR | O_CREAT, 0600);
	if (f < 0 || ftruncate(f, sizeof *pair)) return;
	pair = mmap(NULL, sizeof *pair, PROT_READ | PROT_WRITE, MAP_SHARED, f, 0); close(f);
	if (pair == MAP_FAILED) pair = NULL; else atexit(left);
}

static void frame(void) {
	++frames; pairing();
	if (pair && pair->open && pair->knocked) {
		long since = now(), mine = ++pair->at[me];
		while (mine > pair->at[!me] + 2 && !pair->gone[!me]) {
			if (now() - since > 100) { pair->at[me] = pair->at[!me] + 2; break; }   /* the other is loading a floor */
			nap();
		}
	}
}

static int bind_here(int s, const struct sockaddr* a, socklen_t n, int (*real)(int, const struct sockaddr*, socklen_t)) {
	int r;
	if (a && a->sa_family == AF_INET) {
		struct sockaddr_in in = *(const struct sockaddr_in*)a; in.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
		r = real(s, (const struct sockaddr*)&in, sizeof in); pairing();
		if (!r && pair && !me && in.sin_port) pair->open = 1;
		return r;
	}
	return real(s, a, n);
}

static int lost(const char* b, size_t n) {
	static int loss = -1, late; static long first, ate; static unsigned sent, dropped, seed = 12345;
	static char tag[16], eat[32]; size_t el, i; const char* v;
	if (loss < 0) {
		loss = (v = getenv("SAMLP_LOSS")) ? atoi(v) : 0;
		if ((v = getenv("SAMLP_LATE")) && strlen(v) > 5) { strncpy(tag, v, 15); late = atoi(tag + 5); }
		if ((v = getenv("SAMLP_EAT"))) strncpy(eat, v, 31);
		pairing();
		if (pair && me && !pair->knocked) {   /* the joiner knocks when the host's door is open */
			long since = now(); while (!pair->open && !pair->gone[0] && now() - since < 90000) nap();
			pair->knocked = 1;
		}
		first = game_ms();
	}
	++sent;
	if (late && n > 13 && !memcmp(b, "SAFE", 4) && !memcmp(b + 9, tag, 4) && (memcmp(tag, "LVLC", 4) || b[22])) { --late; return 1; }
	el = strlen(eat);
	if (el && (!ate || game_ms() - ate < 3000))
		for (i = 0; i + el <= n; ++i) if (!memcmp(b + i, eat, el)) { if (!ate) ate = game_ms() | 1; return 1; }
	seed = seed * 1103515245u + 12345u;
	if (loss && game_ms() - first > 12000 && (int)((seed >> 16) % 100) < loss) {
		if (++dropped % 20 == 0) {
			char p[600]; FILE* o; snprintf(p, sizeof p, "%s/samlp.txt", getenv("HOME")); o = fopen(p, "w");
			if (o) { fprintf(o, "dropped %u of %u\n", dropped, sent); fclose(o); }
		}
		return 1;
	}
	return 0;
}

struct SDL_Window;
#ifdef __APPLE__
void SDL_GL_SwapWindow(struct SDL_Window*);
static void my_swap(struct SDL_Window* w) { SDL_GL_SwapWindow(w); frame(); }
static int my_bind(int s, const struct sockaddr* a, socklen_t n) { return bind_here(s, a, n, bind); }
static ssize_t my_sendto(int s, const void* b, size_t n, int f, const struct sockaddr* to, socklen_t tn) { return to && lost(b, n) ? (ssize_t)n : sendto(s, b, n, f, to, tn); }
#define INSTEAD(mine, theirs) __attribute__((used, section("__DATA,__interpose"))) static const struct { const void *a, *b; } _##mine = { (const void*)mine, (const void*)theirs };
INSTEAD(my_swap, SDL_GL_SwapWindow) INSTEAD(my_bind, bind) INSTEAD(my_sendto, sendto)
#else
static int skipping, looking;
typedef unsigned (*Pixel)(int, int, void*);
static Pixel pixel;
static unsigned under_cursor(int x, int y, void* camera) { unsigned uid; looking = 1; uid = pixel(x, y, camera); looking = 0; return uid; }
/* windows slide by the measured frame rate; here a frame is always 1/60 s of game, however fast it is drawn */
static double slide(double at_fps) { return at_fps / 60; }

static char *base, *from, *to;
static int find_program(void) {
	FILE* maps; char line[512], how[8], exe[400], self[400]; unsigned long a, b; ssize_t k = readlink("/proc/self/exe", self, sizeof self - 1);
	if (k < 0 || !(maps = fopen("/proc/self/maps", "r"))) return 0;
	self[k] = 0;
	while (fgets(line, sizeof line, maps)) {
		exe[0] = 0; if (sscanf(line, "%lx-%lx %7s %*s %*s %*s %399[^\n]", &a, &b, how, exe) < 3 || strcmp(exe, self)) continue;
		if (!base) base = (char*)a;
		if (strchr(how, 'x')) { if (!from) from = (char*)a; to = (char*)b; }
	}
	fclose(maps); return base && from;
}
/* every "call <it>" in the program calls mine instead; how many there were */
static int calls(char* it, void* mine) {
	char *near_exe = NULL, *p; int n = 0, d;
	for (p = base - 0x100000; !near_exe && p > base - 0x40000000; p -= 0x100000) {
		near_exe = mmap(p, 4096, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED_NOREPLACE, -1, 0);
		if (near_exe == MAP_FAILED) near_exe = NULL;
	}
	if (!near_exe || mprotect(from, to - from, PROT_READ | PROT_WRITE | PROT_EXEC)) return 0;
	memcpy(near_exe, "\x48\xB8", 2); memcpy(near_exe + 2, &mine, 8); memcpy(near_exe + 10, "\xFF\xE0", 2);   /* mov rax, mine; jmp rax */
	for (p = from; p < to - 5; ++p) {
		if (*p != (char)0xE8 && *p != (char)0xE9) continue;
		memcpy(&d, p + 1, 4); if (p + 5 + d != it) continue;
		d = (int)(near_exe - (p + 5)); memcpy(p + 1, &d, 4); ++n;
	}
	mprotect(from, to - from, PROT_READ | PROT_EXEC); return n;
}
static void take_over(void) {
	const char *v = getenv("SAMLP_PIXEL"), *w = getenv("SAMLP_SLIDE"); int n = 0, m = 0;
	if (!find_program()) return;
	if (v && *v) { pixel = (Pixel)(base + strtoul(v, NULL, 16)); n = calls((char*)pixel, (void*)under_cursor); skipping = n > 0; }
	if (w && *w) m = calls(base + strtoul(w, NULL, 16), (void*)slide);
	fprintf(stderr, "dev: drawing is skipped, %d places look under the cursor; %d places slide\n", n, m);
}
void glDrawArrays(unsigned what, int first, int count) {
	static void (*real)(unsigned, int, int); if (!real) real = dlsym(RTLD_NEXT, "glDrawArrays");
	if (!skipping || looking) real(what, first, count);
}
void glClear(unsigned what) {
	static void (*real)(unsigned); if (!real) real = dlsym(RTLD_NEXT, "glClear");
	if (!skipping || looking) real(what);
}
void glBlitFramebuffer(int a, int b, int c, int d, int e, int f, int g, int h, unsigned what, unsigned how) {
	static void (*real)(int, int, int, int, int, int, int, int, unsigned, unsigned); if (!real) real = dlsym(RTLD_NEXT, "glBlitFramebuffer");
	if (!skipping || looking) real(a, b, c, d, e, f, g, h, what, how);
}
void SDL_GL_SwapWindow(struct SDL_Window* w) {
	static void (*real)(struct SDL_Window*); if (!real) { real = dlsym(RTLD_NEXT, "SDL_GL_SwapWindow"); take_over(); }
	if (!skipping || frames % 64 == 0) real(w);
	frame();
}
int bind(int s, const struct sockaddr* a, socklen_t n) { return bind_here(s, a, n, dlsym(RTLD_NEXT, "bind")); }
ssize_t sendto(int s, const void* b, size_t n, int f, const struct sockaddr* to, socklen_t tn) {
	static ssize_t (*real)(int, const void*, size_t, int, const struct sockaddr*, socklen_t); if (!real) real = dlsym(RTLD_NEXT, "sendto");
	if (to && to->sa_family == AF_INET && lost(b, n)) return (ssize_t)n;
	return real(s, b, n, f, to, tn);
}
#endif
