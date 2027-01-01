// The multiplayer runs inside the game: the menu there writes orders to cmd.txt, this does them and writes to ui.txt how things stand.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Threading;

[assembly: System.Reflection.AssemblyTitle("ACR W2W")]
[assembly: System.Reflection.AssemblyVersion("0.10.0.10")]

namespace W2W
{
    /// <summary>One session: the connection, the host's part if this is the host, and the thread between them and the game.</summary>
    public class Session : IDisposable
    {
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
        public volatile Server Server; /* null: a guest. It changes when this PC takes a race over from its host, or loses one to another player */ public readonly Client Client; public readonly List<Bot> Bots = new List<Bot>(); readonly Bridge _b; readonly Thread _t; volatile bool _stop; volatile FromGame _g; string _kind = ""; double _on = -1e9; uint _key; bool _first = true;
        public FromGame Game { get { return _b.GameThere ? _g : null; } }
        public Session(Bridge b, Server server, Client client) { _b = b; Server = server; Client = client; _t = Safe.Thread(Run); }
        /// <summary>kind: "" drives by itself, "bad" over a bad line, "echo" repeats the host's own drive, "echobad" both.</summary>
        public void SetBots(int n, string kind)
        {
            if (kind != _kind) { foreach (var x in Bots) x.Dispose(); Bots.Clear(); _kind = kind; } var line = kind.EndsWith("bad") ? new Line { Delay = 55, Jitter = 25, Loss = 0.03 } : new Line { Delay = 12, Jitter = 5, Loss = 0.002 };
            while (Bots.Count > n) { Bots[Bots.Count - 1].Dispose(); Bots.RemoveAt(Bots.Count - 1); } while (Bots.Count < n) Bots.Add(new Bot(new IPEndPoint(IPAddress.Loopback, Server.Port), Server.Code, Bots.Count, line, () => Game, _b.Road, kind.StartsWith("echo")));
        }
        public string Note()
        {
            if (Client.Error != "") return Client.Error; if (Client.Lost) return "The connection is gone. Trying again"; var l = Client.Now(); if (l.Phase != Phase.Lobby) return ""; if (Server == null) return "Waiting for the host to start"; var w = Server.Waiting(); if (w != "") return w; if (l.Players.Count < 2) return "Waiting for other players"; var no = Server.Without(); return no != "" ? "F9 starts the race without " + no + ": the stage isn't in their game, or not all of it" : "Everybody is here. F9 starts the race";
        }
        void Run()
        {
            timeBeginPeriod(1); double next = 0, note = 0; var says = "";
            while (!_stop)
            {
                try
                {
                    var g = _b.Read(); var l = Client.Now();
                    if (g != null) {
                        _g = g; if (g.OnStage) _on = Clock.Ms; if (g.OnStage || Clock.Ms - _on > 1000) Client.Tell(g.Car, g.Stage, g.OnStage, g.Race, g.Finish, g.Splits, g.Damage, g.Home); // off the stage for a few pictures only: the others must not see the car go and come
                        if (g.OnStage && g.Sure) Client.Move(g.S); if (_first) { _first = false; _key = g.BeginKey; } else if (g.BeginKey != _key) { _key = g.BeginKey; if (Server != null) Client.Begin(); }
                    }
                    else if (!_b.GameThere) Client.Tell("", "", false, l.Race, -1);
                    if (Clock.Ms > note) { note = Clock.Ms + 250; says = Note(); } if (Clock.Ms > next) { next = Clock.Ms + 7; _b.Write(Client, Server != null, says); }
                }
                catch (IOException) { } catch (Exception e) { System.Diagnostics.Trace.WriteLine("ACR W2W: " + e); Log.Few("session: " + e.GetType().Name, ": " + e); } // whatever it was: this thread is what makes the car seen
                Thread.Sleep(2);
            }
            timeEndPeriod(1);
        }
        public void Dispose() { _stop = true; _t.Join(500); foreach (var x in Bots) x.Dispose(); Client.Dispose(); var v = Server; if (v != null) v.Dispose(); _b.Clear(); }
    }

