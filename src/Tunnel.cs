// Races over the internet without opening a port. The race itself knows nothing of it: Net.cs still talks UDP, only to a socket on its own PC,
// and what comes in there goes through the routers to the other PC (libjuice: ICE, with a relay when there is no direct way).
// A small service (tunnel/worker) introduces the PCs to each other by the race's code. No race traffic goes through it.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace W2W
{
    /// <summary>The little of libjuice 1.7 that is needed. Strings are UTF-8 there, but all of these are plain ASCII.</summary>
    static class Juice
    {
        const string Dll = "juice"; const CallingConvention C = CallingConvention.Cdecl;
        [UnmanagedFunctionPointer(C)] public delegate void OnState(IntPtr agent, int state, IntPtr user);
        [UnmanagedFunctionPointer(C)] public delegate void OnText(IntPtr agent, IntPtr sdp, IntPtr user);
        [UnmanagedFunctionPointer(C)] public delegate void OnDone(IntPtr agent, IntPtr user);
        [UnmanagedFunctionPointer(C)] public delegate void OnData(IntPtr agent, IntPtr data, UIntPtr size, IntPtr user);
        [StructLayout(LayoutKind.Sequential)] public struct Turn { public IntPtr Host, User, Pass; public ushort Port; }
        [StructLayout(LayoutKind.Sequential)] public struct Config
        {
            public int Mode; public IntPtr StunHost; public ushort StunPort; public IntPtr Turns; public int TurnCount; public IntPtr Bind; public ushort From, To;
            public IntPtr State, Candidate, Done, Data, User;
        }
        [DllImport(Dll, CallingConvention = C)] public static extern IntPtr juice_create(ref Config c);
        [DllImport(Dll, CallingConvention = C)] public static extern void juice_destroy(IntPtr a);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_gather_candidates(IntPtr a);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_get_local_description(IntPtr a, byte[] b, UIntPtr n);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_set_remote_description(IntPtr a, byte[] sdp);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_add_remote_candidate(IntPtr a, byte[] sdp);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_set_remote_gathering_done(IntPtr a);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_send(IntPtr a, byte[] b, UIntPtr n);
        [DllImport(Dll, CallingConvention = C)] public static extern int juice_get_selected_candidates(IntPtr a, byte[] l, UIntPtr ln, byte[] r, UIntPtr rn);
        [DllImport(Dll, CallingConvention = C)] public static extern void juice_set_log_level(int level);
        [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr LoadLibraryW(string path);
        /// <summary>Takes juice.dll from our own folder and from nowhere else. "" when all is well.</summary>
        public static string Load(string dir)
        {
            try { if (Environment.OSVersion.Platform == PlatformID.Win32NT) { var f = Path.GetFullPath(Path.Combine(dir, "juice.dll")); if (!File.Exists(f)) return "juice.dll is missing"; if (LoadLibraryW(f) == IntPtr.Zero) return "juice.dll can't be loaded: " + Marshal.GetLastWin32Error(); } int log; if (!int.TryParse(Environment.GetEnvironmentVariable("W2W_JUICE_LOG"), out log)) log = 6; juice_set_log_level(log); return ""; }
            catch (Exception e) { return e.GetType().Name + ": " + e.Message; }
        }
        public static byte[] Z(string s) { return Encoding.ASCII.GetBytes(s + "\0"); }
        public static string S(byte[] b) { int n = Array.IndexOf(b, (byte)0); return Encoding.ASCII.GetString(b, 0, n < 0 ? b.Length : n); }
    }

    /// <summary>One line to one other PC. Its other end is a UDP socket on this PC.</summary>
    class Link : IDisposable
    {
        // libjuice calls back on a thread of its own, perhaps after we are done with a line: so it only gets a number, never an object
        static readonly ConcurrentDictionary<int, Link> All = new ConcurrentDictionary<int, Link>(); static int _last;
        static readonly Juice.OnState DState = (a, s, u) => Safely(u, l => l.State(s)); static readonly Juice.OnText DCandidate = (a, s, u) => Safely(u, l => l.Say("cand", Marshal.PtrToStringAnsi(s)));
        static readonly Juice.OnDone DDone = (a, u) => Safely(u, l => l.Say("done", "")); static readonly Juice.OnData DData = (a, d, n, u) => Safely(u, l => l.In(d, (int)n));
        static void Safely(IntPtr u, Action<Link> f) { try { Link l; if (All.TryGetValue(u.ToInt32(), out l)) f(l); } catch (Exception e) { Log.Few("line: " + e.GetType().Name, ": " + e.Message); } } // an exception must never go back into native code

        readonly int _me = Interlocked.Increment(ref _last); IntPtr _a; readonly object _use = new object(); readonly Action<string, string> _say; readonly Socket _s; volatile EndPoint _game; readonly bool _fixed; readonly Thread _t; volatile bool _stop;
        public volatile bool Up, Dead; public bool Told; /* its owner has written into the log that it stands */ public int Me { get { return _me; } } public readonly double Born = Clock.Ms; public double UpAt = -1; public double Last; /* when something last came in */ public readonly int Port;
        /// <summary>game: where the race's server listens; null for a guest, whose client speaks first. say: what must get to the other PC, through the service.</summary>
        public Link(string servers, IPEndPoint game, Action<string, string> say, int port = 0)
        {
            _say = say; _game = game; _fixed = game != null; var mem = new List<IntPtr>(); Func<string, IntPtr> keep = x => { var p = Marshal.StringToHGlobalAnsi(x); mem.Add(p); return p; };
            _s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
            try
            {
                Wire.Quiet(_s); _s.Bind(new IPEndPoint(IPAddress.Loopback, port)); Port = ((IPEndPoint)_s.LocalEndPoint).Port;
                var c = new Juice.Config { Mode = 0, User = new IntPtr(_me), State = Marshal.GetFunctionPointerForDelegate(DState), Candidate = Marshal.GetFunctionPointerForDelegate(DCandidate), Done = Marshal.GetFunctionPointerForDelegate(DDone), Data = Marshal.GetFunctionPointerForDelegate(DData) };
                var turns = new List<Juice.Turn>();
                foreach (var l in servers.Split('\n')) { var f = l.Trim().Split('|'); ushort n; if (f[0] != "ice" || f.Length < 3 || !ushort.TryParse(f[2], out n)) continue; if (f.Length >= 5) { if (turns.Count < 2) turns.Add(new Juice.Turn { Host = keep(f[1]), Port = n, User = keep(Uri.UnescapeDataString(f[3])), Pass = keep(Uri.UnescapeDataString(f[4])) }); } else if (c.StunHost == IntPtr.Zero) { c.StunHost = keep(f[1]); c.StunPort = n; } }
                if (turns.Count > 0) { int z = Marshal.SizeOf(typeof(Juice.Turn)); c.Turns = Marshal.AllocHGlobal(z * turns.Count); mem.Add(c.Turns); for (int i = 0; i < turns.Count; i++) Marshal.StructureToPtr(turns[i], new IntPtr(c.Turns.ToInt64() + i * z), false); c.TurnCount = turns.Count; }
                All[_me] = this; _a = Juice.juice_create(ref c); if (_a == IntPtr.Zero) throw new IOException("no line could be made"); // libjuice copies all it was given
            }
            catch { Link x; All.TryRemove(_me, out x); _s.Close(); throw; }
            finally { foreach (var p in mem) Marshal.FreeHGlobal(p); }
            _t = Safe.Thread(Run);
        }
        /// <summary>The guest begins: its description goes out, then every way to reach it as it is found.</summary>
        public void Begin() { lock (_use) { if (_a == IntPtr.Zero) return; var b = new byte[4096]; if (Juice.juice_get_local_description(_a, b, new UIntPtr((uint)b.Length)) < 0) { Log.Say("line " + _me + ": it can't describe itself"); Dead = true; return; } _say("desc", Juice.S(b)); if (Juice.juice_gather_candidates(_a) < 0) Log.Say("line " + _me + ": it can't look for ways"); } }
        public void Heard(string type, string data)
        {
            lock (_use)
            {
                if (_a == IntPtr.Zero) return;
                if (type == "desc") { if (Juice.juice_set_remote_description(_a, Juice.Z(data)) < 0) { Log.Say("line " + _me + ": what the other PC said of itself can't be used"); Dead = true; } else if (_fixed) Begin(); }
                else if (type == "cand" && RelayOnly && !data.Contains("typ relay")) return; else if (type == "cand") { if (Juice.juice_add_remote_candidate(_a, Juice.Z(data)) < 0) Log.Few("line " + _me + ": a way the other PC offered can't be used"); } else if (type == "done") Juice.juice_set_remote_gathering_done(_a);
            }
        }
        /// <summary>For tests: only the way through the relay is offered or taken. Set W2W_RELAY_ONLY=1 on both PCs.</summary>
        static readonly bool RelayOnly = Environment.GetEnvironmentVariable("W2W_RELAY_ONLY") == "1";
        void Say(string type, string data) { if (RelayOnly && type == "cand" && !data.Contains("typ relay")) return; _say(type, data); }
        static readonly string[] States = { "nothing yet", "looking for ways", "trying them", "it stands", "it stands, all ways tried", "no way through" };
        void State(int s) { Log.Say("line " + _me + ": " + (s >= 0 && s < States.Length ? States[s] : "state " + s) + ", " + (int)(Clock.Ms - Born) + " ms old"); if (s == 3 || s == 4) { if (UpAt < 0) UpAt = Clock.Ms; Up = true; } else if (s == 5) { Up = false; Dead = true; } }
        [ThreadStatic] static byte[] _buf;
        void In(IntPtr d, int n) { var to = _game; if (to == null || n <= 0 || n > 1400 || _stop) return; var b = _buf ?? (_buf = new byte[2048]); Marshal.Copy(d, b, 0, n); Last = Clock.Ms; _s.SendTo(b, n, SocketFlags.None, to); }
        void Run()
        {
            var b = new byte[2048];
            while (!_stop) try
                {
                    EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = Wire.Next(_s, b, ref from, 50); if (n <= 0 || n > 1400) continue; if (_fixed) { if (!from.Equals(_game)) continue; } else _game = from;
                    lock (_use) if (_a != IntPtr.Zero && Up && Juice.juice_send(_a, b, new UIntPtr((uint)n)) < 0) Log.Few("line " + _me + ": a packet could not be sent");
                }
                catch (Exception e) { if (_stop) return; Log.Few("line " + _me + ": " + e.GetType().Name, ": " + e.Message); Thread.Sleep(1); }
        }
        /// <summary>"direct", "relay", or "" while there is none.</summary>
        public string Way() { if (!Up) return ""; lock (_use) { if (_a == IntPtr.Zero) return ""; byte[] l = new byte[256], r = new byte[256]; if (Juice.juice_get_selected_candidates(_a, l, new UIntPtr(256), r, new UIntPtr(256)) < 0) return ""; return (Juice.S(l) + Juice.S(r)).Contains("typ relay") ? "relay" : "direct"; } }
        public void Dispose()
        {
            _stop = true; Link x; All.TryRemove(_me, out x); IntPtr a; lock (_use) { a = _a; _a = IntPtr.Zero; } if (a != IntPtr.Zero) Juice.juice_destroy(a); // outside the lock: it waits for a callback that is still running
            _s.Close(); if (Thread.CurrentThread != _t) _t.Join(500);
        }
    }

    /// <summary>The service that introduces the players.</summary>
    class Signal
    {
        public class Gone : Exception { public readonly int Status; /* what the service answered: 403 not allowed, 404 no such race, 409, 429, 503 */ public Gone(string s, int status = 0) : base(s) { Status = status; } } public class Busy : Exception { public Busy(string s) : base(s) { } }
        /// <summary>Who plays here, for the service alone: with it the service's admin can keep somebody out. Pc is made from the number of this PC and isn't that number, Steam is the number of the Steam account, or "". They go along when a race is opened, joined or taken over, and with nothing else.</summary>
        public static volatile string Pc = "", Steam = "";
        readonly string _url; public string Code = "", Key = "", Heir = ""; /* the word for whoever carries the race on, see Keep. "" from a service that doesn't know of it */ HttpWebRequest _now; volatile bool _stop; int _after;
        static Signal() { try { ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; } catch (Exception) { } } // TLS 1.2: .NET 4 has it, but may not use it by itself
        public Signal(string url) { _url = url.TrimEnd('/'); }
        string Post(string path, string body, int ms, bool poll = false)
        {
            var q = (HttpWebRequest)WebRequest.Create(_url + path); q.Method = "POST"; q.Timeout = q.ReadWriteTimeout = ms; q.UserAgent = "acr-w2w"; q.Accept = "text/plain"; q.AllowAutoRedirect = false; q.ContentType = "text/plain"; q.ServicePoint.ConnectionLimit = 16; q.ServicePoint.Expect100Continue = false; if (Key != "") q.Headers["Key"] = Key;
            if (path == "/v1/rooms" || path.EndsWith("/join") || path.EndsWith("/take")) { if (Pc != "") q.Headers["Pc"] = Pc; if (Steam != "") q.Headers["Steam"] = Steam; }
            if (poll) { _now = q; if (_stop) throw new Gone(""); }
            try
            {
                var b = Encoding.UTF8.GetBytes(body); q.ContentLength = b.Length; if (b.Length > 0) using (var s = q.GetRequestStream()) s.Write(b, 0, b.Length);
                using (var r = (HttpWebResponse)q.GetResponse()) return Read(r);
            }
            catch (WebException e) { var r = e.Response as HttpWebResponse; if (r == null) throw; using (r) { int c = (int)r.StatusCode; if (!(r.ContentType ?? "").StartsWith("text/plain")) throw new IOException("something on the way answered instead of it, status " + c); /* a web page: a check for browsers, or a hotel's login. The race isn't gone */ var s = Read(r).Trim(); if (c == 403 || c == 404 || c == 409 || c == 410 && s.StartsWith("This race was closed by the admin") /* our own words, not an error of something in between */ || c == 429 && (path.EndsWith("/join") || path == "/v1/rooms") || c == 503 && path.EndsWith("/join")) throw new Gone(s, c); if (c == 429 && s.StartsWith("Too many calls")) throw new Busy(s); throw; } }
        }
        /// <summary>The public races that can be joined now, one a line: see Races.</summary>
        public static string List(string url)
        {
            var q = (HttpWebRequest)WebRequest.Create(url.TrimEnd('/') + "/v1/races"); q.Timeout = q.ReadWriteTimeout = 8000; q.UserAgent = "acr-w2w"; q.Accept = "text/plain"; q.AllowAutoRedirect = false; using (var r = (HttpWebResponse)q.GetResponse()) { if (r.StatusCode != HttpStatusCode.OK || !(r.ContentType ?? "").StartsWith("text/plain")) throw new IOException("something on the way answered instead of it"); var s = Read(r); if (s != "end\n" && !s.EndsWith("\nend\n")) throw new IOException("only a part of it came"); return s; /* an answer that isn't whole must not look like "no races" */ }
        }
        static string Read(HttpWebResponse r) { using (var s = r.GetResponseStream()) { var m = new MemoryStream(); var b = new byte[4096]; int n; while ((n = s.Read(b, 0, b.Length)) > 0) { m.Write(b, 0, n); if (m.Length > 600000) throw new IOException("too much"); } return Encoding.UTF8.GetString(m.ToArray()); } }
        static string Field(string t, string name) { var l = t.Split('\n').FirstOrDefault(x => x.StartsWith(name + "|")); return l == null ? "" : l.Substring(name.Length + 1).Trim(); }
        public void Open() { var t = Post("/v1/rooms", "", 10000); Code = Field(t, "room"); Key = Field(t, "key"); Heir = Keep.Word(Field(t, "heir")); Log.Hide(Code); if (Code.Length != 8 || Key == "") throw new IOException("a strange answer"); }
        /// <summary>Gives the servers that help to find a way.</summary>
        public string Join(string code) { Log.Hide(code); Code = code; Key = ""; var t = Post("/v1/rooms/" + code + "/join", "", 6000); Key = Field(t, "key"); _after = 0; return t; }
        public void Send(string lines) { Post("/v1/rooms/" + Code + "/send", lines, 10000); }
        public void Status(string line) { Post("/v1/rooms/" + Code + "/status", line, 10000); }
        public void Close() { Post("/v1/rooms/" + Code + "/close", "", 3000); }
        /// <summary>The host leaves, the race stays: whoever has the word may take it at once.</summary>
        public void Handover() { Post("/v1/rooms/" + Code + "/handover", "", 3000); }
        /// <summary>A guest becomes the host of a race whose host is gone. The service waits a few seconds for that host first. Gives the host's key, the next word, and whether the race is public (2) or not.</summary>
        public static string[] Take(string url, string code, string word) { var s = new Signal(url) { Code = code, Key = word }; var t = s.Post("/v1/rooms/" + code + "/take", "", 15000); var k = Field(t, "key"); if (k == "") throw new IOException("a strange answer"); return new[] { k, Keep.Word(Field(t, "heir")), Field(t, "listed") }; }
        /// <summary>Waits up to 20 s. Each: from, type, data.</summary>
        public List<string[]> Poll()
        {
            var o = new List<string[]>(); foreach (var l in Post("/v1/rooms/" + Code + "/poll?after=" + _after, "", 30000, true).Split('\n')) { var f = l.Trim().Split('|'); int n; if (f[0] != "m" || f.Length < 5 || !int.TryParse(f[1], out n) || n <= _after) continue; _after = n; o.Add(new[] { f[2], f[3], Uri.UnescapeDataString(f[4]) }); }
            return o;
        }
        public void Stop() { _stop = true; try { var q = _now; if (q != null) q.Abort(); } catch (Exception) { } }
        /// <summary>How many relays the service has given a login for. Only the number is for the log.</summary>
        public static int Relays(string servers) { return (servers ?? "").Split('\n').Count(l => l.StartsWith("ice|") && l.Split('|').Length >= 5); }
    }

    /// <summary>The server browser's list. It comes from outside: whatever isn't exactly right is left out.</summary>
    public static class Races
    {
        public class One { public string Code, Phase, Title, Host; public int Laps, Players, Most; }
        /// <summary>For the log, each time the list came: how many races, and why some aren't shown. Never a code or a name. Full and private races aren't in the list at all.</summary>
        public static string Story(string s, int shown, int others, int wire, int ms)
        {
            var all = s.Split('\n').Where(x => x.StartsWith("race|")).ToList(); int odd = all.Count - shown - others, w; var wires = all.Select(x => x.Trim().Split('|')).Where(f => f.Length > 7 && int.TryParse(f[7], out w) && w != wire).Select(f => int.Parse(f[7])).Distinct().OrderBy(x => x).Take(5);
            return "server browser: " + all.Count + " public race(s) with a free seat, " + shown + " shown" + (others > 0 ? ", " + others + " hidden: another version (wire " + string.Join(", ", wires) + ", this is " + wire + ")" : "") + (odd > 0 ? ", " + odd + " hidden: not understood" : "") + ", after " + ms + " ms";
        }
        /// <summary>others: how many more there are that need another version of the mod.</summary>
        public static List<One> Read(string s, int wire, out int others)
        {
            others = 0; var o = new List<One>(); foreach (var l in (s ?? "").Split('\n'))
            {
                var f = l.Trim().Split('|'); int laps, players, most, w; if (f.Length < 8 || f[0] != "race" || !GuestTunnel.Good(f[1]) || !new[] { "lobby", "countdown", "racing", "results" }.Contains(f[2]) || !int.TryParse(f[4], out laps) || !int.TryParse(f[5], out players) || !int.TryParse(f[6], out most) || !int.TryParse(f[7], out w)) continue;
                if (players < 1 || most > 16 || players >= most || o.Any(x => x.Code == f[1])) continue; if (w != wire) { others++; continue; } if (o.Count >= 200) break;
                string t; try { t = Uri.UnescapeDataString(f[3]); } catch (UriFormatException) { continue; } t = new string(t.Select(c => char.IsControl(c) || c == '|' ? ' ' : c).Take(60).ToArray()).Trim(); var h = ""; if (f.Length > 8 && f[8] != "") try { h = Text.Name(Uri.UnescapeDataString(f[8])); } catch (UriFormatException) { } o.Add(new One { Code = f[1], Phase = f[2], Title = t, Host = h, Laps = Math.Max(0, Math.Min(Lobby.MostLaps, laps)), Players = players, Most = most });
            }
            return o;
        }
    }

    /// <summary>What has to go to the others through the service: gathered for a moment, so that ten ways to reach a PC are one message.</summary>
    class Post : IDisposable
    {
        readonly BlockingCollection<string> _q = new BlockingCollection<string>(); readonly Signal _s; readonly Thread _t;
        public Post(Signal s) { _s = s; _t = Safe.Thread(Run); }
        public void Say(int to, string type, string data) { try { _q.Add(to + "|" + type + "|" + Uri.EscapeDataString(data)); } catch (InvalidOperationException) { } }
        void Run()
        {
            string first; while (_q.TryTake(out first, Timeout.Infinite))
            {
                Thread.Sleep(30); var b = new StringBuilder(first); string l; while (b.Length < 12000 && _q.TryTake(out l)) b.Append('\n').Append(l);
                int busy = 0; for (int i = 0; i < 3; i++) try { _s.Send(b.ToString()); break; } catch (Signal.Busy e) { /* counted over a minute: the message waits that long */ if (_q.IsAddingCompleted || ++busy > 15) break; Log.Few("the service takes no more calls this minute, a message waits", ": " + e.Message); Thread.Sleep(5000); i--; } catch (Signal.Gone e) { Log.Few("the service didn't take a message for the other PC", ": " + e.Message); break; } catch (Exception e) { if (_q.IsAddingCompleted) return; Log.Few("a message for the other PC didn't get to the service, try " + (i + 1), ": " + Log.Why(e)); Thread.Sleep(300 << i); }
            }
        }
        public void Dispose() { _q.CompleteAdding(); }
    }

    /// <summary>The host's side: a code for the others, and a line for each of them.</summary>
    public class HostTunnel : IDisposable
    {
        const double Patience = 45000; volatile Signal _s; volatile Post _post; readonly string _url; int _room; /* each code's guests are counted from 1 */ readonly Dictionary<int, Link> _links = new Dictionary<int, Link>(); IPEndPoint _game; volatile bool _stop; Thread _t; string _told = ""; double _tell;
        public string Code { get { return _s.Code; } } public volatile string Error = ""; public string Heir { get { return _s.Heir; } }
        /// <summary>The service gave this race to another player: it didn't hear this PC for too long. The others are with that player now, or will be.</summary>
        public volatile bool Taken;
        /// <summary>The admin of the service has ended this race: it is over for everybody, and nobody carries it on.</summary>
        public volatile bool Shut;
        /// <summary>The admin has banned a guest: the race lets go of whoever comes through the line with this port.</summary>
        public Action<int> Out;
        int _direct, _relay, _none; /* how the lines to guests went, for the service's numbers */
        /// <summary>Close it as a host who leaves the race to the others.</summary>
        public volatile bool Handing;
        /// <summary>For a race that was taken over from its host: the code is the same, the key is the new one.</summary>
        public HostTunnel(string url, string code, string key, string heir) { _url = url; _s = new Signal(url) { Code = code, Key = key, Heir = heir }; Log.Hide(code); _post = new Post(_s); }
        /// <summary>One line about the race for the service, "phase|stage|laps|players|most|open|wire|version", open 1: everybody may see it and join. Otherwise only the service's admin sees that there is a race. Null: nothing is said.</summary>
        public Func<string> Listed;
        /// <summary>The host's name for the public list, or "": then it isn't sent at all.</summary>
        public Func<string> Host;
        /// <summary>Asks for a code; that can take a few seconds. Then Start, with the port of the server that was made with this code.</summary>
        public HostTunnel(string url) { _url = url; var t = Clock.Ms; _s = new Signal(url); _s.Open(); _post = new Post(_s); Log.Say("the service gave a code for the internet, in " + (int)(Clock.Ms - t) + " ms"); }
        /// <summary>Another code. The old one is dead at once, the lines that stand stay. Throws, and changes nothing, when the service gives none.</summary>
        public void Renew()
        {
            var s = new Signal(_url); s.Open(); var old = _s; var post = _post; lock (_links) { _room++; _post = new Post(s); _s = s; _told = null; _tell = 0; } Error = ""; old.Stop(); post.Dispose(); Safe.Thread(() => { try { old.Close(); } catch (Exception e) { Log.Few("the old code could not be closed", ": " + Log.Why(e)); } }); Log.Say("the race has a new code");
        }
        public void Start(int port) { _game = new IPEndPoint(IPAddress.Loopback, port); _t = Safe.Thread(Run); Safe.Thread(Tell); }
        void Run()
        {
            int wait = 500; Signal s_ = null; while (!_stop) try
                {
                    var s = s_ = _s; List<string[]> l; int room; lock (_links) { s = s_ = _s; room = _room; } try { l = s.Poll(); } catch (Exception) { if (s != _s && !_stop) continue; throw; } if (s != _s) continue; if (wait > 500) Log.Say("the service answers again"); wait = 500; foreach (var m in l) try { Take(room, int.Parse(m[0]), m[1], m[2]); } catch (Exception e) { Log.Few("a message from a guest could not be used: " + e.GetType().Name, ": " + e.Message); }
                }
                catch (Signal.Gone e) { if (!_stop) Log.Say("the service no longer knows this race: " + e.Message); if (e.Status == 410 && s_ == _s) Shut = true; if (!_stop && e.Status == 403 && Heir != "") { Taken = true; Log.Say("another player may have been made the host"); } if (!_stop) Error = "The code no longer works. Those who are here stay, but nobody new can join with it"; var dead = _s; while (!_stop && dead == _s) { Tidy(); Thread.Sleep(500); } }
                catch (Exception e) { if (_stop) return; Log.Few("the service gave no answer to the host", ": " + Log.Why(e)); Thread.Sleep(wait); wait = Math.Min(3000, wait * 2); /* not longer: a host who is not heard for a quarter of a minute may lose the race to a guest */ }
                finally { Tidy(); }
        }
        void Tidy() // lines that broke, or never stood
        {
            List<Link> old; lock (_links) { old = _links.Where(x => x.Value.Dead || !x.Value.Up && Clock.Ms - x.Value.Born > Patience).Select(x => x.Value).ToList(); foreach (var k in _links.Where(x => old.Contains(x.Value)).Select(x => x.Key).ToList()) _links.Remove(k); foreach (var x in _links.Values.Where(x => x.Up && !x.Told)) { x.Told = true; if (x.Way() == "relay") _relay++; else _direct++; Log.Say("line " + x.Me + " to a guest stands: " + x.Way() + ", after " + (int)(x.UpAt - x.Born) + " ms"); } }
            foreach (var x in old) { if (x.UpAt < 0) _none++; Log.Say("line " + x.Me + " to a guest is taken down: " + (x.Dead ? x.UpAt >= 0 ? "it broke" : "no way through" : "it never stood")); x.Dispose(); }
        }
        void Take(int room, int from, string type, string data)
        {
            Link l; var post = _post; var key = room * 100000 + from; if (type == "out") { int n; if (from != 0 || !int.TryParse(data, out n)) return; /* only the service speaks as 0 */ lock (_links) if (!_links.TryGetValue(room * 100000 + n, out l)) return; Log.Say("the service's admin has banned a guest: line " + l.Me); var f = Out; if (f != null) f(l.Port); return; } if (type == "join") { l = new Link(data, _game, (t, d) => post.Say(from, t, d)); lock (_links) { if (!_stop) { _links[key] = l; Log.Say("a guest asks for a line: line " + l.Me + ", " + Signal.Relays(data) + " relay(s) offered, " + _links.Count + " line(s) now"); return; } } l.Dispose(); return; }
            lock (_links) if (!_links.TryGetValue(key, out l)) return; l.Heard(type, data);
        }
        /// <summary>Which guests of the present code are here, and how the lines went: the service can't know, because no race goes through it.</summary>
        string Here() { lock (_links) return "|" + string.Join(",", _links.Where(x => x.Value.Up && x.Key / 100000 == _room).Select(x => x.Key % 100000)) + "|" + _direct + "." + _relay + "." + _none; }
        void Tell()
        {
            while (!_stop) { var f = Listed; if (f != null) try { var x = f(); if (x != null) { x += Here(); var who = Host == null ? "" : Host(); if (who != "") x += "|" + Uri.EscapeDataString(who); } if (x == null && _told != "") x = "off"; /* taken off the list again: said at once, until it is heard */ if (x != null && (Clock.Ms >= _tell || x != _told)) { _told = x; _tell = Clock.Ms + 25000; /* the service forgets who is silent for a minute */ /* before it is tried: one that fails must not come again at once */ _s.Status(x); if (x == "off") _told = ""; } } catch (Signal.Gone e) { Log.Few("the service didn't take how the race stands", ": " + e.Message); _told = null; Thread.Sleep(15000); } catch (Exception e) { Log.Few("the service could not be told how the race stands", ": " + Log.Why(e)); } Thread.Sleep(1000); }
        }
        /// <summary>Is this the end of a line to another PC?</summary>
        public bool Has(EndPoint at) { var p = ((IPEndPoint)at).Port; lock (_links) return _links.Values.Any(x => x.Port == p); }
        public List<string> Ways() { lock (_links) return _links.Values.Select(x => x.Way()).Where(x => x != "").ToList(); }
        public void Dispose()
        {
            _stop = true; Thread.Sleep(60); /* the last word of the race is still on its way */ _s.Stop(); var hand = Handing; Safe.Thread(() => { try { if (hand) _s.Handover(); else _s.Close(); } catch (Exception) { } }); _post.Dispose(); List<Link> l; lock (_links) { l = _links.Values.ToList(); _links.Clear(); } foreach (var x in l) x.Dispose();
        }
    }

    /// <summary>A guest becomes the host, and a host a guest: for a race that goes on when its host is gone.</summary>
    public static class Heir
    {
        public class Got { public Server Server; public HostTunnel Tunnel; public int Listed; }
        /// <summary>Is it for this player to try now? The first in line after 6 s without the host, or at once when the host said goodbye; each next one 4 s later.</summary>
        public static bool Due(Client c) { var k = c.Keep; if (k == null || !c.Connected) return false; int turn = k.Turn(c.Now(), c.Id); return turn >= 0 && (c.Left ? c.Quiet + 6000 : c.Quiet) > 6000 + turn * 4000; }
        /// <summary>Asks the service for the race and, when it gives it, opens the race here as it was and sends the own client to it. 0: done. Otherwise what the service said: 409 the host is still there,
        /// 403 somebody else has it, 404 the race is gone; -1: no answer, or no port here. make: a server for this code on a free port.</summary>
        public static int Take(string url, string code, Client c, Func<Server> make, out Got got)
        {
            got = null; var k = c.Keep; if (k == null || k.Heir == "") return 403; string[] t; var t0 = Clock.Ms;
            try { t = Signal.Take(url, code, k.Heir); } catch (Signal.Gone e) { Log.Few("taking the race over: the service says no", ": " + e.Message); return e.Status == 0 ? -1 : e.Status; } catch (Exception e) { Log.Few("taking the race over: the service gave no answer", ": " + Log.Why(e)); return -1; }
            Server v = null; HostTunnel h = null;
            try
            {
                v = make(); if (v == null) throw new IOException("no free port"); v.Tunneled = true; v.Heir = t[1]; v.Resume(c.Now(), k, c.Offset, c.Id, c.Left); h = new HostTunnel(url, code, t[0], t[1]); v.Outside = h.Has; h.Start(v.Port); c.Aim(new IPEndPoint(IPAddress.Loopback, v.Port));
                int n; int.TryParse(t[2], out n); got = new Got { Server = v, Tunnel = h, Listed = n == 2 ? 1 : 0 }; Log.Say("this PC is the host of the race now, " + (int)(Clock.Ms - t0) + " ms after asking"); return 0;
            }
            catch (Exception e) // the race is ours and can't be held here: give it on to the next one
            {
                Log.Say("the race was taken over but can't be held here: " + Log.Why(e)); if (h != null) { h.Handing = true; h.Dispose(); } else try { new Signal(url) { Code = code, Key = t[0] }.Handover(); } catch (Exception) { } if (v != null) v.Cut(); return -1;
            }
        }
        /// <summary>This PC was the host and the service gave the race to another player: join that one as a guest, and send the players who are still here after it. Null: the race can't be found;
        /// then everything stays as it is. go on: false when the player has left meanwhile.</summary>
        public static GuestTunnel Follow(string url, string code, Client c, Server v, HostTunnel h, Func<bool> on)
        {
            var g = new GuestTunnel(url, code); var end = Clock.Ms + 40000; while (!g.Up && g.Error == "" && Clock.Ms < end && on()) Thread.Sleep(20);
            if (!g.Up || !on()) { Log.Say("the race's new host can't be reached" + (g.Error != "" ? ": " + g.Error : "")); g.Dispose(); return null; }
            v.Handing = true; c.Aim(g.At); v.Dispose(); h.Dispose(); Log.Say("this PC is a guest of the race now: another player is its host"); return g;
        }
    }

    /// <summary>A guest's side: a port on this PC that is the host's. When the line breaks a new one takes over the same port; the race's own client keeps knocking and gets its seat back.</summary>
    public class GuestTunnel : IDisposable
    {
        const double Patience = 30000, Quiet = 5000; readonly string _url; volatile string _code; /// <summary>The host has a new one: from the next line on.</summary>
        public string Code { get { return _code; } set { if (Good(value)) _code = value; } }
        readonly Thread _t; volatile bool _stop; volatile Link _l; volatile Signal _s; int _port;
        public volatile string Error = ""; public volatile int Lines; // how many lines there have been so far
        public IPEndPoint At { get { return new IPEndPoint(IPAddress.Loopback, _port); } }
        public bool Up { get { var l = _l; return l != null && l.Up; } } public string Way { get { var l = _l; return l == null ? "" : l.Way(); } }
        public static bool Good(string code) { return code != null && code.Length == 8 && code.ToUpperInvariant().All(c => "ABCDEFGHJKMNPQRSTUVWXYZ23456789".IndexOf(c) >= 0); }
        public GuestTunnel(string url, string code) { _url = url; _code = code.ToUpperInvariant(); _t = Safe.Thread(Run); }
        void Run()
        {
            int wait = 500; while (!_stop && Error == "")
            {
                try { if (Once()) wait = 500; } catch (Signal.Gone e) { Log.Few("joining by code: the service says no", ": " + e.Message); if (Lines == 0) Error = e.Message == "" ? "No race has this code" : e.Message; } catch (Exception e) { Log.Few("joining by code failed", ": " + Log.Why(e)); if (Lines == 0 && wait > 500) Error = "The service that introduces the players can't be reached (" + e.Message + ")"; }
                for (int i = 0; i < wait && !_stop && Error == ""; i += 50) Thread.Sleep(50); wait = Math.Min(4000, wait * 2);
            }
        }
        /// <summary>One line, from its beginning to its end. True when it ever stood.</summary>
        bool Once()
        {
            var t0 = Clock.Ms; var s = new Signal(_url); _s = s; var servers = s.Join(_code); if (_stop) return false; var why = "it was closed here"; Log.Say("joining by code: the service knows the race, in " + (int)(Clock.Ms - t0) + " ms, " + Signal.Relays(servers) + " relay(s) offered");
            using (var post = new Post(s)) using (var l = new Link(servers, null, (t, d) => post.Say(0, t, d), _port))
            {
                _port = l.Port; _l = l; var done = false; string gone = null; l.Begin();
                Safe.Thread(() => { while (!done && !_stop) try { foreach (var m in s.Poll()) if (m[0] == "0") l.Heard(m[1], m[2]); } catch (Signal.Gone e) { if (!done && !_stop && e.Message != "") gone = e.Message; return; } catch (Exception e) { if (!done) { Log.Few("the service gave no answer to the guest", ": " + Log.Why(e)); Thread.Sleep(500); } } });
                double since = -1; try
                {
                    while (!_stop && !l.Dead)
                    {
                        var now = Clock.Ms; if (l.Up && since < 0) { since = now; Lines++; Log.Say("line " + l.Me + " to the host stands: " + l.Way() + ", after " + (int)(now - l.Born) + " ms, the " + Lines + ". line of this race"); } if (since < 0 && now - l.Born > Patience) { why = "no way was found in " + (int)(Patience / 1000) + " s"; break; } if (since < 0 && gone != null) { why = "the service says the race is gone: " + gone; break; } // the host closed it while the way was looked for: not half a minute of waiting, and not the word about UDP
                        if (since >= 0 && !done && now - since > 5000) { done = true; s.Stop(); } // everything there was to say is said
                        if (l.Last > 0 && now - l.Last > Quiet) { why = "nothing came from the host for " + (int)(Quiet / 1000) + " s"; break; } /* the host says something at least twice a second */ Thread.Sleep(20);
                    }
                    if (l.Dead) why = since < 0 ? "no way through" : "it broke";
                }
                finally { done = true; s.Stop(); _l = null; Log.Say("line " + l.Me + " to the host is over: " + why + (since < 0 ? "" : ", it stood for " + (int)((Clock.Ms - since) / 1000) + " s")); }
                if (since < 0 && Lines == 0 && !_stop) Error = gone ?? "There is no way through to the host. A network that blocks UDP can do that"; return since >= 0;
            }
        }
        public void Dispose() { Thread.Sleep(60); /* the client's goodbye is still on its way */ _stop = true; var s = _s; if (s != null) s.Stop(); _t.Join(2000); }
    }
}
