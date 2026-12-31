/* The stand-in for the Steam library (stand_ins.py). Every Steam interface is an object whose methods all answer 0: not
   logged on, no lobby, no friends, no achievement, no DLC. The slot numbers are the order in the headers of SDK 1.58. */
#include <stdlib.h>
#include <string.h>
#define API
typedef void* (*Slot)();
typedef struct { Slot* methods; } Interface;

static void* zero() { return 0; }
static const char* text() { return ""; }
static const char* name() { return "Tester"; }
API void* SteamInternal_FindOrCreateUserInterface(int user, const char* version)
{
	Interface* i = malloc(sizeof *i);
	int n;
	(void)user;
	i->methods = malloc(256 * sizeof(Slot));
	for ( n = 0; n < 256; ++n ) { i->methods[n] = (Slot)zero; }
	if ( !strncmp(version, "SteamFriends", 12) ) { i->methods[0] = i->methods[7] = (Slot)name; }             /* Get(Friend)PersonaName */
	if ( !strncmp(version, "STEAMAPPS_", 10) ) { i->methods[4] = i->methods[5] = (Slot)text; }                    /* languages */
	return i;
}

/* the accessors of steam_api_internal.h: { how to fill it, filled yet, the interface } */
API void* SteamInternal_ContextInit(void** data)
{
	if ( !data[1] ) { data[1] = (void*)1; ((void (*)(void*))data[0])(&data[2]); }
	return &data[2];
}
API char SteamAPI_Init(void) { return 1; }   /* an old library: it has no SteamInternal_SteamAPI_Init */
API char SteamAPI_RestartAppIfNecessary(unsigned int app) { (void)app; return 0; }
API int SteamAPI_GetHSteamUser(void) { return 1; }
API void SteamAPI_RunCallbacks(void) {}
API void SteamAPI_Shutdown(void) {}
API void SteamAPI_RegisterCallback(void* c, int id) { (void)c; (void)id; }
API void SteamAPI_UnregisterCallback(void* c) { (void)c; }
API void SteamAPI_RegisterCallResult(void* c, unsigned long long call) { (void)c; (void)call; }
API void SteamAPI_UnregisterCallResult(void* c, unsigned long long call) { (void)c; (void)call; }