    /// <summary>What the host sends to the others, in one line: the code, the port and every address this PC has.</summary>
    public static class Invitation
    {
        public static string Make(string code, int port, IEnumerable<string> addresses) { return "ACR W2W " + code + " " + string.Join(",", addresses.Take(6)) + ":" + port; }
        /// <summary>Also takes a hand-written "192.168.1.20 K3F7P". False when it isn't one.</summary>
        public static bool Read(string s, out string code, out List<string> hosts, out int port)
        {
            code = null; hosts = new List<string>(); port = Wire.Port; if (s == null || s.Length > 500) return false;
            foreach (var w in s.Split(new[] { ' ', ',', ';', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            {
                if (w.Contains(".")) { var p = w.Split(':'); int n; if (p.Length > 2 || p[0].Any(c => c > 127 || !(char.IsLetterOrDigit(c) || c == '.' || c == '-'))) return false; if (p.Length == 2) { if (!int.TryParse(p[1], out n) || n < 1 || n > 65535) return false; port = n; } if (hosts.Count < 8) hosts.Add(p[0]); }
                else if (w.Length == 5 && w.All(c => c < 128 && char.IsLetterOrDigit(c)) || GuestTunnel.Good(w)) code = w.ToUpperInvariant();
            }
            return code != null && (hosts.Count > 0 || code.Length == 8); // the long code is enough by itself
        }
        /// <summary>A code by itself, exactly as the host's page writes it: in capitals, and none of the letters that are never in one. It only fills the field; nothing is asked or sent until Join is pressed.</summary>
        public static bool Bare(string s) { s = (s ?? "").Trim(); return s.Length == 8 && s.All(c => "ABCDEFGHJKMNPQRSTUVWXYZ23456789".IndexOf(c) >= 0); }
        /// <summary>A network that only exists inside this PC, for virtual machines or WSL: nobody else can reach it. One with a way out is a real one, even through a virtual switch.</summary>
        public static bool Inside(string what, bool wayOut) { return !wayOut && new[] { "Hyper-V", "VirtualBox", "VMware" }.Any(x => (what ?? "").IndexOf(x, StringComparison.OrdinalIgnoreCase) >= 0); }
        /// <summary>This PC's addresses. A virtual network such as Tailscale is among them. The ones with a way out come first.</summary>
        public static List<string> Addresses()
        {
            return NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback && !Inside(n.Description, n.GetIPProperties().GatewayAddresses.Count > 0)).OrderByDescending(n => n.GetIPProperties().GatewayAddresses.Count > 0)
                .SelectMany(n => n.GetIPProperties().UnicastAddresses).Select(a => a.Address).Where(a => a.AddressFamily == AddressFamily.InterNetwork && !a.ToString().StartsWith("169.254")).Select(a => a.ToString()).Distinct().ToList();
        }
    }

    /// <summary>Is there a newer version? One small file in the mod's own repository says so. Nothing about the player or the PC is sent, nothing is downloaded or installed; without an answer nobody hears of it.
    /// Its first line is the newest version, 0.10.0-rc.4 or 0.10.0; the release's tag is the same with a v in front. Its second line is "wire 10", which versions can race together (Wire.Version).</summary>
    public static class Update
    {
        /// <summary>This version. version.txt says the same, and the two change together.</summary>
        public const string Mine = "0.10.0-rc.10", Repo = "TechnoJaguar/acr-w2w-mod";
        /// <summary>Where a version is downloaded. Made here, from a version that was read as numbers: nothing in the file can lead anywhere else.</summary>
        public static string Page(string version) { return "https://github.com/" + Repo + "/releases/tag/v" + version; }
        /// <summary>Shows a page in the player's own browser.</summary>
        public static Func<string, bool> Open = url => { try { using (System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(url) { UseShellExecute = true })) return true; } catch (Exception e) { Log.Say("the browser didn't open: " + Log.Why(e)); return false; } };
        public static string Ask(string url)
        {
            try
            {
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; /* TLS 1.2 */ var q = (HttpWebRequest)WebRequest.Create(url); q.Timeout = q.ReadWriteTimeout = 6000; q.AllowAutoRedirect = false; q.UserAgent = "version-check"; q.KeepAlive = false;
                using (var r = (HttpWebResponse)q.GetResponse()) { if (r.StatusCode != HttpStatusCode.OK) return ""; using (var s = r.GetResponseStream()) { var b = new byte[64]; int n = 0, k; while (n < b.Length && (k = s.Read(b, n, b.Length - n)) > 0) n += k; if (n == b.Length) q.Abort(); return n == b.Length ? "" : Encoding.ASCII.GetString(b, 0, n); } }
            }
            catch (Exception) { return ""; } // offline, no such file, anything
        }
        static string Line(string s, int i) { var l = (s ?? "").Split('\n'); return i < l.Length ? l[i].Trim() : ""; }
        /// <summary>1.2.3 or 1.2.3-rc.4 as four numbers, or null for anything else. The version itself is newer than all its RCs.</summary>
        static int[] Read(string s) { var m = System.Text.RegularExpressions.Regex.Match(s, @"\A([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})(?:-rc\.([0-9]{1,3}))?\z"); if (!m.Success) return null; return new[] { 1, 2, 3, 4 }.Select(i => m.Groups[i].Success ? int.Parse(m.Groups[i].Value) : 1000).ToArray(); }
        /// <summary>Can this version race with the newest one? Null: the file doesn't say.</summary>
        public static bool? Together(string said) { var m = System.Text.RegularExpressions.Regex.Match(Line(said, 1), @"\Awire ([0-9]{1,3})\z"); return m.Success ? int.Parse(m.Groups[1].Value) == Wire.Version : (bool?)null; }
        /// <summary>The newest version if it is newer than this one, otherwise "".</summary>
        public static string Newer(string said, string mine = null)
        {
            said = Line(said, 0); var a = Read(said); var b = Read(mine ?? Mine); if (a == null || b == null) return ""; for (int i = 0; i < 4; i++) if (a[i] != b[i]) return a[i] > b[i] ? said : ""; return "";
        }
    }

