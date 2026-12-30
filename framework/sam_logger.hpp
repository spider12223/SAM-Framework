/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_logger.hpp
	Desc: console + file logger for the S.A.M Barony modding framework.
	      This is the first system built -- every other S.A.M system depends
	      on it, so it has no dependency on any other S.A.M file and only a
	      minimal dependency on the C++ standard library.

	v0.7.0 -- structured session logs: a boxed session header, phase sections
	(INIT / MOD LOAD / GAMEPLAY), a load-summary and session-summary block,
	5-session rotation, a persistent session counter, ERROR "!!!" highlighting,
	and session-relative timestamps during gameplay.

	Usage:
	    SAMLogger::init(outputdir);            // once, from initApp()
	    SAM_INFO("CORE", "S.A.M initializing...");
	    SAM_WARN("ITEMS", "No model found, using fallback");
	    SAM_ERROR("SYNC", "Mod list mismatch");
	    SAM_DEBUG("LOADER", "verbose detail");  // only shown when debug mode on

-------------------------------------------------------------------------------*/

#pragma once

#include <string>
#include <vector>
#include <map>
#include <fstream>
#include <mutex>
#include <chrono>

// S.A.M framework version -- stamped into the session banner in the log file.
#define SAM_FRAMEWORK_VERSION "3.20.0"

// Barony release this build is patched against -- shown in the session banner.
#define SAM_BARONY_TARGET "5.0.2"

// NOTE: members are CamelCase on purpose. Barony's src/game.hpp does
// `#define DEBUG 1` and <windows.h> (wingdi.h) does `#define ERROR 0`, so
// all-caps enum members (DEBUG/ERROR) get macro-expanded and break the enum
// when this header is included inside a Barony translation unit. CamelCase
// names can't collide with those all-caps macros.
enum class SAMLogLevel
{
	Info,
	Warn,
	Error,
	Debug
};

// Counts handed to logLoadSummary() after all mods finish loading. The loader
// fills these from its registries; the logger owns only the presentation.
struct SAMLoadStats
{
	int mods = 0;
	int classesRegistered = 0, classesDeclared = 0;
	int itemsRegistered = 0,   itemsDeclared = 0;
	int monstersRegistered = 0, monstersDeclared = 0;
	int spawnLevels = 0;
	int scriptsLua = 0, scriptsJs = 0; // scriptsJs counts .js + .ts
	int patchOps = 0,   patchFiles = 0;
	int plugins = 0;
};

class SAMLogger
{
public:
	// Opens <outputDir>/sam_log.txt, rotates old sessions (keeps the most recent
	// 5), bumps the persistent session counter (<outputDir>/sam_session.txt),
	// enables ANSI colour on Windows consoles, and writes the boxed session
	// header followed by the INIT section. Idempotent. If the log file cannot be
	// opened, logging still proceeds to stdout.
	static void init(const std::string& outputDir, bool debugModeEnabled = false);

	// Closes the log file. Optional -- mainly for a clean standalone test run.
	static void shutdown();

	// Core logging entry point. DEBUG messages are suppressed unless debug
	// mode is enabled. Thread-safe.
	static void log(SAMLogLevel level, const std::string& module, const std::string& message);

	// Convenience wrappers around log().
	static void info(const std::string& module, const std::string& message);
	static void warn(const std::string& module, const std::string& message);
	static void error(const std::string& module, const std::string& message);
	static void debug(const std::string& module, const std::string& message);

	// ---- structured sections (v0.7.0) -----------------------------------------

	// Mark the start of mod loading (opens the MOD LOAD section + starts the
	// load-time clock). Called by the loader before it scans mods.
	static void beginModLoad();

	// Print the LOAD SUMMARY block from the loader's final counts. Ends the load
	// clock. Called once, after all mods are registered.
	static void logLoadSummary(const SAMLoadStats& stats);

	// Print the SESSION SUMMARY block + closing box. Called from the loader's
	// unload path when SAM tears down (Mods::unloadMods).
	static void logSessionSummary();

	// ---- gameplay counters (v0.7.0) -------------------------------------------

	// A hook was dispatched to `scriptsReached` scripts. The FIRST call opens the
	// GAMEPLAY section. Called from each runtime's dispatchEvent().
	// `eventName` is tallied so the session summary can report WHICH hooks fired and how
	// often, instead of one log line per dispatch (which was 80% of a real session).
	static void noteHookFired(int scriptsReached, const char* eventName = nullptr);
	// A host API function was invoked (from a script). Called by sam_* bindings.
	static void noteApiCall();
	// A script was disabled by an on_event error. Called from dispatchEvent().
	static void noteScriptError();

