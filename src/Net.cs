// The network part: small UDP packets. One player hosts; everybody, the host too, is a client of that host.
// Everything important is sent again and again, so a lost packet never matters.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace W2W
{
    /// <summary>Threads that can't take the game down with them: this runs in the game's own process.</summary>
    public static class Safe
    {
        public static Thread Thread(Action f, ThreadPriority p = ThreadPriority.AboveNormal) { var t = new Thread(() => { try { f(); } catch (Exception e) { Trace.WriteLine("ACR W2W: " + e); Log.Few("a thread has ended: " + e.GetType().Name, ": " + e); } }) { IsBackground = true, Priority = p }; t.Start(); return t; } // above the game's own for what carries the cars; what only reads files or asks the web says so
    }
    /// <summary>What happened, in a file next to the mod: for when something doesn't work and somebody has to find out why. Players post such a file in public,
    /// so no code of a race, no address, no key and no folder of this PC ever stands in it: nothing of the kind is handed to it, and what is handed to it is searched for them all the same.</summary>
    public static class Log
    {
        static readonly object L = new object(); static StreamWriter _w; static long _size; static bool _full; const long Most = 2 << 20, Old = 512 << 10; static readonly List<string> _hide = new List<string>(); static readonly Dictionary<string, int> _times = new Dictionary<string, int>();
        static readonly System.Text.RegularExpressions.Regex Path_ = new System.Text.RegularExpressions.Regex(@"(?:file:/+)?(?:\b[A-Za-z]:[\\/]|\\\\)(?:[^'""<>|\r\n]|'(?=\w))*"), Ice = new System.Text.RegularExpressions.Regex(@"ice\|[^\r\n]*"), Room = new System.Text.RegularExpressions.Regex(@"rooms/[A-Za-z0-9]{5,8}"), Key = new System.Text.RegularExpressions.Regex(@"\b[0-9a-fA-F]{24,}\b"),
            V4 = new System.Text.RegularExpressions.Regex(@"\b\d{1,3}(?:\.\d{1,3}){3}\b"), V6 = new System.Text.RegularExpressions.Regex(@"(?<![0-9A-Za-z])(?:(?:[0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}|(?:[0-9a-fA-F]{1,4}(?::[0-9a-fA-F]{1,4})*)?::(?:[0-9a-fA-F]{1,4}(?::[0-9a-fA-F]{1,4})*)?)"); // all eight parts, or with the gap of two colons: a time of day is neither
        /// <summary>file: where it is written. What an earlier evening left there is kept once, as .old, when it has grown.</summary>
        public static bool Open(string file)
        {
            lock (L) try
                {
                    if (_w != null) return true; try { if (File.Exists(file) && new FileInfo(file).Length > Old) { var old = Path.ChangeExtension(file, ".old.log"); File.Delete(old); File.Move(file, old); } } catch (Exception) { } // open in another program: it goes on in the same file
                    var f = new FileStream(file, FileMode.Append, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete); _size = f.Length; _w = new StreamWriter(f, new UTF8Encoding(false)) { AutoFlush = true }; _full = false;
                    _w.WriteLine(); _w.WriteLine("---- " + DateTime.Now.ToString("yyyy-MM-dd HH:mm", System.Globalization.CultureInfo.InvariantCulture) + " ----"); return true;
                }
                catch (Exception) { _w = null; return false; } // no log, then: the race goes on without one
        }
        /// <summary>A code of a race: from now on it can't get into the file, whoever writes it there.</summary>
        public static void Hide(string secret) { if (string.IsNullOrEmpty(secret) || secret.Length < 4) return; secret = secret.ToUpperInvariant(); /* as the codes are written; in small letters one of five could be a word of the log itself */ lock (L) { if (_hide.Contains(secret)) return; _hide.Add(secret); if (_hide.Count > 32) _hide.RemoveAt(0); } }
        /// <summary>The text as it may stand in the file.</summary>
        public static string Clean(string s)
        {
            s = s ?? ""; if (s.Length > 4000) s = s.Substring(0, 4000); s = Ice.Replace(s, "<servers>").Replace("\r", "").Replace("\n", " / ");
            lock (L) foreach (var h in _hide) { int at; while ((at = s.IndexOf(h, StringComparison.Ordinal)) >= 0) s = s.Substring(0, at) + "<code>" + s.Substring(at + h.Length); }
            s = Room.Replace(s, "rooms/<code>"); s = Path_.Replace(s, "<folder>"); s = Key.Replace(s, "<key>"); s = V4.Replace(s, "<address>"); s = V6.Replace(s, "<address>"); return s.Length > 600 ? s.Substring(0, 600) + "..." : s; // cut last: half a key or half an address at the cut would not be known for what it is
        }
        public static void Say(string s)
        {
            try
            {
                lock (L) { if (_w == null || _full) return; var m = Clock.Ms; if (m - _minute > 60000) { if (_left > 0) Put(_left + " line(s) were left out: more than " + Busy + " in a minute"); _minute = m; _lines = 0; _left = 0; } if (++_lines > Busy) { _left++; return; } } // whoever has the code can make the host write: they don't get to fill the file
                s = Clean(s); lock (L) { if (_w == null || _full) return; if (_size > Most) { _full = true; s = "the log is full: nothing more is written until the game starts again"; } Put(s); }
            }
            catch (Exception) { } // a full disk, a file that is gone: never the race's problem
        }
        const int Busy = 150; static double _minute = -1e9; static int _lines, _left;
        static void Put(string s) { var l = DateTime.Now.ToString("HH:mm:ss.fff", System.Globalization.CultureInfo.InvariantCulture) + " " + s; _size += l.Length + 2; _w.WriteLine(l); }
        /// <summary>For what can come a thousand times: the first three times, then every tenth, hundredth, thousandth time, with how often it has been.</summary>
        public static void Few(string what, string more = "")
        {
            int n; lock (L) { if (_times.Count > 200) _times.Clear(); _times.TryGetValue(what, out n); _times[what] = ++n; }
            if (n <= 3) Say(what + more); else if (n == 10 || n == 100 || n == 1000 || n % 10000 == 0) Say(what + more + " (" + n + " times by now)");
        }
        /// <summary>What went wrong, in one line.</summary>
        public static string Why(Exception e) { var w = e as WebException; var r = w == null ? null : w.Response as HttpWebResponse; var i = e.InnerException; return e.GetType().Name + (r != null ? " " + (int)r.StatusCode : "") + ": " + e.Message + (i != null ? " (" + i.GetType().Name + ": " + i.Message + ")" : ""); }
        /// <summary>For the checks.</summary>
        public static void Close() { lock (L) { if (_w != null) try { _w.Dispose(); } catch (Exception) { } _w = null; _hide.Clear(); _times.Clear(); } }
    }
    public static class Clock { static readonly Stopwatch W = Stopwatch.StartNew(); public static double Ms { get { return W.Elapsed.TotalMilliseconds; } } }

    /// <summary>Where a car is and how it moves. Centimetres and degrees, as the game counts. T is in the host's clock, in ms.</summary>
    public struct State
    {
        public uint Seq; public double T; public float X, Y, Z, Pitch, Yaw, Roll, Vx, Vy, Vz, Ax, Ay, YawRate, Steer, S, Rpm, Gas, Brake, Lamps /* 1 low beam, 2 high beam, 4 reversing */; public byte Flags; /* 1: only knows the middle of the road (test cars) */ public byte[] Live; // how the wheels stand and turn, the gear, flames. Only the game knows what it means; null or all zero: nothing known
        public void Write(BinaryWriter w) { w.Write(Seq); w.Write(T); foreach (var f in Floats()) w.Write(f); w.Write(Flags); w.Write(Live ?? NoLive); w.Write(Touch ?? NoTouch); }
        /// <summary>For whom this car isn't solid (a bit for each number: 0 to 7 in the first byte, 8 to 12 in the upper five bits of the second), how many hits (the lower three bits), and those, 10 bytes each: see contact.lua. Only the two PCs whose cars touched know what they mean; the host passes them on as they are.</summary>
        public byte[] Touch; public const int TouchMost = 4, TouchOne = 10, TouchSize = 2 + TouchMost * TouchOne; public static readonly byte[] NoTouch = new byte[2];
        public const int Ghosts = 13; /* the numbers there is a bit for. Ten seats have numbers up to 10 */ public static int Many(byte[] touch) { return touch == null || touch.Length < 2 ? 0 : touch[1] & 7; }
        public static bool Ghost(byte[] touch, int id) { return touch != null && touch.Length >= 2 && id >= 0 && id < Ghosts && ((touch[0] | touch[1] >> 3 << 8) >> id & 1) == 1; }
        /// <summary>The same, no longer than it says, or filled up to `size`; nothing when it can't be right.</summary>
        public static byte[] Hits(byte[] b, int at, int size) { int many = b != null && b.Length >= at + 2 ? b[at + 1] & 7 : 99, n = many <= TouchMost && b.Length >= at + 2 + many * TouchOne ? 2 + many * TouchOne : 0; var r = new byte[Math.Max(size, Math.Max(n, 2))]; if (n > 0) Array.Copy(b, at, r, 0, n); return r; }
        public const int LiveSize = 20; public static readonly byte[] NoLive = new byte[LiveSize];
        public float[] Floats() { return new[] { X, Y, Z, Pitch, Yaw, Roll, Vx, Vy, Vz, Ax, Ay, YawRate, Steer, S, Rpm, Gas, Brake, Lamps }; }
        public const int Count = 18;
        public static State Read(BinaryReader r)
        {
            var s = new State(); s.Seq = r.ReadUInt32(); s.T = r.ReadDouble(); var f = new float[Count]; for (int i = 0; i < Count; i++) f[i] = r.ReadSingle(); s.Flags = r.ReadByte(); s.Live = r.ReadBytes(LiveSize); if (s.Live.Length < LiveSize) throw new EndOfStreamException(); byte ghosts = r.ReadByte(), more = r.ReadByte(); int hits = more & 7; if (hits > TouchMost) throw new InvalidDataException(); var rest = r.ReadBytes(hits * TouchOne); if (rest.Length < hits * TouchOne) throw new EndOfStreamException(); s.Touch = new byte[2 + rest.Length]; s.Touch[0] = ghosts; s.Touch[1] = more; rest.CopyTo(s.Touch, 2); s.Set(f); return s;
        }
        public void Set(float[] f) { X = f[0]; Y = f[1]; Z = f[2]; Pitch = f[3]; Yaw = f[4]; Roll = f[5]; Vx = f[6]; Vy = f[7]; Vz = f[8]; Ax = f[9]; Ay = f[10]; YawRate = f[11]; Steer = f[12]; S = f[13]; Rpm = f[14]; Gas = f[15]; Brake = f[16]; Lamps = f[17]; }
        static bool Bad(float f) { return float.IsNaN(f) || Math.Abs(f) > 1e7f; }
        /// <summary>Numbers from another PC go straight into the game, so nonsense is dropped here.</summary>
        public bool Sane() { if (Bad(Ax)) Ax = 0; if (Bad(Ay)) Ay = 0; if (Bad(YawRate)) YawRate = 0; if (Bad(Steer)) Steer = 0; if (float.IsNaN(S) || Math.Abs(S) > 1e9f) S = 0; /* the road of all laps together: 20 long ones are more than 100 km */ if (Bad(Rpm)) Rpm = 0; if (Bad(Gas)) Gas = 0; if (Bad(Brake)) Brake = 0; if (Bad(Lamps)) Lamps = 0; /* a car isn't hidden because of its rev counter */ if (double.IsNaN(T) || double.IsInfinity(T)) return false; var road = S; S = 0; var all = Floats(); S = road; foreach (var f in all) if (Bad(f)) return false; return Math.Abs(Vx) < 15000 && Math.Abs(Vy) < 15000 && Math.Abs(Vz) < 15000; }
    }

    /// <summary>Can this car really be there? The host asks for every guest's news, so that nobody appears inside another car again and again or drives at 1000 km/h. A real car is put somewhere else now and then:
    /// back on the road, on the grid, to the start of a stage. So a few leaps are always free and one more comes every 3 s; what is over that isn't passed on, and nobody is thrown out for it.</summary>
    public class Real
    {
        public const double Fast = 12000 /* cm/s, 432 km/h */, Pull = 3000 /* cm/s that a car can gain in a second, downhill too */, Hit = 2500 /* and at once, from a hit */, Off = 450 /* cm: as far as the others let a car glide over instead of leaping */, Leaps = 5, Each = 3000;
        State _was; bool _known; double _at, _over, _free = Leaps, _filled;
        /// <summary>now: the host's clock, ms. False: don't pass it on.</summary>
        public bool Fine(State s, double now)
        {
            double v = Math.Sqrt((double)s.Vx * s.Vx + (double)s.Vy * s.Vy + (double)s.Vz * s.Vz); if (v > Fast) return false; if (!_known) { _filled = now; Take(s, now); return true; }
            _free = Math.Min(Leaps, _free + Math.Max(0, now - _filled) / Each); _filled = now;
            double dt = Math.Max(0, Math.Min(s.T - _was.T, now - _at + 1000)) / 1000; /* by the car's own clock, for a line that holds news back; but that clock can't run ahead of ours */ double x = s.X - _was.X, y = s.Y - _was.Y, z = s.Z - _was.Z, u = Math.Sqrt((double)_was.Vx * _was.Vx + (double)_was.Vy * _was.Vy + (double)_was.Vz * _was.Vz);
            var over = Math.Max(0, _over + Math.Sqrt(x * x + y * y + z * z) - (Math.Max(u, v) * 1.1 + 100) * dt); // too far for its speed. It adds up, so many small leaps are one; a picture taken a bit early or late evens out with the next
            if (over > Off || v > u + Hit + Pull * dt) { if (_free < 1) return false; _free--; over = 0; } _over = over; Take(s, now); return true;
        }
        void Take(State s, double now) { _was = s; _at = now; _known = true; }
    }

    public enum Phase : byte { Lobby = 0, Countdown = 1, Racing = 2, Results = 3 }

    public class Player
    {
        public byte Id, Slot; public string Name = "", Car = "", Stage = ""; public bool OnStage, Bot; public float Ping; public double Finish = -1; /* ms */ public float[] Splits = NoSplits(); // seconds from this car's GO to the end of each sector, -1: not there yet
        public byte[] Damage = new byte[Hurt]; /* only the game knows what it means; all zero: whole */ public bool Home; // drove on to the marshal after the finish and stopped there
        public byte Has; /* the stage the host has picked: 0 not known, 1 has it, 2 doesn't have it, 3 has another version of it, 4 may not have it: only its name is there, or it could not be loaded */ public const byte HasIt = 1, Lacks = 2, Other = 3, Doubt = 4; public bool Near; /* lacks it, but its files are on that PC: the game has to be started again to know it. Older versions don't read this and only show that it's missing */ public bool Out { get { return (Has == Lacks || Has == Doubt) && !OnStage; } } // can't take part
        public const int Hurt = 32; public static byte[] ReadDamage(BinaryReader r) { var b = r.ReadBytes(Hurt); if (b.Length < Hurt) throw new EndOfStreamException(); return b; }
        public const int Sectors = 6; public static float[] NoSplits() { return Enumerable.Repeat(-1f, Sectors).ToArray(); }
        public static float[] ReadSplits(BinaryReader r) { var s = new float[Sectors]; for (int i = 0; i < Sectors; i++) { var f = r.ReadSingle(); s[i] = f > 0 && f < 1e5f ? f : -1; } return s; }
        /// <summary>In the host's list every player goes out to every player twice a second, so it is kept short: what most players share (the car, the stage) is said once, and what a player doesn't have yet
        /// (a time, sector times, damage) isn't sent at all. Ten players are about 500 bytes that way. Only when most are damaged or have all their times it is more than one packet: see Wire.Split. bare: without what changes all the time.</summary>
        public void Write(BinaryWriter w, List<Player> before, bool bare = false)
        {
            int marks = 0; for (int i = 0; i < Sectors; i++) if (Splits[i] > 0) marks |= 1 << i; bool hurt = Damage.Any(b => b != 0);
            w.Write(Id); w.Write(Slot); w.Write(Name); w.Write((byte)((OnStage ? 1 : 0) | (Bot ? 2 : 0) | (Home ? 4 : 0) | (Finish > 0 ? 8 : 0) | (hurt ? 16 : 0) | (Near && Has == Lacks ? 32 : 0))); w.Write(Has); w.Write((ushort)(bare ? 0 : Math.Max(0, Math.Min(9999, Ping)))); Same(w, Car, before.Select(p => p.Car)); Same(w, Stage, before.Select(p => p.Stage));
            if (Finish > 0) w.Write(Finish); w.Write((byte)marks); for (int i = 0; i < Sectors; i++) if (Splits[i] > 0) w.Write(Splits[i]); if (hurt) w.Write(Damage);
        }
        const byte Told = 255; /* the name itself follows; below it: the same as that player's, earlier in the list */
        static void Same(BinaryWriter w, string s, IEnumerable<string> before) { int i = s == "" ? -1 : before.ToList().IndexOf(s); if (i >= 0 && i < Told) w.Write((byte)i); else { w.Write(Told); w.Write(s); } }
        static string Same(BinaryReader r, List<Player> before, Func<Player, string> of) { int i = r.ReadByte(); if (i == Told) return Text.Id(Wire.Str(r)); if (i >= before.Count) throw new InvalidDataException(); return of(before[i]); }
        public static Player Read(BinaryReader r, List<Player> before)
        {
            var p = new Player(); p.Id = r.ReadByte(); p.Slot = r.ReadByte(); p.Name = Text.Name(Wire.Str(r)); int f = r.ReadByte(); p.OnStage = (f & 1) != 0; p.Bot = (f & 2) != 0; p.Home = (f & 4) != 0; p.Has = r.ReadByte(); if (p.Has > Doubt) p.Has = 0; p.Near = p.Has == Lacks && (f & 32) != 0; p.Ping = r.ReadUInt16(); p.Car = Same(r, before, x => x.Car); p.Stage = Same(r, before, x => x.Stage);
            if ((f & 8) != 0) p.Finish = r.ReadDouble(); int marks = r.ReadByte(); for (int i = 0; i < Sectors; i++) if ((marks & 1 << i) != 0) { var t = r.ReadSingle(); p.Splits[i] = t > 0 && t < 1e5f ? t : -1; } if ((f & 16) != 0) p.Damage = ReadDamage(r);
            if (p.Slot >= Wire.Most) p.Slot = Wire.Most - 1; if (!(p.Ping >= 0 && p.Ping < 10000)) p.Ping = 0; if (!(p.Finish > 0 && p.Finish < 1e8)) p.Finish = -1; return p; // the host's numbers go into the game too: a grid place 2 km back or a time that is no number must not
        }
    }

    public class Lobby
    {
        public uint Seq; /* a late packet must not bring back how things were */ public Phase Phase; public uint Race; public double Go; public float Gap; public string Stage = ""; /* what the host has picked in the menu: place/stage */ public string Title = ""; /* and what it is called there, for who doesn't have it */ public ushort Metres; /* its length in the game's list, 0: not known */ public string Weather = ""; /* and its weather and time, see W2W.Weather */ public bool Ready; /* the host has gone there: only now may the others */ public bool Thin; /* less cloud behind the cars, for all */ public byte Laps = 1; /* only where the stage is a circuit */ public List<Player> Players = new List<Player>(); public string Code = ""; /* the race's code: the host may take a new one, and who is here must be able to come back */
        public void Write(BinaryWriter w, bool bare = false) { w.Write(bare ? 0 : Seq); w.Write((byte)Phase); w.Write(Race); w.Write(Go); w.Write(Gap); w.Write(Stage); w.Write(Title); w.Write(Metres); w.Write(Weather); w.Write(Ready); w.Write(Thin); w.Write(Laps); w.Write((byte)Players.Count); for (int i = 0; i < Players.Count; i++) Players[i].Write(w, Players.GetRange(0, i), bare); w.Write(Code); }
        public static Lobby Read(BinaryReader r)
        {
            var l = new Lobby(); l.Seq = r.ReadUInt32(); l.Phase = (Phase)r.ReadByte(); l.Race = r.ReadUInt32(); l.Go = r.ReadDouble(); l.Gap = r.ReadSingle(); if (double.IsNaN(l.Go) || double.IsInfinity(l.Go)) throw new InvalidDataException(); if (!(l.Gap >= 0 && l.Gap <= 120)) l.Gap = 0; l.Stage = Text.Place(Wire.Str(r)); l.Title = Text.Title(Wire.Str(r)); l.Metres = r.ReadUInt16(); l.Weather = W2W.Weather.Clean(Wire.Str(r)); l.Ready = r.ReadBoolean(); l.Thin = r.ReadBoolean(); l.Laps = Lap(r.ReadByte()); int n = Math.Min((int)r.ReadByte(), Wire.Most); for (int i = 0; i < n; i++) l.Players.Add(Player.Read(r, l.Players)); l.Code = Wire.Str(r); return l;
        }
        public const int MostLaps = 20; public static byte Lap(int n) { return (byte)Math.Max(1, Math.Min(MostLaps, n)); }
        public Player Of(int id) { return Players.FirstOrDefault(p => p.Id == id); }
    }

    /// <summary>What the host tells every player once a second, so that one of them can be the host when this one is gone: who the host is, how the race is set, the word the join-code service
    /// wants from whoever takes over, and for each seat whether its player's build can do that and the proof of its ticket.</summary>
    public class Keep
    {
        public byte Host; public bool Auto = true; public byte Order; public uint States; public string Heir = ""; public Dictionary<int, byte[]> Proofs = new Dictionary<int, byte[]>(); public HashSet<int> Able = new HashSet<int>(); public ulong Salt; /* the race's own number, see Server */ public List<ulong> Out = new List<ulong>(); /* who the host has removed: not their numbers, only what tells them apart, see Server.Mark */ public const int MostOut = 16;
        public void Write(BinaryWriter w) { w.Write(Host); w.Write(Auto); w.Write(Order); w.Write(States); w.Write(Heir); w.Write((byte)Proofs.Count); foreach (var x in Proofs) { w.Write((byte)x.Key); w.Write(Able.Contains(x.Key)); w.Write(x.Value); } w.Write((byte)Math.Min(MostOut, Out.Count)); foreach (var x in Out.Take(MostOut)) w.Write(x); w.Write(Salt); }
        public static Keep Read(BinaryReader r)
        {
            var k = new Keep(); k.Host = r.ReadByte(); k.Auto = r.ReadBoolean(); k.Order = Math.Min(r.ReadByte(), (byte)2); k.States = r.ReadUInt32(); k.Heir = Word(Wire.Str(r)); int n = Math.Min((int)r.ReadByte(), Wire.Most);
            for (int i = 0; i < n; i++) { int id = r.ReadByte(); var able = r.ReadBoolean(); var p = r.ReadBytes(8); if (p.Length < 8) throw new EndOfStreamException(); k.Proofs[id] = p; if (able) k.Able.Add(id); } if (r.BaseStream.Position < r.BaseStream.Length) { int o = Math.Min((int)r.ReadByte(), MostOut); for (int i = 0; i < o; i++) k.Out.Add(r.ReadUInt64()); } if (r.BaseStream.Length - r.BaseStream.Position >= 8) k.Salt = r.ReadUInt64(); return k;
        }
        /// <summary>It goes to the join-code service as it is: letters and digits only, or it is nothing.</summary>
        public static string Word(string s) { return !string.IsNullOrEmpty(s) && s.Length <= 64 && s.All(c => c < 128 && char.IsLetterOrDigit(c)) ? s : ""; }
        /// <summary>Who takes over, in which order: the players whose build can, without the host and the test drivers, lowest number first. -1: not this one.</summary>
        public int Turn(Lobby l, int me) { var q = l.Players.Where(p => !p.Bot && p.Id != Host && Able.Contains(p.Id)).Select(p => (int)p.Id).OrderBy(x => x).ToList(); return Heir == "" ? -1 : q.IndexOf(me); }
    }

    public static class Text
    {
        public static string Name(string s) { s = new string((s ?? "").Where(c => char.IsLetterOrDigit(c) || c == ' ' || c == '-' || c == '_' || c == '.').ToArray()).Trim(); while (Encoding.UTF8.GetByteCount(s) > 23) s = s.Substring(0, s.Length - 1); return s == "" ? "Player" : s; }
        /// <summary>A car or stage name of the game or of a mod: letters, digits, spaces, a few signs, and / between two names. It is never changed: it fits, or it is nothing. It goes into the game, the log and the files' text, but never into a path; .. is refused all the same.</summary>
        public static string Id(string s) { return Good(s, 63) ? s : ""; }
        static bool Good(string s, int most) { return !string.IsNullOrEmpty(s) && Encoding.UTF8.GetByteCount(s) <= most && s.Trim() == s && !s.Contains("..") && s.All(c => char.IsLetterOrDigit(c) || " _-.+()&'/".IndexOf(c) >= 0); }
        /// <summary>A stage in the menu: its place and its variant, each with a name as long as Id allows, and exactly one / between them. Or the variant alone.</summary>
        public static string Place(string s) { var p = (s ?? "").Split('/'); return p.Length <= 2 && p.All(x => Good(x, 63)) ? s : ""; }
        /// <summary>What the stage is called on the page: anything readable, on one line.</summary>
        public static string Title(string s) { s = new string((s ?? "").Where(c => !char.IsControl(c) && c != '|' && !char.IsSurrogate(c)).ToArray()).Trim(); while (Encoding.UTF8.GetByteCount(s) > 60) s = s.Substring(0, s.Length - 1).TrimEnd(); return s; }
        /// <summary>A short number for a stage's name, to know what an answer is about.</summary>
        public static ushort Sum(string s) { uint h = 2166136261; foreach (var b in Encoding.UTF8.GetBytes(s ?? "")) h = unchecked((h ^ b) * 16777619); return (ushort)(h ^ h >> 16); }
    }

    /// <summary>The weather and the time of day the host has set, as the game's menu part writes them down: 15 numbers with commas between them, in the order of the list W in menu.lua. They go
    /// straight into the game's settings on every other PC, so each has to be a number the game itself could have. The text is never changed: both ends compare it letter by letter.</summary>
    public static class Weather
    {
        static readonly double[][] Fit = { new[] { 0.0, 11, 0 }, new[] { -1000.0, 1000, 1 }, new[] { 0.0, 1, 0 }, new[] { 0.0, 11, 0 }, new[] { -1000.0, 1000, 1 }, new[] { 0.0, 1, 0 }, new[] { 0.0, 1000, 0 }, new[] { 0.0, 1000, 0 }, new[] { 0.0, 1, 0 }, new[] { 0.0, 86400, 1 }, new[] { 0.0, 1000, 0 }, new[] { -2147483648.0, 2147483647, 0 }, new[] { 0.0, 1000, 1 }, new[] { 0.0, 1000, 1 }, new[] { 0.0, 20, 0 } }; // least, most, 1: may have a fraction
        public static string Clean(string s)
        {
            if (string.IsNullOrEmpty(s) || s.Length > 120) return ""; var p = s.Split(','); if (p.Length != Fit.Length) return "";
            for (int i = 0; i < p.Length; i++)
            {
                double v; var x = p[i]; if (x.Length == 0 || x.Length > 13 || x.Any(c => !(c >= '0' && c <= '9' || c == '.' && Fit[i][2] == 1 || c == '-' && Fit[i][0] < 0))) return "";
                if (!double.TryParse(x, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out v) || v < Fit[i][0] || v > Fit[i][1]) return "";
            }
            return s;
        }
    }

    public static class Wire
    {
        public const int Most = 10, /* the host and nine others. The game draws each of them as a whole car */ Port = 27960; public const byte Version = 11;
        public enum Kind : byte { Join = 1, Welcome, Refuse, Ping, Pong, State, Lobby, Info, Leave, Begin, Keep /* what another player needs to carry the race on when the host is gone */, Part /* a piece of a packet that is too long for one, see Split */ }
        /// <summary>A line to a guest carries 1400 bytes in one packet, and some lines on the way a little less. Ten players with long names, damage and all their times are more than that: then the packet goes
        /// out in pieces, each with the receiver's secret at the same place as in any other. A piece that gets lost is no harm: the next whole list comes a moment later.</summary>
        public const int Whole = 1150, Piece = 1100, Pieces = 4, Longest = 12 + Piece * Pieces;
        public static List<byte[]> Split(byte[] b, uint number)
        {
            if (b.Length <= Whole) return new List<byte[]> { b }; int all = (b.Length - 12 + Piece - 1) / Piece; if (all > Pieces) throw new InvalidDataException("a packet of " + b.Length + " bytes");
            return Enumerable.Range(0, all).Select(i => Pack(Kind.Part, w => { w.Write(0ul); w.Write(number); w.Write(b[3]); w.Write((byte)i); w.Write((byte)all); int at = 12 + i * Piece; w.Write(b, at, Math.Min(Piece, b.Length - at)); })).ToList();
        }
        public static byte[] Pack(Kind k, Action<BinaryWriter> body) { var m = new MemoryStream(); var w = new BinaryWriter(m, Encoding.UTF8); w.Write((byte)'W'); w.Write((byte)'2'); w.Write(Version); w.Write((byte)k); if (body != null) body(w); w.Flush(); return m.ToArray(); }
        /// <summary>null when it isn't ours. A different version is still opened, so the host can say so.</summary>
        public static BinaryReader Open(byte[] b, int n, out Kind k, out byte version)
        {
            k = 0; version = 0; if (n < 4 || n > Longest || b[0] != 'W' || b[1] != '2') return null; version = b[2]; k = (Kind)b[3]; return new BinaryReader(new MemoryStream(b, 4, n - 4), Encoding.UTF8);
        }
        /// <summary>Someone leaving must not break the socket. Only Windows has this, and only Windows needs it.</summary>
        public static void Quiet(Socket s) { if (Environment.OSVersion.Platform == PlatformID.Win32NT) s.IOControl(unchecked((int)0x9800000C), new byte[] { 0, 0, 0, 0 }, null); }
        public static Socket Socket(int port, bool any)
        {
            var s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp); Quiet(s);
            s.Bind(new IPEndPoint(any ? IPAddress.Any : IPAddress.Any, port)); return s;
        }
        /// <summary>The next packet, or 0 when there was none for so long. It asks first: a receive that times out makes an exception every time, twenty a second, and now and then .NET itself broke while
        /// it made one. That ended the thread, and the player was there for the others no more, or saw nobody, for the rest of the evening.</summary>
        public static int Next(Socket s, byte[] b, ref EndPoint from, int ms) { return s.Poll(ms * 1000, SelectMode.SelectRead) ? s.ReceiveFrom(b, ref from) : 0; }
        /// <summary>A packet longer than any of ours: Windows makes an error of it. It is dropped like any other that isn't ours, without a pause: with a pause for each, a few hundred of them a second from anybody who can reach the port held up every car.</summary>
        public static bool TooLong(Exception e) { var s = e as SocketException; return s != null && s.SocketErrorCode == SocketError.MessageSize; }
        /// <summary>A text, never longer than what is left of the packet. BinaryReader's own takes room for as much as the packet claims, up to 2 GB, before it looks.</summary>
        public static string Str(BinaryReader r)
        {
            int n = 0, at = 0; byte b; do { if (at > 14) throw new InvalidDataException(); b = r.ReadByte(); n |= (b & 127) << at; at += 7; } while (b > 127);
            if (n > r.BaseStream.Length - r.BaseStream.Position) throw new EndOfStreamException(); return Encoding.UTF8.GetString(r.ReadBytes(n));
        }
        /// <summary>What a player shows to get their own seat back from a host who never saw them: the host who gave it tells the others only its Proof.</summary>
        public static byte[] Ticket() { var b = new byte[16]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return b; }
        public static byte[] Proof(byte[] ticket) { using (var h = SHA256.Create()) return h.ComputeHash(ticket).Take(8).ToArray(); }
        public static uint Random() { var b = new byte[4]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return BitConverter.ToUInt32(b, 0) | 1; }
        /// <summary>What only the one it is for may know: who has it speaks as that player, or as the host to that player. Too long to be guessed.</summary>
        public static ulong Secret() { var b = new byte[8]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return BitConverter.ToUInt64(b, 0) | 1; }
        public static string Code() { const string a = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; var b = new byte[5]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return new string(b.Select(x => a[x % a.Length]).ToArray()); }
    }

    /// <summary>The host. Passes every car on to the others at once and runs the race.</summary>
    public class Server : IDisposable
    {
        class Seat { public readonly Real Real = new Real(); public uint From; public int Got; public double Last = -1, Long; /* for the log: news since it was last asked, from which number on, and the longest wait between two */ public Player P; public EndPoint At; public string Asked; public ulong Token, Nonce, Who; public uint Seq, InfoSeq; public double Second; public int Packets; /* how many in this second */ public double Seen, Pinged = -1, In = -1, Off, OffSince = -1, Moved; public float Far; /* how far along the road it last was, and when it last got 50 m on from there */ public bool Known; public float X, Y, Z; public uint Nth; /* where its car was last, and how many of its news went through here */ public bool Spoke, Able; /* its build can take the race over */ public byte[] Ticket, Proof; /* see Wire.Ticket */ public byte Has; public bool Near; public ushort Of; /* what it said about having which stage */ }
        public const double Silent = 8000, Kept = 30000; // ms without a word: from then on nobody waits for this player; and from then on the seat is free. A game that loads or a line that breaks comes back to its own seat
        public double Patience = 120000; /* so long after the last car is in the results come, wherever the cars are */ uint _states;
        public double Still = 60000; /* a car that hasn't got on for so long is no longer waited for, once somebody is in: it lies in a ditch, or its driver has gone for tea. Its time still counts if it comes in later */
        readonly Socket _s; readonly Thread _t; volatile bool _stop; readonly object _lock = new object(); readonly List<Seat> _seats = new List<Seat>(); readonly Lobby _l = new Lobby(); double _next, _together = -1;
        volatile string _codeNow; public string Code { get { return _codeNow; } private set { _codeNow = value; } }
        /// <summary>From now on nobody new comes in with the old code. Who is here stays, hears the new one, and comes back by the number of their PC.</summary>
        public void Renew(string code) { Log.Hide(code); lock (_lock) { Code = code; Tell(); } }
        bool _there; public float Gap; public bool Thin; public int Laps = 3; public int Order; /* the grid: 0 last race's result, 1 by lot, 2 as the host puts them */ readonly Random _lot = new Random(); public bool Auto = true; public double Lead = 12000; public readonly int Port;
        /// <summary>Which player is the host. 0 in a race that was opened here; another one in a race that was taken over.</summary>
        public byte HostId; /* the word for the join-code service, see Keep; "" where there is none */ public volatile string Heir = ""; double _shift, _kept;
        /// <summary>The race's clock. A race that was taken over goes on in the clock of the host who opened it: every player's GO and every car's time are in it.</summary>
        double Now { get { return Clock.Ms + _shift; } }
        readonly List<ulong> _out = new List<ulong>(); /* who was removed from this race, see Mark */ ulong _salt = Wire.Secret() | 1; // this race's own number, the same under every code and every host: each PC makes its mark for this race from it (Client.Who), and by that mark who was removed stays out after a new code too
        /// <summary>What tells a PC apart in this race without being its number: the others hear it when the race is carried on, and must not be able to come in as that player with it.</summary>
        static ulong Mark(ulong nonce) { using (var h = SHA256.Create()) return BitConverter.ToUInt64(h.ComputeHash(BitConverter.GetBytes(nonce)), 0); }
        /// <summary>The host removes a player. They are told so, their seat is free, and their PC doesn't get back into this race, not with another host either. Never the host itself. True when there was such a player.</summary>
        public bool Kick(int id)
        {
            lock (_lock)
            {
                var x = _seats.FirstOrDefault(s => s.P.Id == id); if (x == null || id == HostId) return false; _seats.Remove(x);
                if (x.Nonce != 0 && !x.P.Bot) foreach (var m in new[] { Mark(x.Nonce), x.Who == 0 ? 0 : Mark(x.Who) }.Where(y => y != 0)) { _out.Remove(m); _out.Add(m); while (_out.Count > Keep.MostOut) _out.RemoveAt(0); }
                for (int i = 0; i < 2; i++) Send(Wire.Pack(Wire.Kind.Leave, w => { w.Write(x.Nonce); w.Write((byte)2); }), x.At); Log.Say("host: player " + id + " is removed by the host"); _kept = 0; Tell(); return true;
            }
        }
        /// <summary>The same for whoever comes from this port of this PC, where a line to them ends.</summary>
        public bool KickFrom(int port) { int id; lock (_lock) { var x = _seats.FirstOrDefault(y => { var at = y.At as IPEndPoint; return at != null && at.Port == port && IPAddress.IsLoopback(at.Address); }); if (x == null) return false; id = x.P.Id; } return Kick(id); }
        /// <summary>The host empties the race, before a new code: everybody from another PC goes and is told why. They are not kept out: who gets the new code can come back. Gives how many went.</summary>
        public int Clear()
        {
            lock (_lock)
            {
                var all = _seats.Where(x => x.P.Id != HostId && !x.P.Bot).ToList(); foreach (var x in all) { _seats.Remove(x); for (int i = 0; i < 2; i++) Send(Wire.Pack(Wire.Kind.Leave, w => { w.Write(x.Nonce); w.Write((byte)3); }), x.At); }
                if (all.Count > 0) { Log.Say("host: the race is emptied, " + all.Count + " player(s) go"); _kept = 0; Tell(); } return all.Count;
            }
        }
        /// <summary>Carry on a race whose host is gone, from what that host last told this player: the same race, phase, GO, grid, times and seats. Each player gets their seat back for their ticket.
        /// left: the old host said goodbye, so its seat isn't kept.</summary>
        public void Resume(Lobby l, Keep k, double shift, int me, bool left)
        {
            lock (_lock)
            {
                _shift = shift; var now = Now; HostId = (byte)me; _l.Seq = l.Seq + 1000; _l.Phase = _was = l.Phase; _l.Race = l.Race; _l.Go = l.Go; _l.Gap = Gap = l.Gap; _l.Stage = l.Stage; _l.Title = l.Title; _l.Metres = l.Metres; _l.Weather = l.Weather; _l.Ready = l.Ready; _l.Thin = Thin = l.Thin; _l.Laps = l.Laps; Laps = l.Laps;
                Auto = k.Auto; Order = k.Order; if (k.Salt != 0) _salt = k.Salt; _out.Clear(); _out.AddRange(k.Out.Take(Keep.MostOut)); _states = k.States + 1000000; /* well past what the old host can have counted since */ _seats.Clear(); _next = 0;
                foreach (var p in l.Players.Where(p => !(left && p.Id == k.Host)).GroupBy(p => p.Id).Select(g => g.First()).Take(Wire.Most))
                { byte[] proof; k.Proofs.TryGetValue(p.Id, out proof); _seats.Add(new Seat { P = p, Asked = p.Name, Proof = proof, Token = Wire.Secret(), Seen = now, Spoke = true, Moved = now, In = p.Finish > 0 ? now : -1 }); }
                _there = _seats.Any(x => x.P.Id == HostId && x.P.OnStage); Log.Say("host: race " + _l.Race + " (" + _l.Phase + ") is carried on here, by player " + me + ", with " + _seats.Count + " seat(s) kept" + (left ? "; the old host has left" : ""));
            }
        }
        public Server(int port, string code)
        {
            Log.Hide(code); Code = code; _s = Wire.Socket(port, true); Port = ((IPEndPoint)_s.LocalEndPoint).Port; _t = Safe.Thread(Run);
        }
        void Send(byte[] b, EndPoint to) { if (to == null) return; /* a seat that is kept for somebody who hasn't come back yet */ try { _s.SendTo(b, to); } catch (Exception e) { if (!_stop) Log.Few("host: a packet could not be sent: " + e.GetType().Name, ": " + e.Message); } } // whatever is wrong with one address, the others go on
        void Run()
        {
            var b = new byte[2048];
            while (!_stop)
            {
                EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = 0;
                try { n = Wire.Next(_s, b, ref from, 50); } catch (Exception e) { if (_stop) return; n = 0; if (!Wire.TooLong(e)) { Log.Few("host: nothing can be received: " + e.GetType().Name, ": " + e.Message); Thread.Sleep(1); } }
                try { lock (_lock)
                {
                    if (n > 0 && !Mirror(b, n)) try { Take(b, n, from); } catch (Exception) { } // a broken packet: forget it
                    if (Now >= _next) { _next = Now + 100; Step(); }
                } } catch (Exception e) { Trace.WriteLine("ACR W2W: " + e); Log.Few("host: " + e.GetType().Name, ": " + e); } // this thread must live as long as the race
            }
        }
        // ---- the address the internet sees: a public STUN server says it. Only asked when the host wants it.
        volatile byte[] _ask; public volatile string Public = "";
        public void AskPublic()
        {
            if (_ask != null) return; var q = new byte[20]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(q); q[0] = 0; q[1] = 1; q[2] = q[3] = 0; q[4] = 0x21; q[5] = 0x12; q[6] = 0xA4; q[7] = 0x42; _ask = q; Public = "...";
            Safe.Thread(() =>
            {
                for (int i = 0; i < 6 && !_stop && Public == "..."; i++)
                {
                    var h = i % 2 == 0 ? "stun.l.google.com:19302" : "stun.cloudflare.com:3478"; var p = h.Split(':');
                    try { var ip = Dns.GetHostAddresses(p[0]).FirstOrDefault(x => x.AddressFamily == AddressFamily.InterNetwork); if (ip != null) Send(q, new IPEndPoint(ip, int.Parse(p[1]))); } catch (SocketException) { } catch (ObjectDisposedException) { }
                    for (int k = 0; k < 20 && Public == "..." && !_stop; k++) Thread.Sleep(50);
                }
                if (Public == "...") Public = "?"; _ask = null;
            });
        }
        public static string Mirrored(byte[] b, int n, byte[] ask)
        {
            if (n < 20 || b[0] != 1 || b[1] != 1) return null; for (int i = 4; i < 20; i++) if (b[i] != ask[i]) return null;
            for (int at = 20; at + 4 <= n; ) { int kind = b[at] << 8 | b[at + 1], size = b[at + 2] << 8 | b[at + 3]; if (at + 4 + size > n) return null; if (kind == 0x20 && size >= 8 && b[at + 5] == 1) return (b[at + 8] ^ 0x21) + "." + (b[at + 9] ^ 0x12) + "." + (b[at + 10] ^ 0xA4) + "." + (b[at + 11] ^ 0x42); at += 4 + (size + 3) / 4 * 4; }
            return null;
        }
        bool Mirror(byte[] b, int n) { var q = _ask; if (q == null) return false; var s = Mirrored(b, n, q); if (s != null) Public = s; return s != null; }
        /// <summary>All guests come through tunnels on this PC: then one address says nothing about who it is, only the number that stays the same on each PC.</summary>
        public volatile bool Tunneled;
        void Again(Seat s) { s.Token = Wire.Secret(); s.Seq = s.InfoSeq = 0; s.Got = 0; s.Long = 0; s.Pinged = -1; s.Off = 0; s.OffSince = -1; s.Moved = Now; }
        double _refuse; int _refused; // ten answers a second at most: each is longer than its question, and whoever guesses codes needn't be told quickly
        void Refuse(EndPoint to, string why) { Log.Few("host: somebody is turned away: " + why); var now = Now; if (now - _refuse > 1000) { _refuse = now; _refused = 0; } if (++_refused > 10) return; Send(Wire.Pack(Wire.Kind.Refuse, w => w.Write(why)), to); }
        /// <summary>Did this come through a tunnel, so from another PC? Such a one is never the host and never a test driver, whatever it says.</summary>
        public Func<EndPoint, bool> Outside; bool Foreign(EndPoint from) { var f = Outside; return !IPAddress.IsLoopback(((IPEndPoint)from).Address) || f != null && f(from); }
        readonly Dictionary<string, double[]> _wrong = new Dictionary<string, double[]>(); // wrong codes by where they came from: how many, and since when
        /// <summary>Ten wrong codes a minute from one address, then it isn't heard for the rest of that minute: a code of 5 letters would be guessed in an evening.</summary>
        bool Guesses(EndPoint from, bool wrong)
        {
            var a = ((IPEndPoint)from).Address; var k = IPAddress.IsLoopback(a) ? from.ToString() : a.ToString(); double[] w; var now = Now; if (_wrong.TryGetValue(k, out w) && now - w[1] > 60000) { _wrong.Remove(k); w = null; }
            if (wrong) { if (w == null) { if (_wrong.Count > 2000) _wrong.Clear(); _wrong[k] = w = new[] { 0, now }; } w[0]++; } return w != null && w[0] > 10;
        }
        /// <summary>For one player: with that player's secret in front, so that nobody else can speak to them as the host.</summary>
        void Send(byte[] b, Seat to) { Buffer.BlockCopy(BitConverter.GetBytes(to.Token), 0, b, 4, 8); Send(b, to.At); }
        void Take(byte[] b, int n, EndPoint from)
        {
            Wire.Kind k; byte v; var r = Wire.Open(b, n, out k, out v); if (r == null) return;
            if (k == Wire.Kind.Join)
            {
                if (v != Wire.Version) { Refuse(from, "Not the same version of ACR W2W. Everybody needs the same one."); return; }
                var nonce = r.ReadUInt64(); var code = Wire.Str(r); var name = Text.Name(Wire.Str(r)); var foreign = Foreign(from); var bot = r.ReadBoolean() && !foreign; int claim = 255; byte[] ticket = null; if (r.BaseStream.Length - r.BaseStream.Position >= 17) { claim = r.ReadByte(); ticket = r.ReadBytes(16); } /* the seat they had, and their ticket for it */ if (Guesses(from, false)) return;
                if (!string.Equals(code.Trim(), Code, StringComparison.OrdinalIgnoreCase) && !_seats.Any(x => x.Nonce == nonce)) { Guesses(from, true); Refuse(from, "Wrong code. Ask the host for the code on their screen."); return; }
                if (_out.Count > 0 && _out.Contains(Mark(nonce))) { Refuse(from, "The host has removed you from this race."); return; }
                var seat = _seats.FirstOrDefault(x => x.Nonce == nonce); if (seat != null) { seat.At = from; /* the same player, perhaps through another door of their router */ if (Now - seat.Seen > 1500) Again(seat); } // or after a crash
                if (seat == null && ticket != null && claim < 255) // the same player with another host before: the ticket says it. Never the host's own seat from another PC
                {
                    var proof = Wire.Proof(ticket); seat = _seats.FirstOrDefault(x => x.P.Id == claim && x.P.Bot == bot && x.Proof != null && x.Proof.SequenceEqual(proof) && !(foreign && x.P.Id == HostId) && (x.At == null || Now - x.Seen > 1500)); // not while somebody sits there and talks: a game that was started twice has the ticket twice
                    if (seat != null) { seat.At = from; seat.Nonce = nonce; seat.Ticket = ticket; Again(seat); Log.Say("host: player " + seat.P.Id + " is back on their seat, with their ticket"); }
                }
                if (seat == null) // the same player again after a crash: the old seat, with its number, grid place and times
                {
                    seat = foreign ? null : _seats.FirstOrDefault(x => x.Asked == name && /* a name proves nothing: another PC needs its number */ x.P.Bot == bot && x.At != null && Now - x.Seen > 1500 && ((IPEndPoint)x.At).Address.Equals(((IPEndPoint)from).Address) && !(Tunneled && !bot && IPAddress.IsLoopback(((IPEndPoint)from).Address)));
                    if (seat != null) { seat.At = from; seat.Nonce = nonce; Again(seat); Log.Say("host: player " + seat.P.Id + " is back on their seat, under a new number"); }
                }
                if (seat == null)
                {
                    if (_seats.Count >= Wire.Most) { var gone = _seats.Where(x => Now - x.Seen > Silent).OrderBy(x => x.Seen).FirstOrDefault(); if (gone != null) { _seats.Remove(gone); Log.Say("host: the seat of player " + gone.P.Id + ", silent for " + (int)((Now - gone.Seen) / 1000) + " s, goes to a new one"); } }
                    if (_seats.Count >= Wire.Most) { Refuse(from, "The race is full: " + Wire.Most + " cars at most."); return; }
                    if (foreign && Outside != null && _seats.Count(x => x.At != null && x.At.Equals(from) && Now - x.Seen < Silent) > 0) { Refuse(from, "This line has its player already."); return; } byte id = (byte)(foreign ? 1 : 0); /* 0 is the host */ while (_seats.Any(x => x.P.Id == id) || foreign && id == HostId) id++; /* nor the number of a host who took the race over */ var free = name; for (int i = 2; _seats.Any(x => x.P.Name == free); i++) free = Text.Name(name.Length > 18 ? name.Substring(0, 18) : name) + " " + i;
                    var fresh = Wire.Ticket(); seat = new Seat { At = from, Asked = name, Nonce = nonce, Token = Wire.Secret(), Moved = Now, Ticket = fresh, Proof = Wire.Proof(fresh), P = new Player { Id = id, Name = free, Bot = bot, Slot = Free() } }; _seats.Add(seat); Log.Say("host: player " + id + " has joined" + (bot ? " (a test driver)" : "") + ", " + _seats.Count + " of " + Wire.Most + " seats taken");
                }
                seat.Seen = Now; seat.Able = ticket != null; _kept = Math.Min(_kept, Now + 150); /* a new player soon hears how the race is kept */ Send(Wire.Pack(Wire.Kind.Welcome, w => { w.Write(nonce); w.Write(seat.P.Id); w.Write(seat.Token); w.Write(seat.Ticket ?? new byte[16]); w.Write(_salt); }), from); return;
            }
            if (v != Wire.Version) return; var token = r.ReadUInt64(); var me = _seats.FirstOrDefault(x => x.Token == token); if (me == null) return; if (Now - me.Second > 1000) { me.Second = Now; me.Packets = 0; } if (++me.Packets > 400) { if (me.Packets == 401) Log.Few("host: player " + me.P.Id + " sends far too much, the rest isn't heard"); return; } /* a game sends about 70: nobody floods the others through us */ me.Seen = Now; me.Spoke = true;
            switch (k)
            {
                case Wire.Kind.Ping: { var t = r.ReadDouble(); var ping = r.ReadSingle(); if (t > me.Pinged) { me.Pinged = t; me.At = from; } /* a router may give a player a new port in the middle of a race */ me.P.Ping = ping >= 0 && ping < 10000 ? ping : 0; Send(Wire.Pack(Wire.Kind.Pong, w => { w.Write(me.Token); w.Write(t); w.Write(Now); }), from); break; }
                case Wire.Kind.State:
                    {
                        var s = State.Read(r); if (!s.Sane() || (me.Seq != 0 && (int)(s.Seq - me.Seq) <= 0)) return; me.Seq = s.Seq; if (me.Got++ == 0) me.From = s.Seq; else me.Long = Math.Max(me.Long, Now - me.Last); me.Last = Now; if (me.P.Id != HostId && !me.Real.Fine(s, Now)) { Log.Few("host: player " + me.P.Id + " says to be where no car can be: not passed on"); return; } if (Math.Abs(s.S - me.Far) > 5000) { me.Far = s.S; me.Moved = Now; } me.Known = true; me.X = s.X; me.Y = s.Y; me.Z = s.Z; s.T = Timed(me, s.T); s.Seq = ++_states; // counted here: whoever gets this player's number next goes on from there
                        var o = Wire.Pack(Wire.Kind.State, w => { w.Write(0ul); w.Write(me.P.Id); s.Write(w); }); bool hits = State.Many(s.Touch) > 0, still = s.Vx * s.Vx + s.Vy * s.Vy + s.Vz * s.Vz < 2500; var nth = me.Nth++; foreach (var x in _seats) if (x != me && (hits || nth % Every(me, x, still) == 0)) Send(o, x); break;
                    }
                case Wire.Kind.Info:
                    {
                        var seq = r.ReadUInt32(); var car = Text.Id(Wire.Str(r)); var stage = Text.Id(Wire.Str(r)); var on = r.ReadBoolean(); var race = r.ReadUInt32(); var fin = r.ReadDouble(); var splits = Player.ReadSplits(r); var hurt = Player.ReadDamage(r); var home = r.ReadBoolean(); var has = r.ReadByte(); var of = r.ReadUInt16(); var who = r.BaseStream.Length - r.BaseStream.Position >= 8 ? r.ReadUInt64() : 0; var near = r.BaseStream.Position < r.BaseStream.Length && r.ReadByte() == 1; if (who != 0 && !me.P.Bot && me.P.Id != HostId) { me.Who = who; if (_out.Contains(Mark(who))) { Kick(me.P.Id); return; } /* removed under an earlier code of this race */ }
                        if (me.InfoSeq != 0 && (int)(seq - me.InfoSeq) <= 0) return; me.InfoSeq = seq; me.P.Car = car; me.P.Stage = stage; me.P.OnStage = on; me.P.Damage = hurt; me.Has = has <= Player.Doubt ? has : (byte)0; me.Near = near; me.Of = of; Judge();
                        if (race == _l.Race && _l.Phase != Phase.Lobby && me.P.Finish < 0 && fin > 0 && fin < 1e8 && Now > _l.Go) { me.P.Finish = fin; me.In = Now; Log.Say("host: player " + me.P.Id + " has finished race " + _l.Race + " in " + (fin / 1000).ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + " s"); } if (race == _l.Race && (_l.Phase == Phase.Racing || _l.Phase == Phase.Results)) { me.P.Splits = splits; if (home && me.P.Finish > 0) me.P.Home = true; } break;
                    }
                case Wire.Kind.Begin: if (me.P.Id == HostId && !Foreign(from)) { var x = r.ReadUInt32(); if (x == _l.Race) Begin(); } break;
                case Wire.Kind.Leave: _seats.Remove(me); Log.Say("host: player " + me.P.Id + " has left"); break;
            }
        }
        /// <summary>With ten cars everybody's every move to everybody would be 81 streams out of the host's line. Only who is near needs all of it: a car further away is small, and is drawn from where it is, how fast it goes and
        /// how it turns, so every second or fourth news does. The same for a car that stands, and for who isn't on the stage. Hits always go to all, and the host's own game, on this PC, hears everything.</summary>
        int Every(Seat of, Seat to, bool still)
        {
            if (to.P.Id == HostId) return 1; if (!to.P.OnStage || still) return 4; if (!to.Known) return 1; double x = of.X - to.X, y = of.Y - to.Y, z = of.Z - to.Z, d = x * x + y * y + z * z; return d < Near * Near ? 1 : d < Mid * Mid ? 2 : 4;
        }
        const double Near = 15000, Mid = 40000; // cm
        /// <summary>A car whose time is seconds off is never drawn by the others. If one stays off, its clock is wrong and not the line: then it is put right by a fixed amount, so that it still moves evenly.</summary>
        double Timed(Seat x, double t)
        {
            var now = Now; var late = now - t - x.Off; if (late > -500 && late < 1500) x.OffSince = -1;
            else if (x.OffSince < 0) x.OffSince = now; else if (now - x.OffSince > 1000) { x.Off = now - t - x.P.Ping / 2; if (Math.Abs(x.Off) < 1000) x.Off = 0; x.OffSince = -1; }
            return t + x.Off;
        }
        byte Free() { byte s = 0; while (_seats.Any(x => x.P.Slot == s)) s++; return s; }
        bool Settled { get { return _l.Phase == Phase.Lobby || _l.Phase == Phase.Results; } }
        /// <summary>One place further to the front; the first one goes to the back.</summary>
        /// <summary>The host drags a player to another place in the starting order. From then on the order is as chosen.</summary>
        public void Place(int id, int slot)
        {
            lock (_lock) { if (!Settled) return; Order = 2; var q = _seats.OrderBy(x => x.P.Slot).ToList(); var i = q.FindIndex(x => x.P.Id == id); if (i < 0) return; var s = q[i]; q.RemoveAt(i); q.Insert(Math.Max(0, Math.Min(q.Count, slot)), s); for (byte k = 0; k < q.Count; k++) q[k].P.Slot = k; Tell(); }
        }
        public void Up(int id)
        {
            lock (_lock) { if (!Settled) return; var q = _seats.OrderBy(x => x.P.Slot).ToList(); var i = q.FindIndex(x => x.P.Id == id); if (i < 0) return; var s = q[i]; q.RemoveAt(i); q.Insert(i == 0 ? q.Count : i - 1, s); for (byte k = 0; k < q.Count; k++) q[k].P.Slot = k; Tell(); }
        }
        /// <summary>What stands on the host's page now. Something else than before: the others wait again until the host has gone there.</summary>
        public void Pick(string stage, string weather = "", string title = "", int metres = 0) { lock (_lock) { stage = Text.Place(stage); _l.Title = stage == "" ? "" : Text.Title(title); _l.Metres = (ushort)Math.Max(0, Math.Min(65535, metres)); weather = Weather.Clean(weather); if (stage != _l.Stage || weather != _l.Weather) _l.Ready = false; _l.Stage = stage; _l.Weather = weather; Judge(); } }
        /// <summary>What a player said about having the stage only counts for the stage that is picked now.</summary>
        void Judge() { var sum = Text.Sum(_l.Stage); foreach (var x in _seats) { x.P.Has = _l.Stage != "" && x.Of == sum && x.P.Id != HostId ? x.Has : (byte)0; x.P.Near = x.Near && x.P.Has == Player.Lacks; } }
        /// <summary>Who can't take part because the stage isn't in their game. The race neither waits for them nor for their finish.</summary>
        public string Without() { lock (_lock) return string.Join(", ", _seats.Where(x => x.P.Out).Select(x => x.P.Name)); }
        public void Go(bool there = true) { lock (_lock) if (_l.Stage != "") { _l.Ready = there; Tell(); } } // false: the host's game could not load it
        static void Fresh(Player p) { p.Finish = -1; p.Splits = Player.NoSplits(); p.Home = false; }
        /// <summary>Everybody to the grid. The order: last race's finishers first, in their order; at first by who joined. Or by lot, or as the host wants it.</summary>
        void Begin()
        {
            byte i = 0; var order = Order; foreach (var x in _seats.OrderBy(x => x.P.Out).ThenBy(x => order == 1 ? _lot.NextDouble() : order == 2 || x.P.Finish < 0 ? (order == 2 ? 0 : double.MaxValue) : x.P.Finish).ThenBy(x => x.P.Slot).ToList()) { x.P.Slot = i++; Fresh(x.P); x.Moved = Now + Lead; }
            _l.Race++; _l.Gap = Gap; _l.Go = Now + Lead; _l.Phase = Phase.Countdown; Log.Say("host: race " + _l.Race + " is called, " + _seats.Count(x => !x.P.Out) + " car(s), " + Lobby.Lap(Laps) + " lap(s) where it goes round, order " + order); Tell();
        }
        public void Start() { lock (_lock) if (_seats.Count > 0) Begin(); }
        public void BackToLobby() { lock (_lock) { _l.Phase = Phase.Lobby; _together = -1; } }
        /// <summary>Why the race can't start yet, or "".</summary>
        public string Waiting() { lock (_lock) return WaitingFor(); }
        string WaitingFor()
        {
            if (_seats.Count == 0) return "Nobody is here yet."; var off = _seats.Where(x => !x.P.OnStage && !x.P.Out).Select(x => x.P.Name).ToList(); if (off.Count > 0) return "Not on a stage yet: " + string.Join(", ", off);
            var host = _seats.FirstOrDefault(x => x.P.Id == HostId); var stage = (host ?? _seats[0]).P.Stage; var other = _seats.Where(x => !x.P.Out && !string.Equals(x.P.Stage, stage, StringComparison.OrdinalIgnoreCase)).Select(x => x.P.Name).ToList(); return other.Count > 0 ? "On another stage than the host: " + string.Join(", ", other) : "";
        }
        void Step()
        {
            var now = Now; foreach (var x in _seats) if (now - x.Seen > (x.Spoke ? Kept : 3000)) Log.Say("host: player " + x.P.Id + " is gone: not a word for " + (int)((now - x.Seen) / 1000) + " s"); _seats.RemoveAll(x => now - x.Seen > (x.Spoke ? Kept : 3000)); foreach (var x in _seats) if (now - x.Seen > Silent) x.P.OnStage = false; var here = _seats.Where(x => now - x.Seen <= Silent && !x.P.Out).ToList();
            var there = here.Any(x => x.P.Id == HostId && x.P.OnStage); if (there && _l.Stage != "") _l.Ready = true; else if (_there && !there) _l.Ready = false; _there = there; /* back in the menu the host may pick another one */ if (_l.Phase == Phase.Countdown && now >= _l.Go) _l.Phase = Phase.Racing;
            var done = here.Where(x => x.P.Finish > 0).ToList(); // all who still drive are in, and at the marshal or back in the menu. Who stands still doesn't hold the others up for ever
            if (_l.Phase == Phase.Racing && done.Count > 0 && here.All(x => x.P.Finish > 0 || now - Math.Max(x.Moved, _l.Go + x.P.Slot * _l.Gap * 1000) > Still) && /* nobody stands still before their own start */ (done.All(x => x.P.Home || !x.P.OnStage) || now - done.Max(x => x.In) > Patience)) { foreach (var x in here) if (x.P.Finish <= 0) Log.Say("host: player " + x.P.Id + " is not waited for: not 50 m further in " + (int)(Still / 1000) + " s"); _l.Phase = Phase.Results; }
            if (_l.Phase == Phase.Racing && done.Count > 0 && now - _waits > 30000) { _waits = now; var on = here.Where(x => x.P.Finish <= 0).ToList(); Log.Say("host: the results wait for " + (on.Count > 0 ? string.Join("; ", on.Select(x => "player " + x.P.Id + (x.P.OnStage ? " at " + (x.Far / 100000).ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + " km" : " in the menu") + ", last got on " + (int)((now - x.Moved) / 1000) + " s ago")) : "who is in to come to a stop")); }
            if (_l.Phase != Phase.Lobby && _seats.All(x => !x.P.OnStage)) { _l.Phase = Phase.Lobby; _together = -1; foreach (var x in _seats) Fresh(x.P); } // all went back to the menu
            if (_l.Phase == Phase.Lobby && Auto && _seats.Count(x => !x.P.Out) > 1 && WaitingFor() == "") { if (_together < 0) _together = now; else if (now - _together > 3000) Begin(); } else if (_l.Phase == Phase.Lobby) _together = -1;
            if (_l.Phase != _was) { _was = _l.Phase; Log.Say("host: race " + _l.Race + " is now " + _was + ", " + here.Count + " player(s) here, " + here.Count(x => x.P.Finish > 0) + " at the finish"); }
            Settle(); var as_ = Bare(); if (!as_.SequenceEqual(_bare)) { _bare = as_; _again = 3; } if (_again > 0 || now - _said >= 400) { if (_again > 0) _again--; Tell(); } /* something new: at once, and twice more, for it may get lost. Otherwise only now and then */ if (now >= _kept) { _kept = now + 1000; var k = new Keep { Host = HostId, Auto = Auto, Order = (byte)Math.Max(0, Math.Min(2, Order)), States = _states, Heir = Keep.Word(Heir), Salt = _salt }; foreach (var x in _seats) if (x.Proof != null) { k.Proofs[x.P.Id] = x.Proof; if (x.Able) k.Able.Add(x.P.Id); } k.Out.AddRange(_out); var o = Wire.Pack(Wire.Kind.Keep, w => { w.Write(0ul); k.Write(w); }); foreach (var x in _seats) Send(o, x); }
        }
        /// <summary>For the log: how each guest's news got here since this was last asked. A guest who sends little has a slow game; one whose news gets lost has a bad line.</summary>
        public string How() { lock (_lock) { var r = string.Join("; ", _seats.Where(x => x.P.Id != HostId).Select(x => { var sent = x.Got > 0 ? x.Seq - x.From + 1 : 0; var s = "player " + x.P.Id + ": ping " + (int)x.P.Ping + " ms" + (x.Got > 1 ? ", sent " + sent + ", lost " + (sent - x.Got) + ", longest wait " + (int)x.Long + " ms" : ""); x.Got = 0; x.Long = 0; return s; })); return r; } }
        Phase _was; double _waits = -1e9;
        byte[] _bare = new byte[0]; int _again; double _said = -1e9; uint _parts; byte[] Bare() { var m = new MemoryStream(); _l.Write(new BinaryWriter(m, Encoding.UTF8), true); return m.ToArray(); }
        void Settle() { _l.Thin = Thin; if (Settled || _l.Phase == Phase.Countdown) _l.Laps = Lobby.Lap(Laps); /* never in the middle of a race */ _l.Players = _seats.Select(x => x.P).ToList(); _l.Code = Code; }
        void Tell() { Settle(); _said = Now; _l.Seq++; var o = Wire.Split(Wire.Pack(Wire.Kind.Lobby, w => { w.Write(0ul); _l.Write(w); }), ++_parts); foreach (var x in _seats) foreach (var p in o) Send(p, x); }
        /// <summary>The host closes the race: the others needn't wait for it to come back.</summary>
        public void Goodbye() { if (_stop) return; var hand = Handing; lock (_lock) for (int i = 0; i < 2; i++) foreach (var x in _seats) Send(Wire.Pack(Wire.Kind.Leave, w => { w.Write(x.Nonce); w.Write((byte)(hand ? 1 : 0)); }), x.At); }
        /// <summary>The host goes, the race stays: the goodbye says that one of the others carries it on. Only where the join-code service has been told the same.</summary>
        public volatile bool Handing;
        /// <summary>How many other players' builds could carry the race on.</summary>
        public int Heirs() { if (Heir == "") return 0; lock (_lock) return _seats.Count(x => x.Able && !x.P.Bot && x.P.Id != HostId && Now - x.Seen <= Silent); }
        public void Dispose() { Goodbye(); Cut(); }
        /// <summary>Gone without a word, as after a crash. For tests.</summary>
        public void Cut() { _stop = true; _s.Close(); _t.Join(500); }
    }

    /// <summary>A bad line, for trying things out: delay with jitter, and lost packets.</summary>
    public class Line { public double Delay, Jitter, Loss; }

    public class Client : IDisposable
    {
        readonly Socket _s; volatile EndPoint _host; readonly Thread _t; volatile bool _stop; readonly object _lock = new object(); volatile string _code; readonly string _name; /// <summary>The race's code, as the host last said it.</summary>
        public string Code { get { return _code; } }
        readonly ulong _nonce; readonly bool _bot;
        ulong _token; uint _seq; double _nextJoin, _nextPing, _nextInfo, _heard, _began = Clock.Ms; readonly Queue<double[]> _pings = new Queue<double[]>(); double _off, _aim, _slid; bool _synced; uint _infos;
        readonly Line _line; readonly Random _rnd = new Random(), _rnd2 = new Random(Environment.TickCount ^ 0x5A5A); /* one for each direction: two threads on one break it, and then nothing gets through */ readonly List<KeyValuePair<double, byte[]>> _out = new List<KeyValuePair<double, byte[]>>(), _in = new List<KeyValuePair<double, byte[]>>();
        public volatile string Error = ""; public int Id = -1; public float Ping; public Lobby Lobby = new Lobby(); readonly Dictionary<int, State> _cars = new Dictionary<int, State>();
        string _car = "", _stage = ""; bool _on; uint _race; double _finish = -1; float[] _splits = Player.NoSplits(); byte[] _hurt = new byte[Player.Hurt]; bool _home;
        /// <summary>Nothing heard for seconds. It keeps knocking and gets its own seat back.</summary>
        public bool Lost { get { return _token != 0 && (Left || Clock.Ms - _heard > 3000); } }
        void Knock() { Send(Wire.Pack(Wire.Kind.Join, w => { w.Write(_nonce); w.Write(_code); w.Write(_name); w.Write(_bot); w.Write((byte)(Id >= 0 && Id < 255 ? Id : _claim)); w.Write(Ticket ?? new byte[16]); })); }
        /// <summary>The ticket for this seat, see Wire.Ticket: the host gives it, and another host gives the seat back for it.</summary>
        public volatile byte[] Ticket; int _claim = 255; public ulong Nonce { get { return _nonce; } }
        /// <summary>What the host last said about carrying the race on; null: nothing, an older host.</summary>
        public volatile Keep Keep;
        /// <summary>The host said goodbye and left the race to the others.</summary>
        public volatile bool Left;
        /// <summary>ms since the host was last heard.</summary>
        public double Quiet { get { return Clock.Ms - _heard; } }
        /// <summary>So long without the host, and it is over. Longer where another player can become the host: that takes its time.</summary>
        public double Patience { get { var k = Keep; return k != null && k.Heir != "" ? 90000 : Server.Kept; } }
        /// <summary>The host is somewhere else from now on: knock there at once, for the same seat.</summary>
        public void Aim(IPEndPoint host) { _host = host; _again = true; }
        volatile bool _again;
        public bool Connected { get { return _token != 0 && Error == ""; } }
        /// <summary>This PC's mark for one race: made from the PC's own number and the race's (the second argument; the first is what this client knocked with). The same under every code of that race, another in every other race, so no host knows a PC again elsewhere.</summary>
        public static Func<ulong, ulong, ulong> Who; ulong _who;
        public Client(IPEndPoint host, string code, string name, bool bot = false, Line line = null, ulong nonce = 0, int claim = 255, byte[] ticket = null)
        {
            if (ticket != null && ticket.Length == 16 && claim >= 0 && claim < 255) { _claim = claim; Ticket = ticket; } Log.Hide(code); _host = host; _code = code; _name = name; _bot = bot; _line = line; _nonce = nonce != 0 ? nonce : Wire.Secret(); _s = Wire.Socket(0, false); _t = Safe.Thread(Run);
        }
        void Raw(byte[] b) { try { _s.SendTo(b, _host); } catch (Exception e) { if (!_stop && !_bot) Log.Few("a packet to the host could not be sent: " + e.GetType().Name, ": " + e.Message); } } // a firewall that says no looks like a host that doesn't answer: the log tells them apart
        void Send(byte[] b) { if (_line == null) { Raw(b); return; } lock (_out) if (_rnd.NextDouble() >= _line.Loss) _out.Add(new KeyValuePair<double, byte[]>(Clock.Ms + _line.Delay + _rnd.NextDouble() * _line.Jitter, b)); }
        static List<byte[]> Due(List<KeyValuePair<double, byte[]>> q) { lock (q) { var now = Clock.Ms; var d = q.Where(x => x.Key <= now).OrderBy(x => x.Key).Select(x => x.Value).ToList(); q.RemoveAll(x => x.Key <= now); return d; } }
        void Run()
        {
            var b = new byte[2048];
            while (!_stop)
            {
                EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = 0; try { n = Wire.Next(_s, b, ref from, _line == null ? 50 : 1); } catch (Exception e) { if (_stop) return; n = 0; if (!Wire.TooLong(e)) { Log.Few("nothing can be received: " + e.GetType().Name, ": " + e.Message); Thread.Sleep(1); } }
                try
                {
                    if (n > 0 && from.Equals(_host)) { var c = new byte[n]; Array.Copy(b, c, n); if (_line == null) Take(c); else lock (_in) if (_rnd2.NextDouble() >= _line.Loss) _in.Add(new KeyValuePair<double, byte[]>(Clock.Ms + _line.Delay + _rnd2.NextDouble() * _line.Jitter, c)); }
                    if (_line != null) { foreach (var x in Due(_in)) Take(x); foreach (var x in Due(_out)) Raw(x); }
                    Step();
                }
                catch (Exception e) { Trace.WriteLine("ACR W2W: " + e); Log.Few("client: " + e.GetType().Name, ": " + e); }
            }
        }
        double _left; bool _gone; /* the log knows that nothing is heard */ double _knock; // after a move to another host: knock until that one answers
        void Step()
        {
            if (Error != "") return; var now = Clock.Ms; if (!_bot && Lost != _gone) { _gone = !_gone; Log.Say(_gone ? "nothing heard from the host for 3 s. Still knocking" : "the host is heard again"); }
            if (_token == 0) { if (now - _began > 12000) { Error = "No answer from the host. Is the address right, and is the port open?"; return; } if (now >= _nextJoin) { _nextJoin = now + 400; Knock(); } return; }
            if (_again) { _again = false; _nextJoin = 0; _knock = now + 8000; } if ((now - _heard > 2000 || now < _knock) && now >= _nextJoin) { _nextJoin = now + (now < _knock ? 300 : 1000); Knock(); }
            if (now - _heard > Patience) { Error = "The connection to the host was lost."; return; }
            if (now >= _nextPing) { _nextPing = now + (_pings.Count < 8 ? 100 : 500); Send(Wire.Pack(Wire.Kind.Ping, w => { w.Write(_token); w.Write(Clock.Ms); w.Write(Ping); })); }
            if (now >= _nextInfo) { _nextInfo = now + 200; lock (_lock) Send(Wire.Pack(Wire.Kind.Info, w => { w.Write(_token); w.Write(++_infos); w.Write(!_on && _pick != "" ? _pick : _car); w.Write(_stage); w.Write(_on); w.Write(_race); w.Write(_finish); foreach (var f in _splits) w.Write(f); w.Write(_hurt); w.Write(_home); w.Write(_has); w.Write(_of); w.Write(_who); w.Write((byte)(_near ? 1 : 0)); })); }
        }
        void Take(byte[] b)
        {
            try
            {
                Wire.Kind k; byte v; var r = Wire.Open(b, b.Length, out k, out v); if (r == null) return;
                if (k == Wire.Kind.Refuse) { if (_token == 0) { var s = Wire.Str(r); Error = s.Length > 200 ? s.Substring(0, 200) : s; } return; }
                if (v != Wire.Version) return; var now = Clock.Ms; if (k != Wire.Kind.Welcome && k != Wire.Kind.Leave && (r.ReadUInt64() != _token || _token == 0)) return; // not from our host, only from something with its address
                lock (_lock) switch (k)
                    {
                        case Wire.Kind.Part: if (_token != 0) Gather(b, r); break;
                        case Wire.Kind.Welcome: if (r.ReadUInt64() == _nonce) { int id = r.ReadByte(); var token = r.ReadUInt64(); _heard = now; if (token != _token) { if (!_bot) Log.Say((_token == 0 ? "the host has let us in: player " : "the host has given the seat anew: player ") + id + ", after " + (int)(now - _began) + " ms"); if (id != Id) _cars.Clear(); Id = id; _token = token; _pieces = null; _piece = 0; _knock = 0; Left = false; } if (r.BaseStream.Length - r.BaseStream.Position >= 16) { var t = r.ReadBytes(16); if (t.Any(x => x != 0)) Ticket = t; } if (r.BaseStream.Length - r.BaseStream.Position >= 8) { var salt = r.ReadUInt64(); var f = Who; _who = f != null && salt != 0 && !_bot ? f(_nonce, salt) : 0; } } break;
                        case Wire.Kind.Leave: if (r.ReadUInt64() == _nonce) { int how = r.BaseStream.Position < r.BaseStream.Length ? r.ReadByte() : 0; /* 1: the race goes on with another host, 2: the host has removed this player */ if (how == 2) Error = "The host has removed you from this race."; else if (how == 3) Error = "The host took a new code and emptied the race. Ask them for the new code."; else if (how == 1 && Patience > Server.Kept) { if (!Left && !_bot) Log.Say("the host has left the race to the others"); Left = true; _left = now; } else Error = "The host has closed the race."; } break;
                        case Wire.Kind.Keep: if (_token != 0) Keep = W2W.Keep.Read(r); break;
                        case Wire.Kind.Pong:
                            {
                                _heard = now; double sent = r.ReadDouble(), host = r.ReadDouble(), trip = now - sent; if (trip < 0 || trip > 5000) return; _pings.Enqueue(new[] { trip, host - (sent + trip / 2) }); while (_pings.Count > 20) _pings.Dequeue();
                                var best = _pings.OrderBy(x => x[0]).First(); _aim = best[1]; Slide(); Ping = (float)_pings.Average(x => x[0]); _synced = _pings.Count >= 3; break; // the quickest round trip tells the time best
                            }
                        case Wire.Kind.Lobby: if (_token != 0) { _heard = now; if (Left && now - _left > 1500) Left = false; /* a host who has left says nothing more. This one still speaks: the goodbye was not its own */ var l = W2W.Lobby.Read(r); if (Lobby.Seq != 0 && (int)(l.Seq - Lobby.Seq) <= 0) return; Lobby = l; if (l.Code != _code && (l.Code.Length == 5 || l.Code.Length == 8) && l.Code.All(c => c >= 'A' && c <= 'Z' || c >= '2' && c <= '9')) { Log.Hide(l.Code); _code = l.Code; if (!_bot) Log.Say("the race has a new code"); } foreach (var gone in _cars.Keys.Where(i => Lobby.Of(i) == null).ToList()) _cars.Remove(gone); } break;
                        case Wire.Kind.State: { int id = r.ReadByte(); var s = State.Read(r); State was; if (_token == 0 || id == Id || !s.Sane()) return; if (_cars.TryGetValue(id, out was) && (int)(s.Seq - was.Seq) <= 0) return; _cars[id] = s; Heard++; break; }
                    }
            }
            catch (Exception) { } // a broken packet: forget it
        }
        byte[][] _pieces; uint _piece; // of which packet, and what has come of it
        /// <summary>A long packet comes in pieces, in any order. Only the newest one counts; when it is whole it is taken like any other.</summary>
        void Gather(byte[] b, BinaryReader r)
        {
            uint number = r.ReadUInt32(); byte kind = r.ReadByte(); int i = r.ReadByte(), all = r.ReadByte(); if (kind != (byte)Wire.Kind.Lobby || all < 2 || all > Wire.Pieces || i >= all || _piece != 0 && (int)(number - _piece) < 0) return;
            if (_piece != number) { _piece = number; _pieces = new byte[all][]; } if (_pieces == null || _pieces.Length != all) return; _pieces[i] = r.ReadBytes(Wire.Piece); if (_pieces.Any(x => x == null)) return;
            var whole = b.Take(12).Concat(_pieces.SelectMany(x => x)).ToArray(); whole[3] = kind; _pieces = null; Take(whole);
        }
        public bool Synced { get { return _synced; } }
        /// <summary>For the log: how often another car's place came in, and how often our own went out.</summary>
        public int Heard, Told;
        /// <summary>A better idea of the host's time comes in slowly, 1 ms in 100: at 150 km/h a step of 10 ms is a jump of 40 cm, for every car.</summary>
        double Slide() { var now = Clock.Ms; double d = _aim - _off, most = (now - _slid) * 0.01; _off = Math.Abs(d) > 50 || _pings.Count < 10 ? _aim : _off + Math.Max(-most, Math.Min(most, d)); _slid = now; return _off; }
        public double HostNow { get { lock (_lock) return Clock.Ms + Slide(); } }
        public double Offset { get { lock (_lock) return Slide(); } }
        /// <summary>s.T is in this PC's clock; it goes out in the host's.</summary>
        public void Move(State s) { if (!Connected || !_synced) return; lock (_lock) { s.T += Slide(); s.Seq = ++_seq; } if (s.Sane()) { Told++; Send(Wire.Pack(Wire.Kind.State, w => { w.Write(_token); s.Write(w); })); } }
        /// <summary>Is the stage the host has picked in this game? What: see Player.Has.</summary>
        public void Have(int what, string stage, bool near = false) { lock (_lock) { _near = near && what == Player.Lacks; _has = (byte)(what >= 0 && what <= Player.Doubt ? what : 0); _of = Text.Sum(stage); } } byte _has; ushort _of; bool _near;
        /// <summary>The car chosen in the menu. Said in place of the car while this player is not on the stage; who has an older build just says nothing there.</summary>
        public void Pick(string car) { lock (_lock) _pick = Text.Id(car); } string _pick = "";
        public void Tell(string car, string stage, bool on, uint race, double finish, float[] splits = null, byte[] damage = null, bool home = false) { lock (_lock) { _hurt = damage != null && damage.Length == Player.Hurt ? damage : new byte[Player.Hurt]; _home = home; _splits = splits != null && splits.Length == Player.Sectors ? splits : Player.NoSplits(); _car = Text.Id(car); _stage = Text.Id(stage); _on = on; _race = race; _finish = finish; } }
        public void Begin() { uint race; lock (_lock) race = Lobby.Race; if (Connected) for (int i = 0; i < 3; i++) Send(Wire.Pack(Wire.Kind.Begin, w => { w.Write(_token); w.Write(race); })); } // three times: the host only takes the first
        public Dictionary<int, State> Cars() { lock (_lock) return new Dictionary<int, State>(_cars); }
        public Lobby Now() { lock (_lock) return Lobby; }
        /// <summary>The game closes: tell the host, without waiting for anything.</summary>
        public int Port { get { return ((IPEndPoint)_s.LocalEndPoint).Port; } } /* the own end of the line to the host */ public void Goodbye() { if (_token != 0) for (int i = 0; i < 2; i++) Raw(Wire.Pack(Wire.Kind.Leave, w => w.Write(_token))); }
        public void Dispose() { if (_token != 0) for (int i = 0; i < 2; i++) Raw(Wire.Pack(Wire.Kind.Leave, w => w.Write(_token))); _stop = true; _s.Close(); _t.Join(500); }
    }
}
