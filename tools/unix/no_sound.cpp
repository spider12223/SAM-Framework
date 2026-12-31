/* The stand-in for FMOD (stand_ins.py): a sound system that plays into nothing. Sounds are opened (a file that is no
   sound is refused), have a length, start, run, loop, pause and end in real time. Built only where FMOD's own headers are. */
#include <fmod.hpp>
#include <cstdio>
#include <cstring>
#include <algorithm>
#include <chrono>
#include <mutex>
#include <set>
#include <string>
#include <vector>
using namespace FMOD;
static double now() { return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

struct FakeSound { unsigned mode = 0, ms = 1000; int rate = 44100, channels = 1, bits = 16; void* user = nullptr; std::vector<char> pcm; };
struct FakeGroup { float volume = 1; };
struct FakeChannel { FakeSound* sound = nullptr; double at = 0, since = 0; bool paused = false, on = false; float volume = 1, pitch = 1; unsigned mode = 0; FMOD_CHANNELCONTROL_CALLBACK tell = nullptr; FMOD_VECTOR pos{}, vel{}; bool group = false; };
static FakeChannel s_channels[512]; static FakeChannel s_master; static int s_system, s_dsp; static FMOD_VECTOR s_ears[4][4];
static FakeChannel* C(const void* p) { return (FakeChannel*)p; }
static FakeSound* S(const void* p) { return (FakeSound*)p; }
static double place(FakeChannel* c) { return c->at + (c->paused ? 0 : (now() - c->since) * c->pitch); }
static bool alive(FakeChannel* c)
{
	if ( c->on && !c->group && !(c->mode & (FMOD_LOOP_NORMAL | FMOD_LOOP_BIDI)) && place(c) >= c->sound->ms )
	{
		c->on = false;
		if ( c->tell ) { c->tell((FMOD_CHANNELCONTROL*)c, FMOD_CHANNELCONTROL_CHANNEL, FMOD_CHANNELCONTROL_CALLBACK_END, nullptr, nullptr); }
	}
	return c->on;
}

static std::set<FakeSound*> s_open; static std::mutex s_lock;   // the game loads on several threads, and closes some sounds twice
static FMOD_RESULT done(FakeSound* s, Sound** out) { std::lock_guard<std::mutex> l(s_lock); s_open.insert(s); *out = (Sound*)s; return FMOD_OK; }
static FMOD_RESULT open(const char* what, FMOD_MODE mode, FMOD_CREATESOUNDEXINFO* more, Sound** out)
{
	auto* s = new FakeSound; s->mode = mode;
	if ( mode & FMOD_OPENUSER )
	{
		s->rate = more->defaultfrequency; s->channels = more->numchannels; s->pcm.resize(more->length); s->ms = (unsigned)(more->length * 1000.0 / (s->rate * s->channels * 2));
		return done(s, out);
	}
	std::string b;
	if ( mode & (FMOD_OPENMEMORY | FMOD_OPENMEMORY_POINT) ) { b.assign(what, more->length); }
	else
	{
		FILE* f = fopen(what, "rb"); if ( !f ) { delete s; return FMOD_ERR_FILE_NOTFOUND; }
		char part[65536]; size_t n; while ( (n = fread(part, 1, sizeof(part), f)) > 0 ) { b.append(part, n); } fclose(f);
	}
	auto u32 = [&b](size_t i) { unsigned v = 0; if ( i + 4 <= b.size() ) { memcpy(&v, b.data() + i, 4); } return v; };
	if ( b.compare(0, 4, "RIFF") == 0 )
	{
		const size_t fmt = b.find("fmt "), data = b.find("data"); const unsigned per = fmt == std::string::npos ? 0 : u32(fmt + 16);
		if ( data == std::string::npos || !per ) { delete s; return FMOD_ERR_FORMAT; }
		s->rate = (int)u32(fmt + 12); s->ms = (unsigned)(u32(data + 4) * 1000.0 / per);
	}
	else if ( b.compare(0, 4, "OggS") == 0 )
	{
		const size_t head = b.find("\x01vorbis"), last = b.rfind("OggS"); if ( head == std::string::npos ) { delete s; return FMOD_ERR_FORMAT; }
		s->rate = (int)u32(head + 12); s->ms = s->rate ? (unsigned)(u32(last + 6) * 1000.0 / s->rate) : 1000;
	}
	else if ( b.compare(0, 3, "ID3") != 0 && b.compare(0, 4, "fLaC") != 0 && !(b.size() > 2 && (unsigned char)b[0] == 0xFF) ) { delete s; return FMOD_ERR_FORMAT; }
	return done(s, out);
}

extern "C" FMOD_RESULT F_API FMOD_System_Create(FMOD_SYSTEM** system, unsigned int) { *system = (FMOD_SYSTEM*)&s_system; s_master.group = s_master.on = true; return FMOD_OK; }
// The game sometimes asks a sound or a channel that is not there, and FMOD answers with an error.
#define SOMETHING if ( !(const void*)this ) { return FMOD_ERR_INVALID_HANDLE; }
FMOD_RESULT F_API System::createSound(const char* n, FMOD_MODE m, FMOD_CREATESOUNDEXINFO* e, Sound** s) { return open(n, m, e, s); }
FMOD_RESULT F_API System::createStream(const char* n, FMOD_MODE m, FMOD_CREATESOUNDEXINFO* e, Sound** s) { return open(n, m, e, s); }
FMOD_RESULT F_API System::createChannelGroup(const char*, ChannelGroup** g) { auto* c = new FakeChannel; c->group = c->on = true; *g = (ChannelGroup*)c; return FMOD_OK; }
FMOD_RESULT F_API System::getMasterChannelGroup(ChannelGroup** g) { *g = (ChannelGroup*)&s_master; return FMOD_OK; }
FMOD_RESULT F_API System::createDSPByType(FMOD_DSP_TYPE, DSP** d) { *d = (DSP*)&s_dsp; return FMOD_OK; }
FMOD_RESULT F_API System::playSound(Sound* s, ChannelGroup*, bool paused, Channel** out)
{
	{ std::lock_guard<std::mutex> l(s_lock); if ( !s_open.count(S(s)) ) { return FMOD_ERR_INVALID_HANDLE; } }
	for ( auto& c : s_channels )
	{
		if ( alive(&c) ) { continue; }
		c = FakeChannel(); c.sound = S(s); c.on = true; c.paused = paused; c.since = now(); c.mode = c.sound->mode; if ( out ) { *out = (Channel*)&c; } return FMOD_OK;
	}
	return FMOD_ERR_CHANNEL_ALLOC;
}
FMOD_RESULT F_API System::update() { for ( auto& c : s_channels ) { alive(&c); } return FMOD_OK; }
FMOD_RESULT F_API System::getNumDrivers(int* n) { *n = 1; return FMOD_OK; }
FMOD_RESULT F_API System::getDriver(int* n) { *n = 0; return FMOD_OK; }
FMOD_RESULT F_API System::getDriverInfo(int, char* name, int len, FMOD_GUID* g, int* rate, FMOD_SPEAKERMODE* m, int* ch) { if ( name && len ) { snprintf(name, len, "nobody"); } if ( g ) { *g = FMOD_GUID(); } if ( rate ) { *rate = 44100; } if ( m ) { *m = FMOD_SPEAKERMODE_STEREO; } if ( ch ) { *ch = 2; } return FMOD_OK; }
FMOD_RESULT F_API System::getRecordNumDrivers(int* n, int* connected) { if ( n ) { *n = 0; } if ( connected ) { *connected = 0; } return FMOD_OK; }
FMOD_RESULT F_API System::getRecordPosition(int, unsigned int* p) { *p = 0; return FMOD_OK; }
FMOD_RESULT F_API System::isRecording(int, bool* r) { *r = false; return FMOD_OK; }
FMOD_RESULT F_API System::getSoftwareFormat(int* rate, FMOD_SPEAKERMODE* m, int* raw) { if ( rate ) { *rate = 44100; } if ( m ) { *m = FMOD_SPEAKERMODE_STEREO; } if ( raw ) { *raw = 2; } return FMOD_OK; }
FMOD_RESULT F_API System::getDSPBufferSize(unsigned int* len, int* n) { if ( len ) { *len = 1024; } if ( n ) { *n = 4; } return FMOD_OK; }
FMOD_RESULT F_API System::set3DListenerAttributes(int i, const FMOD_VECTOR* a, const FMOD_VECTOR* b, const FMOD_VECTOR* c, const FMOD_VECTOR* d) { const FMOD_VECTOR* v[4] = { a, b, c, d }; for ( int k = 0; k < 4; ++k ) { if ( v[k] ) { s_ears[i & 3][k] = *v[k]; } } return FMOD_OK; }
FMOD_RESULT F_API System::get3DListenerAttributes(int i, FMOD_VECTOR* a, FMOD_VECTOR* b, FMOD_VECTOR* c, FMOD_VECTOR* d) { FMOD_VECTOR* v[4] = { a, b, c, d }; for ( int k = 0; k < 4; ++k ) { if ( v[k] ) { *v[k] = s_ears[i & 3][k]; } } return FMOD_OK; }

FMOD_RESULT F_API Sound::release() { SOMETHING std::lock_guard<std::mutex> l(s_lock); if ( !s_open.erase(S(this)) ) { return FMOD_ERR_INVALID_HANDLE; } for ( auto& c : s_channels ) { if ( c.sound == S(this) ) { c.on = false; } } delete S(this); return FMOD_OK; }
FMOD_RESULT F_API Sound::getLength(unsigned int* n, FMOD_TIMEUNIT unit) { SOMETHING  *n = unit == FMOD_TIMEUNIT_PCM ? (unsigned)(S(this)->ms / 1000.0 * S(this)->rate) : unit == FMOD_TIMEUNIT_PCMBYTES ? (unsigned)S(this)->pcm.size() : S(this)->ms; return FMOD_OK; }
FMOD_RESULT F_API Sound::getDefaults(float* f, int* p) { SOMETHING  if ( f ) { *f = (float)S(this)->rate; } if ( p ) { *p = 128; } return FMOD_OK; }
FMOD_RESULT F_API Sound::getFormat(FMOD_SOUND_TYPE* t, FMOD_SOUND_FORMAT* f, int* ch, int* bits) { SOMETHING  if ( t ) { *t = FMOD_SOUND_TYPE_WAV; } if ( f ) { *f = FMOD_SOUND_FORMAT_PCM16; } if ( ch ) { *ch = S(this)->channels; } if ( bits ) { *bits = 16; } return FMOD_OK; }
FMOD_RESULT F_API Sound::getOpenState(FMOD_OPENSTATE* s, unsigned int* pc, bool* starving, bool* busy) { SOMETHING  if ( s ) { *s = FMOD_OPENSTATE_READY; } if ( pc ) { *pc = 100; } if ( starving ) { *starving = false; } if ( busy ) { *busy = false; } return FMOD_OK; }
FMOD_RESULT F_API Sound::getUserData(void** u) { SOMETHING  *u = S(this)->user; return FMOD_OK; }
FMOD_RESULT F_API Sound::getNumSyncPoints(int* n) { SOMETHING  *n = 0; return FMOD_OK; }
FMOD_RESULT F_API Sound::lock(unsigned int at, unsigned int n, void** a, void** b, unsigned int* an, unsigned int* bn)
{
	SOMETHING
	auto& p = S(this)->pcm; if ( p.empty() ) { return FMOD_ERR_BADCOMMAND; }
	at %= p.size(); const unsigned first = (unsigned)std::min<size_t>(n, p.size() - at); *a = p.data() + at; *an = first; *b = n > first ? p.data() : nullptr; *bn = n - first; return FMOD_OK;
}

FMOD_RESULT F_API Channel::getCurrentSound(Sound** s) { SOMETHING  *s = alive(C(this)) ? (Sound*)C(this)->sound : nullptr; return FMOD_OK; }
FMOD_RESULT F_API Channel::getPosition(unsigned int* p, FMOD_TIMEUNIT) { SOMETHING  auto* c = C(this); if ( !alive(c) ) { *p = 0; return FMOD_ERR_INVALID_HANDLE; } *p = c->sound->ms ? (unsigned)place(c) % c->sound->ms : 0; return FMOD_OK; }
FMOD_RESULT F_API Channel::setPosition(unsigned int p, FMOD_TIMEUNIT) { SOMETHING  C(this)->at = p; C(this)->since = now(); return FMOD_OK; }
FMOD_RESULT F_API Channel::isVirtual(bool* v) { SOMETHING  *v = false; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::isPlaying(bool* p) { SOMETHING  *p = alive(C(this)); return *p ? FMOD_OK : FMOD_ERR_INVALID_HANDLE; }
FMOD_RESULT F_API ChannelControl::stop() { SOMETHING  auto* c = C(this); if ( c->group ) { return FMOD_OK; } const bool was = c->on; c->on = false; if ( was && c->tell ) { c->tell((FMOD_CHANNELCONTROL*)c, FMOD_CHANNELCONTROL_CHANNEL, FMOD_CHANNELCONTROL_CALLBACK_END, nullptr, nullptr); } return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::setPaused(bool p) { SOMETHING  auto* c = C(this); if ( p != c->paused ) { c->at = place(c); c->since = now(); c->paused = p; } return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getPaused(bool* p) { SOMETHING  *p = C(this)->paused; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::setVolume(float v) { SOMETHING  C(this)->volume = v; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getVolume(float* v) { SOMETHING  *v = C(this)->volume; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getAudibility(float* v) { SOMETHING  *v = C(this)->volume; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::setPitch(float v) { SOMETHING  auto* c = C(this); c->at = place(c); c->since = now(); c->pitch = v; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::setMode(FMOD_MODE m) { SOMETHING  C(this)->mode = m; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getMode(FMOD_MODE* m) { SOMETHING  *m = C(this)->mode; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::setCallback(FMOD_CHANNELCONTROL_CALLBACK t) { SOMETHING  C(this)->tell = t; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::set3DAttributes(const FMOD_VECTOR* p, const FMOD_VECTOR* v) { SOMETHING  if ( p ) { C(this)->pos = *p; } if ( v ) { C(this)->vel = *v; } return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::get3DAttributes(FMOD_VECTOR* p, FMOD_VECTOR* v) { SOMETHING  if ( p ) { *p = C(this)->pos; } if ( v ) { *v = C(this)->vel; } return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getDSPClock(unsigned long long* a, unsigned long long* b) { SOMETHING  const auto t = (unsigned long long)(now() * 44.1); if ( a ) { *a = t; } if ( b ) { *b = t; } return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getDelay(unsigned long long* a, unsigned long long* b, bool* s) { SOMETHING  if ( a ) { *a = 0; } if ( b ) { *b = 0; } if ( s ) { *s = false; } return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getNumDSPs(int* n) { SOMETHING  *n = 0; return FMOD_OK; }
FMOD_RESULT F_API ChannelControl::getDSP(int, DSP** d) { SOMETHING  *d = (DSP*)&s_dsp; return FMOD_OK; }
FMOD_RESULT F_API ChannelGroup::getNumChannels(int* n) { SOMETHING  int k = 0; for ( auto& c : s_channels ) { k += alive(&c); } *n = k; return FMOD_OK; }
FMOD_RESULT F_API ChannelGroup::getChannel(int i, Channel** out) { SOMETHING  for ( auto& c : s_channels ) { if ( alive(&c) && i-- == 0 ) { *out = (Channel*)&c; return FMOD_OK; } } return FMOD_ERR_INVALID_PARAM; }
FMOD_RESULT F_API ChannelGroup::release() { SOMETHING  if ( C(this) != &s_master ) { delete C(this); } return FMOD_OK; }
FMOD_RESULT F_API DSP::getMeteringEnabled(bool* a, bool* b) { if ( a ) { *a = false; } if ( b ) { *b = false; } return FMOD_OK; }
FMOD_RESULT F_API DSP::getMeteringInfo(FMOD_DSP_METERING_INFO* a, FMOD_DSP_METERING_INFO* b) { if ( a ) { memset(a, 0, sizeof(*a)); } if ( b ) { memset(b, 0, sizeof(*b)); } return FMOD_OK; }
FMOD_RESULT F_API DSP::getParameterFloat(int, float* v, char* s, int n) { if ( v ) { *v = 0; } if ( s && n ) { *s = 0; } return FMOD_OK; }
FMOD_RESULT F_API DSP::getParameterInt(int, int* v, char* s, int n) { if ( v ) { *v = 0; } if ( s && n ) { *s = 0; } return FMOD_OK; }
FMOD_RESULT F_API DSP::getType(FMOD_DSP_TYPE* t) { *t = FMOD_DSP_TYPE_UNKNOWN; return FMOD_OK; }
