/* Part of SAMLP.dll, so in test copies only: it makes the very exe players get start sooner, run faster and say why it
   died, without a line of it in that exe. run_all_tests.py switches it on with SAMLP_DEV=1; without that it does nothing.
     - pictures are never shown, so nothing waits for the monitor (180 Hz held every test to 3 times real time)
     - nothing is drawn either, but for the hidden pass that finds what is under the cursor (SAMLP_DRAW=1: everything is)
     - sounds are opened but not unpacked (SAMLP_SOUND=1: as in the real game)
     - the "Turning Wheel" fade at the start is over at once
     - SAMLP_PAIR=<port>:<0 host, 1 joiner>: the joiner knocks as soon as the host's door is open, and in a sped-up game
       neither copy gets more than two frames ahead of the other, however busy the PC is
     - SAMLP_DIE=crash, throw or hang: does that after ten seconds of game, for why_check.py
     - windows slide in game time, not by how fast the PC draws, so a click lands the same on every PC
     - the user's mouse is never moved, locked in or listened to
     - a crash is written to crash.txt with its calls, and no error box ever opens
   SAMLP_VARS=<name>:<hex offset>,...: where the exe keeps the variables used here, from the linker's map. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char folder[MAX_PATH];
static int fast;                      /* times faster than real time; 0 = at the game's own speed */
static volatile LONG64 frames;
static struct Pair { volatile LONG64 at[2]; volatile LONG open, knocked, gone[2]; } *pair;
static int me;
static char die;

static void died(const char* what, CONTEXT* c);
static int number(const char* name, int none) { char v[16]; return GetEnvironmentVariableA(name, v, sizeof v) ? atoi(v) : none; }

/* The time samlp.c counts in: the game's own, so that a busy PC changes nothing. */
DWORD dev_ms(void) { return fast ? (DWORD)(frames * 1000 / 60) : GetTickCount(); }

/* ---- a module's own table of imported functions (NULL: the exe's) ---- */
static void* instead_in(const char* module, const char* dll, const char* starts, void* mine) {
	char* exe = (char*)GetModuleHandleA(module);
	IMAGE_NT_HEADERS* nt = (IMAGE_NT_HEADERS*)(exe + ((IMAGE_DOS_HEADER*)exe)->e_lfanew);
	IMAGE_IMPORT_DESCRIPTOR* d = (IMAGE_IMPORT_DESCRIPTOR*)(exe + nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT].VirtualAddress);
	for (; d->Name; ++d) {
		if (_stricmp(exe + d->Name, dll)) continue;
		IMAGE_THUNK_DATA* name = (IMAGE_THUNK_DATA*)(exe + d->OriginalFirstThunk), *at = (IMAGE_THUNK_DATA*)(exe + d->FirstThunk);
		for (; name->u1.AddressOfData; ++name, ++at) {
			DWORD old; void* was;
			if (IMAGE_SNAP_BY_ORDINAL(name->u1.Ordinal) || strncmp(((IMAGE_IMPORT_BY_NAME*)(exe + name->u1.AddressOfData))->Name, starts, strlen(starts))) continue;
			was = (void*)at->u1.Function;
			VirtualProtect(&at->u1.Function, sizeof(void*), PAGE_READWRITE, &old);
			at->u1.Function = (ULONGLONG)mine;
			VirtualProtect(&at->u1.Function, sizeof(void*), old, &old);
			return was;
		}
	}
	return NULL;
}

static void* instead(const char* dll, const char* starts, void* mine) { return instead_in(NULL, dll, starts, mine); }

/* ---- the real mouse is the user's: the game has one of its own, which it moves and asks for as if it were real ---- */
static POINT mouse;
static BOOL WINAPI move(int x, int y) { mouse.x = x; mouse.y = y; return TRUE; }
static BOOL WINAPI where(POINT* p) { *p = mouse; return TRUE; }
static BOOL WINAPI lock_in(const RECT* r) { (void)r; return TRUE; }

static void* variable(const char* name) {
	static char all[512]; char* at; char key[40];
	if (!all[0]) { all[0] = ','; GetEnvironmentVariableA("SAMLP_VARS", all + 1, sizeof all - 1); }
	sprintf(key, ",%s:", name); at = strstr(all, key);
	return at ? (char*)GetModuleHandleA(NULL) + strtoull(at + strlen(key), NULL, 16) : NULL;
}

/* ---- drawing: only inside GO_GetPixelU32, which draws the uids of the things in view and reads one pixel ---- */
typedef unsigned (*Pixel)(int, int, void*);
static Pixel pixel; static int looking;
static void (APIENTRY *arrays)(unsigned, int, int);
static void APIENTRY draw(unsigned what, int from, int count) { if (looking) arrays(what, from, count); }
static unsigned APIENTRY no_error(void) { return 0; }   /* asking makes the driver finish what it is doing */
static unsigned under_cursor(int x, int y, void* camera) { unsigned uid; looking = 1; uid = pixel(x, y, camera); looking = 0; return uid; }