    /// <summary>Is a level from a mod installed? A mod can add a stage to the game's lists without having the stage itself. The name of the level's file stands in plain text in the list of files inside a mod's .utoc or .pak.
    /// The files are only read, on a thread of its own, one level after the other. The level's name is only compared, it never becomes a path.</summary>
    public static class Levels
    {
        public const int No = 0, Yes = 1, Unsure = 2; public static string Paks = ""; public static long MostAll = 1L << 30, MostPak = 32 << 20; static readonly Dictionary<string, int> _known = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase); static readonly Dictionary<string, double> _when = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase); static readonly object _lock = new object(), _one = new object();
        public static void Ask(string level)
        {
            if (string.IsNullOrEmpty(level) || level.Length > 80 || !level.All(c => c < 128 && (char.IsLetterOrDigit(c) || c == '_' || c == '-'))) return;
            lock (_lock) { int k; double at; if (_known.TryGetValue(level, out k) ? k != No || _when.TryGetValue(level, out at) && Clock.Ms - at < 20000 : _known.Count >= 40) return; if (k != No || !_known.ContainsKey(level)) _known[level] = -1; _when[level] = Clock.Ms; /* what isn't there may be installed meanwhile */ } Safe.Thread(() => { int r; var t = Clock.Ms; lock (_one) r = Search(Paks, level); lock (_lock) _known[level] = r; Log.Say("level " + level + ": " + (r == Yes ? "installed" : r == No ? "not installed" : "can't tell") + ", looked for " + (int)(Clock.Ms - t) + " ms"); }, ThreadPriority.BelowNormal); // up to a gigabyte is read: never ahead of the game
        }
        public static List<KeyValuePair<string, int>> Known() { lock (_lock) return _known.Where(x => x.Value >= 0).ToList(); }
        public static int Search(string dir, string level)
        {
            try
            {
                if (!Directory.Exists(dir)) return Unsure; dir = Path.GetFullPath(dir).TrimEnd('\\'); var want = Encoding.ASCII.GetBytes((level + ".umap").ToLowerInvariant()); long left = MostAll; bool whole = true;
                var files = Directory.GetFiles(dir, "*", SearchOption.AllDirectories).Where(f => { var n = Path.GetFileName(f).ToLowerInvariant(); return (n.EndsWith(".utoc") || n.EndsWith(".pak")) && !(string.Equals(Path.GetDirectoryName(f), dir, StringComparison.OrdinalIgnoreCase) && (n.StartsWith("pakchunk") || n.StartsWith("global"))); }).OrderBy(f => f.EndsWith(".pak", StringComparison.OrdinalIgnoreCase)); // the game's own are left out
                foreach (var f in files) try
                    {
                        using (var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1))
                        {
                            if (f.EndsWith(".pak", StringComparison.OrdinalIgnoreCase) && s.Length > MostPak) s.Position = s.Length - MostPak; /* the list stands at the end */ if (s.Length - s.Position > left) { whole = false; continue; } left -= s.Length - s.Position; if (Holds(s, want)) return Yes;
                        }
                    }
                    catch (IOException) { whole = false; } catch (UnauthorizedAccessException) { whole = false; }
                return whole ? No : Unsure;
            }
            catch (Exception) { return Unsure; }
        }
        static bool Name(byte c) { return c >= '0' && c <= '9' || c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '_' || c == '-'; }
        static bool Holds(Stream s, byte[] want) // want: in small letters. What stands before it must not belong to the name
        {
            var b = new byte[1 << 20]; bool first = true; int have = 0, k; while ((k = s.Read(b, have, b.Length - have)) > 0)
            {
                have += k; int dot = want.Length - 5; for (int i = Array.IndexOf(b, (byte)'.', 0, have); i >= 0; i = i + 1 < have ? Array.IndexOf(b, (byte)'.', i + 1, have - i - 1) : -1)
                {
                    int at = i - dot; if (at < 0 || at + want.Length > have) continue; int j = 0; while (j < want.Length && (b[at + j] >= 'A' && b[at + j] <= 'Z' ? b[at + j] + 32 : b[at + j]) == want[j]) j++; if (j == want.Length && (at == 0 ? first : !Name(b[at - 1]))) return true; // at 0 later on: it was looked at in the piece before
                }
                int keep = Math.Min(have, want.Length + 1); Array.Copy(b, have - keep, b, 0, keep); if (keep < have) first = false; have = keep;
            }
            return false;
        }
    }

    /// <summary>What is pressed on a controller, for our page in the menu. The game's own menu takes these buttons for itself, so they are read here, past it. One byte in pad.bin: 1 up, 2 down, 4 left, 8 right (the cross or the left stick), 16 A, 32 B.
    /// Only while the menu asks for it and the game is the window in front.</summary>
    public class Pad
    {
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)] struct State_ { public uint Packet; public ushort Buttons; public byte Lt, Rt; public short Lx, Ly, Rx, Ry; }
        [System.Runtime.InteropServices.DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint i, out State_ s);
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        static readonly string[] Names = { "up", "down", "left", "right", "A", "B" }; volatile bool _stop; double _until; readonly double[] _next = new double[4]; readonly bool[] _there = new bool[4]; bool _none; int _test; double _testEnd; Thread _t; readonly object _lock = new object();
        public void Want() { lock (_lock) _until = Clock.Ms + 20000; }
        public void Press(string name, int ms) { var i = Array.IndexOf(Names, name); if (i >= 0) lock (_lock) { _test = 1 << i; _testEnd = Clock.Ms + Math.Max(20, Math.Min(5000, ms)); } }
        public static int Bits(ushort b, short x, short y) { return ((b & 1) != 0 || y > 18000 ? 1 : 0) | ((b & 2) != 0 || y < -18000 ? 2 : 0) | ((b & 4) != 0 || x < -18000 ? 4 : 0) | ((b & 8) != 0 || x > 18000 ? 8 : 0) | ((b & 0x1000) != 0 ? 16 : 0) | ((b & 0x2000) != 0 ? 32 : 0); }
        int Real()
        {
            if (_none) return 0; uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); if (pid != (uint)System.Diagnostics.Process.GetCurrentProcess().Id) return 0; int r = 0;
            for (uint i = 0; i < 4; i++) { if (!_there[i] && Clock.Ms < _next[i]) continue; State_ s; _there[i] = XInputGetState(i, out s) == 0; if (_there[i]) r |= Bits(s.Buttons, s.Lx, s.Ly); else _next[i] = Clock.Ms + 3000 + i * 200; } // asking for one that isn't there takes long
            return r;
        }
        public void Start(string dir)
        {
            _stop = false; _t = Safe.Thread(() =>
            {
                using (var f = new FileStream(Path.Combine(dir, "pad.bin"), FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete, 1))
                {
                    int was = -1; while (!_stop)
                    {
                        bool on; int now = 0; lock (_lock) { on = Clock.Ms < _until; if (Clock.Ms < _testEnd) { now = _test; on = true; } } if (on) try { now |= Real(); } catch (Exception) { _none = true; } // no XInput on this PC
                        if (now != was) { was = now; f.Position = 0; f.WriteByte((byte)now); f.Flush(); } Thread.Sleep(on ? 8 : 100);
                    }
                }
            });
        }
        public void Stop() { _stop = true; if (_t != null) _t.Join(500); }
    }

    public static class InGame
    {
        public static string Service = "https://acrw2w.simmsp.com"; /* introduces the players to each other, see Tunnel.cs. "": only by address, as before */
        static string _dir; static Bridge _b; static volatile Session _s; static HostTunnel _ht; static GuestTunnel _gt; static string _net = ""; static int _list; /* 1: public, everybody finds it in the server browser and can join. 0: only who has the code */ static bool _round; /* does the host's stage go round */ static string _races = ""; static volatile bool _finding; static int _finds; static double _found_at = -1e9; static int _looks; static List<string> _here = new List<string>(); static string _said = "", _last = "", _invite = "", _found = "", _at = ""; static int _bots; static bool _public; static bool _connecting, _started; static double _away = -1; public static double Away = 60000; /* the host is in the game, but not with us: since when, and how long the race waits */ static readonly Pad _pad = new Pad(); static bool _named; /* and with this player's name: only who chose PUBLIC here, not who took a public race over */ static volatile string _new = ""; static bool? _fits; static volatile int _news; /* 1: asking for the newest version, 2: heard */ public static string News = "https://raw.githubusercontent.com/" + Update.Repo + "/main/version.txt"; /* "": don't ask */
        public static void Start(string net)
        {
            if (_started) return; _started = true; Logs(net); try { Begin(net); } catch (Exception e) { Log.Say("the mod could not start: " + Log.Why(e)); _started = false; throw; } // a folder that can't be written, a file that is held: without this nobody ever knew why the page stayed empty
        }
        /// <summary>w2w.log in the mod's folder. Where that can't be written it goes into the link folder, and main.lua says so in the mod loader's log.</summary>
        static void Logs(string net)
        {
            if (Log.Open(Path.GetFullPath(Path.Combine(net, "..", "w2w.log")))) return; var link = Path.GetFullPath(Path.Combine(net, "..", "link"));
            try { Directory.CreateDirectory(link); } catch (Exception) { } if (Log.Open(Path.Combine(link, "w2w.log"))) Log.Say("the mod's folder can't be written, so this log is in the link folder");
        }
        static void Begin(string net)
        {
            _net = net; _dir = Path.GetFullPath(Path.Combine(net, "..", "link")); Levels.Paks = Path.GetFullPath(Path.Combine(net, "..\\..\\..\\..\\..\\..", "Content", "Paks")); /* from acr\Binaries\Win64\ue4ss\Mods\ACR W2W\net */ Directory.CreateDirectory(_dir); foreach (var f in new[] { "cmd.txt", "cmd.tmp", "ui.txt" }) File.Delete(Path.Combine(_dir, f));
            Log.Say("ACR W2W " + Update.Mine + ", Windows " + Environment.OSVersion.Version.Major + "." + Environment.OSVersion.Version.Minor + " build " + Environment.OSVersion.Version.Build + ", .NET " + Environment.Version.Major + "." + Environment.Version.Minor + ", " + Environment.ProcessorCount + " processors, the service is " + (Service == "" ? "off" : "on"));
            _b = new Bridge(_dir); _pad.Start(_dir); AppDomain.CurrentDomain.ProcessExit += (o, e) => { var s = _s; var h = _ht; if (s != null) { var sv = s.Server; if (sv != null && h != null && !h.Shut && sv.Heirs() > 0) sv.Handing = h.Handing = true; s.Client.Goodbye(); if (sv != null) sv.Goodbye(); } var g = _gt; if (g != null) g.Dispose(); if (h != null) h.Dispose(); try { File.Delete(Path.Combine(_dir, "ui.txt")); } catch (Exception) { } /* the code and this PC's addresses stand in it */ Log.Say("the game closes"); }; Safe.Thread(Run);
        }
        public static void Stop() { End(); _pad.Stop(); _b.Dispose(); _started = false; }
        static void Run()
        {
            double next = 0;
            while (_started)
            {
                try
                {
                    var f = Path.Combine(_dir, "cmd.txt"); if (File.Exists(f)) { var l = File.ReadAllLines(f, Encoding.UTF8); File.Delete(f); next = 0; foreach (var x in l) try { Do(x.Split('|')); } catch (Exception e) { Log.Few("the order " + Order(x) + " failed: " + e.GetType().Name, ": " + e.Message); } } // one order that fails must not take the others with it
                    var s = _s; if (s != null && s.Client.Error != "") { var e = s.Client.Error; End(); _said = e; } Watch(); if (s != null && _gt != null) _gt.Code = s.Client.Code; if (_away >= 0 && Clock.Ms - _away > Away) { Log.Say("the host has left Wheel to Wheel"); End(); _said = "Your race was closed because you left Wheel to Wheel"; }
                    if (Clock.Ms > next) { next = Clock.Ms + 200; Said(); Show(); } Stats();
                }
                catch (IOException) { } catch (Exception e) { Log.Few("the mod's own thread: " + e.GetType().Name, ": " + e.Message); } // a file in use, or anything else: next time
                Thread.Sleep(40);
            }
        }
        static long _read;
        /// <summary>What the game's part has written down since the last look goes into the log as well: then one file tells the whole story, in one clock.</summary>
        static void Said() { foreach (var l in Fresh(Path.Combine(_dir, "said.txt"), ref _read)) Log.Say("game: " + l); }
        /// <summary>The whole lines that have come since the last look; from the start again when the file has begun anew.</summary>
        public static List<string> Fresh(string file, ref long read)
        {
            var r = new List<string>(); var i = new FileInfo(file); if (!i.Exists) return r; if (i.Length < read) read = 0; if (i.Length == read) return r; byte[] b;
            using (var s = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) { s.Position = read; b = new byte[Math.Min(64 << 10, s.Length - read)]; int n = s.Read(b, 0, b.Length); n = n == 0 ? 0 : Array.LastIndexOf(b, (byte)10, n - 1) + 1; read += n; Array.Resize(ref b, n); }
            foreach (var l in Encoding.UTF8.GetString(b).Split('\n')) if (l.Trim() != "") r.Add(l.Trim()); return r;
        }
        /// <summary>An order's first word, and nothing else of it: what follows can be a code or an address.</summary>
        static string Order(string line) { var w = (line ?? "").Split('|')[0]; return w.Length <= 8 && w.All(c => c >= 'a' && c <= 'z') ? w : "?"; }
        static double _stats; static int _heard, _told, _pics; static string _logged = "";
        /// <summary>Twice a minute while a race is open: how the line is, and how often cars are told and heard. Whoever reads the log sees from it whether the game, this PC or the line was slow.</summary>
        static void Stats()
        {
            var s = _s; var now = Clock.Ms; if (s == null) { _stats = 0; return; } if (_stats == 0) { _stats = now; _heard = s.Client.Heard; _told = s.Client.Told; _pics = _b.Pictures; return; } if (now - _stats < 30000) return;
            double t = (now - _stats) / 1000; var c = s.Client; var l = c.Now(); int others = Math.Max(1, l.Players.Count(p => p.OnStage && p.Id != c.Id)); var g = _gt; var h = _ht;
            Log.Say("how it goes: " + (s.Server != null ? "host" : "guest") + ", " + l.Phase + ", " + l.Players.Count + " player(s), ping " + (int)c.Ping + " ms, the game spoke " + (int)((_b.Pictures - _pics) / t) + " times a second, own car told " + (int)((c.Told - _told) / t) + ", each other car heard (far ones less often) " + (int)((c.Heard - _heard) / t / others)
                + (g != null ? ", line to the host: " + (g.Way == "" ? "none" : g.Way) + ", " + g.Lines + " so far" : "") + (h != null ? ", lines to guests: " + string.Join(" ", h.Ways().DefaultIfEmpty("none")) : "") + (c.Lost ? ", the host is not heard" : "")); if (s.Server != null) { var how = s.Server.How(); if (how != "") Log.Say("the guests' news: " + how); }
            _stats = now; _heard = c.Heard; _told = c.Told; _pics = _b.Pictures;
        }
        static void End()
        {
            var s = _s; var h = _ht; if (s != null || _gt != null || h != null) Log.Say("the race is left"); var v = s == null ? null : s.Server;
            if (v != null && h != null && !h.Shut && v.Heirs() > 0) { v.Handing = h.Handing = true; Log.Say("the race is left to the other players"); } // the host goes, the race stays: one of the others carries it on. With nobody there who can, it is closed
            _s = null; _bots = 0; _public = false; if (s != null) s.Dispose(); var g = _gt; _gt = null; if (g != null) g.Dispose(); _ht = null; _list = 0; _round = false; _races = ""; _away = -1; if (h != null) h.Dispose();
        }
        static volatile bool _moving; static double _try; static int _tries; static string _kept = "";
        /// <summary>A race with a code goes on without its host. As a guest: when the host is gone and it is this player's turn, ask the service for the race and be its host. As a host whose race the service
        /// gave to another player while this PC couldn't be heard: follow as a guest, and send the others after it. Both take seconds, so they run beside the orders.</summary>
        static void Watch()
        {
            var s = _s; if (s == null || _moving || Service == "") return; var c = s.Client; var v = s.Server; var g = _gt; var h = _ht; var now = Clock.Ms;
            var t = c.Ticket; if (t != null && g != null && c.Id >= 0) { var line = c.Id + "|" + BitConverter.ToString(Wire.Proof(Encoding.UTF8.GetBytes(c.Code))) + "|" + BitConverter.ToString(t); if (line != _kept) { _kept = line; try { File.WriteAllText(Path.Combine(_dir, "seat.txt"), line); } catch (Exception) { } } } // so that a game that was started again gets its seat back, whoever is the host by then
            if (h != null && h.Shut) { Log.Say("the service's admin has closed the race"); End(); _said = "This race was closed by the admin of the online service"; return; }
            if (v == null && g != null && Heir.Due(c))
            {
                if (now < _try) return; _try = now + (c.Left && _tries < 5 ? 1000 : Math.Min(8000, 3000 + 1000 * _tries)); _tries++; /* a host who said goodbye tells the service too, a moment later */ _moving = true; var code = c.Code;
                Safe.Thread(() => { try
                {
                    Heir.Got got; int r = Heir.Take(Service, code, c, Room(code), out got); if (r == 403 || r == 404) _try = Clock.Ms + 20000; /* somebody else has it: the line finds that one by itself */ if (r != 0) return;
                    if (_s != s) { got.Server.Handing = got.Tunnel.Handing = true; got.Server.Dispose(); got.Tunnel.Dispose(); return; } // left meanwhile: on to the next one
                    got.Tunnel.Listed = Listed; got.Tunnel.Host = Named; _named = false; _list = got.Listed; got.Tunnel.Out = p => got.Server.KickFrom(p); _ht = got.Tunnel; s.Server = got.Server; _gt = null; _tries = 0; var here = new List<string>(); try { here = Invitation.Addresses(); } catch (Exception) { }
                    _at = string.Join(",", here.Take(4)) + (got.Server.Port == Wire.Port ? "" : ":" + got.Server.Port); _here = here; _invite = Invitation.Make(code, got.Server.Port, here); _said = "The host is gone. You are the host of this race now"; g.Dispose();
                } catch (Exception e) { Log.Say("taking the race over failed: " + Log.Why(e)); } finally { _moving = false; } });
            }
            else if (v == null) { if (!c.Lost) _tries = 0; }
            else if (h != null && h.Taken)
            {
                h.Taken = false; _moving = true; var code = h.Code;
                Safe.Thread(() => { try
                {
                    var g2 = Heir.Follow(Service, code, c, v, h, () => _s == s && _started); if (g2 == null) return; if (_s != s) { g2.Dispose(); return; }
                    foreach (var x in s.Bots) x.Dispose(); s.Bots.Clear(); _bots = 0; s.Server = null; _ht = null; _list = 0; _away = -1; _gt = g2; _said = "Your line was gone for too long: another player is the host of this race now";
                } catch (Exception e) { Log.Say("following the race to its new host failed: " + Log.Why(e)); } finally { _moving = false; } });
            }
        }
        /// <summary>A server for a race that is taken over: on the usual port, or on one of the next ones.</summary>
        static Func<Server> Room(string code) { return () => { for (int port = Wire.Port; port < Wire.Port + 10; port++) try { return new Server(port, code); } catch (SocketException) { } return null; }; } // the race first: its last word still has to get through
        static void Do(string[] a)
        {
            Func<int, string> at = i => a.Length > i ? a[i] : ""; int n; int.TryParse(at(1), out n); var v = _s == null ? null : _s.Server; if (a[0] != "note" && a[0] != "stage" && a[0] != "go" && a[0] != "pad" && a[0] != "thin" && a[0] != "have" && a[0] != "level" && a[0] != "away" && a[0] != "peek" && a[0] != "find" && a[0] != "found" && a[0] != "news") { _said = ""; if (a[0] != "look" && a[0] != "find") Log.Say("order: " + Order(a[0]) + (a[0] == "list" || a[0] == "kick" || a[0] == "code" || a[0] == "auto" || a[0] == "bots" || a[0] == "laps" || a[0] == "gap" || a[0] == "order" ? " " + n : "")); }
            switch (a[0])
            {
                case "host": if (_s == null) Host(at(1)); break;
                case "join": if (_s == null) Join(at(2) != "" ? at(2) : Clip(null), at(1)); break;
                case "leave": End(); break;
                case "away": _away = v == null || n != 1 ? -1 : _away >= 0 ? _away : Clock.Ms; break; // the host does something else in the menu
                case "peek": case "look": { _looks++; string code; List<string> at_; int port; var clip = Clip(null); _found = Invitation.Read(clip, out code, out at_, out port) && (at_.Count > 0 || clip.StartsWith("ACR W2W ") || Invitation.Bare(clip)) ? (at_.Count == 0 ? "" : string.Join(",", at_)) + (port == Wire.Port ? "" : ":" + port) + "|" + code : ""; } break; // an invitation in the clipboard fills in the join page
                case "code": if (v != null) try { int went = n == 1 ? v.Clear() : -1; /* code|1: nobody stays. First, so that who goes doesn't hear the new one */ if (_ht != null) { _ht.Renew(); v.Renew(_ht.Code); v.Heir = _ht.Heir; /* the new code has its own word for whoever carries the race on */ } else v.Renew(Wire.Code()); _invite = Invitation.Make(v.Code, v.Port, _here); _said = went < 0 ? "The race has a new code. The old one no longer works" : "The race has a new code and is empty. Only who gets the code from you can join"; } catch (Exception e) { Log.Say("no new code: " + Log.Why(e)); _said = "The code could not be changed, the old one still works (" + e.Message + ")"; } break;
                case "public": if (v != null) { _public = n == 1; if (_public && (v.Public == "" || v.Public == "?")) v.AskPublic(); } break;
                case "order": if (v != null) v.Order = Math.Max(0, Math.Min(2, n)); break;
                case "up": if (v != null) v.Up(n); break;
                case "place": { int to; if (v != null && int.TryParse(at(2), out to)) v.Place(n, to); } break;
                case "stage": if (v != null) { int m; int.TryParse(at(4), out m); v.Pick(at(1), at(2), at(3), m); _round = at(5) == "1"; } break;
                case "car": if (_s != null) _s.Client.Pick(at(1)); break; // the car chosen in the menu, for the others to see
                case "have": if (_s != null) _s.Client.Have(n == 5 ? Player.Lacks : n, at(2), n == 5); break; // is the host's stage in this game
                case "level": Levels.Ask(at(1)); break; // is this level installed? The answer comes in ui.txt
                case "go": if (v != null) v.Go(at(1) != "0"); break; // the host is on the way to the stage
                case "thin": if (v != null) v.Thin = n == 1; break;
                case "laps": if (v != null) v.Laps = Lobby.Lap(n); break;
                case "pad": _pad.Want(); break; // the menu can use a controller now; it asks again every few seconds
                case "press": { int ms; if (!int.TryParse(at(2), out ms)) ms = 120; _pad.Press(at(1), ms); } break; // as if a button on a controller was pressed, for trying it out without one
                case "copy": if (v != null) { _said = Clip(_public && v.Public.Contains(".") ? _invite.Replace("ACR W2W " + v.Code + " ", "ACR W2W " + v.Code + " " + v.Public + ",") : _invite) == "1" ? "The invitation is copied. Paste it into a message to the others" : "The invitation could not be copied: another program holds the clipboard. Try again"; } break;
                case "kick": if (v != null) { if (v.Kick(n)) _said = "The player was removed and can't come back to this race"; } break; // from the pause menu, the host only: see kick.lua
                case "list": _list = _ht != null && n == 1 ? 1 : 0; _named = _list == 1; break; // in the server browser, only if the host wants it
                case "find": Find(); break; // the server browser is open
                case "found": _races = ""; break; // and closed again
                case "news": Newest(); break; // the page is open
                case "get": if (_new != "") _said = Update.Open(Update.Page(_new)) ? "The download page of version " + _new + " is open in your browser" : "Your browser didn't open. The download is at " + Update.Page(_new); break;
                case "auto": if (v != null) v.Auto = n == 1; break;
                case "gap": if (v != null) v.Gap = Math.Max(0, Math.Min(120, n)); break;
                case "bots": if (v != null) { for (int i = 0; i < 100 && !_s.Client.Connected; i++) Thread.Sleep(10); /* the host has the first seat */ _bots = Math.Max(0, Math.Min(Wire.Most - 1, n)); _s.SetBots(_bots, at(2) == "bad" || at(2) == "echo" || at(2) == "echobad" ? at(2) : ""); } break;
                case "start": if (v != null) { var w = v.Waiting(); if (w != "") _said = w; else v.Start(); } break;
            }
        }
        /// <summary>How the race stands, for the service: see HostTunnel.Listed.</summary>
        static string Listed()
        {
            var s = _s; if (s == null) return null; var l = s.Client.Now(); return (l.Phase == Phase.Lobby ? "lobby" : l.Phase == Phase.Countdown ? "countdown" : l.Phase == Phase.Racing ? "racing" : "results") + "|" + Uri.EscapeDataString(l.Title != "" ? l.Title : l.Stage) + "|" + (_round ? l.Laps : 0) + "|" + l.Players.Count + "|" + Wire.Most + "|" + (_list == 1 && _away < 0 ? 1 : 0) + "|" + Wire.Version + "|" + Update.Mine;
        }
        /// <summary>The host's name for the server browser, or "": only while the race is public, and only if this player made it so.</summary>
        static string Named() { var s = _s; if (s == null || _list != 1 || !_named || _away >= 0) return ""; var p = s.Client.Now().Players.FirstOrDefault(x => x.Id == s.Client.Id); return p == null ? "" : p.Name; }
        /// <summary>Asks once whether there is a newer version. Without an answer it asks again when the page is opened the next time.</summary>
        static void Newest()
        {
            if (News == "" || _news != 0) return; _news = 1; Safe.Thread(() => { var a = ""; try { a = Update.Ask(News); _fits = Update.Together(a); _new = Update.Newer(a); if (_new != "") Log.Say("a newer version is out: " + _new); } finally { _news = a == "" ? 0 : 2; } }, ThreadPriority.BelowNormal);
        }
        /// <summary>Asks for the list of public races, on a thread of its own and at most every 3 s. Nothing asks while the server browser is closed.</summary>
        static void Find()
        {
            if (_finding || _s != null) return; if (Service == "") { _races = "finds|" + ++_finds + "|0|There is no server browser without the online service\n"; return; } _finding = true; var early = (int)Math.Max(0, 3000 - (Clock.Ms - _found_at));
            Safe.Thread(() => { try
            {
                Thread.Sleep(early); _found_at = Clock.Ms; int others; var all = Signal.List(Service); var l = Races.Read(all, Wire.Version, out others); Log.Say(Races.Story(all, l.Count, others, Wire.Version, (int)(Clock.Ms - _found_at))); var t = new StringBuilder("finds|" + ++_finds + "|" + others + "|\n"); foreach (var x in l) t.Append("race|" + x.Code + "|" + x.Phase + "|" + x.Players + "|" + x.Most + "|" + x.Laps + "|" + One(x.Host) + "|" + One(x.Title) + "\n"); _races = t.ToString();
            } catch (Exception e) { Log.Say("server browser: the list didn't come: " + Log.Why(e)); _races = "finds|" + ++_finds + "|0|The list can't be reached (" + One(e.Message) + ")\n"; } finally { _finding = false; } }, ThreadPriority.BelowNormal);
        }
        /// <summary>A code that works from everywhere, or null: then the race is still there for those who can reach this PC's address.</summary>
        static HostTunnel Reach()
        {
            if (Service == "") return null; _connecting = true; try { try { Show(); } catch (IOException) { } Ids(); var e = Juice.Load(_net); if (e == "") return new HostTunnel(Service); _said = "Without a code for the internet: " + e; } catch (Signal.Gone e) { Log.Say("no code for the internet: " + e.Message); _said = "Without a code for the internet: " + e.Message; } catch (Exception e) { Log.Say("no code for the internet: " + Log.Why(e)); _said = "Without a code for the internet: the service can't be reached (" + e.Message + ")"; } finally { _connecting = false; } return null;
        }
        static void Host(string name)
        {
            _ht = Reach(); var here = new List<string>(); try { here = Invitation.Addresses(); } catch (Exception e) { Log.Say("this PC's addresses can't be read: " + Log.Why(e)); }
            for (int port = Wire.Port; port < Wire.Port + 10; port++)
            {
                Server v; try { v = new Server(port, _ht != null ? _ht.Code : Wire.Code()); } catch (SocketException e) { Log.Say("port " + port + " can't be used: " + e.SocketErrorCode); continue; }
                try // from here on nothing is tried again on another port: a server that was left behind kept its port and its thread
                {
                    if (_ht != null) { v.Tunneled = true; v.Heir = _ht.Heir; v.Outside = _ht.Has; _ht.Listed = Listed; _ht.Host = Named; _ht.Out = p => v.KickFrom(p); _ht.Start(v.Port); } _at = string.Join(",", here.Take(4)) + (v.Port == Wire.Port ? "" : ":" + v.Port); _here = here; _invite = Invitation.Make(v.Code, v.Port, here); _s = new Session(_b, v, new Client(new IPEndPoint(IPAddress.Loopback, v.Port), v.Code, Text.Name(name))); Log.Say("hosting: " + (v.Port == Wire.Port ? "the usual port" : "port " + v.Port) + ", " + (_ht != null ? "with" : "without") + " a code for the internet, " + here.Count + " address(es) on this PC"); return;
                }
                catch (Exception e) { Log.Say("hosting failed: " + Log.Why(e)); v.Dispose(); if (_ht != null) { _ht.Dispose(); _ht = null; } _said = "The race could not be opened (" + e.Message + ")"; return; }
            }
            if (_ht != null) { _ht.Dispose(); _ht = null; } _said = "No free port for the race. Is another program hosting one?";
        }
        static void Join(string invitation, string name)
        {
            string code; List<string> hosts; int port; if (!Invitation.Read(invitation, out code, out hosts, out port)) { _said = "That isn't right yet. The IP address looks like 192.168.1.20, the code is 5 letters or digits. A code of 8 needs no address. The host sees them on this page"; return; }
            _connecting = true; try
            {
                try { Show(); } catch (IOException) { } /* the game is just reading it: joining goes on all the same */ Log.Hide(code); Log.Say("joining: a code of " + code.Length + ", " + hosts.Count + " address(es) with it"); if (code.Length == 8 && Service != "" && Through(code, name) || !_connecting) return; if (hosts.Count == 0) { if (_said == "") _said = "No answer from the host. Is their race still open?"; return; } var why = _said; _said = ""; foreach (var h in hosts)
                {
                    IPAddress ip; if (!IPAddress.TryParse(h, out ip)) try { ip = Dns.GetHostAddresses(h).FirstOrDefault(x => x.AddressFamily == AddressFamily.InterNetwork); } catch (SocketException) { } if (ip == null) continue;
                    var c = new Client(new IPEndPoint(ip, port), code, Text.Name(name), false, null, Me(code)); var end = Clock.Ms + 2500; while (Clock.Ms < end && !c.Connected && c.Error == "" && !Cancelled()) Thread.Sleep(20);
                    if (!_connecting) { c.Dispose(); return; } if (c.Connected) { _s = new Session(_b, null, c); Log.Say("joined by address"); return; } Log.Say("an address gave no answer in 2.5 s" + (c.Error != "" ? ": " + c.Error : "")); var e = c.Error; c.Dispose(); if (e != "") { _said = e; return; }
                }
                _said = why != "" ? why + ". The IP address gave no answer either" : "No answer from the host. Is their race still open? Over the internet you both need the same virtual network, or an open port";
            }
            finally { _connecting = false; }
        }
        /// <summary>While joining nobody else reads the orders. The menu may still use a controller, or give up.</summary>
        static bool Cancelled()
        {
            if (!_connecting) return true; try { var f = Path.Combine(_dir, "cmd.txt"); if (!File.Exists(f)) return false; var l = File.ReadAllLines(f, Encoding.UTF8); File.Delete(f); if (l.Contains("pad")) _pad.Want(); if (l.Contains("leave")) { _connecting = false; _said = ""; } } catch (Exception) { } return !_connecting;
        }
        /// <summary>A number of this PC, so that the host knows a player again after a crash. Drawn by lot; only the hosts one joins get it. With the PC's name in it, because folders get copied.</summary>
        static ulong Me(string code)
        {
            if (Client.Who == null) Client.Who = (n, salt) => Me("race " + salt.ToString("x16"));
            var f = Path.Combine(_dir, "me.txt"); var s = ""; try { s = File.ReadAllText(f).Trim(); } catch (Exception) { } if (s.Length != 32) { s = Guid.NewGuid().ToString("N"); try { File.WriteAllText(f, s); } catch (Exception) { } }
            using (var h = new System.Security.Cryptography.HMACSHA256(Encoding.UTF8.GetBytes(s + Environment.MachineName))) return BitConverter.ToUInt64(h.ComputeHash(Encoding.UTF8.GetBytes(code.Trim().ToUpperInvariant())), 0) | 1; // another one for every race: a host who learns it can't take our seat in somebody else's
        }
        /// <summary>The player's two IDs for the service, see Signal.Pc. Neither the PC's number nor its name can be told from the first. The second is what Steam has written into the registry for whoever is signed in on this PC; without it everything works too.</summary>
        static void Ids()
        {
            try { var a = Me("the service"); var b = Me("the service, second half"); Signal.Pc = a.ToString("x16") + b.ToString("x16"); } catch (Exception e) { Log.Say("no ID of this PC: " + e.GetType().Name); }
            try { using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Valve\Steam\ActiveProcess")) { var v = k == null ? null : k.GetValue("ActiveUser"); Signal.Steam = Steam(v is int ? (int)v : 0); } } catch (Exception e) { Log.Say("no Steam ID: " + e.GetType().Name); }
        }
        /// <summary>An account's number as Steam writes it in the registry, as the long number everybody knows. 0: nobody is signed in.</summary>
        public static string Steam(int account) { return account == 0 ? "" : (76561197960265728UL + unchecked((uint)account)).ToString(); }
        /// <summary>Joins by the code alone. False when there is no way; _said then tells why.</summary>
        static bool Through(string code, string name)
        {
            Ids(); var e = Juice.Load(_net); if (e != "") { _said = e + ". Unpack the whole zip into the game folder again"; return false; }
            var g = new GuestTunnel(Service, code); while (!g.Up && g.Error == "" && _started && !Cancelled()) Thread.Sleep(20); if (!g.Up || !_connecting) { var e2 = g.Error; g.Dispose(); if (_connecting) _said = e2; return false; }
            int claim = 255; byte[] ticket = null; try { var k = File.ReadAllText(Path.Combine(_dir, "seat.txt")).Trim().Split('|'); if (k.Length == 3 && k[1] == BitConverter.ToString(Wire.Proof(Encoding.UTF8.GetBytes(code.Trim().ToUpperInvariant())))) { claim = int.Parse(k[0]); ticket = k[2].Split('-').Select(x => Convert.ToByte(x, 16)).ToArray(); } } catch (Exception) { } // the seat in this race from before, if there was one
            var c = new Client(g.At, code, Text.Name(name), false, null, Me(code), claim, ticket); var end = Clock.Ms + 6000; while (Clock.Ms < end && !c.Connected && c.Error == "" && !Cancelled()) Thread.Sleep(20);
            if (c.Connected && _connecting) { _gt = g; _s = new Session(_b, null, c); Log.Say("joined by code, " + g.Way); return true; } Log.Say("the line stands, but the host's race gave no answer through it" + (c.Error != "" ? ": " + c.Error : "")); if (_connecting) _said = c.Error; c.Dispose(); g.Dispose(); return false;
        }
        /// <summary>The clipboard: puts s there ("1" when that worked), or with null gives what is there. It only works from a thread of its own.</summary>
        static string Clip(string s)
        {
            string r = ""; var t = new Thread(() => { try { if (s != null) { System.Windows.Forms.Clipboard.SetText(s); r = "1"; } else r = System.Windows.Forms.Clipboard.GetText(); } catch (Exception e) { Log.Few("the clipboard: " + e.GetType().Name); } }) { IsBackground = true }; t.SetApartmentState(ApartmentState.STA); t.Start(); t.Join(2000); return r;
        }
        static string One(string s) { return s.Replace("|", " ").Replace("\r", "").Replace("\n", " "); }
        static void Show()
        {
            var t = new StringBuilder(); var s = _s; t.Append("state|" + (_connecting ? "connecting" : s == null ? "off" : s.Server != null ? "host" : "guest") + "\nsaid|" + One(_said) + "\n" + (_found == "" ? "" : "found|" + _found + "\n") + "look|" + _looks + "\nmine|" + Update.Mine + "\n" + (_new == "" ? "" : "new|" + _new + "|" + (_fits == null ? "" : _fits.Value ? "1" : "0") + "\n"));
            if (s != null)
            {
                var l = s.Client.Now(); var v = s.Server; t.Append("note|" + One(l.Phase == Phase.Lobby || s.Client.Lost ? s.Note() : l.Phase == Phase.Results ? "Finished" : "A race is on") + "\n"); if (v != null) t.Append("code|" + v.Code + "\nat|" + _at + "\nauto|" + (v.Auto ? 1 : 0) + "\ngap|" + (int)v.Gap + "\norder|" + v.Order + "\npub|" + (_public ? v.Public : "") + "\nport|" + v.Port + "\nbots|" + _bots + "\n" + (_ht != null && _ht.Error == "" ? "easy|1\nlist|" + _list + "\n" : "")); var h = _ht; if (h != null && h.Error != "" && _said == "") _said = h.Error;
                foreach (var p in l.Players.OrderBy(p => p.Slot)) t.Append("p|" + One(p.Name) + "|" + (int)(Math.Round(p.Ping / 5) * 5) + "|" + (p.OnStage ? One(p.Stage) : "") + "|" + (p.Id == s.Client.Id ? 1 : 0) + "|" + p.Id + "|" + (p.Near ? 5 : p.Has) + "\n" + (p.Car != "" ? "pc|" + p.Id + "|" + One(p.Car) + "\n" : "")); if (l.Stage != "") t.Append("stage|" + l.Stage + "\ntitle|" + One(l.Title) + "\nmetres|" + l.Metres + "\n"); if (l.Weather != "") t.Append("weather|" + l.Weather + "\n"); if (l.Seq != 0) t.Append("ready|" + (l.Ready ? 1 : 0) + "\nthin|" + (l.Thin ? 1 : 0) + "\nlaps|" + l.Laps + "\n");
            }
            else t.Append(_races);
            if (_said != _logged) { _logged = _said; if (_said != "") Log.Say("the page says: " + _said); }
            foreach (var q in Levels.Known()) t.Append("level|" + q.Key + "|" + q.Value + "\n"); t.Append("end\n"); var x = t.ToString(); if (x == _last) return; File.WriteAllText(Path.Combine(_dir, "ui.txt"), x, new UTF8Encoding(false)); _last = x;
        }
    }
}
