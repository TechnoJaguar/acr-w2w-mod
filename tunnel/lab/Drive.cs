// A player without the game: the mod's own server and client, through the tunnel. Used by lab.sh.
using System; using System.IO; using System.Linq; using System.Net; using System.Threading;
namespace W2W
{
    static class Drive
    {
        static void Main(string[] a) // host URL FILE SECONDS | guest URL FILE SECONDS [DELAY JITTER LOSS]. Pc: an ID like the mod's
        {
            string url = a[1], file = a[2]; double end = Clock.Ms + double.Parse(a[3]) * 1000, began = Clock.Ms; var e = Juice.Load(AppDomain.CurrentDomain.BaseDirectory); if (e != "") { Console.WriteLine("library: " + e); Environment.Exit(3); }
            if (a[0] == "host" || a[0] == "guest") { Signal.Pc = Guid.NewGuid().ToString("N"); } HostTunnel h = null; GuestTunnel g = null; Server s = null; Client c;
            if (a[0] == "host")
            {
                h = new HostTunnel(url); s = new Server(0, h.Code) { Heir = h.Heir, Tunneled = true }; h.Start(s.Port); if (a.Length > 4) h.Listed = () => { var l = s_lobby(); return (l.Phase == Phase.Racing ? "racing" : l.Phase == Phase.Countdown ? "countdown" : l.Phase == Phase.Results ? "results" : "lobby") + "|Test%20stage|3|" + l.Players.Count + "|4|1|" + Wire.Version + "|0.9.3"; }; { var hs = s; h.Out = p => Console.WriteLine("ADMIN bans a guest: let go " + hs.KickFrom(p)); }
                if (a.Length > 4 && a[4] == "outside") s.Outside = h.Has; if (a.Length > 4 && a[4] == "newcode") { h.Listed = null; var th = new Thread(() => { Thread.Sleep(9000); h.Renew(); s.Renew(h.Code); s.Heir = h.Heir; File.WriteAllText(file + ".second", h.Code); Console.WriteLine("new code"); }) { IsBackground = true }; th.Start(); }
                c = new Client(new IPEndPoint(IPAddress.Loopback, s.Port), h.Code, "Host"); s_lobby = c.Now; File.WriteAllText(file + ".tmp", h.Code); File.Move(file + ".tmp", file);
            }
            else
            {
                while (!File.Exists(file)) Thread.Sleep(50); began = Clock.Ms; g = new GuestTunnel(url, File.ReadAllText(file)); while (!g.Up && g.Error == "" && Clock.Ms < end) Thread.Sleep(10); if (!g.Up) { Console.WriteLine("RESULT error after " + ((Clock.Ms - began) / 1000).ToString("0.0") + " s: " + g.Error); g.Dispose(); return; }
                Console.WriteLine("up after " + ((Clock.Ms - began) / 1000).ToString("0.00") + " s, " + g.Way); c = new Client(g.At, File.ReadAllText(file), "Guest", false, a.Length > 6 ? new Line { Delay = double.Parse(a[4]), Jitter = double.Parse(a[5]), Loss = double.Parse(a[6]) } : null);
            }
            double tryAt = 0, quit = Env("W2W_QUIT"), die = Env("W2W_DIE"); int first = -1; // W2W_QUIT=N: after N s this player leaves, and as the host leaves the race to the others. W2W_DIE=N: gone without a word, as after a crash
            bool break_ = false, told_ = false; double next = 0, tell = Clock.Ms + 5000, longest = 0, lastNew = -1, ageSum = 0, ageMost = 0; int sent = 0, got = 0; uint last = 0; int seen = 0;
            while (Clock.Ms < end)
            {
                if (g != null) g.Code = c.Code; var now = Clock.Ms; if (now >= next) { next = now + 1000.0 / 60; var st = new State { T = now }; st.Live = new byte[State.LiveSize]; st.Set(Enumerable.Range(0, 18).Select(i => (float)i).ToArray()); if (c.Synced) { c.Move(st); sent++; } }
                foreach (var k in c.Cars()) if (k.Value.Seq > last) { last = k.Value.Seq; got++; var age = now + c.Offset - k.Value.T; ageSum += age; ageMost = Math.Max(ageMost, age); if (lastNew > 0) longest = Math.Max(longest, now - lastNew); lastNew = now; }
                seen = Math.Max(seen, c.Now().Players.Count); if (first < 0 && c.Connected) first = c.Id;
                if (die > 0 && now - began > die * 1000) { Console.WriteLine("DIES"); Console.Out.Flush(); System.Diagnostics.Process.GetCurrentProcess().Kill(); }
                if (h != null && h.Shut) { Console.WriteLine(((now - began) / 1000).ToString("0.0") + " s: ADMIN has closed the race"); break_ = true; }
                if (g != null && c.Error != "" && !told_) { told_ = true; Console.WriteLine(((now - began) / 1000).ToString("0.0") + " s: ENDS: " + c.Error); }
                if (break_) break;
                if (quit > 0 && now - began > quit * 1000) { Console.WriteLine("LEAVES, " + (s != null ? s.Heirs() + " who can carry on" : "as a guest")); if (s != null && h != null && s.Heirs() > 0) s.Handing = h.Handing = true; break; }
                if (s == null && g != null && now >= tryAt && Heir.Due(c)) { tryAt = now + (c.Left ? 1000 : 3000); var code = c.Code; Heir.Got ours; int r = Heir.Take(url, code, c, () => new Server(0, code), out ours); Console.WriteLine(((now - began) / 1000).ToString("0.0") + " s: asked for the race: " + r); if (r == 0) { s = ours.Server; h = ours.Tunnel; var old = g; g = null; old.Dispose(); Console.WriteLine("HOST NOW, as player " + c.Id + ", after " + ((Clock.Ms - now) / 1000).ToString("0.0") + " s"); } else if (r == 403 || r == 404) tryAt = now + 20000; }
                if (s != null && h != null && h.Taken) { h.Taken = false; var g2 = Heir.Follow(url, c.Code, c, s, h, () => true); if (g2 != null) { g = g2; s = null; h = null; Console.WriteLine("GUEST NOW"); } }
                if (now >= tell) { tell = now + 5000; Console.WriteLine(((now - began) / 1000).ToString("0") + " s: players " + c.Now().Players.Count + " sent " + sent + " got " + got + " age " + (got > 0 ? ageSum / got : 0).ToString("0.0") + " worst " + ageMost.ToString("0") + " gap " + longest.ToString("0") + " ping " + c.Ping.ToString("0.0") + " way " + (g != null ? g.Way + " lines " + g.Lines : string.Join(",", h.Ways())) + (c.Error != "" ? " ERROR " + c.Error : "")); ageMost = 0; Console.Out.Flush(); }
                Thread.Sleep(1);
            }
            Console.WriteLine("RESULT " + (c.Error == "" && c.Connected ? "ok" : "BAD " + c.Error) + (s != null ? " host" : " guest") + " id " + first + ">" + c.Id + " players " + c.Now().Players.Count + " most " + seen + " sent " + sent + " got " + got + " longest gap " + longest.ToString("0") + " ms way " + (g != null ? g.Way + " lines " + g.Lines : string.Join(",", h.Ways())));
            var t0 = Clock.Ms; c.Dispose(); if (g != null) g.Dispose(); if (s != null) s.Dispose(); if (h != null) h.Dispose(); Console.WriteLine("closed in " + (Clock.Ms - t0).ToString("0") + " ms"); Thread.Sleep(300);
        }
        static Func<Lobby> s_lobby; static double Env(string n) { double v; return double.TryParse(Environment.GetEnvironmentVariable(n), out v) ? v : 0; }
    }
}
