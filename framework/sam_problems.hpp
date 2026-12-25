// sam_problems.hpp -- what went wrong in a mod, said on the screen as well as in sam_log.txt.
//
// ONE ERROR SKIPS ONE CALL. A handler that raises an error used to switch its whole script off for
// the session. Now that one call is skipped, and only after three errors in the same event is that
// event switched off for that script, until the next floor. A runaway loop or full memory still
// stops the script at once: the runtimes do that themselves and call stopped().
#pragma once

#include <string>

namespace SAMProblems
{
	// A handler for `event` raised an error.
	void strike(const std::string& mod, const std::string& script, const std::string& event);
	// Is `event` switched off for this script? One comparison while nothing is.
	bool isOff(const std::string& script, const std::string& event);
	// A whole script was stopped for the session.
	void stopped(const std::string& mod, const std::string& script, const std::string& why);
	// Every count starts again: a new floor, or the mods loaded anew.
	void onFloorChange();

	// Read a script before it runs and warn in the log about sam_ functions and events that do not
	// exist, with the nearest real name. Never stops a script.
	void checkNames(const std::string& path);
}
