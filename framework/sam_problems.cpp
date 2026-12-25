/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_problems.cpp
	Desc: errors in mods, counted and shown. See sam_problems.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_problems.hpp"
#include "sam_logger.hpp"

#include "main.hpp"
#include "game.hpp"
#include "player.hpp"
#include "net.hpp"

#include <algorithm>
#include <cctype>
#include <cstring>
#include <fstream>
#include <iterator>
#include <map>
#include <set>
#include <sstream>
#include <vector>

namespace
{
	constexpr int MAX_STRIKES = 3;
	std::map<std::pair<std::string, std::string>, int> s_strikes;   // (script, event) -> errors on this floor
	bool s_anyOff = false;

	// Scripts run on the host, so only the host is told.
	void say(const std::string& line)
	{
		SAM_WARN("SAM", line);
		if ( !intro ) { messagePlayer(clientnum, MESSAGE_MISC, "[S.A.M] %s", line.c_str()); }
	}
}

void SAMProblems::strike(const std::string& mod, const std::string& script, const std::string& event)
{
	SAMLogger::noteScriptError();
	const int n = ++s_strikes[{ script, event }];
	if ( n < MAX_STRIKES )
	{
		SAM_WARN("SAM", "That call of '" + event + "' in '" + script + "' was skipped (" + std::to_string(n) + " of "
			+ std::to_string(MAX_STRIKES) + " errors before it is switched off until the next floor).");
		return;
	}
	s_anyOff = true;
	if ( n == MAX_STRIKES )
	{
		say("The mod " + mod + " had " + std::to_string(MAX_STRIKES) + " errors in " + event
			+ ". That part of it is off until the next floor. Details: sam_log.txt.");
	}
}

bool SAMProblems::isOff(const std::string& script, const std::string& event)
{
	if ( !s_anyOff ) { return false; }
	auto it = s_strikes.find({ script, event });
	return it != s_strikes.end() && it->second >= MAX_STRIKES;
}

void SAMProblems::stopped(const std::string& mod, const std::string& script, const std::string& why)
{
	SAMLogger::noteScriptError();
	SAM_WARN("SAM", "Script '" + script + "' is stopped for this session.");
	say("The mod " + mod + " was stopped: " + why + ". Details: sam_log.txt.");
}

void SAMProblems::onFloorChange()
{
	s_strikes.clear();
	s_anyOff = false;
}

namespace
{
	// How many letters to add, drop or change to get from a to b.
	size_t distance(const std::string& a, const std::string& b)
	{
		std::vector<size_t> row(b.size() + 1);
		for ( size_t j = 0; j <= b.size(); ++j ) { row[j] = j; }
		for ( size_t i = 1; i <= a.size(); ++i )
		{
			size_t diagonal = row[0];
			row[0] = i;
			for ( size_t j = 1; j <= b.size(); ++j )
			{
				const size_t up = row[j];
				row[j] = std::min({ up + 1, row[j - 1] + 1, diagonal + (a[i - 1] != b[j - 1]) });
				diagonal = up;
			}
		}
		return row[b.size()];
	}

	// The known name closest to `name`, or "" when none is closer than `limit`.
	std::string nearest(const std::string& name, const std::set<std::string>& known, size_t limit)
	{
		std::string best;
		for ( const std::string& k : known )
		{
			const size_t d = distance(name, k);
			if ( d < limit ) { limit = d; best = k; }
		}
		return best;
	}

	const std::set<std::string> s_functions = {
#define SAM_MP(fn, kind, target, arg, refusal) #fn,
#include "sam_mp_contracts.inc"
#undef SAM_MP
	};
	const std::set<std::string> s_events = {
#include "sam_event_names.inc"
	};

	// sam_get_leader -> sam_get_follower_leader: the shortest function with the same words in the
	// same order and others between them, or "". Two words of its own at least, or anything would do.
	std::string sameWords(const std::string& name)
	{
		std::vector<std::string> words;
		std::stringstream in(name);
		for ( std::string w; std::getline(in, w, '_'); ) { words.push_back(w); }
		std::string best;
		for ( const std::string& f : s_functions )
		{
			size_t have = 0;
			std::stringstream other(f);
			for ( std::string w; std::getline(other, w, '_'); ) { if ( have < words.size() && w == words[have] ) { ++have; } }
			if ( words.size() > 2 && have == words.size() && (best.empty() || f.size() < best.size()) ) { best = f; }
		}
		return best;
	}
}

