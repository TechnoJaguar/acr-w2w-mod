// The checks: real sockets on this PC, with test clients on good and bad lines. No game needed.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Threading;

namespace W2W
{
    public static class Tests
    {
        static int _bad; static readonly object L = new object(); static readonly string News = InGame.News; /* before the Menu test puts its own there */
        static void Is(bool good, string what) { lock (L) { Console.WriteLine((good ? "ok   " : "FAIL ") + what); if (!good) _bad++; } }
        static bool Wait(Func<bool> f, int ms = 4000) { var t = Clock.Ms + ms; while (Clock.Ms < t) { if (f()) return true; Thread.Sleep(5); } return f(); }
        static IPEndPoint To(Server s) { return new IPEndPoint(IPAddress.Loopback, s.Port); }
        static byte[] Said() { return new byte[] { 0x22, 2, 0, 7, 2, 9, 60, 0, 0x10, 0x27, 0xF0, 0xD8, 1, 8, 1, 0, 90, 0, 1, 0, 0xFF, 0xFF }; } // two hits
        static State At(double t, float x) { var s = new State { T = t }; s.Set(new float[] { x, 2, 3, 4, 5, 6, 700, 8, 9, 10, 11, 12, 13, 14, 5000, 0.5f, 0.25f, 3 }); s.Touch = Said(); s.Live = Enumerable.Range(1, State.LiveSize).Select(i => (byte)(i * 12)).ToArray(); return s; }