	// Every error logged since the mods began to load: what did not load, for the menu to show.
	static const std::vector<std::string>& loadProblems() { return loadErrors; }
	static void clearLoadProblems() { loadErrors.clear(); }

	// Legacy rule/separator (kept for compatibility; now draws a section divider).
	static void separator(const std::string& label = "");

	// Toggle verbose DEBUG output at runtime (SAM_DEBUG=1 style flag).
	static void setDebugMode(bool enabled) { debugMode = enabled; }
	static bool isDebugMode() { return debugMode; }
	static bool isInitialized() { return initialized; }

private:
	// Which phase we are in -- controls the relative-time suffix on gameplay lines.
	enum class Phase { Init, ModLoad, Gameplay };

	// Consecutive-duplicate collapsing: a per-frame hook would otherwise emit the same

	// line hundreds of times and bury everything else. See SAMLogger::log.

	static std::string repeatModule;

	static std::string repeatMessage;

	static SAMLogLevel repeatLevel;

	static int repeatCount;

	static std::map<std::string, long long> hookTally;

	static void flushRepeatLocked();


	static std::vector<std::string> loadErrors;
	static std::ofstream logFile;
	static std::mutex logMutex;
	static bool debugMode;
	static bool initialized;
	static bool summaryWritten; // guards the session summary against a double write

	// Session state.
	static int         sessionNumber;
	static Phase       phase;
	static std::chrono::steady_clock::time_point sessionStart;
	static std::chrono::steady_clock::time_point modLoadStart;
	static long long   loadMillis;      // measured mod-load time
	// Cumulative counters.
	static long long   warnCount, errorCount, hookCount, hookScriptsTotal, apiCallCount, scriptErrorCount;
	// Snapshots taken at logLoadSummary(), so the session summary reports the
	// gameplay-phase deltas.
	static long long   warnAtLoadEnd, errorAtLoadEnd;

	// Emit a raw line (already fully formatted) to both sinks. Caller holds lock.
	static void emitRaw(const std::string& fileLine, const char* color, const std::string& stdoutLine);

	static std::string getTimestamp();         // "HH:MM:SS"
	static std::string getDateTimeStamp();     // "YYYY-MM-DD HH:MM:SS"
	static std::string relativeStamp();        // "+H:MM:SS" since session start
	static std::string levelToString(SAMLogLevel level);  // padded to 5 chars
	static const char* levelToColor(SAMLogLevel level);   // ANSI colour code
	static std::string padModule(const std::string& module);  // padded to 8 chars

	static void rotateAndOpen(const std::string& path);   // keep last 5 sessions
	static int  bumpSessionCounter(const std::string& dir);
	static int  readSessionCounter(const std::string& dir);
	static void writeSessionHeader();

	// TWO COPIES OF THE GAME IN ONE FOLDER. Testing multiplayer alone means launching the
	// same install twice and joining 127.0.0.1, and both copies would otherwise open, rotate
	// and truncate the same sam_log.txt: the host's log would be archived and emptied the
	// moment the client started, and the two runs would interleave line by line. Each copy
	// therefore claims a numbered slot by holding a lock file open exclusively, and writes
	// sam_log.txt (slot 1), sam_log_2.txt, sam_log_3.txt ... Only slot 1 rotates and only
	// slot 1 bumps the session counter; the rest leave the first copy's files alone.
	// 1 in singleplayer and for the first copy, so nothing changes for a normal launch.
	// A machine that cannot create the lock file at all (Controlled Folder Access, an AV
	// policy, a share with no locking) gets slot 1 as well, so an ordinary launch never
	// silently writes its session to sam_log_8.txt; see claimInstanceSlot's comment.
	static int  instanceIndex;
	static int  claimInstanceSlot(const std::string& dir);  // 1-based; holds the lock
	static void releaseInstanceSlot();
};

/*-------------------------------------------------------------------------------
	Convenience macros -- the intended way to call the logger everywhere in SAM.
-------------------------------------------------------------------------------*/
#define SAM_INFO(module, msg)  SAMLogger::info((module), (msg))
#define SAM_WARN(module, msg)  SAMLogger::warn((module), (msg))
#define SAM_ERROR(module, msg) SAMLogger::error((module), (msg))
#define SAM_DEBUG(module, msg) SAMLogger::debug((module), (msg))
