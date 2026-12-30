/* Test copies only: ws2_32 for SDL2_net, except that every socket is bound to 127.0.0.1. Two game copies
   on this PC can talk, nothing reaches the network, and Windows shows no firewall prompt. */
#include <winsock2.h>
#include <stdlib.h>
#include <string.h>
/* SAMLP_LOSS=<percent>: that many datagrams are thrown away, from 12 s after this copy's first one (in the game,
   past the join, which Barony sends only once). Each copy logs what it dropped to samlp.txt.
   SAMLP_LATE=<tag>:<count>, e.g. LVLC:2: only the first sends of that one message are thrown away, so it comes late.
   SAMLP_EAT=<text>: the message with that text in it is lost for good, every retry of it too.
   SAMLP_SPEED=<n>: the games run up to n times faster than real time (-samtestfast): the times above are game time. */
#include <stdio.h>
DWORD dev_ms(void); void dev_bound(int port); void dev_knock(void);   /* dev.c */
#pragma comment(linker, "/export:WSACancelBlockingCall=ws2_32.WSACancelBlockingCall")
#pragma comment(linker, "/export:WSACleanup=ws2_32.WSACleanup")
#pragma comment(linker, "/export:WSAGetLastError=ws2_32.WSAGetLastError")
#pragma comment(linker, "/export:WSASetLastError=ws2_32.WSASetLastError")
#pragma comment(linker, "/export:WSAStartup=ws2_32.WSAStartup")
#pragma comment(linker, "/export:__WSAFDIsSet=ws2_32.__WSAFDIsSet")
#pragma comment(linker, "/export:accept=ws2_32.accept")
#pragma comment(linker, "/export:closesocket=ws2_32.closesocket")
#pragma comment(linker, "/export:connect=ws2_32.connect")
#pragma comment(linker, "/export:gethostbyaddr=ws2_32.gethostbyaddr")
#pragma comment(linker, "/export:gethostbyname=ws2_32.gethostbyname")
#pragma comment(linker, "/export:getsockname=ws2_32.getsockname")
#pragma comment(linker, "/export:inet_addr=ws2_32.inet_addr")
#pragma comment(linker, "/export:inet_ntoa=ws2_32.inet_ntoa")
#pragma comment(linker, "/export:ioctlsocket=ws2_32.ioctlsocket")
#pragma comment(linker, "/export:listen=ws2_32.listen")
#pragma comment(linker, "/export:recv=ws2_32.recv")
#pragma comment(linker, "/export:recvfrom=ws2_32.recvfrom")
#pragma comment(linker, "/export:select=ws2_32.select")
#pragma comment(linker, "/export:send=ws2_32.send")
#pragma comment(linker, "/export:sendto=samlp_sendto")
#pragma comment(linker, "/export:setsockopt=ws2_32.setsockopt")
#pragma comment(linker, "/export:socket=ws2_32.socket")

typedef int (WSAAPI *BindFn)(SOCKET, const struct sockaddr*, int);
__declspec(dllexport) int WSAAPI samlp_bind(SOCKET s, const struct sockaddr* a, int n) {
	struct sockaddr_in in = *(const struct sockaddr_in*)a;
	in.sin_addr.s_addr = 0x0100007F;
	n = ((BindFn)GetProcAddress(GetModuleHandleA("ws2_32.dll"), "bind"))(s, (const struct sockaddr*)&in, n);
	if (!n) dev_bound((unsigned char)((char*)&in.sin_port)[0] << 8 | (unsigned char)((char*)&in.sin_port)[1]);
	return n;
}
#pragma comment(linker, "/export:bind=samlp_bind")

typedef int (WSAAPI *SendFn)(SOCKET, const char*, int, int, const struct sockaddr*, int);
__declspec(dllexport) int WSAAPI samlp_sendto(SOCKET s, const char* b, int n, int f, const struct sockaddr* to, int tn) {
	static int loss = -1; static DWORD first; static unsigned sent, dropped, seed = 12345;
	if (loss < 0) { char v[16] = "0"; GetEnvironmentVariableA("SAMLP_LOSS", v, sizeof v); loss = atoi(v); dev_knock(); first = dev_ms(); }
	++sent;
	/* the first <count> sends of that message (a safe one: 9 bytes of envelope, then its tag) */
	static int late = -1; static char tag[16] = "";
	if (late < 0) { late = GetEnvironmentVariableA("SAMLP_LATE", tag, sizeof tag) > 5 ? atoi(tag + 5) : 0; }
	if (late && n > 13 && !memcmp(b, "SAFE", 4) && !memcmp(b + 9, tag, 4)
		&& (memcmp(tag, "LVLC", 4) || b[22])) {   /* not the reminders of the start floor */ --late; return n; }
	/* one message lost for good: every datagram with this text in it, for three seconds after the first one */
	static char eat[32] = "?"; static DWORD ate; static size_t el;
	if (eat[0] == '?') { eat[0] = 0; GetEnvironmentVariableA("SAMLP_EAT", eat, sizeof eat); el = strlen(eat); }
	if (el && (!ate || dev_ms() - ate < 3000)) {
		for (int i = 0; i + (int)el <= n; ++i) { if (!memcmp(b + i, eat, el)) { if (!ate) { ate = dev_ms() | 1; } return n; } }
	}
	seed = seed * 1103515245u + 12345u;
	if (loss && dev_ms() - first > 12000 && (int)((seed >> 16) % 100) < loss) {
		++dropped;
		if (dropped % 20 == 0) { FILE* o = fopen("samlp.txt", "w"); if (o) { fprintf(o, "dropped %u of %u\n", dropped, sent); fclose(o); } }
		return n;
	}
	return ((SendFn)GetProcAddress(GetModuleHandleA("ws2_32.dll"), "sendto"))(s, b, n, f, to, tn);
}