# Overlay Laptop. Shows this screen in Overlay on your phone and lets your hands work it.
# It only connects to the phone address you type, and stops when you close this window.
$code = @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Drawing.Drawing2D; using System.IO; using System.Net.Sockets; using System.Runtime.InteropServices; using System.Text; using System.Threading; using System.Windows.Forms;
public static class OverlayLaptop {
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern bool GetCursorPos(out Point p);
  [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, INPUT[] i, int size);
  [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy; public int data; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit)] struct U { [FieldOffset(0)] public MOUSEINPUT m; [FieldOffset(0)] public KEYBDINPUT k; }
  [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public U u; }
  static void Mouse(uint f, int data) { INPUT[] i = new INPUT[1]; i[0].type = 0; i[0].u.m.flags = f; i[0].u.m.data = data; SendInput(1, i, Marshal.SizeOf(typeof(INPUT))); }
  static void Key(ushort vk, ushort scan, uint f) { INPUT[] i = new INPUT[1]; i[0].type = 1; i[0].u.k.vk = vk; i[0].u.k.scan = scan; i[0].u.k.flags = f; SendInput(1, i, Marshal.SizeOf(typeof(INPUT))); }
  static void Tap(ushort vk) { uint x = (vk >= 0x25 && vk <= 0x28) ? 1u : 0u; Key(vk, 0, x); Key(vk, 0, x | 2); }
  static volatile bool live; static int free; static bool held;

  static void Do(string l, Rectangle r) {
    if (l.Length == 0) return; string a = l.Length > 2 ? l.Substring(2) : "";
    switch (l[0]) {
      case 'A': Interlocked.Increment(ref free); break;
      case 'M': string[] p = a.Split(' '); int mx, my; if (p.Length == 2 && int.TryParse(p[0], out mx) && int.TryParse(p[1], out my)) SetCursorPos(r.X + (int)(Math.Max(0, Math.Min(10000, mx)) / 10000.0 * (r.Width - 1)), r.Y + (int)(Math.Max(0, Math.Min(10000, my)) / 10000.0 * (r.Height - 1))); break;
      case 'D': held = true; Mouse(2, 0); break;
      case 'U': if (held) { held = false; Mouse(4, 0); } break;
      case 'R': Mouse(8, 0); Mouse(16, 0); break;
      case 'W': int w; if (int.TryParse(a, out w)) Mouse(0x800, Math.Max(-1200, Math.Min(1200, w))); break;
      case 'T': foreach (char c in Encoding.UTF8.GetString(Convert.FromBase64String(a))) { if (c == '\n') Tap(0x0D); else { Key(0, c, 4); Key(0, c, 6); } } break;
      case 'K':
        ushort mod = 0; if (a.StartsWith("CTRL+")) { mod = 0x11; a = a.Substring(5); } else if (a.StartsWith("ALT+")) { mod = 0x12; a = a.Substring(4); }
        ushort vk = 0;
        switch (a) { case "BACK": vk = 8; break; case "ENTER": vk = 0x0D; break; case "ESC": vk = 0x1B; break; case "TAB": vk = 9; break; case "LEFT": vk = 0x25; break; case "UP": vk = 0x26; break; case "RIGHT": vk = 0x27; break; case "DOWN": vk = 0x28; break;
          default: if (a.Length == 1 && ((a[0] >= 'A' && a[0] <= 'Z') || (a[0] >= '0' && a[0] <= '9'))) vk = a[0]; break; }
        if (vk == 0) break; if (mod != 0) Key(mod, 0, 0); Tap(vk); if (mod != 0) Key(mod, 0, 2); break;
    }
  }
  static void Listen(NetworkStream s, Rectangle r) {
    try { StreamReader rd = new StreamReader(s, Encoding.UTF8); string l; while (live && (l = rd.ReadLine()) != null) { try { Do(l, r); } catch (FormatException) { } } } catch (IOException) { } catch (ObjectDisposedException) { }
    live = false;
  }
  public static string Run(string ip, string pin) {
    SetProcessDPIAware(); Rectangle r = Screen.PrimaryScreen.Bounds;
    using (TcpClient c = new TcpClient()) {
      IAsyncResult w = c.BeginConnect(ip, 48123, null, null);
      if (!w.AsyncWaitHandle.WaitOne(6000)) return "Could not reach the phone. Are both on the same Wi-Fi, with Overlay open?";
      try { c.EndConnect(w); } catch (SocketException) { return "Could not reach the phone. Check the address and that Overlay is open."; }
      c.NoDelay = true; c.SendBufferSize = 1 << 18; NetworkStream s = c.GetStream();
      byte[] hi = Encoding.ASCII.GetBytes("OVERLAY " + pin); s.Write(hi, 0, hi.Length); s.ReadTimeout = 5000; byte[] ok = new byte[3]; int got = 0;
      try { while (got < 3) { int n = s.Read(ok, got, 3 - got); if (n <= 0) return "The code did not match. Check it on the phone."; got += n; } } catch (IOException) { return "The code did not match. Check it on the phone."; }
      s.ReadTimeout = Timeout.Infinite; live = true; free = 2; held = false;
      Thread t = new Thread(delegate() { Listen(s, r); }); t.IsBackground = true; t.Start();
      Console.WriteLine("Connected. Keep this window open. Close it to stop.");
      ImageCodecInfo jpg = null; foreach (ImageCodecInfo k in ImageCodecInfo.GetImageEncoders()) if (k.MimeType == "image/jpeg") jpg = k;
      EncoderParameters q = new EncoderParameters(1); q.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 72L);
      double f = Math.Min(1.0, 1920.0 / r.Width); int W = (int)(r.Width * f), H = (int)(r.Height * f); byte[] last = null; int still = 0;
      try {
        using (Bitmap full = new Bitmap(r.Width, r.Height, PixelFormat.Format24bppRgb)) using (Bitmap small = new Bitmap(W, H, PixelFormat.Format24bppRgb)) using (Graphics g = Graphics.FromImage(full)) using (Graphics z = Graphics.FromImage(small)) {
          z.InterpolationMode = InterpolationMode.HighQualityBilinear;
          while (live) {
            if (Thread.VolatileRead(ref free) <= 0) { Thread.Sleep(4); continue; }
            int began = Environment.TickCount;
            try { g.CopyFromScreen(r.X, r.Y, 0, 0, r.Size, CopyPixelOperation.SourceCopy); } catch (System.ComponentModel.Win32Exception) { Thread.Sleep(400); continue; }
            Point m; if (GetCursorPos(out m)) { int x = m.X - r.X, y = m.Y - r.Y; Point[] a = { new Point(x, y), new Point(x, y + 22), new Point(x + 6, y + 17), new Point(x + 16, y + 16) }; g.FillPolygon(Brushes.White, a); g.DrawPolygon(Pens.Black, a); }
            Bitmap use = full; if (f < 1.0) { z.DrawImage(full, 0, 0, W, H); use = small; }
            byte[] b; using (MemoryStream o = new MemoryStream()) { use.Save(o, jpg, q); b = o.ToArray(); }
            bool same = last != null && last.Length == b.Length; if (same) for (int i = 0; i < b.Length; i++) if (b[i] != last[i]) { same = false; break; }
            if (same && ++still < 40) { Thread.Sleep(25); continue; }
            still = 0; last = b; Interlocked.Decrement(ref free);
            byte[] n = { (byte)(b.Length >> 24), (byte)(b.Length >> 16), (byte)(b.Length >> 8), (byte)b.Length };
            s.Write(n, 0, 4); s.Write(b, 0, b.Length);
            int spent = Environment.TickCount - began; if (spent < 33) Thread.Sleep(33 - spent);
          }
        }
      } catch (IOException) { } finally { live = false; if (held) Mouse(4, 0); }
      return "Disconnected.";
    }
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing, System.Windows.Forms
Write-Host "Overlay Laptop" -ForegroundColor Cyan
Write-Host "Open the Laptop window in Overlay on your phone. Use this only on your own Wi-Fi."
while ($true) {
  $ip = (Read-Host "Address shown on the phone").Trim()
  $pin = (Read-Host "Six number code").Trim()
  if ($pin -notmatch '^\d{6}$') { Write-Host "The code is six numbers."; continue }
  Write-Host ([OverlayLaptop]::Run($ip, $pin))
}