void SAMProblems::checkNames(const std::string& path)
{
	std::ifstream file(path.c_str(), std::ios::binary);
	const std::string s((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
	const bool lua = path.size() > 4 && path.compare(path.size() - 4, 4, ".lua") == 0;
	const std::string shortName = path.substr(path.find_last_of("/\\") + 1);

	auto at = [&](size_t i, const char* what) { return s.compare(i, strlen(what), what) == 0; };
	auto isName = [](char ch) { return isalnum((unsigned char)ch) || ch == '_'; };
	std::map<std::string, int> called;   // sam_ name that does not exist -> line of its first call
	std::set<std::string> handled;       // defined or tested by the script itself
	std::string previous;                // the word before this one, "" after anything but a space
	int line = 1;
	for ( size_t i = 0; i < s.size(); )
	{
		size_t end = i;                  // where the piece that starts here ends
		if ( lua && (at(i, "--[") || s[i] == '[') )
		{
			// --[[ comment ]], [[ string ]], and both with = signs between the brackets
			const size_t open = s[i] == '-' ? i + 3 : i + 1;
			size_t eq = open;
			while ( eq < s.size() && s[eq] == '=' ) { ++eq; }
			if ( eq < s.size() && s[eq] == '[' )
			{
				const std::string close = "]" + std::string(eq - open, '=') + "]";
				end = s.find(close, eq);
				end = end == std::string::npos ? s.size() : end + close.size();
			}
		}
		if ( end == i && at(i, lua ? "--" : "//") ) { end = std::min(s.find('\n', i), s.size()); }
		if ( end == i && !lua && at(i, "/*") ) { end = s.find("*/", i + 2); end = end == std::string::npos ? s.size() : end + 2; }
		if ( end == i && (s[i] == '"' || s[i] == '\'' || (!lua && s[i] == '`')) )
		{
			for ( end = i + 1; end < s.size() && s[end] != s[i] && (s[i] == '`' || s[end] != '\n'); ++end )
			{
				if ( s[end] == '\\' ) { ++end; }
			}
			end = std::min(end + 1, s.size());
			const std::string text = s.substr(i + 1, end - i - 2);
			// A mod may name its own events, so only a near miss is worth a word.
			if ( text.find(".on_") != std::string::npos && text.find(':') == std::string::npos && !s_events.count(text) )
			{
				const std::string meant = nearest(text, s_events, 4);
				if ( !meant.empty() )
				{
					SAM_WARN("SAM", shortName + ":" + std::to_string(line) + ": there is no event called '" + text
						+ "'. Did you mean '" + meant + "'?");
				}
			}
		}
		if ( end > i )
		{
			line += (int)std::count(s.begin() + i, s.begin() + end, '\n');
			previous.clear();
			i = end;
			continue;
		}
		if ( isName(s[i]) )
		{
			while ( end < s.size() && isName(s[end]) ) { ++end; }
			const std::string word = s.substr(i, end - i);
			if ( word.compare(0, 4, "sam_") == 0 && !s_functions.count(word) && !(i > 0 && (s[i - 1] == '.' || s[i - 1] == ':')) )
			{
				size_t next = end;
				while ( next < s.size() && isspace((unsigned char)s[next]) ) { ++next; }
				const bool call = next < s.size() && s[next] == '(' && previous != "function";
				if ( call ) { called.insert({ word, line }); }
				else { handled.insert(word); }
			}
			previous = word;
			i = end;
			continue;
		}
		if ( s[i] == '\n' ) { ++line; }
		if ( !isspace((unsigned char)s[i]) ) { previous.clear(); }
		++i;
	}
	for ( const auto& c : called )
	{
		if ( handled.count(c.first) ) { continue; }
		std::string meant = nearest(c.first, s_functions, std::max<size_t>(4, c.first.size() / 4));
		if ( meant.empty() ) { meant = sameWords(c.first); }
		SAM_WARN("SAM", shortName + ":" + std::to_string(c.second) + ": this S.A.M has no function called " + c.first + "."
			+ (meant.empty() ? std::string() : " Did you mean " + meant + "?"));
	}
}
