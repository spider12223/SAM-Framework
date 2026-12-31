/*-------------------------------------------------------------------------------

	S.A.M Framework
	File: unix/sam_unix.cpp
	Desc: what only the Linux and macOS builds need. Windows does not compile it.

-------------------------------------------------------------------------------*/

#include <cstdlib>
#include <cstring>
#include <string>
#include <sys/wait.h>
#include <unistd.h>
#include <dlfcn.h>

#include "nfd.h"
#include "main.hpp" // STEAMWORKS, printlog

#ifdef STEAMWORKS
#include <steam/steam_api.h>

// S.A.M is built with one Steamworks SDK everywhere, but it runs with the libsteam_api the game brings, and the one in
// Barony's Linux and macOS versions can be older. The old ones have no SteamInternal_SteamAPI_Init, they start with
// SteamAPI_Init. Everything else S.A.M and the game call is in both, and the Steam client itself knows every version
// of its interfaces. So the start is looked up here instead of linked.
extern "C" ESteamAPIInitResult SteamInternal_SteamAPI_Init(const char* versions, SteamErrMsg* why)
{
	typedef ESteamAPIInitResult (*NewInit)(const char*, SteamErrMsg*);
	typedef bool (*OldInit)();
	if ( const auto init = (NewInit)dlsym(RTLD_NEXT, "SteamInternal_SteamAPI_Init") ) { return init(versions, why); }
	const auto init = (OldInit)dlsym(RTLD_NEXT, "SteamAPI_Init");
	printlog("[STEAM]: the game's Steam library is an older one%s\n", init ? "" : " and has no start S.A.M knows");
	if ( init && init() ) { return k_ESteamAPIInitResult_OK; }
	if ( why ) { strncpy(*why, "SteamAPI_Init failed", sizeof(SteamErrMsg) - 1); (*why)[sizeof(SteamErrMsg) - 1] = '\0'; }
	return k_ESteamAPIInitResult_FailedGeneric;
}
#endif

// The folder window. The desktop's own program shows it, so S.A.M needs no window library of its own.
static std::string s_nfdError = "";

// Runs a program without a shell, so nothing in a path can be read as a command. Its answer, or false when it is not there.
static bool ask(const char* const* args, std::string& answer, int& code)
{
	int out[2];
	if ( pipe(out) ) { return false; }
	const pid_t child = fork();
	if ( child < 0 ) { close(out[0]); close(out[1]); return false; }
	if ( child == 0 )
	{
		dup2(out[1], STDOUT_FILENO); close(out[0]); close(out[1]);
		execvp(args[0], const_cast<char* const*>(args));
		_exit(127);
	}
	close(out[1]);
	char part[512]; ssize_t n;
	while ( (n = read(out[0], part, sizeof(part))) > 0 ) { answer.append(part, (size_t)n); }
	close(out[0]);
	int status = 0;
	waitpid(child, &status, 0);
	code = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
	return code != 127;
}

extern "C" nfdresult_t NFD_PickFolder(const nfdchar_t* defaultPath, nfdchar_t** outPath)
{
	const std::string from = defaultPath && defaultPath[0] ? defaultPath : ".";
	std::string answer; int code = 0;
#ifdef __APPLE__
	const char* const mac[] = { "osascript", "-e", "on run argv", "-e",
		"POSIX path of (choose folder with prompt \"Choose your mod's folder\" default location (POSIX file (item 1 of argv)))",
		"-e", "end run", from.c_str(), nullptr };
	const bool shown = ask(mac, answer, code);
#else
	const std::string zenityFrom = "--filename=" + from + "/";
	const char* const zenity[] = { "zenity", "--file-selection", "--directory", zenityFrom.c_str(), nullptr };
	const char* const kdialog[] = { "kdialog", "--getexistingdirectory", from.c_str(), nullptr };
	const bool shown = ask(zenity, answer, code) || ask(kdialog, answer, code);
#endif
	if ( !shown ) { s_nfdError = "No program to choose a folder with (zenity or kdialog)."; return NFD_ERROR; }
	while ( !answer.empty() && (answer.back() == '\n' || answer.back() == '/') ) { answer.pop_back(); }
	if ( code != 0 || answer.empty() ) { return NFD_CANCEL; }
	*outPath = strdup(answer.c_str());
	return NFD_OKAY;
}

extern "C" const char* NFD_GetError(void) { return s_nfdError.c_str(); }
