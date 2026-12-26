// Films a test run of a mod: node tools/record_mod.mjs <Barony folder> <Mod> <out.mkv> [run_mod_test.sh options...]
//
// The game runs hidden (-samtestfast) and hands every finished frame to ffmpeg through a pipe, 60 a second, however long
// one takes to draw. Its sound goes to a file instead of the speakers and is put under the picture. The mod directs itself,
// as in any test: "HANDS mark <words>" in its log notes which frame it is at. Needs ffmpeg on the PATH.
import net from 'node:net';
import { spawn } from 'node:child_process';
import { readFileSync, rmSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const [game, mod, out, ...more] = process.argv.slice(2);
if (!out) { console.error('node tools/record_mod.mjs <Barony folder> <Mod> <out.mkv> [run_mod_test.sh options...]'); process.exit(64); }
const at = more.indexOf('--size'), size = at < 0 ? '1920x1080' : more[at + 1];
if (at < 0) more.push('--size', size);
if (!more.includes('--fast')) more.push('--fast', '8');
const name = 'samfilm' + process.pid, wav = path.join(game, name + '.wav'), raw = out + '.video.mkv';
const start_it = async (cmd, args, opts) => {   // Windows now and then refuses to start a program for a moment
  for (let left = 20; ; left--) {
    try { return spawn(cmd, args, { windowsHide: true, ...opts }); } catch (e) { if (e.code !== 'EPERM' || !left) throw e; }
    await new Promise((ok) => setTimeout(ok, 500));
  }
};
const run = async (cmd, args, opts) => { const p = await start_it(cmd, args, opts); return new Promise((ok, no) => p.on('close', ok).on('error', no)); };

const film = new Promise((ok, no) => net.createServer(async function (socket) {
  this.close();
  const enc = await start_it('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'bgra', '-s', size, '-r', '60', '-i', '-',
    '-vf', 'vflip', '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '12', '-pix_fmt', 'yuv420p', raw], { stdio: ['pipe', 'inherit', 'inherit'] });
  socket.pipe(enc.stdin); socket.on('error', () => enc.stdin.end()); enc.on('close', ok); enc.on('error', no);
}).listen('\\\\.\\pipe\\' + name));

const sh = path.join(path.dirname(fileURLToPath(import.meta.url)), 'run_mod_test.sh');
const code = await run('bash', [sh, mod, '--game', game, '--record', name, ...more], { stdio: 'inherit' });
const log = readFileSync(path.join(game, 'sam_log.txt'), 'utf8');
const start = /film: \d+x\d+, the sound starts at sample (\d+)/.exec(log);
if (!start) { console.error('nothing was filmed: see sam_log.txt'); process.exit(1); }
await film;
const sound = existsSync(wav) ? ['-ss', String(start[1] / 48000), '-i', wav] : [];
await run('ffmpeg', ['-y', '-loglevel', 'error', '-i', raw, ...sound, '-c:v', 'copy', ...(sound.length ? ['-c:a', 'flac', '-shortest'] : []), out], { stdio: 'inherit' });
if (!process.env.KEEP) { rmSync(raw, { force: true }); rmSync(wav, { force: true }); }
for (const m of log.matchAll(/film: frame (\d+) (.*)/g)) console.log((m[1] / 60).toFixed(2) + ' s  ' + m[2].trim());
process.exit(code);