        static void Joining()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "abcde", "Ana")) using (var wrong = new Client(To(s), "XXXXX", "Eve"))
            {
                Is(Wait(() => a.Connected && a.Synced && a.Now().Players.Count == 1), "join: the code works, big or small letters"); Is(Wait(() => wrong.Error.Contains("code")) && !wrong.Connected, "join: a wrong code is refused");
                using (var b = new Client(To(s), "ABCDE", "Ana")) using (var c = new Client(To(s), "ABCDE", "Ž%s\n<b>")) using (var d = new Client(To(s), "ABCDE", new string('x', 90)))
                {
                    var more = Enumerable.Range(0, Wire.Most - 4).Select(i => new Client(To(s), "ABCDE", "More" + i)).ToList(); Is(Wait(() => a.Now().Players.Count == Wire.Most), "join: as many as there are seats fit"); using (var e = new Client(To(s), "ABCDE", "Late")) Is(Wait(() => e.Error.Contains("full")), "join: one more is told it's full");
                    var n = a.Now().Players.Select(p => p.Name).ToList(); more.ForEach(x => x.Dispose()); Is(n.Distinct().Count() == Wire.Most && n.Contains("Ana 2") && n.Contains("Žsb") && n.All(x => System.Text.Encoding.UTF8.GetByteCount(x) < 24), "join: names are cleaned and different: " + string.Join("|", n));
                }
                Is(Wait(() => a.Now().Players.Count == 1), "leave: the others see it at once");
            }
            using (var nobody = new Server(0, "A")) { var ep = To(nobody); nobody.Dispose(); using (var a = new Client(ep, "A", "x")) { Thread.Sleep(300); Is(!a.Connected && a.Error == "", "join: no host, it keeps trying"); } }
        }
        static void Lines()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bad line", false, new Line { Delay = 60, Jitter = 20, Loss = 0.05 }))
            {
                Is(Wait(() => a.Synced && b.Synced && b.Now().Players.Count == 2, 8000), "bad line: joins all the same"); Thread.Sleep(2500);
                // all clocks here are the same one, so the host's time minus ours must be nothing
                Is(Math.Abs(a.Offset) < 2, "clock: good line off by " + a.Offset.ToString("0.00") + " ms"); Is(Math.Abs(b.Offset) < 15, "clock: bad line off by " + b.Offset.ToString("0.00") + " ms"); Is(b.Ping > 110 && b.Ping < 190, "ping of the bad line: " + b.Ping.ToString("0"));
                int id = a.Id, got = 0; uint last = 0; double age = 0, back = 0; var until = Clock.Ms + 3000; double next = 0; int sent = 0;
                while (Clock.Ms < until) { if (Clock.Ms >= next) { next = Clock.Ms + 16; a.Move(At(Clock.Ms, sent++)); } State x; if (b.Cars().TryGetValue(id, out x) && x.Seq != last) { if (x.Seq < last) back++; last = x.Seq; got++; age += Clock.Ms + b.Offset - x.T; } Thread.Sleep(1); }
                Is(got > sent * 0.6, "cars: " + got + " of " + sent + " arrived over the bad line"); Is(back == 0, "cars: never an older place after a newer one"); Is(age / got > 55 && age / got < 110, "cars: " + (age / got).ToString("0") + " ms old on arrival");
                a.Move(At(Clock.Ms, float.NaN)); var evil = At(Clock.Ms, 1); evil.Vx = 9e6f; a.Move(evil); Thread.Sleep(250); State y; Is(b.Cars().TryGetValue(id, out y) && y.Sane(), "cars: nonsense isn't passed on");
            }
        }
        static void Garbage()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var u = new UdpClient())
            {
                Wait(() => a.Synced); var r = new Random(3); for (int i = 0; i < 20000; i++) { var b = new byte[r.Next(0, 300)]; r.NextBytes(b); if (b.Length > 4 && i % 2 == 0) { b[0] = (byte)'W'; b[1] = (byte)'2'; b[2] = 1; b[3] = (byte)r.Next(0, 12); } u.Send(b, b.Length, To(s)); if (i % 200 == 0) Thread.Sleep(1); }
                Thread.Sleep(300); var n = a.Now().Players; Is(a.Connected && n.Count == 1 && n[0].Name == "Ana", "garbage: 20000 broken packets change nothing"); a.Tell("A/B", "X", true, 0, -1); Is(Wait(() => a.Now().Players[0].Stage == "X"), "garbage: the host still answers");
            }
        }
        static void Race()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor"))
            {
                s.Lead = 700; Wait(() => b.Synced); a.Tell("A/A", "One", true, 0, -1); b.Tell("B/B", "Two", true, 0, -1); Is(Wait(() => s.Waiting().Contains("another stage")), "race: another stage is noticed"); Thread.Sleep(500); Is(a.Now().Phase == Phase.Lobby, "race: and it doesn't start");
                b.Begin(); Thread.Sleep(300); Is(a.Now().Phase == Phase.Lobby, "race: only the host can start it"); b.Tell("B/B", "One", true, 0, -1); Is(Wait(() => a.Now().Phase == Phase.Countdown, 6000), "race: starts by itself when all are there"); var l = a.Now(); Is(l.Race == 1 && l.Of(a.Id).Slot == 0 && l.Of(b.Id).Slot == 1, "race: the host is first on the grid");
                Is(Math.Abs((a.Now().Go - a.HostNow) - (b.Now().Go - b.HostNow)) < 3, "race: the same GO for both"); b.Tell("B/B", "One", true, 1, 5); Thread.Sleep(300); Is(a.Now().Of(b.Id).Finish < 0, "race: nobody finishes before GO");
                b.Tell("B/B", "One", true, 1, -1); Is(Wait(() => a.Now().Phase == Phase.Racing), "race: runs"); b.Tell("B/B", "One", true, 1, 61000, null, null, true); Is(Wait(() => a.Now().Of(b.Id).Finish == 61000) && a.Now().Phase == Phase.Racing, "race: one is in, the other still drives"); a.Tell("A/A", "One", true, 1, 62000, null, null, true); Is(Wait(() => a.Now().Phase == Phase.Results), "race: results when all are in");
                a.Begin(); Is(Wait(() => a.Now().Race == 2 && a.Now().Phase == Phase.Countdown), "race: another one"); Thread.Sleep(300); Is(a.Now().Race == 2, "race: three asks are one start"); Is(a.Now().Of(b.Id).Slot == 0 && a.Now().Of(b.Id).Finish < 0, "race: the winner is first on the next grid");
                s.Order = 2; Wait(() => a.Now().Race == 2 && a.Now().Phase == Phase.Racing); a.Tell("A/A", "One", true, 2, 100, null, null, true); b.Tell("B/B", "One", true, 2, 200, null, null, true); Is(Wait(() => a.Now().Phase == Phase.Results), "race: the second is over"); int first = a.Now().Of(a.Id).Slot; s.Up(first == 1 ? a.Id : b.Id); Is(Wait(() => a.Now().Of(a.Id).Slot == 1 - first), "grid: the host moves a player up"); s.Order = 0; s.Place(a.Id, 0); Is(Wait(() => a.Now().Of(a.Id).Slot == 0 && a.Now().Of(b.Id).Slot == 1) && s.Order == 2, "grid: the host drags a player to the front"); s.Place(a.Id, 9); Is(Wait(() => a.Now().Of(a.Id).Slot == 1), "grid: and to the end"); s.Place(77, 0); s.Up(first == 1 ? a.Id : b.Id); if (a.Now().Of(a.Id).Slot != 1 - first) { Wait(() => a.Now().Of(a.Id).Slot == 1 - first, 300); s.Place(a.Id, 1 - first); Wait(() => a.Now().Of(a.Id).Slot == 1 - first); } a.Begin(); Is(Wait(() => a.Now().Race == 3) && a.Now().Of(a.Id).Slot == 1 - first, "grid: and that order stays"); s.Up(a.Id); Thread.Sleep(150); Is(a.Now().Of(a.Id).Slot == 1 - first, "grid: not while a race is on");
                s.Order = 1; var got = new HashSet<int>(); for (int i = 0; i < 40; i++) { s.Start(); var want = 4 + i; Wait(() => a.Now().Race == want); var o = a.Now(); got.Add(o.Of(a.Id).Slot); if (o.Of(a.Id).Slot == o.Of(b.Id).Slot) got.Add(99); } Is(got.Count == 2 && !got.Contains(99), "grid: by lot, both come first at times");
                s.Pick("Alsace/AlsaceS2MunsterFullReverse"); Is(Wait(() => b.Now().Stage == "Alsace/AlsaceS2MunsterFullReverse"), "stage: the guests hear what the host picked"); s.Pick("no | good"); Is(Wait(() => b.Now().Stage == ""), "stage: nonsense isn't passed on");
                a.Tell("", "", false, 2, -1); Is(Wait(() => a.Now().Of(a.Id) != null && !a.Now().Of(a.Id).OnStage), "ready: the host is in the menu"); s.Pick("A/One", Sky); Is(Wait(() => b.Now().Weather == Sky && b.Now().Stage == "A/One") && !b.Now().Ready, "weather: arrives, and the guests wait"); s.Go(); Is(Wait(() => b.Now().Ready), "ready: the host is on the way"); s.Pick("A/One", Sky); Thread.Sleep(200); Is(b.Now().Ready, "ready: the same again changes nothing");
                s.Pick("A/One", Sky.Replace("50400", "32400")); Is(Wait(() => b.Now().Weather.Contains("32400.0") && !b.Now().Ready), "ready: another time of day, and they wait again"); a.Tell("A/A", "One", true, 2, -1); Is(Wait(() => b.Now().Ready), "ready: the host is on the stage"); a.Tell("", "", false, 2, -1); Is(Wait(() => !b.Now().Ready), "ready: and back in the menu"); b.Tell("Old/Old", "", false, 2, -1); b.Pick("AlpineA110"); Is(Wait(() => a.Now().Of(b.Id).Car == "AlpineA110" && !a.Now().Of(b.Id).OnStage), "cars: what is chosen in the menu is heard by all"); b.Pick("Audi/Quattro"); Is(Wait(() => a.Now().Of(b.Id).Car == "Audi/Quattro"), "cars: and what is chosen instead"); b.Tell("B/B", "One", true, 2, -1); Is(Wait(() => a.Now().Of(b.Id).Car == "B/B"), "cars: on the stage it is the car they sit in"); b.Tell("B/B", "", false, 2, -1); Is(Wait(() => a.Now().Of(b.Id).Car == "Audi/Quattro"), "cars: back in the menu, the chosen one again"); b.Pick("bad\nname"); Is(Wait(() => a.Now().Of(b.Id).Car == "B/B"), "cars: a name that is none is no choice"); b.Pick(""); b.Tell("", "", false, 2, -1); s.Pick("", Sky); s.Go(); Thread.Sleep(200); Is(!b.Now().Ready, "ready: never without a stage"); s.Pick("A/One", "rain"); Is(Wait(() => b.Now().Weather == ""), "weather: nonsense isn't passed on");
                s.Thin = true; Is(Wait(() => b.Now().Thin), "less cloud: the host's word for all"); s.Laps = 7; b.Tell("", "", false, 2, -1); Is(Wait(() => b.Now().Phase == Phase.Lobby && b.Now().Laps == 7), "laps: arrive"); s.Laps = 99; Is(Wait(() => b.Now().Laps == 20), "laps: 20 at most"); s.Laps = -4; Is(Wait(() => b.Now().Laps == 1), "laps: 1 at least"); s.Laps = 3;
                a.Tell("A/A", "One", true, 2, -1); b.Tell("B/B", "One", true, 2, -1); Wait(() => a.Now().Players.All(p => p.OnStage)); s.Lead = 0; s.Start(); Wait(() => a.Now().Phase == Phase.Racing); s.Laps = 9; Thread.Sleep(300); Is(b.Now().Laps == 3, "laps: not changed in the middle of a race");
                a.Tell("", "", false, 2, -1); b.Tell("", "", false, 2, -1); Is(Wait(() => a.Now().Phase == Phase.Lobby), "race: back to the lobby when all have left the stage");
            } }
        }
        static void Files()
        {
            var ck = new GameClock(); double ct = 0; for (int i = 0; i < 100; i++) { ct += 16; ck.Take(ct + 500 + i % 3, ct); } Is(Math.Abs(ck.Off - 500) < 1, "game clock: found"); ck.Take(ct + 2000, ct); Is(Math.Abs(ck.Off - 500) < 1, "game clock: a stutter of 1.5 s doesn't move it"); for (int i = 0; i < 30; i++) { ct += 16; ck.Take(ct + 90000, ct); } Is(Math.Abs(ck.Off - 90000) < 1, "game clock: a new one is followed");
            ck.Take(ct + 90016, 5); Is(Math.Abs(ck.Off - (ct + 90011)) < 1 && !ck.Sure, "game clock: back at 0, a new one at once"); double cn = ct + 90016, cg = 5; for (int i = 0; i < 20; i++) ck.Take(cn += 16, cg += 16); var c0 = ck.Off; cn += 700; for (int i = 0; i < 13; i++) ck.Take(cn += 16, cg += 16); Is(Math.Abs(ck.Off - c0 - 700) < 1, "game clock: time the game lost while loading is noticed in a dozen pictures");
            var cr = new Random(5); double worst = 0, was = ck.Off; for (int i = 0; i < 3000; i++) { ck.Take((cn += 16) + 5 + cr.NextDouble() * 30, cg += 16); worst = Math.Max(worst, Math.Abs(ck.Off - was)); was = ck.Off; } Is(worst < 0.5, "game clock: uneven pictures move it by " + worst.ToString("0.00") + " ms at most");
            var dir = Path.Combine(Path.GetTempPath(), "w2wtest" + System.Diagnostics.Process.GetCurrentProcess().Id); Directory.CreateDirectory(dir); try
            {
                using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bor")) using (var br = new Bridge(dir))
                {
                    Wait(() => a.Synced && b.Synced); a.Tell("A/A", "One", true, 0, -1); s.Auto = false; s.Lead = 0; b.Tell("SkodaFabiaRSRally2/SkodaFabiaRSRally2", "One", true, 0, -1); Wait(() => a.Now().Players.Count(p => p.OnStage) == 2); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); b.Tell("SkodaFabiaRSRally2/SkodaFabiaRSRally2", "One", true, 1, 65000, new[] { 61.5f, -1, -1, -1, -1, -1 }, Hurt(), true); b.Move(At(Clock.Ms, 77)); Wait(() => a.Now().Of(b.Id).Home); Wait(() => a.Cars().Count == 1 && a.Now().Players.All(p => p.OnStage)); br.Write(a, true, "Živjo"); File.Copy(Path.Combine(dir, "in.bin"), "build\\sample_in.bin", true);
                    Is(new FileInfo("build\\sample_in.bin").Length == Bridge.InSize, "files: the game's file has its size"); Is(br.Read() == null, "files: nothing from the game yet");
                    var ob = new byte[Bridge.OutSize]; ob[0] = ob[Bridge.OutSize - 4] = 9; BitConverter.GetBytes(12.5).CopyTo(ob, 4); ob[12] = 1; ob[13] = 3; ob[17] = 2; BitConverter.GetBytes(-1.0).CopyTo(ob, 21); System.Text.Encoding.ASCII.GetBytes("One").CopyTo(ob, 29); System.Text.Encoding.ASCII.GetBytes("A/B").CopyTo(ob, 93); for (int i = 0; i < 24; i++) BitConverter.GetBytes(i + 0.5f).CopyTo(ob, 157 + i * 4); Hurt().CopyTo(ob, 253); ob[285] = 1; At(0, 0).Live.CopyTo(ob, 286); Said().CopyTo(ob, 306);
                    using (var of = new FileStream(Path.Combine(dir, "out.bin"), FileMode.Open, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) of.Write(ob, 0, ob.Length); File.WriteAllBytes("build\\sample_out.bin", ob); var og = br.Read(); Is(og != null && og.Seq == 9 && og.Time == 12.5 && og.Stage == "One" && og.Car == "A/B" && og.S.Lamps == 17.5f && og.Splits[5] == 23.5f && og.Damage.SequenceEqual(Hurt()) && og.Home && og.S.Live.SequenceEqual(At(0, 0).Live) && og.S.Touch.SequenceEqual(Said()), "files: the game's words are read, damage and all");
                    var road = Path.Combine(dir, "road.txt"); var lines = new List<string> { "One 5000.0 80000.0 7000.0 80000.0" }; for (int i = 0; i < 400; i++) lines.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture, "{0:0.0} {1:0.0} 0.0", i * 300.0, 2000 * Math.Sin(i / 30.0))); File.WriteAllText(road, string.Join("\n", lines) + "\n"); Is(Road.Load(road, "One") == null, "files: a road that is still being written is left alone"); File.AppendAllText(road, "end\n"); var r = Road.Load(road, "One"); Is(r != null && r.Marks.Length == 2 && r.P.Count == 400 && Road.Load(road, "Two") == null, "files: the road is read, only for its own stage");
                    // a test driver over a bad line, on that road
                    var g = new FromGame { OnStage = true, Stage = "One" }; s.Auto = false; using (var bot = new Bot(To(s), "ABCDE", 0, new Line { Delay = 40, Jitter = 10, Loss = 0.02 }, () => g, x => r)) { Is(Wait(() => a.Now().Players.Any(p => p.Bot && p.OnStage)), "test driver: is on the stage"); s.Lead = 500; s.Start(); Thread.Sleep(3500); int id = bot.Client.Id; State q; Is(a.Cars().TryGetValue(id, out q) && q.Vx > 800 && q.S > r.Line - 4000, "test driver: drives off, " + (q.Vx * 0.036).ToString("0")  + " km/h after 3 s"); Is(Wait(() => a.Now().Of(id).Splits[0] > 0, 6000) && a.Now().Of(id).Splits[1] < 0, "test driver: its first sector time arrives"); }
                }
            }
            finally { foreach (var f in Directory.GetFiles(dir)) File.Delete(f); Directory.Delete(dir); }
        }
        static void Menu()
        {
            var ask = new byte[20]; ask[1] = 1; ask[4] = 0x21; ask[5] = 0x12; ask[6] = 0xA4; ask[7] = 0x42; ask[9] = 7; var mir = new byte[32]; Array.Copy(ask, mir, 20); mir[0] = 1; mir[1] = 1; mir[3] = 12; mir[21] = 0x20; mir[23] = 8; mir[25] = 1; mir[28] = 203 ^ 0x21; mir[29] = 0 ^ 0x12; mir[30] = 113 ^ 0xA4; mir[31] = 9 ^ 0x42; Is(Server.Mirrored(mir, 32, ask) == "203.0.113.9", "public address: read"); mir[9] = 8; Is(Server.Mirrored(mir, 32, ask) == null && Server.Mirrored(new byte[5], 5, ask) == null, "public address: somebody else's answer is refused");
            string code; List<string> at; int port; Is(Invitation.Read("hey! ACR W2W K3F7P 192.168.1.20,100.90.1.2:27961\r\n".Substring(5), out code, out at, out port) && code == "K3F7P" && at.Count == 2 && at[1] == "100.90.1.2" && port == 27961, "invitation: read back");
            Is(Invitation.Read("my.house.net k3f7p", out code, out at, out port) && code == "K3F7P" && at[0] == "my.house.net" && port == Wire.Port, "invitation: written by hand"); Is(!Invitation.Read("192.168.1.20", out code, out at, out port) && !Invitation.Read("", out code, out at, out port) && !Invitation.Read(null, out code, out at, out port) && !Invitation.Read("K3F7P ../x.y/z", out code, out at, out port), "invitation: anything else is refused");
            Is(Invitation.Read("ACR W2W K3F7PQ2X", out code, out at, out port) && code == "K3F7PQ2X" && at.Count == 0 && Invitation.Read(" k3f7pq2x ", out code, out at, out port) && code == "K3F7PQ2X", "invitation: the long code is enough"); Is(Invitation.Inside("Hyper-V Virtual Ethernet Adapter #2", false) && !Invitation.Inside("Hyper-V Virtual Ethernet Adapter", true) && !Invitation.Inside("Tailscale Tunnel", false) && !Invitation.Inside(null, false), "invitation: no addresses that only this PC knows"); Is(!Invitation.Read("K3F7PQ0X", out code, out at, out port) && !Invitation.Read("K3F7PQ2X9", out code, out at, out port) && !Invitation.Read("nonsense", out code, out at, out port), "invitation: letters that are never in a code"); InGame.Service = ""; // this test is about the page without the service
            var d = Path.GetFullPath("build\\menu"); if (Directory.Exists(d)) Directory.Delete(d, true); Directory.CreateDirectory(d + "\\net"); InGame.News = ""; InGame.Start(d + "\\net"); var ui = d + "\\link\\ui.txt"; Is(Levels.Paks.EndsWith("Content\\Paks"), "level: where the mods are"); Levels.Paks = d + "\\paks\\"; Directory.CreateDirectory(d + "\\paks\\~mods"); File.WriteAllText(d + "\\paks\\~mods\\a.utoc", "\0Here.umap\0");
            Func<string> says = () => { try { return File.ReadAllText(ui); } catch (IOException) { return ""; } }; Action<string> order = s => { Wait(() => !File.Exists(d + "\\link\\cmd.txt")); File.WriteAllText(d + "\\link\\cmd.tmp", s + "\n"); File.Move(d + "\\link\\cmd.tmp", d + "\\link\\cmd.txt"); };
            Is(Wait(() => says().Contains("state|off")), "menu: starts with nothing"); order("host|Ana"); Is(Wait(() => says().Contains("state|host") && says().Contains("p|Ana|")), "menu: hosting"); order("bots|2"); Is(Wait(() => says().Contains("p|Test driver 2|")), "menu: test drivers come");
            var mine = says().Split('\n').First(l => l.StartsWith("code|")).Substring(5); order("stage|A/One|" + Sky + "\nthin|1\nlaps|5"); Is(Wait(() => says().Contains("weather|" + Sky + "\n") && says().Contains("ready|0\nthin|1\nlaps|5\n")), "menu: weather, less cloud and laps"); order("go"); Is(Wait(() => says().Contains("ready|1\n")), "menu: the host is on the way"); order("stage|" + Far + "||Costa Brava: Tossa|13870"); Is(Wait(() => says().Contains("stage|" + Far + "\ntitle|Costa Brava: Tossa\nmetres|13870\n") && says().Contains("ready|0\n")), "menu: a stage from a mod"); order("level|Here\nlevel|Biskupice\nlevel|../x\nlevel|"); Is(Wait(() => says().Contains("level|Here|1\n") && says().Contains("level|Biskupice|0\n")) && !says().Contains("level|.") && !says().Contains("level||"), "level: asked and answered"); order("go"); Wait(() => says().Contains("ready|1\n")); order("go|0"); Is(Wait(() => says().Contains("ready|0\n")), "menu: the host's game could not load it"); order("press|down|150"); Is(Wait(() => { try { using (var f = new FileStream(d + "\\link\\pad.bin", FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) return f.ReadByte() == 2; } catch (IOException) { return false; } }), "menu: a button can be tried without a controller"); order("gap|30\nauto|0"); Is(Wait(() => says().Contains("gap|30") && says().Contains("auto|0")), "menu: rules"); order("bots|1|echobad"); Is(Wait(() => says().Contains("bots|1\n") && says().Contains("p|Test driver 1|") && !says().Contains("p|Test driver 2|")), "menu: other test drivers"); order("leave"); Is(Wait(() => says().Contains("state|off")), "menu: leaving");
            order("join|Bor|nonsense"); Is(Wait(() => says().Contains("right yet")), "menu: a wrong invitation is explained");
            using (var v = new Server(0, "ABCDE")) using (var h = new Client(To(v), "ABCDE", "Host")) { Wait(() => h.Synced); order("join|Bor|ACR W2W ABCDE 127.0.0.1:" + v.Port); Is(Wait(() => says().Contains("state|guest") && says().Contains("p|Bor|")), "menu: joining"); v.Pick(Far); using (var w = new Client(To(v), "ABCDE", "Watch")) { Wait(() => says().Contains("stage|" + Far)); order("have|2|" + Far); Is(Wait(() => w.Now().Players.Any(p => p.Has == 2)) && Wait(() => System.Text.RegularExpressions.Regex.IsMatch(says(), "p\\|Bor\\|\\d+\\|\\|1\\|\\d+\\|2\n")), "menu: a guest says that the stage is missing"); } order("leave"); Wait(() => says().Contains("state|off")); order("join|Bor|ACR W2W XXXXX 127.0.0.1:" + v.Port); Is(Wait(() => says().Contains("code")), "menu: a wrong code is explained"); }
            // a host who is somewhere else in the game, and another code
            Wait(() => says().Contains("state|off") || says().Contains("state|guest")); order("leave"); Wait(() => says().Contains("state|off")); order("host|Ana"); Wait(() => says().Contains("state|host") && says().Contains("p|Ana|")); InGame.Away = 700; order("away|1"); Thread.Sleep(300); order("away|0"); Thread.Sleep(900); Is(says().Contains("state|host"), "menu: a host who comes back keeps the race");
            Func<string> now = () => { var l = says().Split('\n').FirstOrDefault(x => x.StartsWith("code|")); return l == null ? "" : l.Substring(5); }; Func<int> at2 = () => int.Parse(says().Split('\n').First(x => x.StartsWith("port|")).Substring(5)); var first = now(); using (var g = new Client(new IPEndPoint(IPAddress.Loopback, at2()), first, "Bor", false, null, 9))
            {
                Wait(() => g.Synced); int id = g.Id; order("code"); Is(Wait(() => now() != "" && now() != first) && says().Contains("a new code") && Wait(() => g.Code == now()) && g.Error == "" && g.Id == id, "menu: a new code, and who is here stays and hears it"); using (var o = new Client(new IPEndPoint(IPAddress.Loopback, at2()), first, "Old")) Is(Wait(() => o.Error.Contains("Wrong code")), "menu: the old one no longer works"); using (var b = new Client(new IPEndPoint(IPAddress.Loopback, at2()), now(), "New")) Is(Wait(() => b.Synced), "menu: the new one does");
                order("away|1"); Is(Wait(() => says().Contains("state|off"), 3000) && says().Contains("because you left") && Wait(() => g.Error.Contains("closed")), "menu: a host who stays away has no race any more, and the guests hear it"); InGame.Away = 60000;
            }
            Is(Invitation.Bare(" ABCD2345\r\n") && !new[] { "abcd2345", "ABCD234", "ABCD23456", "PASSWORD", "ABCD 345", "ABCDEFG1", "", null }.Any(Invitation.Bare), "invitation: a code by itself, and nothing that only looks like one");
            // a newer version: asked once, when the page opens, and its page opened when the player wants it
            Is(says().Contains("\nmine|" + Update.Mine + "\n") && !says().Contains("new|"), "menu: the page knows this version"); var opened = new List<string>(); Update.Open = x => { opened.Add(x); return true; }; int asks = 0; var body = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"; var web = new TcpListener(IPAddress.Loopback, 0); web.Start(); new Thread(() => { while (true) try { using (var c = web.AcceptTcpClient()) { var q = c.GetStream(); q.Read(new byte[4096], 0, 4096); asks++; var o = System.Text.Encoding.ASCII.GetBytes(body); q.Write(o, 0, o.Length); } } catch (Exception) { return; } }) { IsBackground = true }.Start();
            InGame.News = "http://127.0.0.1:" + ((IPEndPoint)web.LocalEndpoint).Port + "/version.txt"; order("get\nnews"); Is(Wait(() => asks == 1) && opened.Count == 0, "menu: no newer version, nothing to open"); Thread.Sleep(500); var two = "99.1.0-rc.2\nwire " + (Wire.Version + 1) + "\n"; body = "HTTP/1.1 200 OK\r\nContent-Length: " + two.Length + "\r\nConnection: close\r\n\r\n" + two; order("news"); Is(Wait(() => says().Contains("\nnew|99.1.0-rc.2|0\n")) && asks == 2, "menu: no answer at first, a newer version the next time"); order("news"); order("get"); Is(Wait(() => says().Contains("is open in your browser")) && asks == 2 && opened.Count == 1 && opened[0] == Update.Page("99.1.0-rc.2"), "menu: heard once is enough, and its page opens"); web.Stop();
            InGame.Stop();
        }
        /// <summary>One is in, the other stands in a ditch and stays in the race: the results come all the same, only later.</summary>
        static void Ditch()
        {
            using (var s = new Server(0, "ABCDE") { Lead = 300, Still = 1500 }) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor"))
            {
                Wait(() => b.Synced); a.Tell("A/A", "One", true, 0, -1); b.Tell("B/B", "One", true, 0, -1); Wait(() => a.Now().Phase == Phase.Racing, 8000); a.Tell("A/A", "One", true, 1, -1); b.Tell("B/B", "One", true, 1, -1);
                double until = Clock.Ms + 2500; float far = 1.2e7f; /* 120 km: many laps of a long circuit */ bool early = false; while (Clock.Ms < until) { var o = At(Clock.Ms, 1); o.S = far += 400; b.Move(o); if (Clock.Ms > until - 1800) a.Tell("A/A", "One", true, 1, 50000, null, null, true); if (a.Now().Phase == Phase.Results) early = true; Thread.Sleep(16); }
                Is(!early && a.Now().Phase == Phase.Racing, "ditch: a car that still gets on is waited for"); Is(Wait(() => a.Now().Phase == Phase.Results, 4000) && a.Now().Of(b.Id).Finish < 0, "ditch: one that stands still for long is not, and has no time");
                b.Tell("B/B", "One", true, 1, 90000, null, null, true); Is(Wait(() => a.Now().Of(b.Id).Finish == 90000), "ditch: its time still counts when it comes in after all");
            }}
        }
        /// <summary>Who still waits for their own start, and who comes in late, doesn't stand still yet.</summary>
        static void Held()
        {
            using (var s = new Server(0, "ABCDE") { Lead = 300, Still = 1500 }) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor"))
            {
                Wait(() => b.Synced); s.Gap = 5; a.Tell("A/A", "One", true, 0, -1); b.Tell("B/B", "One", true, 0, -1); Wait(() => a.Now().Phase == Phase.Racing, 8000); double go = Clock.Ms; a.Tell("A/A", "One", true, 1, 1000, null, null, true); b.Tell("B/B", "One", true, 1, -1);
                Thread.Sleep(3500); Is(a.Now().Phase == Phase.Racing, "held: a car that waits for its own start is waited for"); Is(Wait(() => a.Now().Phase == Phase.Results, 6000) && Clock.Ms - go > 5500, "held: and not for ever after it");
            }}
            using (var s = new Server(0, "ABCDE") { Lead = 300, Still = 2500 }) using (var a = new Client(To(s), "ABCDE", "Ana"))
            {
                Wait(() => a.Synced); a.Tell("A/A", "One", true, 0, -1); Wait(() => a.Now().Players.Any(p => p.OnStage)); s.Start(); Wait(() => a.Now().Phase == Phase.Racing, 8000); Thread.Sleep(2600); using (var b = new Client(To(s), "ABCDE", "Bor")) { Wait(() => b.Synced); a.Tell("A/A", "One", true, 1, 1000, null, null, true); Thread.Sleep(1200); Is(a.Now().Phase == Phase.Racing, "held: who comes in late gets time to load"); }
            }
        }
        /// <summary>"Too many calls this minute": the message waits and goes out, whole and once.</summary>
        static void Busy()
        {
            var t = new TcpListener(IPAddress.Loopback, 0); t.Start(); int asked = 0, taken = 0; var th = new Thread(() => { while (true) try { using (var c = t.AcceptTcpClient()) { var q = c.GetStream(); var b = new byte[8192]; int n = 0, k; while (!System.Text.Encoding.ASCII.GetString(b, 0, n).Contains("|cand|") && (k = q.Read(b, n, b.Length - n)) > 0) n += k; bool ok = ++asked > 1; if (ok) taken++; var say = ok ? "" : "Too many calls. Wait a minute.\n"; var o = System.Text.Encoding.ASCII.GetBytes("HTTP/1.1 " + (ok ? "200 OK" : "429 Too Many Requests") + "\r\nContent-Type: text/plain\r\nContent-Length: " + say.Length + "\r\nConnection: close\r\n\r\n" + say); q.Write(o, 0, o.Length); } } catch (Exception) { return; } }) { IsBackground = true }; th.Start();
            using (var p = new Post(new Signal("http://127.0.0.1:" + ((IPEndPoint)t.LocalEndpoint).Port))) { p.Say(0, "cand", "x"); Is(Wait(() => taken == 1, 9000) && asked == 2, "busy: a message waits while the service takes no more calls"); } t.Stop();
        }
        /// <summary>The server browser's list, the player's IDs, and what the service's admin can do to a race. The service is played by a small listener.</summary>
        static void Browser()
        {
            int others; var l = Races.Read("race|ABCD2345|lobby|Alsace%3A%20Col|0|2|4|9|Zo%C3%AB\nrace|ABCD2346|racing|Ring%7C%0Aend|3|1|4|9|A%7Cb%0A%3Ci%3E%E2%80%AE"+ new string('x', 90) + "\nrace|ABCD2343|lobby|New|0|1|4|9|\nrace|ABCD2347|lobby|Old|0|1|4|8\nrace|ABCD2348|lobby|Full|0|4|4|9\nrace|ABCD2345|lobby|Twice|0|1|4|9\nrace|SHORT|lobby|x|0|1|4|9\nrace|ABCD2349|party|x|0|1|4|9\nrace|ABCD2342|lobby|x|0|x|4|9\n<html>\nend\n", 9, out others);
            Is(l.Count == 3 && l[0].Host == "Zo\u00eb" && l[1].Host.StartsWith("Abixxx") && l[1].Host.Length == 23 && l[2].Host == "", "browser: the host's name, and only what a name may hold: " + l[1].Host); Is(others == 1 && l[0].Title == "Alsace: Col" && l[0].Players == 2 && l[0].Most == 4 && l[1].Laps == 3 && l[1].Title == "Ring  end", "browser: what is joinable, and nothing that isn't right"); var story = "race|ABCD2345|lobby|Alsace|0|2|4|9|Ana\nrace|ABCD2347|lobby|Old|0|1|4|8\nrace|ABCD2349|party|x|0|1|4|9\nend\n"; l = Races.Read(story, 9, out others); story = Races.Story(story, l.Count, others, 9, 120); Is(story == "server browser: 3 public race(s) with a free seat, 1 shown, 1 hidden: another version (wire 8, this is 9), 1 hidden: not understood, after 120 ms" && Log.Clean(story) == story, "browser: the log says what came and what isn't shown: " + story); Is(Races.Read(null, 9, out others).Count == 0 && others == 0, "browser: an empty answer");
            Is(InGame.Steam(0) == "" && InGame.Steam(1) == "76561197960265729" && InGame.Steam(-1) == "76561202255233023", "ids: the Steam account as everybody writes it");
            string lists = "end\n"; var heads = new List<string>(); int polls = 0, status = 0; string last = ""; var t = new TcpListener(IPAddress.Loopback, 0); t.Start(); var th = new Thread(() => { while (true) try
            {
                var c = t.AcceptTcpClient(); ThreadPool.QueueUserWorkItem(_ => { try { using (c) { var q = c.GetStream(); var b = new byte[8192]; int n = 0, k; string g = ""; while (true) { k = q.Read(b, n, b.Length - n); if (k <= 0) break; n += k; g = System.Text.Encoding.ASCII.GetString(b, 0, n); int e = g.IndexOf("\r\n\r\n"); if (e < 0) continue; var m = System.Text.RegularExpressions.Regex.Match(g, "Content-Length: (\\d+)", System.Text.RegularExpressions.RegexOptions.IgnoreCase); if (n >= e + 4 + (m.Success ? int.Parse(m.Groups[1].Value) : 0)) break; }
                    var what = g.Split(' ')[1]; var say = ""; var code = "200 OK"; lock (heads) heads.Add(g); if (what == "/v1/rooms") say = "room|ABCD2345\nkey|" + new string('a', 32) + "\nheir|" + new string('b', 32) + "\n"; else if (what.Contains("/poll")) { int p = Interlocked.Increment(ref polls); if (p == 1) say = "m|1|1|out|7\nm|2|0|out|7\n"; else { Thread.Sleep(400); if (p > 3) { code = "410 Gone"; say = "This race was closed by the admin of the service.\n"; } } } else if (what == "/v1/races") say = lists; else if (what.EndsWith("/status")) { status++; last = g.Substring(g.IndexOf("\r\n\r\n") + 4); } else if (what.EndsWith("/join")) { code = "403 Forbidden"; say = "This player is banned from the online service.\n"; }
                    var o = System.Text.Encoding.ASCII.GetBytes("HTTP/1.1 " + code + "\r\nContent-Type: text/plain\r\nContent-Length: " + say.Length + "\r\nConnection: close\r\n\r\n" + say); q.Write(o, 0, o.Length); } } catch (Exception) { } });
            } catch (Exception) { return; } }) { IsBackground = true }; th.Start(); var url = "http://127.0.0.1:" + ((IPEndPoint)t.LocalEndpoint).Port; Signal.Pc = new string('c', 32); Signal.Steam = "76561197960265729";
            Func<string, string> list = x => { lists = x; try { return Signal.List(url); } catch (IOException e) { return "! " + e.Message; } }; Is(list("end\n") == "end\n" && list("race|a\nend\n") == "race|a\nend\n" && new[] { "", "race|a\n", "welcome to the hotel\n", "end" }.All(x => list(x).StartsWith("! ")), "browser: an answer that isn't whole is an error, not an empty list");
            using (var h = new HostTunnel(url)) { h.Listed = () => "lobby|x|0|1|4|0|9|0.9.3"; var who = "Zo\u00eb |2"; h.Host = () => who; h.Start(9); Is(Wait(() => last.EndsWith("|0.0.0|Zo%C3%AB%20%7C2"), 3000), "browser: a public race says who hosts it: " + last); who = ""; Is(Wait(() => h.Shut, 8000) && !h.Taken && h.Error != "", "admin: a race that was closed is over, and nobody takes it on"); Is(status > 0 && last == "lobby|x|0|1|4|0|9|0.9.3||0.0.0", "admin: the service hears how the race stands: " + last); }
            using (var g = new GuestTunnel(url, "ABCD2345")) Is(Wait(() => g.Error != "", 5000) && g.Error.Contains("banned"), "admin: who is banned reads why: " + g.Error); Signal.Pc = Signal.Steam = ""; lock (heads) Is(heads.All(x => x.Contains("Steam: ") == (x.StartsWith("POST /v1/rooms HTTP") || x.Contains("/join HTTP")) && x.Contains("Steam: ") == x.Contains("Pc: ")), "ids: only sent where a race is opened or joined"); t.Stop();
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor")) { Wait(() => b.Synced); int port = 0; using (var probe = new UdpClient(0)) port = ((IPEndPoint)probe.Client.LocalEndPoint).Port; Is(!s.KickFrom(port) && s.KickFrom(b.Port) && Wait(() => b.Error != "" && a.Now().Players.Count == 1, 3000), "admin: a banned guest is let go by their line"); } }
        }
        static byte[] Ask(UdpClient u, byte[] b, IPEndPoint to, Wire.Kind want) { u.Client.ReceiveTimeout = 400; u.Send(b, b.Length, to); var from = new IPEndPoint(IPAddress.Any, 0); try { for (int i = 0; i < 50; i++) { var r = u.Receive(ref from); if (r[3] == (byte)want) return r; } } catch (SocketException) { } return null; }
        static byte[] Knock(ulong nonce, string code, string name, bool bot) { return Wire.Pack(Wire.Kind.Join, w => { w.Write(nonce); w.Write(code); w.Write(name); w.Write(bot); }); }
        /// <summary>Somebody with the code, who may be here, tries to be the host or another player; and somebody without it tries from outside.</summary>
        /// <summary>A drive as a game sends it, 60 times a second: corners, braking, jitter in the time of each picture. from the start, ms; the state there.</summary>
        static State Drive(double t, Random r, double at = 0) { double v = 3500 + 2500 * Math.Sin(t / 4000), a = t / 3000; var x = new State { T = t + (r == null ? 0 : r.NextDouble() * 24 - 12) }; double s = 3500 * t / 1000 - 2500 * 4 * Math.Cos(t / 4000); x.X = (float)(s * 0.8 + at); x.Y = (float)(s * 0.6); x.Z = 50 * (float)Math.Sin(a); x.Vx = (float)(v * 0.8); x.Vy = (float)(v * 0.6); x.Vz = (float)(50 * Math.Cos(a) / 3); return x; }
        static void Believed()
        {
            foreach (var line in new[] { "an even line", "a line that loses a fifth and holds the rest back", "a game at 20 pictures a second" })
            {
                var r = new Random(5); var j = new Real(); int no = 0, all = 0; double held = 0; for (double t = 0; t < 120000; t += line.StartsWith("a game") ? 50 : 16.6) { if (line.StartsWith("a line")) { if (r.NextDouble() < 0.2) continue; if (r.NextDouble() < 0.02) held = t + 900; } all++; if (!j.Fine(Drive(t, r), Math.Max(t, held) + 60)) no++; }
                Is(no == 0, "real: a whole drive counts, " + line + ": " + no + " of " + all + " refused");
            }
            { var j = new Real(); var r = new Random(6); int no = 0; double put = 0; for (double t = 0; t < 120000; t += 16.6) { if (t > 10000 && t < 70000 && (int)(t / 5000) != (int)((t - 16.6) / 5000)) put += 30000; if (!j.Fine(Drive(t, r, put), t + 60)) no++; } Is(no == 0, "real: put back on the road every 5 s for a minute: " + no + " refused"); }
            { var j = new Real(); int no = 0; double t = 0; foreach (var gap in new[] { 0.0, 6000, 20000, 100, 100 }) { t += gap; var s = Drive(t, null, gap * 900); if (gap == 100) s.Vx = s.Vy = 0; if (!j.Fine(s, t + 60)) no++; } Is(no == 0, "real: another stage, a long silence, the grid and a car that stops dead at a wall"); }
            { var j = new Real(); int no = 0; var hit = Drive(0, null); hit.Vx = hit.Vy = 0; j.Fine(hit, 0); for (int i = 1; i < 60; i++) { hit.T = i * 16.6; if (i % 10 == 0) hit.Vx = hit.Vx > 0 ? 0 : 2000; hit.X += hit.Vx * 0.0166f; if (!j.Fine(hit, hit.T)) no++; } Is(no == 0, "real: hit by other cars again and again: " + no + " refused"); }
            { var j = new Real(); int yes = 0; for (int i = 0; i < 600; i++) if (j.Fine(Drive(i * 16.6, null, i % 2 * 5000), i * 16.6)) yes++; Is(yes < 320, "real: a car in two places at once stays in one: " + yes + " of 600 passed"); }
            { var j = new Real(); int far = 0; double was = 0; for (int i = 0; i < 600; i++) { var s = Drive(i * 16.6, null); s.X = i * 400; s.Vx = 1000; s.Vy = 0; if (j.Fine(s, i * 16.6)) { was = s.X; far++; } } Is(far < 100, "real: small leaps, one after the other, don't get a car further: " + far + " of 600 passed"); }
            { var j = new Real(); var s = Drive(0, null); j.Fine(s, 0); s.T = 100; s.Vx = 13000; Is(!j.Fine(s, 100), "real: no car drives 468 km/h"); int yes = 0; for (int i = 0; i < 600; i++) { s.T = 100 + i * 60000.0; s.Vx = 0; s.X = i * 100000; if (j.Fine(s, 100 + i * 16.6)) yes++; } Is(yes < 12, "real: a clock that runs ahead buys no way: " + yes + " of 600 passed"); }
            using (var s = new Server(0, "ABCDE")) using (var h = new Client(To(s), "ABCDE", "Host"))
            {
                Wait(() => h.Synced && h.Id == 0); using (var g = new Client(To(s), "ABCDE", "Guest"))
                {
                    Wait(() => g.Synced); s.How(); for (int k = 0; k < 20; k++) { g.Move(At(Clock.Ms, 1)); Thread.Sleep(15); } Wait(() => h.Cars().ContainsKey(g.Id)); Thread.Sleep(50); var how = s.How(); Is(how.Contains("player 1: ping ") && how.Contains("sent 20, lost 0, longest wait "), "how: the host's log says what came of a guest's news: " + how); Is(!s.How().Contains("sent"), "how: and starts to count again");
                    State q = new State(); int leaps = 0; float x = 0; double end = Clock.Ms + 2500; int i = 0; while (Clock.Ms < end) { g.Move(At(Clock.Ms, ++i % 2 * 50000)); Thread.Sleep(15); if (h.Cars().TryGetValue(g.Id, out q)) { if (Math.Abs(q.X - x) > 1000) leaps++; x = q.X; } }
                    Is(leaps > 0 && leaps <= 6, "real: the others see a leaping car leap " + leaps + " times and no more"); Thread.Sleep(3200); g.Move(At(Clock.Ms, 777777)); Is(Wait(() => h.Cars().TryGetValue(g.Id, out q) && q.X == 777777), "real: a little later it may be put somewhere again"); Is(g.Connected && s != null && h.Now().Players.Count == 2, "real: nobody is thrown out for it");
                }
            }
        }
        static void Forged()
        {
            using (var evil = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0))) using (var s = new Server(0, "ABCDEFGH") { Tunneled = true, Auto = false, Lead = 100 })
            {
                int port = ((IPEndPoint)evil.Client.LocalEndPoint).Port; s.Outside = x => ((IPEndPoint)x).Port == port; var at = To(s);
                var r = Ask(evil, Knock(5, "ABCDEFGH", "Host", true), at, Wire.Kind.Welcome); Is(r != null && r[12] == 1, "forged: whoever comes first, the host's number is only for the host"); ulong token = BitConverter.ToUInt64(r, 13);
                using (var h = new Client(at, "ABCDEFGH", "Host")) { Wait(() => h.Synced); using (var g = new Client(at, "ABCDEFGH", "Bor", false, null, 99))
                {
                    Wait(() => g.Synced); Is(h.Id == 0 && Wait(() => h.Now().Players.Count == 3) && !h.Now().Players.Any(p => p.Bot), "forged: the host has it, and nobody calls themselves a test driver "); s.Pick("A/One");
                    Func<ulong, Wire.Kind, byte[]> order = (t, k) => Wire.Pack(k, w => { w.Write(t); w.Write(h.Now().Race); }); foreach (var t in new ulong[] { token, 0, 1, 5, 99 }) { var b = order(t, Wire.Kind.Begin); evil.Send(b, b.Length, at); } h.Tell("A/A", "One", true, 0, -1); g.Tell("A/A", "One", true, 0, -1); Thread.Sleep(500); Is(h.Now().Phase == Phase.Lobby, "forged: a guest can't start the race as the host");
                    foreach (var t in new ulong[] { 0, 1, 5, 99 }) { var b = order(t, Wire.Kind.Leave); evil.Send(b, b.Length, at); } Is(Ask(evil, Knock(6, "ABCDEFGH", "Host", false), at, Wire.Kind.Welcome) == null && Ask(evil, Knock(0, "ABCDEFGH", "Bor", false), at, Wire.Kind.Welcome) == null, "forged: one line, one player"); Is(h.Id == 0 && h.Now().Players.Count == 3 && h.Error == "" && g.Error == "" && !g.Lost, "forged: nobody is sent away in another's name");
                    var flood = Wire.Pack(Wire.Kind.Ping, w => { w.Write(token); w.Write(1.0); w.Write(0f); }); for (int i = 0; i < 6000; i++) evil.Send(flood, flood.Length, at); h.Move(At(Clock.Ms, 4242)); State q; Is(Wait(() => g.Cars().TryGetValue(0, out q) && q.X == 4242, 3000) || Wait(() => { h.Move(At(Clock.Ms, 4242)); return g.Cars().TryGetValue(0, out q) && q.X == 4242; }, 2000), "forged: a flood doesn't stop the race");
                    Thread.Sleep(1100); var bye = order(token, Wire.Kind.Leave); evil.Send(bye, bye.Length, at); Is(Wait(() => h.Now().Players.Count == 2) && g.Error == "", "forged: it can only leave by itself");
                    for (int i = 0; i < 12; i++) { var b = Knock((ulong)(200 + i), "WRONG" + i, "x", false); evil.Send(b, b.Length, at); } Is(Ask(evil, Knock(7, "ABCDEFGH", "x", false), at, Wire.Kind.Welcome) == null, "forged: who guesses codes isn't heard for a while"); Is(!h.Lost && !g.Lost, "forged: and the others don't notice");
                } }
            }
            // to a guest: packets with the host's address on them, from somebody who doesn't know this guest's secret
            using (var host = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0))) using (var c = new Client((IPEndPoint)host.Client.LocalEndPoint, "ABCDEFGH", "Ana", false, null, 4242))
            {
                var from = new IPEndPoint(IPAddress.Any, 0); host.Client.ReceiveTimeout = 2000; host.Receive(ref from); Action<Wire.Kind, Action<BinaryWriter>> say = (k, w) => { var b = Wire.Pack(k, w); host.Send(b, b.Length, from); };
                say(Wire.Kind.Welcome, w => { w.Write(4241ul); w.Write((byte)3); w.Write(9ul); }); Thread.Sleep(100); Is(!c.Connected, "forged: a welcome for somebody else"); say(Wire.Kind.Welcome, w => { w.Write(4242ul); w.Write((byte)3); w.Write(9ul); }); Is(Wait(() => c.Connected), "forged: the real one");
                var l = new Lobby { Seq = 1000000, Phase = Phase.Results }; foreach (var t in new ulong[] { 0, 8, 4242 }) say(Wire.Kind.Lobby, w => { w.Write(t); l.Write(w); }); foreach (var t in new ulong[] { 0, 9, 4241 }) say(Wire.Kind.Leave, w => w.Write(t)); say(Wire.Kind.Refuse, w => w.Write("Go away")); Thread.Sleep(200); Is(c.Now().Seq == 0 && c.Error == "", "forged: nobody stops a guest's race, or closes it, in the host's name");
                say(Wire.Kind.Lobby, w => { w.Write(9ul); l.Write(w); }); Is(Wait(() => c.Now().Seq == 1000000), "forged: the host itself is heard"); say(Wire.Kind.Leave, w => w.Write(4242ul)); Is(Wait(() => c.Error.Contains("closed")), "forged: and can close it");
            }
        }
        /// <summary>A web page instead of the service's answer: said in a few words, and never taken for "the race is gone".</summary>
        static void Blocked()
        {
            var t = new TcpListener(IPAddress.Loopback, 0); t.Start(); var url = "http://127.0.0.1:" + ((IPEndPoint)t.LocalEndpoint).Port; var stop = false;
            var th = new Thread(() => { while (!stop) try { using (var c = t.AcceptTcpClient()) { var q = c.GetStream(); q.Read(new byte[4096], 0, 4096); var page = "<html>Just a moment...</html>"; var o = System.Text.Encoding.ASCII.GetBytes("HTTP/1.1 403 Forbidden\r\nContent-Type: text/html\r\nContent-Length: " + page.Length + "\r\nConnection: close\r\n\r\n" + page); q.Write(o, 0, o.Length); } } catch (Exception) { } }) { IsBackground = true }; th.Start();
            var said = ""; try { new HostTunnel(url); } catch (Exception e) { said = e.Message; } Is(said.Contains("403") && !said.Contains("<"), "blocked: the host hears it in words: " + said);
            var g = new GuestTunnel(url, "ABCDEFGH"); Is(Wait(() => g.Error != "", 9000) && g.Error.Contains("can't be reached") && !g.Error.Contains("<"), "blocked: so does a guest: " + g.Error); g.Dispose(); stop = true; t.Stop();
        }
        /// <summary>Through tunnels all guests have the same address: their seats must still be their own.</summary>
        static void Seats()
        {
            var bad = new Line(); using (var s = new Server(0, "ABCDE") { Tunneled = true }) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Player", false, bad, 77))
            {
                Wait(() => b.Synced); int id = b.Id; bad.Loss = 1; Thread.Sleep(2000); using (var c = new Client(To(s), "ABCDE", "Player", false, null, 78)) { Is(Wait(() => c.Synced) && c.Id != id, "seats: another player of the same name gets another seat"); bad.Loss = 0; Is(Wait(() => !b.Lost && b.Id == id) && b.Error == "", "seats: the first one still has theirs"); }
                bad.Loss = 1; Thread.Sleep(2000); using (var b2 = new Client(To(s), "ABCDE", "Player", false, null, 77)) { State q; Is(Wait(() => b2.Synced) && b2.Id == id, "seats: back after a crash, by the number of the PC"); b2.Move(At(Clock.Ms, 4242)); Is(Wait(() => a.Cars().TryGetValue(id, out q) && q.X == 4242, 800), "seats: and is seen"); }
            } }
        }
        /// <summary>The host is gone in the middle of a race, and another player's PC carries it on: the same race, clock, seats, grid and times.</summary>
        static void Takeover()
        {
            var s = new Server(0, "ABCDE") { Heir = "0123abcd", Lead = 600, Laps = 5 }; Server n = null, n2 = null;
            using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor")) { Wait(() => b.Synced); using (var c = new Client(To(s), "ABCDE", "Cy")) using (var bot = new Client(To(s), "ABCDE", "Test", true))
            try
            {
                Is(Wait(() => c.Synced && bot.Synced && b.Keep != null && b.Keep.Able.Count == 4 && b.Ticket != null && c.Ticket != null), "takeover: every player has a ticket and hears who could carry on"); var k = b.Keep;
                Is(k.Heir == "0123abcd" && k.Host == a.Id && k.Turn(b.Now(), a.Id) == -1 && k.Turn(b.Now(), b.Id) == 0 && k.Turn(b.Now(), c.Id) == 1 && k.Turn(b.Now(), bot.Id) == -1 && b.Patience > Server.Kept, "takeover: the next player in line is the first guest, never the host or a test driver");
                s.Pick("A/One", Sky); foreach (var x in new[] { a, b, c, bot }) x.Tell("X/X", "One", true, 0, -1); Is(Wait(() => b.Now().Phase == Phase.Racing, 8000), "takeover: a race runs"); c.Tell("X/X", "One", true, 1, 61000, null, null, true); Wait(() => b.Now().Of(c.Id).Finish == 61000);
                var was = b.Now(); double go = was.Go, before = b.HostNow - Clock.Ms; int bi = b.Id, ci = c.Id, bs = was.Of(bi).Slot; b.Move(At(Clock.Ms, 1)); State q; Wait(() => c.Cars().TryGetValue(bi, out q)); uint seq = c.Cars()[bi].Seq;
                s.Cut(); Thread.Sleep(300); // the host's PC is gone without a word
                n = new Server(0, "ABCDE") { Lead = 600, Heir = "next1" }; n.Resume(b.Now(), b.Keep, b.Offset, b.Id, false); foreach (var x in new[] { b, c, bot }) x.Aim(To(n));
                Is(Wait(() => !b.Lost && !c.Lost && !bot.Lost && b.Now().Seq > was.Seq + 500) && b.Id == bi && c.Id == ci && b.Error == "" && c.Error == "", "takeover: the players are with the new host, on their own seats");
                var l = c.Now(); Is(l.Race == was.Race && l.Phase == Phase.Racing && l.Go == go && l.Laps == 5 && l.Stage == "A/One" && l.Weather == Sky && l.Of(bi).Slot == bs && l.Of(ci).Finish == 61000 && l.Players.Count == 4, "takeover: the same race, GO, laps, stage, grid and times");
                Thread.Sleep(1500); Is(Math.Abs((c.HostNow - Clock.Ms) - before) < 5 && Math.Abs((b.HostNow - Clock.Ms) - before) < 5, "takeover: the race's clock goes on as it was, off by " + ((c.HostNow - Clock.Ms) - before).ToString("0.00") + " ms");
                b.Move(At(Clock.Ms, 77)); Is(Wait(() => c.Cars().TryGetValue(bi, out q) && q.X == 77 && (int)(q.Seq - seq) > 0, 1500), "takeover: the cars are passed on again"); Is(Wait(() => b.Keep.Host == bi && b.Keep.Able.Contains(ci)), "takeover: and the next one in line is known");
                using (var thief = new Client(To(n), "ABCDE", "Eve", false, null, 0, a.Id, new byte[16])) { Thread.Sleep(600); Is(!thief.Connected || thief.Id != a.Id, "takeover: no seat without its ticket"); }
                using (var a2 = new Client(To(n), "ABCDE", "Ana", false, null, 0, a.Id, a.Ticket)) // the old host is back, as a guest
                {
                    Is(Wait(() => a2.Synced) && a2.Id == a.Id, "takeover: the old host gets its seat back for its ticket"); b.Tell("X/X", "One", true, 1, 62000, null, null, true); a2.Tell("X/X", "One", true, 1, 63000, null, null, true); bot.Tell("X/X", "One", true, 1, 64000, null, null, true);
                    Is(Wait(() => c.Now().Phase == Phase.Results) && c.Now().Of(a.Id).Finish == 63000, "takeover: the race is run to its end"); a2.Begin(); Thread.Sleep(300); Is(c.Now().Race == was.Race, "takeover: the old host can't start the next one"); b.Begin(); Is(Wait(() => c.Now().Race == was.Race + 1), "takeover: the new host can");
                    Is(c.Now().Of(ci).Slot == 0 && c.Now().Of(bi).Slot == 1, "takeover: and the grid is by the result");
                    n.Handing = true; n.Dispose(); Is(Wait(() => c.Left && a2.Left) && c.Error == "" && c.Lost, "takeover: a host who leaves says so, and nobody takes it for the end"); // and once more: the new host leaves, the old one carries on
                    n2 = new Server(0, "ABCDE"); n2.Resume(a2.Now(), a2.Keep, a2.Offset, a2.Id, true); a2.Aim(To(n2)); c.Aim(To(n2)); Is(Wait(() => !c.Lost && !a2.Lost && c.Now().Players.Count == 3 && c.Now().Of(bi) == null) && c.Id == ci, "takeover: a second time, and who left has no seat");
                }
            }
            finally { s.Cut(); if (n != null) n.Cut(); if (n2 != null) n2.Cut(); } } }
            using (var old = new Server(0, "ABCDE")) using (var a = new Client(To(old), "ABCDE", "Ana")) using (var b = new Client(To(old), "ABCDE", "Bor")) { Wait(() => b.Synced && b.Keep != null); Is(b.Keep.Heir == "" && b.Keep.Turn(b.Now(), b.Id) == -1 && b.Patience == Server.Kept, "takeover: not in a race without a join code"); old.Handing = false; old.Goodbye(); Is(Wait(() => b.Error.Contains("closed")), "takeover: there the host's goodbye is the end"); }
        }
        /// <summary>The host removes a player: gone at once, told why, and not back in this race, with this host or the next.</summary>
        static void Removed()
        {
            using (var s = new Server(0, "ABCDE") { Heir = "0123abcd" }) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor", false, null, 501)) using (var c = new Client(To(s), "ABCDE", "Cy", false, null, 502))
            {
                Wait(() => b.Synced && c.Synced && a.Now().Players.Count == 3); int bi = b.Id; Is(!s.Kick(a.Id) && !s.Kick(77) && a.Now().Players.Count == 3, "remove: never the host, and nobody who isn't there");
                Is(s.Kick(bi) && Wait(() => b.Error.Contains("removed")) && Wait(() => a.Now().Players.Count == 2 && a.Now().Of(bi) == null), "remove: the player is told and is gone at once"); Is(c.Error == "" && !c.Lost, "remove: the others stay");
                using (var again = new Client(To(s), "ABCDE", "Bor", false, null, 501)) Is(Wait(() => again.Error.Contains("removed")) && !again.Connected, "remove: the same PC doesn't get back in");
                using (var named = new Client(To(s), "ABCDE", "Other name", false, null, 501, bi, b.Ticket)) Is(Wait(() => named.Error.Contains("removed")) && !named.Connected, "remove: not under another name or with the old ticket either");
                using (var d = new Client(To(s), "ABCDE", "Dan", false, null, 503)) Is(Wait(() => d.Synced) && d.Error == "", "remove: another player can still join");
                Is(Wait(() => c.Keep != null && c.Keep.Out.Count == 1), "remove: the others hear who is out, for the next host"); var n = new Server(0, "ABCDE"); try
                {
                    n.Resume(c.Now(), c.Keep, c.Offset, c.Id, true); c.Aim(To(n)); Is(Wait(() => !c.Lost && c.Keep.Host == c.Id), "remove: the race is carried on");
                    using (var later = new Client(To(n), "ABCDE", "Bor", false, null, 501)) Is(Wait(() => later.Error.Contains("removed")) && !later.Connected, "remove: and the next host keeps the same PC out");
                    Is(!n.Kick(c.Id), "remove: the new host can't remove itself");
                }
                finally { n.Cut(); }
            } }
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor", false, null, 501)) using (var c = new Client(To(s), "ABCDE", "Cy", false, null, 502))
            {
                Wait(() => b.Synced && c.Synced && a.Now().Players.Count == 3); Is(s.Clear() == 2 && Wait(() => b.Error.Contains("new code") && c.Error.Contains("new code")), "empty: everybody from another PC goes and reads why"); s.Renew("FGHJK");
                Is(Wait(() => a.Now().Players.Count == 1 && a.Now().Code == "FGHJK") && a.Error == "", "empty: the host stays, with the new code"); Is(b.Now().Code != "FGHJK" && c.Now().Code != "FGHJK", "empty: who went never heard the new code");
                using (var old = new Client(To(s), "ABCDE", "Bor", false, null, 501)) Is(Wait(() => old.Error != "") && !old.Connected, "empty: the old code is no use");
                using (var back = new Client(To(s), "FGHJK", "Bor", false, null, 501)) Is(Wait(() => back.Synced) && back.Error == "", "empty: with the new code the same PC is welcome again");
                Client.Who = (n, salt) => (n % 1000 * 7919 ^ salt) | 1; try { using (var d = new Client(To(s), "FGHJK", "Dan", false, null, 1503)) using (var e = new Client(To(s), "FGHJK", "Eve", false, null, 1504)) /* a PC's number for the join is another under every code: 1503 now, 2503 under the next one */
                {
                    Wait(() => d.Synced && e.Synced); Thread.Sleep(700); Is(s.Kick(d.Id) && Wait(() => d.Error.Contains("removed")), "new code: a player is removed"); s.Renew("LMNPQ"); Wait(() => e.Now().Code == "LMNPQ");
                    using (var sly = new Client(To(s), "LMNPQ", "Dan", false, null, 2503)) Is(Wait(() => sly.Error.Contains("removed")) && Wait(() => a.Now().Players.All(p => p.Name != "Dan")), "new code: with the new code the removed PC gets no further than the door"); Is(e.Error == "" && !e.Lost, "new code: the others stay");
                    using (var f = new Client(To(s), "LMNPQ", "Fay", false, null, 2505)) Is(Wait(() => f.Synced) && Wait(() => a.Now().Players.Any(p => p.Name == "Fay")) && f.Error == "", "new code: another PC is welcome"); Wait(() => e.Keep != null && e.Keep.Salt != 0 && e.Keep.Out.Count >= 2);
                    var n = new Server(0, "LMNPQ"); try { n.Resume(e.Now(), e.Keep, e.Offset, e.Id, true); e.Aim(To(n)); Wait(() => !e.Lost && e.Keep.Host == e.Id); n.Renew("RSTVW"); using (var late = new Client(To(n), "RSTVW", "Dan", false, null, 3503)) Is(Wait(() => late.Error.Contains("removed")), "new code: nor under the next host and yet another code"); } finally { n.Cut(); }
                } } finally { Client.Who = null; }
            } }
        }
        const string Sky = "9,0.3512,0,2,0.7000,1,3,2,1,50400.0,4,-12593,0.2500,0.8000,2";
        static void Outside() // what the others and the internet send
        {
            Is(Weather.Clean(Sky) == Sky, "weather: a good one stays as it is"); var bad = new[] { null, "", "1,2,3", Sky + ",1", Sky + ",", Sky.Replace("50400.0", "1e4"), Sky.Replace("50400.0", "99999"), Sky.Replace("50400.0", "NaN"), Sky.Replace("50400.0", ""), Sky.Replace("9,0.35", "12,0.35"), Sky.Replace("9,0.35", "-1,0.35"), Sky.Replace("9,0.35", "9.5,0.35"), Sky.Replace("9,0.35", "9,0..35"), Sky.Replace("50400.0", "5|\n400"), Sky.Replace("50400.0", " 50400"), Sky.Replace("-12593", "-2147483649"), new string(',', 14), new string('1', 5000) }; for (int i = 0; i < bad.Length; i++) if (Weather.Clean(bad[i]) != "") Is(false, "weather: refused no. " + i); Is(bad.All(x => Weather.Clean(x) == ""), "weather: " + bad.Length + " bad ones are refused");
            var l = new Lobby { Stage = "A/One", Title = "A: One", Metres = 65000, Weather = Sky, Ready = true, Thin = true, Laps = 12, Gap = 5, Seq = 3 }; l.Players.Add(new Player { Name = "Ana", Has = 2 }); Func<Lobby, Lobby> there = x => { var m = new MemoryStream(); x.Write(new BinaryWriter(m)); m.Position = 0; return Lobby.Read(new BinaryReader(m)); }; var g = there(l); Is(g.Stage == "A/One" && g.Weather == Sky && g.Ready && g.Thin && g.Laps == 12 && g.Gap == 5 && g.Players.Count == 1 && g.Players[0].Name == "Ana" && g.Players[0].Has == 2 && g.Title == "A: One" && g.Metres == 65000, "lobby: there and back");
            {
                Func<Lobby, int> size = x => { var m = new MemoryStream(); x.Write(new BinaryWriter(m)); return (int)m.Length + 9; /* with the packet's head and the receiver's secret */ }; string car = "Lancia Delta HF Integrale Evo (Group A)", on = "Wales/Hafren North Reverse", wide = new string('W', 63);
                var six = new Lobby { Stage = on, Title = "Wales: Hafren North (reverse)", Metres = 9000, Weather = Sky, Laps = 3, Code = "ABCDEFGH", Phase = Phase.Racing }; for (int i = 0; i < 6; i++) six.Players.Add(new Player { Id = (byte)i, Slot = (byte)i, Name = "Player number " + i, Car = i == 4 ? "Another car" : car, Stage = i == 5 ? "" : on, OnStage = i != 5, Ping = 40 + i, Has = 1 });
                six.Players[1].Finish = 123456.5; six.Players[1].Splits = new[] { 20.5f, 41f, 60f, -1f, -1f, -1f }; six.Players[1].Home = true; six.Players[2].Damage[7] = 9; six.Players[3].Splits[0] = 19f; six.Players[3].Bot = true;
                {
                    int n = Wire.Most; var some = new Lobby { Stage = six.Stage, Code = six.Code }; some.Players.AddRange(six.Players.Take(n)); var b = there(some); bool same = b.Players.Count == n; for (int i = 0; same && i < n; i++) { Player p = six.Players[i], q = b.Players[i]; same = p.Id == q.Id && p.Slot == q.Slot && p.Name == q.Name && p.Car == q.Car && p.Stage == q.Stage && p.OnStage == q.OnStage && p.Bot == q.Bot && p.Home == q.Home && p.Has == q.Has && p.Ping == q.Ping && p.Finish == q.Finish && p.Splits.SequenceEqual(q.Splits) && p.Damage.SequenceEqual(q.Damage); }
                    Is(same && b.Code == "ABCDEFGH", "lobby: a full race there and back, each player as they were"); Is(size(six) < 600, "lobby: six players in a race are a small packet: " + size(six));
                    foreach (var p in six.Players) { p.Name = new string('W', 23); p.Car = wide.Substring(p.Id) + p.Id; p.Finish = 99; p.Splits = new[] { 1f, 2f, 3f, 4f, 5f, 6f }; p.Damage[0] = 1; } six.Stage = wide + "/" + wide; six.Title = new string('W', 60);
                    some.Players.Clear(); some.Players.AddRange(six.Players.Take(n)); Is(size(six) < 1400 && there(some).Players[n - 1].Car == six.Players[n - 1].Car, "lobby: all finished and damaged, in six cars with the longest names there can be: still one packet on any connection: " + size(six)); foreach (var p in six.Players) p.Stage = wide.Substring(p.Id + 1) + p.Id + "x"; Is(size(six) < 2040, "lobby: and what only players who make it up can bring about still arrives: " + size(six));
                }
                var odd = new MemoryStream(); six.Players.RemoveRange(1, 5); six.Write(new BinaryWriter(odd)); var raw = odd.ToArray(); int at = Array.LastIndexOf(raw, (byte)255, raw.Length - 12); bool threw = false; raw[at] = 3; try { Lobby.Read(new BinaryReader(new MemoryStream(raw))); } catch (Exception) { threw = true; } Is(threw, "lobby: the same as a player who isn't there is refused");
            }
            l.Laps = 200; l.Weather = "x|y"; g = there(l); Is(g.Laps == 20 && g.Weather == "", "lobby: laps and weather are checked on arrival"); l.Laps = 0; Is(there(l).Laps == 1, "lobby: at least one lap");
            Is(Update.Newer("0.10.0\n", "0.9.3") == "0.10.0" && Update.Newer("0.10.0-rc.10\r\nwire 11\r\n", "0.10.0-rc.9") == "0.10.0-rc.10" && Update.Newer("0.10.0", "0.10.0-rc.12") == "0.10.0" && Update.Newer("0.10.1-rc.1", "0.10.0") == "0.10.1-rc.1", "update: a newer one is noticed, RCs too"); Is(new[] { "0.10.0-rc.3", "0.10.0-rc.4", "0.9.9", "0.9.3\n", "", null, "9", "1.0", "1.0.0 beta", "1.0.0-beta.1", "1.0.0|x", "1.0.0/../x", "<html>", "1.-2.0", "1.0.0000", "1.2.3.4", "99999999999.0.0", "\n1.0.0" }.All(x => Update.Newer(x, "0.10.0-rc.4") == ""), "update: not an older one, nor nonsense"); Is(Update.Newer("0.10.0-rc.99", "0.10.0") == "", "update: an RC of what is here already is older"); Is(Update.Together("9.0.0\nwire " + Wire.Version + "\n") == true && Update.Together("9.0.0\r\nwire " + (Wire.Version + 1)) == false && Update.Together("9.0.0\n") == null && Update.Together("9.0.0\nwire x") == null && Update.Together("") == null, "update: whether the two can race together");
            var file = File.ReadAllText("version.txt").Replace("\r", ""); Is(file == Update.Mine + "\nwire " + Wire.Version + "\n", "update: version.txt says what this build says: " + file.Replace("\n", ", ")); Is(Update.Page("0.10.0-rc.5") == "https://github.com/TechnoJaguar/acr-w2w-mod/releases/tag/v0.10.0-rc.5" && News.StartsWith("https://raw.githubusercontent.com/TechnoJaguar/acr-w2w-mod/"), "update: read and downloaded from this project");
            Func<string, string> serve = body => { var t = new TcpListener(IPAddress.Loopback, 0); t.Start(); string head = ""; var th = new Thread(() => { try { using (var c = t.AcceptTcpClient()) { var q = c.GetStream(); var b = new byte[4096]; int n = q.Read(b, 0, b.Length); head = System.Text.Encoding.ASCII.GetString(b, 0, n); var o = System.Text.Encoding.ASCII.GetBytes(body); q.Write(o, 0, o.Length); } } catch (Exception) { } }); th.Start(); var r = Update.Ask("http://127.0.0.1:" + ((IPEndPoint)t.LocalEndpoint).Port + "/version.txt"); th.Join(3000); t.Stop(); return r + "~" + head; };
            var ans = serve("HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\n0.9\n"); Is(ans.StartsWith("0.9\n~GET /version.txt") && ans.Contains("User-Agent: version-check") && !ans.Contains(Environment.UserName) && !ans.Contains(Environment.MachineName), "update: asked, and nothing personal said"); Is(serve("HTTP/1.1 404 Not Found\r\nContent-Length: 3\r\nConnection: close\r\n\r\n9.9").StartsWith("~"), "update: no such file, no word"); Is(serve("HTTP/1.1 200 OK\r\nContent-Length: 5000\r\nConnection: close\r\n\r\n" + new string('1', 5000)).StartsWith("~"), "update: a big file is refused"); Is(Update.Ask("http://127.0.0.1:1/") == "", "update: offline, no word");
            Is(Pad.Bits(0x1001, 0, 0) == 17 && Pad.Bits(0x2000, 0, -30000) == 34 && Pad.Bits(0, -30000, 5000) == 4 && Pad.Bits(12, 0, 0) == 12 && Pad.Bits(0xC3F0, 9000, 9000) == 0, "pad: buttons and stick");
            var d = Path.Combine(Path.GetTempPath(), "w2wpad" + System.Diagnostics.Process.GetCurrentProcess().Id); Directory.CreateDirectory(d); var pad = new Pad(); try { pad.Start(d); Func<int> at = () => { try { using (var f = new FileStream(Path.Combine(d, "pad.bin"), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) return f.ReadByte(); } catch (IOException) { return -1; } }; Is(Wait(() => at() == 0), "pad: nothing pressed"); pad.Want(); Thread.Sleep(150); pad.Press("A", 200); Is(Wait(() => at() == 16, 150), "pad: A goes down"); Is(Wait(() => at() == 0, 1000), "pad: and up"); pad.Press("nonsense", 200); Thread.Sleep(50); Is(at() == 0, "pad: other names are nothing"); } finally { pad.Stop(); Directory.Delete(d, true); }
        }
        const string Far = "WrcgCostaBravaRally/WrcgTossaDeMar-SantFeliu v1.2 (full) Forward";
        /// <summary>Stages from mods: any name, and a player who doesn't have the one the host picked.</summary>
        static void Mods()
        {
            var good = new[] { "One", "Alsace/AlsaceS2MunsterFullReverse", Far, "SemetinRally/Semetin's & co.", "Šentvid/Črni vrh", new string('a', 63) + "/" + new string('b', 63) }; Is(good.All(x => Text.Place(x) == x), "mod: every such name travels unchanged");
            var bad = new[] { null, "", "/", "a/", "/a", "a/b/c", "../b", "a/..", "a/b..c", "a|b", "a\nb", "a\\b", "c:b", "a/ b", " a/b", "a/b ", "a*b", "a\"b", "a<b", "a%b", new string('a', 64) + "/b", "a/" + new string('b', 64), "a/" + new string('Č', 32) }; for (int i = 0; i < bad.Length; i++) if (Text.Place(bad[i]) != "") Is(false, "mod: refused name " + i); Is(bad.All(x => Text.Place(x) == ""), "mod: " + bad.Length + " bad names are refused"); Is(Text.Id("a/../b") == "" && Text.Id("A/B") == "A/B" && Text.Id(new string('x', 64)) == "", "mod: a car's name too");
            Is(Text.Title("Costa Brava: Tossa – Sant Feliu, «1»\n|x") == "Costa Brava: Tossa – Sant Feliu, «1»x" && System.Text.Encoding.UTF8.GetByteCount(Text.Title(new string('Č', 90))) == 60 && Text.Title(null) == "", "mod: the readable name");
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor")) using (var c = new Client(To(s), "ABCDE", "Cene"))
            {
                s.Lead = 200; Wait(() => b.Synced && c.Synced); Func<Client, byte> has = x => { var p = a.Now().Of(x.Id); return p == null ? (byte)99 : p.Has; }; s.Pick(Far, "", "Costa Brava: Tossa", 13870); Is(Wait(() => b.Now().Stage == Far && b.Now().Title == "Costa Brava: Tossa" && b.Now().Metres == 13870), "mod: stage, title and length arrive"); Is(has(b) == 0, "mod: nobody has said anything yet");
                b.Have(Player.Lacks, Far); c.Have(Player.HasIt, Far); Is(Wait(() => has(b) == 2 && has(c) == 1), "mod: the host hears who lacks it"); Func<Client, bool> near = x => a.Now().Of(x.Id).Near; Is(!near(b), "mod: nothing said about its files"); b.Have(Player.Lacks, Far, true); Is(Wait(() => near(b)) && has(b) == 2 && Wait(() => c.Now().Of(b.Id).Near), "mod: its files are there, a restart is enough: everybody hears it"); b.Have(Player.HasIt, Far, true); Is(Wait(() => has(b) == 1) && !near(b), "mod: only who lacks it can be near it"); b.Have(Player.Lacks, Far); Wait(() => has(b) == 2 && !near(b)); Is(s.Without() == "Bor" && !s.Waiting().Contains("Bor") && s.Waiting().Contains("Cene"), "mod: waits for the others only: " + s.Waiting());
                a.Tell("A/A", "tossa", true, 0, -1); Thread.Sleep(3600); Is(a.Now().Phase == Phase.Lobby, "mod: no start without the one who has it"); c.Tell("C/C", "Tossa", true, 0, -1); Is(Wait(() => a.Now().Phase == Phase.Racing, 6000), "mod: starts by itself without the one who lacks it, capital letters don't count"); Is(a.Now().Of(b.Id).Slot == 2, "mod: who stays out stands last in the order");
                a.Tell("A/A", "Tossa", true, 1, 50000, null, null, true); c.Tell("C/C", "Tossa", true, 1, 51000, null, null, true); Is(Wait(() => a.Now().Phase == Phase.Results), "mod: the results don't wait for them either");
                a.Tell("", "", false, 1, -1); c.Tell("", "", false, 1, -1); Wait(() => a.Now().Phase == Phase.Lobby); s.Pick("Wales/Weles1"); Is(Wait(() => has(b) == 0 && has(c) == 0) && s.Without() == "", "mod: another stage, asked anew"); b.Have(Player.Lacks, Far); Thread.Sleep(500); Is(has(b) == 0, "mod: an answer about the old stage doesn't count"); b.Have(Player.HasIt, "Wales/Weles1"); Is(Wait(() => has(b) == 1), "mod: has this one"); b.Have(Player.Other, "Wales/Weles1"); Is(Wait(() => has(b) == 3) && s.Waiting().Contains("Bor"), "mod: another version may drive all the same"); b.Have(Player.Doubt, "Wales/Weles1"); Is(Wait(() => has(b) == 4) && s.Without() == "Bor" && !s.Waiting().Contains("Bor"), "mod: a stage that may not be installed isn't waited for"); b.Tell("B/B", "Weles1", true, 1, -1); Is(Wait(() => s.Without() == ""), "mod: but who arrives all the same takes part"); b.Tell("", "", false, 1, -1); Wait(() => s.Without() == "Bor"); s.Go(); Is(Wait(() => b.Now().Ready), "mod: the host is on the way"); s.Go(false); Is(Wait(() => !b.Now().Ready), "mod: and could not load it"); b.Have(77, "Wales/Weles1"); Is(Wait(() => has(b) == 0), "mod: nonsense is no answer");
                c.Have(Player.Lacks, "Wales/Weles1"); b.Have(Player.Lacks, "Wales/Weles1"); a.Have(Player.Lacks, "Wales/Weles1"); a.Tell("A/A", "Weles1", true, 1, -1); Wait(() => has(b) == 2 && has(c) == 2 && a.Now().Of(a.Id).OnStage); Thread.Sleep(3600); Is(a.Now().Phase == Phase.Lobby && s.Waiting() == "" && has(a) == 0, "mod: the host alone doesn't start by itself, but may");
                b.Tell("B/B", "Weles1", true, 1, -1); Is(Wait(() => a.Now().Of(b.Id).OnStage) && s.Without() == "Cene", "mod: who stands on the stage takes part, whatever was said");
            } }
        }
        /// <summary>Looking for a level's name in the mods' lists of files.</summary>
        static void Installed()
        {
            var root = Path.Combine(Path.GetTempPath(), "w2wpaks" + System.Diagnostics.Process.GetCurrentProcess().Id); var mods = root + "\\~mods\\Stages\\B"; Directory.CreateDirectory(mods); try
            {
                Action<string, int, string, int> put = (f, before, text, after) => { var b = new byte[before + text.Length + after]; new Random(1).NextBytes(b); for (int i = 0; i < b.Length; i++) if (b[i] == '.') b[i] = 0; if (before > 0 && text[0] != '/') b[before - 1] = 0; System.Text.Encoding.ASCII.GetBytes(text).CopyTo(b, before); File.WriteAllBytes(f, b); }; Func<string, int> look = l => Levels.Search(root, l);
                Is(Levels.Search(root + "x", "Tossa") == Levels.Unsure, "level: no such folder, no answer"); Is(look("Tossa") == Levels.No, "level: no mods"); put(root + "\\pakchunk3-Windows.utoc", 9, "Tossa.umap", 9); put(root + "\\global.utoc", 9, "Tossa.umap", 9); Is(look("Tossa") == Levels.No, "level: the game's own files don't count"); put(mods + "\\menu_P.utoc", 100, "T_TossaLogo.uasset", 50); put(mods + "\\big_P.utoc", 2500000, "WrcgTossa.umap", 700); put(mods + "\\big_P.ucas", 5, "Tossa.umap", 5);
                Is(look("WrcgTossa") == Levels.Yes && look("wrcgTOSSA") == Levels.Yes, "level: found, in capitals or not"); Is(look("Tossa") == Levels.No && look("Wrcg") == Levels.No && look("T_TossaLogo") == Levels.No, "level: only the whole name of a level"); bool edge = true; for (int at = -16; at <= 2; at++) { put(mods + "\\edge_P.utoc", (1 << 20) + at, "OnTheEdge.umap", 40); edge &= look("OnTheEdge") == Levels.Yes && look("TheEdge") == Levels.No; } Is(edge, "level: also where two pieces of a file meet");
                put(mods + "\\old_P.pak", 3000, "x/Levels/Old.umap", 300); Is(look("Old") == Levels.Yes, "level: a mod in the old way of packing"); Levels.MostPak = 1000; put(mods + "\\old_P.pak", 9000, "/Old.umap", 300); Is(look("Old") == Levels.Yes, "level: of a large one only the end is read"); Levels.MostPak = 32 << 20; Levels.MostAll = 1000; Is(look("Nowhere") == Levels.Unsure, "level: too much to read, no answer"); Levels.MostAll = 1L << 30;
                using (new FileStream(mods + "\\old_P.pak", FileMode.Open, FileAccess.ReadWrite, FileShare.None)) Is(look("Nowhere") == Levels.Unsure && look("WrcgTossa") == Levels.Yes, "level: a file that can't be opened, no answer"); using (new FileStream(mods + "\\big_P.utoc", FileMode.Open, FileAccess.Read, FileShare.Read)) Is(look("WrcgTossa") == Levels.Yes, "level: the game may have the files open");
            }
            finally { Directory.Delete(root, true); }
        }
        static byte[] Hurt() { return Enumerable.Range(1, Player.Hurt).Select(i => (byte)(i * 7)).ToArray(); }
        /// <summary>Silent for longer than anybody waits, and back: the same player on the same seat.</summary>
        static void Silence()
        {
            var bad = new Line(); var worse = new Line();
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor", false, bad)) { Wait(() => b.Synced); using (var c = new Client(To(s), "ABCDE", "Cene", false, worse))
            {
                s.Auto = false; s.Lead = 0; Wait(() => c.Synced && a.Now().Players.Count == 3); int id = b.Id, slot = a.Now().Of(id).Slot, cid = c.Id; foreach (var x in new[] { a, b, c }) x.Tell("A/A", "One", true, 0, -1); Wait(() => a.Now().Players.All(p => p.OnStage)); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); slot = a.Now().Of(id).Slot;
                c.Tell("A/A", "One", true, 1, 500, null, null, true); Wait(() => a.Now().Of(cid).Finish > 0); for (int i = 0; i < 100; i++) c.Move(At(Clock.Ms, i)); Wait(() => a.Cars().ContainsKey(cid));
                bad.Loss = worse.Loss = 1; Thread.Sleep(2000); // Cene's game crashed: a new client from the same PC
                using (var c2 = new Client(To(s), "ABCDE", "Cene"))
                {
                    Is(Wait(() => c2.Synced) && c2.Id == cid && a.Now().Players.Count == 3 && a.Now().Of(cid).Name == "Cene" && a.Now().Of(cid).Finish == 500, "silence: back after a crash, the same number and time"); c2.Tell("A/A", "One", true, 1, 500, null, null, true); c2.Move(At(Clock.Ms, 4242)); State q; Is(Wait(() => a.Cars().TryGetValue(cid, out q) && q.X == 4242, 500), "silence: and is seen from the first word");
                    Is(Wait(() => b.Lost), "silence: the silent one knows it"); a.Tell("A/A", "One", true, 1, 600, null, null, true); Thread.Sleep(500); Is(a.Now().Phase == Phase.Racing, "silence: the race waits a little"); Is(Wait(() => a.Now().Phase == Phase.Results, 8000), "silence: but not for ever"); Is(a.Now().Of(id) != null && !a.Now().Of(id).OnStage, "silence: the seat stays");
                    Thread.Sleep(6000); bad.Loss = 0; Is(Wait(() => a.Now().Of(id) != null && a.Now().Of(id).OnStage) && b.Id == id && b.Error == "" && a.Now().Of(id).Slot == slot && a.Now().Of(id).Name == "Bor", "silence: 15 s later on the same seat"); b.Move(At(Clock.Ms, 777)); Is(Wait(() => a.Cars().TryGetValue(id, out q) && q.X == 777, 500), "silence: and seen again");
                    worse.Loss = 0; Is(Wait(() => a.Now().Players.Count == 4) && Wait(() => c.Id != cid) && c.Id == a.Now().Players.First(p => p.Name == "Cene 2").Id, "silence: who lost their seat to themselves gets another");
                }
                s.Dispose(); Is(Wait(() => a.Error.Contains("closed") && b.Error.Contains("closed"), 500), "silence: a host who leaves says so");
            } } }
            // a router gives a new port in the middle of a race
            using (var s = new Server(0, "ABCDE")) using (var u = new UdpClient()) using (var u2 = new UdpClient())
            {
                var from = new IPEndPoint(IPAddress.Any, 0); u.Client.ReceiveTimeout = u2.Client.ReceiveTimeout = 1000; var j = Wire.Pack(Wire.Kind.Join, w => { w.Write(77ul); w.Write("ABCDE"); w.Write("Ana"); w.Write(false); }); u.Send(j, j.Length, To(s)); var r = u.Receive(ref from); ulong token = BitConverter.ToUInt64(r, 13);
                var ping = Wire.Pack(Wire.Kind.Ping, w => { w.Write(token); w.Write(5.0); w.Write(0f); }); u2.Send(ping, ping.Length, To(s)); bool pong = false, lobby = false; try { for (int i = 0; i < 5; i++) { r = u2.Receive(ref from); pong |= r[3] == (byte)Wire.Kind.Pong; lobby |= r[3] == (byte)Wire.Kind.Lobby; } } catch (SocketException) { } Is(pong && lobby, "silence: a new port at the router is followed");
            }
        }
        /// <summary>The game's side without the game: writes out.bin 60 times a second with a clock of its own, and looks at in.bin as the game does.</summary>
        class Pretend : IDisposable
        {
            const int Car = 182; /* where the first car begins in in.bin */ readonly FileStream _o, _i; double _zero = Clock.Ms - 5000, _new = Clock.Ms; uint _seq; public bool On = true; public float Speed = 4000; readonly byte[] _b = new byte[Bridge.InSize];
            public Pretend(string dir) { _o = new FileStream(Path.Combine(dir, "out.bin"), FileMode.Open, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete, 1); _i = new FileStream(Path.Combine(dir, "in.bin"), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1); }
            public void Restart() { _zero = _new = Clock.Ms; }
            public void Picture()
            {
                var m = new MemoryStream(new byte[Bridge.OutSize]); var w = new BinaryWriter(m); var now = Clock.Ms; w.Write(++_seq); w.Write((now - _zero) / 1000); w.Write((byte)(On ? 1 : 0)); w.Write(0u); w.Write(0u); w.Write(-1.0); var t = new byte[128]; if (On) { t[0] = (byte)'X'; t[64] = (byte)'A'; } w.Write(t);
                var f = new float[24]; f[0] = (float)(now * Speed / 1000 % 1e6); f[6] = Speed; foreach (var x in f) w.Write(x); w.Flush(); m.Position = Bridge.OutSize - 4; w.Write(_seq); w.Flush(); _o.Position = 0; _o.Write(m.ToArray(), 0, Bridge.OutSize); _o.Flush();
            }
            /// <summary>0 no news, 1 the other car isn't there, 2 it is; off: how many cm from where it really is.</summary>
            public int Look(out double off)
            {
                off = 0; _i.Position = 0; if (_i.Read(_b, 0, _b.Length) < _b.Length || BitConverter.ToUInt32(_b, 0) != BitConverter.ToUInt32(_b, _b.Length - 4) || Clock.Ms - _new < 60) return 0; if (_b[Car] != 2) return 1; var now = Clock.Ms; var age = (now - _zero) / 1000 - BitConverter.ToDouble(_b, Car + 108); if (age > 3) return 1;
                off = Math.Abs(BitConverter.ToSingle(_b, Car + 116) + BitConverter.ToSingle(_b, Car + 140) * age - now * Speed / 1000 % 1e6); if (off > 5e5) off = Math.Abs(off - 1e6); return 2;
            }
            public void Dispose() { _o.Dispose(); _i.Dispose(); }
        }
        /// <summary>Two whole sides, each with a game of its own: is the other car always there, and where it should be?</summary>
        static void Flicker()
        {
            var root = Path.Combine(Path.GetTempPath(), "w2wflick" + System.Diagnostics.Process.GetCurrentProcess().Id); var d1 = root + "a"; var d2 = root + "b";
            try
            {
                var s = new Server(0, "ABCDE"); s.Auto = false; using (var b1 = new Bridge(d1)) using (var b2 = new Bridge(d2)) using (var g1 = new Pretend(d1)) using (var g2 = new Pretend(d2)) using (var one = new Session(b1, s, new Client(To(s), "ABCDE", "Ana"))) using (var two = new Session(b2, null, new Client(To(s), "ABCDE", "Bor", false, new Line { Delay = 60, Jitter = 20, Loss = 0.05 })))
                {
                    Func<int, Action<int>, string> run = (ms, each) =>
                    {
                        int seen1 = 0, seen2 = 0, gone = 0; double worst = 0, off; var end = Clock.Ms + ms; for (int i = 0; Clock.Ms < end; i++) { each(i); g1.Picture(); g2.Picture(); Thread.Sleep(8); int x = g1.Look(out off); if (x == 2) seen1++; if (x == 1) gone++; worst = Math.Max(worst, off); x = g2.Look(out off); if (x == 2) seen2++; if (x == 1) gone++; worst = Math.Max(worst, off); Thread.Sleep(7); }
                        return (gone == 0 && seen1 > 50 && seen2 > 50 && worst < 250 ? "good" : "bad") + ", seen " + seen1 + " and " + seen2 + " times, gone " + gone + ", " + worst.ToString("0") + " cm off at worst";
                    };
                    run(4000, i => { }); var r = run(4000, i => { }); Is(r.StartsWith("good"), "seen: quiet drive over a bad line: " + r); r = run(6000, i => { if (i % 50 == 25) g1.Restart(); if (i % 70 == 35) g2.Restart(); }); Is(r.StartsWith("good"), "seen: both games start their clocks again and again: " + r);
                    r = run(6000, i => { g1.On = i % 60 > 15; g2.On = i % 75 > 15; }); g1.On = g2.On = true; Is(r.StartsWith("good"), "seen: a game that is off the stage for a moment: " + r); r = run(5000, i => { if (i % 40 == 20) Thread.Sleep(250); }); Is(r.StartsWith("good"), "seen: stutters: " + r);
                }
            }
            finally { foreach (var d in new[] { d1, d2 }) if (Directory.Exists(d)) Directory.Delete(d, true); }
        }
        static void Clocks()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bor", false, new Line { Delay = 40, Jitter = 60, Loss = 0.05 })) using (var m = new Client(To(s), "ABCDE", "Mixed", false, new Line { Delay = 5, Jitter = 500 }))
            {
                Is(Wait(() => a.Synced && b.Synced && m.Synced, 9000), "clocks: all there"); a.Tell("A/A", "One", true, 0, -1); s.Auto = false; uint high = 0; int back = 0; var end = Clock.Ms + 4000; double next = 0; while (Clock.Ms < end) { if (Clock.Ms > next) { next = Clock.Ms + 150; s.Start(); } var r = m.Now().Race; if (r < high) back++; high = Math.Max(high, r); Thread.Sleep(2); } Is(high > 10 && back == 0, "clocks: late packets don't bring an old race back (" + high + " races)");
                double was = b.Offset, at = Clock.Ms, worst = 0; end = Clock.Ms + 5000; while (Clock.Ms < end) { Thread.Sleep(5); var o = b.Offset; var n = Clock.Ms; worst = Math.Max(worst, Math.Abs(o - was) - (n - at) * 0.0101); was = o; at = n; } Is(worst < 0.05, "clocks: the host's time never jumps on an uneven line"); Is(Math.Abs(b.Offset) < 40, "clocks: off by " + b.Offset.ToString("0.0") + " ms there");
                var nan = At(Clock.Ms, 55); nan.Rpm = float.NaN; nan.Ax = float.PositiveInfinity; State q; Is(Wait(() => { a.Move(nan); Thread.Sleep(15); return b.Cars().TryGetValue(a.Id, out q) && q.X == 55 && q.Rpm == 0 && q.Ax == 0; }, 1000), "clocks: a broken rev counter doesn't hide the car");
                // a player whose time is a minute off
                end = Clock.Ms + 3000; double last = 0, uneven = 0; uint seq = 0; bool good = false; while (Clock.Ms < end) { a.Move(At(Clock.Ms - 60000, 1)); Thread.Sleep(10); if (b.Cars().TryGetValue(a.Id, out q) && q.Seq != seq) { good = Math.Abs(b.HostNow - q.T) < 500; if (good && last > 0 && Clock.Ms > end - 1200) uneven = Math.Max(uneven, q.T - last); seq = q.Seq; last = q.T; } } Is(good && uneven < 300, "clocks: a time that is a minute off is put right, and stays even");
                // a number that goes to somebody else
                using (var c = new Client(To(s), "ABCDE", "Old")) { Wait(() => c.Synced); int id = c.Id; for (int i = 0; i < 300; i++) c.Move(At(Clock.Ms, 1)); Wait(() => a.Cars().ContainsKey(id)); c.Dispose(); using (var d = new Client(To(s), "ABCDE", "New")) { Wait(() => d.Synced); d.Move(At(Clock.Ms, 99)); Is(Wait(() => a.Cars().TryGetValue(id, out q) && q.X == 99, 500) && d.Id == id, "clocks: a new player with an old number is seen at once"); } }
            }
        }
        static void Home()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor", false, new Line { Delay = 20, Jitter = 20, Loss = 0.1 })) using (var c = new Client(To(s), "ABCDE", "Cene"))
            {
                s.Auto = false; s.Lead = 0; Wait(() => b.Synced && c.Synced); a.Tell("A/A", "One", true, 0, -1); c.Tell("A/A", "One", true, 0, -1); b.Tell("A/A", "One", true, 0, -1, null, Hurt()); Is(Wait(() => a.Now().Of(b.Id) != null && a.Now().Of(b.Id).Damage.SequenceEqual(Hurt())) && a.Now().Of(c.Id).Damage.All(x => x == 0), "damage: arrives, also over a bad line"); Wait(() => a.Now().Players.All(p => p.OnStage));
                Action<Client, uint, bool> fin = (x, race, home) => x.Tell("A/A", "One", true, race, 1000 + x.Id, null, Hurt(), home); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); a.Tell("A/A", "One", true, 1, -1, null, null, true); Thread.Sleep(400); Is(!a.Now().Of(a.Id).Home, "marshal: not before the finish"); fin(a, 1, true); fin(b, 1, true); fin(c, 1, false);
                Is(Wait(() => a.Now().Players.All(p => p.Finish > 0) && a.Now().Of(b.Id).Home && a.Now().Of(a.Id).Home), "marshal: two are there"); Thread.Sleep(400); Is(a.Now().Phase == Phase.Racing && !a.Now().Of(c.Id).Home, "marshal: no results while one still drives there"); fin(c, 1, true); Is(Wait(() => a.Now().Phase == Phase.Results), "marshal: all there, results");
                s.Start(); Is(Wait(() => a.Now().Race == 2) && a.Now().Players.All(p => !p.Home && p.Finish < 0) && a.Now().Of(b.Id).Damage.SequenceEqual(Hurt()), "marshal: a new race forgets it, but not the damage"); s.Patience = 1500; Wait(() => a.Now().Phase == Phase.Racing); fin(a, 2, true); fin(b, 2, true); Thread.Sleep(2000); Is(a.Now().Phase == Phase.Racing, "marshal: the wait begins with the last one in"); var t = Clock.Ms; fin(c, 2, false); Is(Wait(() => a.Now().Phase == Phase.Results) && Clock.Ms - t > 1400, "marshal: who never goes there doesn't stop the results"); s.Patience = 120000;
                s.Start(); Wait(() => a.Now().Race == 3 && a.Now().Phase == Phase.Racing); fin(a, 3, true); fin(b, 3, true); Wait(() => a.Now().Of(b.Id).Home); c.Dispose(); Is(Wait(() => a.Now().Phase == Phase.Results), "marshal: who leaves ends the wait");
                var r = new Road { Stage = "One", Line = 3000, Finish = 8000 }; for (int i = 0; i < 300; i++) r.P.Add(new[] { i * 300.0, 0, 0 }); var g = new FromGame { OnStage = true, Stage = "One" }; using (var bot = new Bot(To(s), "ABCDE", 0, null, () => g, x => r)) { Wait(() => a.Now().Players.Any(p => p.Bot && p.OnStage)); s.Start(); Is(Wait(() => a.Now().Of(bot.Client.Id).Finish > 0, 15000) && !a.Now().Of(bot.Client.Id).Home, "marshal: a test driver is in"); Is(Wait(() => a.Now().Of(bot.Client.Id).Home, 15000), "marshal: and stops there"); }
            } }
            var l = new Lobby { Stage = new string('p', 63) + "/" + new string('s', 63), Title = new string('t', 60), Weather = new string('9', 120) }; for (int i = 0; i < Wire.Most; i++) l.Players.Add(new Player { Name = new string('n', 23), Car = new string('c', 63), Stage = new string('s', 63) }); int size = Wire.Pack(Wire.Kind.Lobby, l.Write).Length; Is(size < 1300, "packets: " + Wire.Most + " players are " + size + " bytes at most");
        }
        static byte[] Word(int ghosts, params int[] one) { var r = new byte[one.Length == 0 ? 2 : 12]; r[0] = (byte)ghosts; if (one.Length == 0) return r; r[1] = 1; for (int i = 0; i < 4; i++) r[2 + i] = (byte)one[i]; for (int i = 0; i < 3; i++) BitConverter.GetBytes((short)one[4 + i]).CopyTo(r, 6 + 2 * i); return r; }
        static byte[] Later(byte[] w, int ms) { var r = (byte[])w.Clone(); BitConverter.GetBytes((ushort)ms).CopyTo(r, 6); return r; }
        /// <summary>What two PCs say to each other about a hit: whole through the host, and nothing that isn't true gets a car pushed.</summary>
        static void Touched()
        {
            var m = new MemoryStream(); At(5, 6).Write(new BinaryWriter(m)); var whole = m.ToArray(); Is(State.Read(new BinaryReader(new MemoryStream(whole))).Touch.SequenceEqual(Said()), "touched: written and read");
            int tail = whole.Length - Said().Length, thrown = 0; foreach (var n in new[] { 3, 5, 200, 255 }) { var bad = (byte[])whole.Clone(); bad[tail + 1] = (byte)n; try { State.Read(new BinaryReader(new MemoryStream(bad))); } catch (Exception) { thrown++; } } Is(thrown == 4, "touched: a tail that is broken is no news at all");
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bor")) { State q; Wait(() => a.Synced && b.Synced); Is(Wait(() => { a.Move(At(Clock.Ms, 1)); Thread.Sleep(10); return b.Cars().TryGetValue(a.Id, out q) && q.Touch.SequenceEqual(Said()); }, 1000), "touched: the host passes it on as it is"); }
            // a car beside another, and what the other one claims. me: who we are; the other one is 1
            Func<int, float, byte[], double> claim = (me, x, w) => { var c = new Contact { Me = me }; var o = new Body(); for (int i = 0; i < 100; i++) c.Step(o, 0, new Dictionary<int, State> { { 1, new State { Seq = (uint)i + 1, T = 1000 + i * 16, X = x, Touch = i > 60 ? Later(w, (i - 60) * 16) : null } } }, 1 + i * 0.016, 0.016); return Math.Abs(o.Vx) + Math.Abs(o.Vy); };
            Is(claim(2, 600, Word(0, 2, 5, 2, 0, 20, 20000, 0)) == 0 && claim(0, 600, Word(0, 0, 5, 1, 0, 20, 20000, 0)) == 0, "touched: a hit from 4 m away is none"); Is(claim(2, 180, Word(0, 3, 5, 2, 0, 20, 20000, 0)) == 0 && claim(0, 180, Word(0, 0, 5, 2, 0, 20, 20000, 0)) == 0, "touched: a hit of somebody else, or from who isn't the referee, neither");
            var most = claim(2, 184, Word(0, 2, 5, 2, 0, 20, 32767, 0)); Is(most > 0 && most < 45, "touched: side by side nobody is thrown by a word: " + most.ToString("0") + " cm/s at most");
            // the host drops everything the one car tells for 0.15 s from the hit on
            { var c = new[] { new Contact { Me = 0 }, new Contact { Me = 1 } }; var b = new[] { new Body(), new Body { X = 60, Y = -2600, Vy = 1400 } }; var got = new[] { new Dictionary<int, State>(), new Dictionary<int, State>() }; var box = new Queue<KeyValuePair<int, State>>(); double t = 1, hit = 1e9;
                for (int k = 0; k < 220; k++, t += 0.016) { while (box.Count > 0 && box.Peek().Value.T / 1000 + 0.04 <= t) { var x = box.Dequeue(); got[1 - x.Key][x.Key] = x.Value; }
                    for (int i = 0; i < 2; i++) { if (c[i].Step(b[i], 0, got[i], t, 0.016) && i == 1 && hit > 1e8) hit = t; b[i].X += b[i].Vx * 0.016; b[i].Y += b[i].Vy * 0.016; } for (int i = 0; i < 2; i++) if (i == 0 || t < hit - 0.001 || t > hit + 0.15) box.Enqueue(new KeyValuePair<int, State>(i, new State { Seq = (uint)k + 1, T = (t + 0.016) * 1000, X = (float)b[i].X, Y = (float)b[i].Y, Yaw = (float)b[i].Yaw, Vx = (float)b[i].Vx, Vy = (float)b[i].Vy, Touch = c[i].Touch(t + 0.016) })); }
                Is(hit < 1e8 && b[0].Vy > 500 && Math.Abs(b[0].Vy + b[1].Vy - 1400) < 30, "touched: news that is dropped during the hit comes again: " + b[0].Vy.ToString("0") + " and " + b[1].Vy.ToString("0") + " of 1400 cm/s"); }
        }
        static void Knock()
        {
            // two cars, each hit on its own PC and hearing of the other one late: from behind at 50 km/h, and into the side
            foreach (var way in new[] { new[] { 0.0, -2600, 0, 1400, 0 }, new[] { -1500.0, 0, 1000, 0, -90 } }) foreach (var delay in new[] { 0.001, 0.01, 0.06, 0.12 })
            {
                var c = new[] { new Contact { Me = 0 }, new Contact { Me = 1 } }; var b = new[] { new Body(), new Body { X = way[0], Y = way[1], Vx = way[2], Vy = way[3], Yaw = way[4] } }; var box = new[] { new Queue<State>(), new Queue<State>() }; var got = new[] { new Dictionary<int, State>(), new Dictionary<int, State>() }; double t = 1;
                for (int k = 0; k < 220; k++, t += 0.016)
                {
                    for (int i = 0; i < 2; i++) { while (box[i].Count > 0 && box[i].Peek().T / 1000 + delay <= t) got[i][1 - i] = box[i].Dequeue(); c[i].Step(b[i], 0, got[i], t, 0.016); b[i].X += b[i].Vx * 0.016; b[i].Y += b[i].Vy * 0.016; }
                    for (int i = 0; i < 2; i++) box[1 - i].Enqueue(new State { Seq = (uint)k + 1, T = (t + 0.016) * 1000, X = (float)b[i].X, Y = (float)b[i].Y, Yaw = (float)b[i].Yaw, Vx = (float)b[i].Vx, Vy = (float)b[i].Vy, Touch = c[i].Touch(t + 0.016) });
                }
                double met = way[2] + way[3], gave = b[0].Vx + b[0].Vy, kept = b[1].Vx + b[1].Vy, gap = way[2] == 0 ? b[0].Y - b[1].Y : b[0].X - b[1].X; Is(Math.Abs(gave - met * 0.575) < met * 0.06 && Math.Abs(gave + kept - met) < met * 0.06 && gap > (way[2] == 0 ? 430 : 300), "knock: " + gave.ToString("0") + " and " + kept.ToString("0") + " of " + met + " cm/s, news " + delay * 1000 + " ms old");
            }
            var far = new Contact(); var me = new Body(); var one = new Dictionary<int, State> { { 1, new State { Seq = 1, T = 1000, X = 300 } }, { 2, new State { Seq = 1, T = 1000, Z = 400 } } }; bool hit = false; for (int i = 0; i < 100; i++) { foreach (var id in new[] { 1, 2 }) { var o = one[id]; o.Seq++; o.T += 16; one[id] = o; } hit |= far.Step(me, 0, one, 1 + i * 0.016, 0.016); } Is(!hit && me.Vx == 0 && me.Vy == 0, "knock: nothing without touching");
        }
        static void Echo()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana"))
            {
                s.Auto = false; s.Lead = 0; Wait(() => a.Synced); a.Tell("Car/Mine", "One", true, 0, -1); FromGame g = null; using (var bot = new Bot(To(s), "ABCDE", 0, null, () => g, x => null, true)) using (var bot2 = new Bot(To(s), "ABCDE", 1, null, () => g, x => null, true))
                {
                    Wait(() => bot.Client.Synced && bot2.Client.Synced); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); var sent = new Dictionary<float, State>(); var got = new Dictionary<float, State>(); int wrong = 0, late = 0, got2 = 0; double end = Clock.Ms + 6000, next = 0, evil = 0; uint n = 0;
                    while (Clock.Ms < end)
                    {
                        if (Clock.Ms >= next) { next = Clock.Ms + 15; var o = At(Clock.Ms, ++n); o.Yaw = n * 0.37f; o.Rpm = 1000 + n; sent[n] = o; g = new FromGame { Seq = n, S = o, OnStage = true, Stage = "One", Car = "Car/Mine", Race = 1, Finish = n > 100 ? 5000 : -1, Damage = Hurt(), Home = n > 150, Arrived = Clock.Ms }; }
                        State q; if (a.Cars().TryGetValue(bot.Client.Id, out q) && !got.ContainsKey(q.X)) { got[q.X] = q; var o = sent[q.X]; if (!o.Floats().SequenceEqual(q.Floats()) || o.Flags != q.Flags) wrong++; evil = Math.Max(evil, Math.Abs(q.T - o.T - 2000)); if (Clock.Ms - q.T > 40) late++; } if (a.Cars().TryGetValue(bot2.Client.Id, out q)) { got2++; if (Math.Abs(q.T - sent[q.X].T - 4000) > 3) wrong++; } Thread.Sleep(1);
                    }
                    Is(got.Count > n * 4 / 6 * 0.7 && got.Count > 60 && wrong == 0 && got2 > 0, "echo: " + got.Count + " places repeated of the " + n * 4 / 6 + " sent in time, wrong numbers: " + wrong); /* they come 2 s later, so of 6 s only 4 count */ Is(evil < 3 && late < 5, "echo: 2 s later to " + evil.ToString("0.0") + " ms, and sent in time"); /* on a busy PC the pictures come slower, and so does the finish */ Wait(() => a.Now().Of(bot2.Client.Id).Finish > 0 && a.Now().Of(bot.Client.Id).Home); var p = a.Now().Of(bot.Client.Id); Is(p.Car == "Car/Mine" && p.Damage.SequenceEqual(Hurt()) && p.Finish == 7000 && p.Home && a.Now().Of(bot2.Client.Id).Finish == 9000, "echo: the same car, its damage and its finish");
                }
            }
        }
        static void Logs()
        {
            { var said_ = Path.GetFullPath("build/said.txt"); long at = 0; File.WriteAllText(said_, "paused\nthe car of pla"); var one = InGame.Fresh(said_, ref at); File.AppendAllText(said_, "yer 1 leapt 30 m\n"); var two = InGame.Fresh(said_, ref at); var none = InGame.Fresh(said_, ref at); File.WriteAllText(said_, "anew\n"); var three = InGame.Fresh(said_, ref at); Is(string.Join("|", one) == "paused" && string.Join("|", two) == "the car of player 1 leapt 30 m" && none.Count == 0 && string.Join("|", three) == "anew", "log: what the game's part says comes in too, whole lines, and from the start when it begins anew"); }
            Log.Hide("K3F7PQRS"); Log.Hide("ab2de"); var key = "0123456789abcdef0123456789abcdef";
            var bad = new[] { "K3F7PQRS", "AB2DE", key, "192.168.1.20", "203.0.113.7", "2001:db8:85a3::8a2e:370:7334", "fe80::1", "::1", "Player", "turnuser", "turnpass" };
            var said = Log.Clean("join K3F7PQRS or AB2DE at 192.168.1.20:27960, 203.0.113.7 and [2001:db8:85a3::8a2e:370:7334]:5, fe80::1 too, and ::1\nKey " + key + " for https://x.example/v1/rooms/ZZZZ2345/poll?after=3\nice|turn.example|3478|turnuser|turnpass\nCould not find file 'C:\\Users\\Player\\acr\\link\\me.txt', after 12:34:56 and 0.9.3 with 1245 bytes at 15.5 ms, in \\\\pc\\Player\\x y");
            Is(!bad.Any(b => said.Contains(b)) && !said.Contains("ZZZZ2345"), "log: no code, address, key or folder gets into it: " + said); Is(said.Contains("0.9.3") && said.Contains("1245 bytes") && said.Contains("15.5 ms") && said.Contains("12:34:56") && said.Contains("join <code> or <code>"), "log: and the rest stays readable");
            var odd = Log.Clean("Access to the path 'C:\\Users\\Sean O'Brien\\acr\\ui.txt' is denied, nor file:///C:/Users/Player/x.dll, see https://a.b/c"); Is(!odd.Contains("Brien") && !odd.Contains("Player") && Log.Clean("see https://a.b/c") == "see https://a.b/c", "log: nor a folder with an apostrophe: " + odd);
            { Log.Close(); var d = Path.GetFullPath("build/nolog"); if (Directory.Exists(d)) Directory.Delete(d, true); Directory.CreateDirectory(d + "/w2w.log"); Is(!Log.Open(d + "/w2w.log") && Log.Open(d + "/other.log") && Log.Open(d + "/w2w.log"), "log: it is known when the file can't be opened, and another one is taken"); Log.Close(); }
            var f = Path.Combine("build", "log-check.log"); File.Delete(f); Log.Close(); /* the menu's check may have it open */ Log.Open(f); Log.Say("line 7 to 10.0.0.9 stands"); for (int i = 0; i < 50; i++) Log.Few("many times"); Log.Close(); var t = File.ReadAllText(f);
            Is(t.Contains("line 7 to <address> stands") && t.Split('\n').Count(l => l.Contains("many times")) == 4 && t.Contains("(10 times by now)"), "log: written to its file, and what comes often is counted");
        }
        public static int Main(string[] only)
        {
            Directory.CreateDirectory("build"); var all = new Action[] { Joining, Lines, Garbage, Race, Files, Menu, Silence, Flicker, Clocks, Home, Knock, Echo, Outside, Mods, Installed, Seats, Blocked, Busy, Logs, Ditch, Held, Forged, Takeover, Touched, Believed, Removed, Browser }.Where(t => only.Length == 0 || only.Contains(t.Method.Name)).Select(t => new Thread(() => { try { t(); } catch (Exception e) { Is(false, t.Method.Name + ": " + e); } })).ToList(); all.ForEach(t => t.Start()); all.ForEach(t => t.Join()); Console.WriteLine(_bad == 0 ? "All fine." : _bad + " failed."); return _bad;
        }
    }
}
