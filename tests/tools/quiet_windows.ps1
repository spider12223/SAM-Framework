# Keeps test copies of Barony out of the user's way: every window of a barony.exe running from under
# -Folder is moved off the screen, to the back, without taking focus. The user's own game is never touched.
#
#   pwsh -File tests/tools/quiet_windows.ps1 -Folder <folder with the game copies> -StopFile <path> -Log <path>
#
# Runs until StopFile exists. The log gets one summary line: how long a test window was on the screen or
# had the focus. Start the games with SDL_WINDOW_NO_ACTIVATION_WHEN_SHOWN=1 and a small resolution_x/_y
# in the copy's config.json (the saved settings override -windowed -size).
param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string]$StopFile, [Parameter(Mandatory)][string]$Log)
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
public static class Quiet {
	delegate bool EnumProc(IntPtr h, IntPtr l);
	[StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
	[DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
	[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
	[DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int ht, uint f);
	[DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
	[DllImport("user32.dll")] static extern IntPtr GetShellWindow();
	[DllImport("user32.dll")] static extern IntPtr GetWindowLongPtrW(IntPtr h, int i);
	[DllImport("user32.dll")] static extern IntPtr SetWindowLongPtrW(IntPtr h, int i, IntPtr v);
	public static string Run(string folder, string stop) {
		string root = Path.GetFullPath(folder).TrimEnd('\\') + "\\";
		var ours = new HashSet<uint>(); var known = new HashSet<uint>(); var seen = new HashSet<IntPtr>(); var styled = new HashSet<IntPtr>();
		long onScreen = 0, focused = 0; int maxW = 0, maxH = 0;
		var clock = Stopwatch.StartNew(); long last = 0, scan = -1000; IntPtr user = IntPtr.Zero;
		while (!File.Exists(stop)) {
			long now = clock.ElapsedMilliseconds, dt = now - last; last = now;
			if (now - scan >= 50) {
				scan = now;
				foreach (var p in Process.GetProcessesByName("barony")) {
					try { if (known.Add((uint)p.Id) && p.MainModule.FileName.StartsWith(root, StringComparison.OrdinalIgnoreCase)) ours.Add((uint)p.Id); }
					catch { known.Remove((uint)p.Id); }   // still starting: look again
					finally { p.Dispose(); }
				}
			}
			IntPtr front = GetForegroundWindow(); uint fp; GetWindowThreadProcessId(front, out fp);
			if (front != IntPtr.Zero && !ours.Contains(fp)) user = front;
			if (ours.Count > 0) {
				if (ours.Contains(fp)) { focused += dt; SetForegroundWindow(IsWindowVisible(user) ? user : GetShellWindow()); }   // give it back
				bool shown = false;
				EnumWindows((h, l) => {
					uint pid; GetWindowThreadProcessId(h, out pid);
					RECT r;
					if (!ours.Contains(pid) || !GetWindowRect(h, out r)) return true;
					if (r.L > -20000) {
						if (IsWindowVisible(h)) { shown = true; maxW = Math.Max(maxW, r.R - r.L); maxH = Math.Max(maxH, r.B - r.T); }
						SetWindowPos(h, (IntPtr)1, -32000, -32000, 0, 0, 0x0001 | 0x0010 | 0x4000);   // to the back, keep the size, no focus, do not wait
					}
					// WS_EX_NOACTIVATE: Windows never hands it the focus when another window closes. Waits for the game, so not here.
					else if (styled.Add(h)) ThreadPool.QueueUserWorkItem(_ => SetWindowLongPtrW(h, -20, (IntPtr)((long)GetWindowLongPtrW(h, -20) | 0x08000000)));
					if (IsWindowVisible(h)) seen.Add(h);
					return true;
				}, IntPtr.Zero);
				if (shown) onScreen += dt;
			}
			Thread.Sleep(5);
		}
		return "windows " + seen.Count + ", on screen " + onScreen + " ms (largest " + maxW + "x" + maxH + "), had focus " + focused + " ms";
	}
}
'@
(Get-Process -Id $PID).PriorityClass = 'High'   # it sleeps 5 ms a round; a busy PC must not delay it
[Quiet]::Run($Folder, $StopFile) | Set-Content $Log