/* Every "call <it>" in the exe calls mine instead; how many there were. */
static int calls(char* it, void* mine) {
	char* exe = (char*)GetModuleHandleA(NULL), *near_exe = NULL, *p; int n = 0; DWORD old;
	IMAGE_SECTION_HEADER* text = IMAGE_FIRST_SECTION((IMAGE_NT_HEADERS*)(exe + ((IMAGE_DOS_HEADER*)exe)->e_lfanew));
	for (p = exe - 0x10000; !near_exe && p > exe - 0x40000000; p -= 0x10000) near_exe = (char*)VirtualAlloc(p, 4096, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE);
	if (!near_exe) return 0;
	memcpy(near_exe, "\x48\xB8", 2); memcpy(near_exe + 2, &mine, 8); memcpy(near_exe + 10, "\xFF\xE0", 2);   /* mov rax, mine; jmp rax */
	p = exe + text->VirtualAddress; VirtualProtect(p, text->Misc.VirtualSize, PAGE_EXECUTE_READWRITE, &old);
	for (; p < exe + text->VirtualAddress + text->Misc.VirtualSize - 5; ++p)
		if (*p == (char)0xE8 && p + 5 + *(int*)(p + 1) == it) { *(int*)(p + 1) = (int)(near_exe - (p + 5)); ++n; }
	VirtualProtect(exe + text->VirtualAddress, text->Misc.VirtualSize, old, &old);
	FlushInstructionCache(GetCurrentProcess(), NULL, 0);
	return n;
}

/* ---- windows slide and fade by the measured frame rate; here a frame is always 1/60 s of game, however fast the PC is ---- */
static double slide(double at_fps) { return at_fps / 60; }

/* ---- a finished picture ---- */
static void picture(void* window) {
	static void (APIENTRY *finish)(void); static int* stage; static char *begun, *fading, *faded;
	if (!finish) {
		finish = (void (APIENTRY *)(void))GetProcAddress(GetModuleHandleA("opengl32.dll"), "glFinish");
		stage = variable("introstage"); begun = variable("initialized"); fading = variable("fadeout"); faded = variable("fadefinished");
	}
	if (die && frames > 600 + 300) {
		if (die == 'c') *(volatile int*)8 = 1;
		if (die == 't') RaiseException(0xE0000001, 0, 0, NULL);
		for (;;) Sleep(1);
	}
	if (frames % 4 == 0) finish();   /* so the graphics card never falls far behind */
	++frames;
	if (stage && begun && fading && faded && *begun && *stage == -1) { *fading = 1; *faded = 1; }
	if (pair && fast && pair->open && pair->knocked) {
		DWORD since = GetTickCount(); LONG64 mine = ++pair->at[me];
		while (mine > pair->at[!me] + 2 && !pair->gone[!me]) {
			if (GetTickCount() - since > 100) { pair->at[me] = pair->at[!me] + 2; break; }   /* the other is loading a floor */
			Sleep(0);
		}
	}
	(void)window;
}

/* ---- sounds ---- */
typedef int (*Create)(void*, const char*, unsigned, void*, void**);
static Create create;
static int sound(void* system, const char* file, unsigned mode, void* more, void** out) {
	if (file && !(mode & (0x80 | 0x400 | 0x800))) mode |= 0x2000;   /* not a stream, not made in memory: FMOD_OPENONLY */
	return create(system, file, mode, more, out);
}

/* ---- the two copies of an online game (called from samlp.c) ---- */
void dev_bound(int port) { if (pair && !me && port) pair->open = 1; }
void dev_knock(void) {
	DWORD since = GetTickCount();
	if (!pair || !me || pair->knocked) return;
	while (!pair->open && !pair->gone[0] && GetTickCount() - since < 90000) Sleep(5);
	pair->knocked = 1;
}

/* ---- why it died ---- */
static void died(const char* what, CONTEXT* c) {
	static LONG once; static char out[8192]; int n, i; char path[MAX_PATH + 16]; HANDLE f; DWORD wrote;
	CONTEXT now;
	if (InterlockedExchange(&once, 1)) return;
	if (!c) { RtlCaptureContext(&now); c = &now; }
	n = sprintf(out, "%.900s\n", what);
	for (i = 0; i < 40 && c->Rip; ++i) {
		HMODULE m = NULL; char name[MAX_PATH] = "?"; char* s; ULONG64 base, frame; void* data; RUNTIME_FUNCTION* fn;
		GetModuleHandleExA(6, (LPCSTR)c->Rip, &m); if (m) GetModuleFileNameA(m, name, sizeof name);
		s = strrchr(name, '\\'); n += sprintf(out + n, "%.60s+%llx\n", s ? s + 1 : name, (unsigned long long)(c->Rip - (m ? (ULONG64)m : 0)));
		fn = RtlLookupFunctionEntry(c->Rip, &base, NULL);
		if (fn) RtlVirtualUnwind(0, base, c->Rip, fn, c, &data, &frame, NULL);
		else { if (IsBadReadPtr((void*)c->Rsp, 8)) break; c->Rip = *(ULONG64*)c->Rsp; c->Rsp += 8; }
	}
	sprintf(path, "%s\\crash.txt", folder);
	f = CreateFileA(path, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL);
	if (f != INVALID_HANDLE_VALUE) { WriteFile(f, out, n, &wrote, NULL); CloseHandle(f); }
}

static LPTOP_LEVEL_EXCEPTION_FILTER theirs;
static LONG WINAPI last(EXCEPTION_POINTERS* e) {
	EXCEPTION_RECORD* r = e->ExceptionRecord; char what[1000]; CONTEXT c = *e->ContextRecord;
	if (r->ExceptionCode == 0xC0000005) sprintf(what, "%s address %llx", r->ExceptionInformation[0] ? "wrote to" : "read from", (unsigned long long)r->ExceptionInformation[1]);
	else if (r->ExceptionCode == 0xC00000FD) sprintf(what, "ran out of stack (endless recursion)");
	else if (r->ExceptionCode == 0xE06D7363) {   /* a C++ exception; most are a std::exception: vtable, then its text */
		const char* text = NULL; ULONG64* o = (ULONG64*)r->ExceptionInformation[1];
		if (!IsBadReadPtr(o, 16)) text = (const char*)o[1];
		sprintf(what, "a C++ exception nobody caught: %.800s", text && !IsBadStringPtrA(text, 800) ? text : "(no text)");
	}
	else sprintf(what, "exception %08lx", r->ExceptionCode);
	died(what, &c);
	return theirs ? theirs(e) : EXCEPTION_CONTINUE_SEARCH;
}
static LPTOP_LEVEL_EXCEPTION_FILTER WINAPI set_filter(LPTOP_LEVEL_EXCEPTION_FILTER f) {
	theirs = f; SetUnhandledExceptionFilter(last); return NULL;
}
static void __cdecl aborted(int s) { (void)s; died("abort() was called", NULL); TerminateProcess(GetCurrentProcess(), 3); }
static int box(unsigned flags, const char* title, const char* text, void* window) {
	char what[1000]; (void)flags; (void)window;
	sprintf(what, "the game opened an error box: %.200s: %.700s", title, text); died(what, NULL); return 0;
}

BOOL WINAPI DllMain(HINSTANCE self, DWORD why, LPVOID more) {
	(void)self; (void)more;
	if (why == DLL_PROCESS_DETACH) { if (pair) pair->gone[me] = 1; return TRUE; }
	if (why != DLL_PROCESS_ATTACH || !number("SAMLP_DEV", 0)) return TRUE;
	GetCurrentDirectoryA(sizeof folder, folder);
	fast = number("SAMLP_SPEED", 0); { char v[16]; if (GetEnvironmentVariableA("SAMLP_DIE", v, sizeof v)) die = v[0]; }
	if (!instead_in("SDL2.dll", "USER32.dll", "SetCursorPos", move) || !instead_in("SDL2.dll", "USER32.dll", "GetCursorPos", where)
		|| !instead_in("SDL2.dll", "USER32.dll", "ClipCursor", lock_in)) died("SDL2.dll could still move the user's mouse", NULL);
	instead("SDL2.dll", "SDL_GL_SwapWindow", picture);
	if (fast) { char* scale = variable("getFPSScale"); if (scale && calls(scale, slide) < 100) died("getFPSScale: windows would slide at the PC's speed", NULL); }
	pixel = (Pixel)variable("GO_GetPixelU32");
	if (!number("SAMLP_DRAW", 0) && pixel && calls((char*)pixel, under_cursor)) {
		arrays = (void (APIENTRY *)(unsigned, int, int))instead("OPENGL32.dll", "glDrawArrays", draw);
		instead("OPENGL32.dll", "glGetError", no_error);
	}
	if (!number("SAMLP_SOUND", 0)) create = (Create)instead("fmod.dll", "?createSound@System@FMOD@@", sound);
	{
		void (__cdecl *(__cdecl *sig)(int, void (__cdecl*)(int)))(int) = (void*)GetProcAddress(GetModuleHandleA("ucrtbase.dll"), "signal");
		SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
		if (sig) sig(22, aborted);   /* SIGABRT */
		SetUnhandledExceptionFilter(last);
		instead("KERNEL32.dll", "SetUnhandledExceptionFilter", set_filter);
		instead("SDL2.dll", "SDL_ShowSimpleMessageBox", box);
	}
	{
		char v[32], name[64]; HANDLE h;
		if (GetEnvironmentVariableA("SAMLP_PAIR", v, sizeof v)) {
			me = strstr(v, ":1") != NULL; sprintf(name, "Local\\samlp_%d_%d", atoi(v), number("SAMLP_RUN", 0));
			h = CreateFileMappingA(INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, sizeof *pair, name);
			if (h) pair = (struct Pair*)MapViewOfFile(h, FILE_MAP_ALL_ACCESS, 0, 0, sizeof *pair);
		}
	}
	return TRUE;
}
