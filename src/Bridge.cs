// Talks to the game's Lua part through two small files that stay open. And the test drivers.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

namespace W2W
{
    /// <summary>What the game says, once per picture. Times are the game's own clock in seconds.</summary>
    public class FromGame { public uint Seq, BeginKey, Race; public double Time, Finish; public bool OnStage; public string Stage = "", Car = ""; public State S; public double Arrived; public float[] Splits = Player.NoSplits(); public byte[] Damage = new byte[Player.Hurt]; public bool Home; /* at the marshal */ public bool Sure = true; /* false: this picture came late or the clock is new, so S.T isn't to be trusted */ }

    /// <summary>How far the game's clock is from ours. One late picture (the game stuttered) must not move it: every car would jump. When it goes back to 0 it is a new clock at once;
    /// when it stays behind (the game lost time while it loaded) a dozen pictures say so. Small corrections come in slowly, 1 ms in 100, because each one moves every car.</summary>
    public class GameClock
    {
        public double Off; public bool Sure; readonly Queue<double[]> _seen = new Queue<double[]>(); double _game, _at; const int Few = 12; const double Step = 60;
        public double Take(double now, double game)
        {
            var d = now - game; if (_seen.Count == 0 || game < _game - 1) { _seen.Clear(); Off = d; } _game = game; _seen.Enqueue(new[] { now, d }); while (now - _seen.Peek()[0] > 3000) _seen.Dequeue();
            if (_seen.Count >= Few && _seen.Skip(_seen.Count - Few).Min(x => x[1]) > Off + Step) { while (_seen.Count > Few) _seen.Dequeue(); Off = _seen.Min(x => x[1]); }
            var low = _seen.Min(x => x[1]); if (low < Off - Step) Off = low; else if (low <= Off + Step) { var most = Math.Max(0, now - _at) * 0.01; Off += Math.Max(-most, Math.Min(most, low - Off)); }
            _at = now; Sure = _seen.Count >= 3 && d - Off < 250; return Off;
        }
    }

    public class Bridge : IDisposable
    {
        public const int OutSize = 352, InSize = 3072; readonly FileStream _out, _in; readonly byte[] _b = new byte[OutSize]; uint _seen, _seq;
        readonly GameClock _clock = new GameClock(); double _last = -1e9; public readonly string Dir;
        public Bridge(string dir)
        {
            Dir = dir; Directory.CreateDirectory(dir); _out = Open("out.bin", OutSize); _in = Open("in.bin", InSize);
        }
        FileStream Open(string n, int size) { var f = new FileStream(Path.Combine(Dir, n), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.ReadWrite | FileShare.Delete, 1); f.SetLength(size); f.Position = 0; f.Write(new byte[size], 0, size); f.Flush(); return f; }
        static string Str(byte[] b, int at, int n) { int e = at; while (e < at + n && b[e] != 0) e++; return Encoding.UTF8.GetString(b, at, e - at); }
        public int Pictures; // for the log: how often the game has spoken
        public bool GameThere { get { return Clock.Ms - _last < 16000; } } // the game can stand still for 15 s while it loads: with 2 s that ended a race that had just begun
        /// <summary>null when there is nothing new. The number stands at both ends: when they differ the game was just writing.</summary>
        public FromGame Read()
        {
            _out.Position = 0; int n = 0, k; while (n < OutSize && (k = _out.Read(_b, n, OutSize - n)) > 0) n += k; if (n < OutSize) return null;
            var seq = BitConverter.ToUInt32(_b, 0); if (seq == 0 || seq == _seen || BitConverter.ToUInt32(_b, OutSize - 4) != seq) return null; _seen = seq; Pictures++; var now = Clock.Ms; _last = now;
            var g = new FromGame { Seq = seq, Arrived = now, Time = BitConverter.ToDouble(_b, 4), OnStage = _b[12] == 1, BeginKey = BitConverter.ToUInt32(_b, 13), Race = BitConverter.ToUInt32(_b, 17), Finish = BitConverter.ToDouble(_b, 21), Stage = Text.Id(Str(_b, 29, 64)), Car = Text.Id(Str(_b, 93, 64)) };
            var f = new float[State.Count]; for (int i = 0; i < State.Count; i++) f[i] = BitConverter.ToSingle(_b, 157 + i * 4); g.S.Set(f); for (int i = 0; i < Player.Sectors; i++) g.Splits[i] = BitConverter.ToSingle(_b, 157 + (State.Count + i) * 4); Array.Copy(_b, 253, g.Damage, 0, Player.Hurt); g.Home = _b[285] == 1; g.S.Live = new byte[State.LiveSize]; Array.Copy(_b, 286, g.S.Live, 0, State.LiveSize); g.S.Touch = State.Hits(_b, 306, 0); // 348 of 352 are used, and the number at the end
            // the game's clock against ours: the quickest answer of the last seconds is the truest
            g.S.T = g.Time * 1000 + _clock.Take(now, g.Time * 1000); g.Sure = _clock.Sure; return g;
        }
        /// <summary>Our clock to the game's, in seconds.</summary>
        public double ToGame(double ms) { return (ms - _clock.Off) / 1000; }
        static void Str(BinaryWriter w, string s, int n) { var b = Encoding.UTF8.GetBytes(s); var r = new byte[n]; Array.Copy(b, r, Math.Min(b.Length, n - 1)); w.Write(r); }
        public static byte[] Frame(uint seq, Client c, bool host, string note, Func<double, double> game)
        {
            var m = new MemoryStream(new byte[InSize]); var w = new BinaryWriter(m); var l = c == null ? new Lobby() : c.Now(); bool on = c != null && c.Connected; var me = on ? l.Of(c.Id) : null; double off = on ? c.Offset : 0; Func<double, double> t = h => game(h - off);
            w.Write(seq); w.Write((byte)(on && me != null ? 1 : 0)); w.Write((byte)l.Phase); w.Write((byte)((host ? 1 : 0) | (me == null ? 0 : me.Id) << 1)); /* and who we are: contact.lua must know it */ w.Write((byte)(me == null ? 0 : me.Slot)); w.Write((byte)l.Players.Count); w.Write(l.Laps); w.Write(l.Race); w.Write(on ? t(l.Go) : 0.0); w.Write(l.Gap); w.Write(me == null ? -1.0 : me.Finish); Str(w, me == null ? "" : me.Name, 24); Str(w, note, 96); foreach (var f in me == null ? Player.NoSplits() : me.Splits) w.Write(f); w.Write(on ? c.Ping : 0f); // this player's own line to the host, in ms: for the list beside the road
            var cars = on ? c.Cars() : new Dictionary<int, State>();
            foreach (var p in l.Players.Where(p => me != null && p.Id != me.Id).Take(Wire.Most - 1)) { State s; bool has = cars.TryGetValue(p.Id, out s) && p.OnStage && string.Equals(p.Stage, me.Stage, StringComparison.OrdinalIgnoreCase); w.Write((byte)(has ? 2 : 1)); w.Write(p.Id); w.Write(p.Slot); w.Write(s.Flags); Str(w, p.Name, 24); Str(w, p.Car, 64); w.Write(p.Finish); w.Write(p.Ping); w.Write(s.Seq); w.Write(has ? t(s.T) : 0.0); foreach (var f in s.Floats()) w.Write(f); foreach (var f in p.Splits) w.Write(f); w.Write(p.Damage); w.Write((byte)(p.Home ? 1 : 0)); w.Write(s.Live ?? State.NoLive); w.Write(State.Hits(s.Touch, 0, State.TouchSize)); }
            w.Flush(); m.Position = InSize - 4; w.Write(seq); w.Flush(); return m.ToArray();
        }
        public void Write(Client c, bool host, string note) { if (++_seq == 0) _seq = 1; var b = Frame(_seq, c, host, note, ToGame); _in.Position = 0; _in.Write(b, 0, b.Length); _in.Flush(); }
        /// <summary>The road the game wrote down: a point every 3 m, in cm. Null when it isn't whole or is another stage's.</summary>
        public Road Road(string stage) { return W2W.Road.Load(Path.Combine(Dir, "road.txt"), stage); }
        public void Clear() { lock (_in) { _in.Position = 0; _in.Write(new byte[InSize], 0, InSize); _in.Flush(); } }
        public void Dispose() { try { _in.Position = 0; _in.Write(new byte[InSize], 0, InSize); _in.Flush(); } catch (IOException) { } _in.Dispose(); _out.Dispose(); }
    }

    public class Road
    {
        public string Stage; public double Line, Finish; public double[] Marks = new double[0]; /* where the sectors end */ public List<double[]> P = new List<double[]>(); // cm
        public static Road Load(string file, string stage)
        {
            try
            {
                if (!File.Exists(file)) return null; string[] l; using (var f = new StreamReader(new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))) l = f.ReadToEnd().Replace("\r", "").TrimEnd('\n').Split('\n'); if (l.Length < 100 || l[l.Length - 1] != "end") return null;
                var i = System.Globalization.CultureInfo.InvariantCulture; var h = l[0].Split(' '); if (h[0].Replace('~', ' ') != stage) return null; var r = new Road { Stage = stage, Line = double.Parse(h[1], i), Finish = double.Parse(h[2], i), Marks = h.Skip(3).Select(x => double.Parse(x, i)).ToArray() }; for (int k = 1; k < l.Length - 1; k++) r.P.Add(l[k].Split(' ').Select(x => double.Parse(x, i)).ToArray()); return r.P.All(x => x.Length >= 3) ? r : null;
            }
            catch (Exception) { return null; } // half written, or not a road at all: a test driver's thread must not end over it
        }
        public double[] At(double s) { var i = Math.Max(0, Math.Min(P.Count - 1.001, s / 300)); int k = (int)i; var t = i - k; return new[] { P[k][0] + (P[k + 1][0] - P[k][0]) * t, P[k][1] + (P[k + 1][1] - P[k][1]) * t, P[k][2] + (P[k + 1][2] - P[k][2]) * t }; }
        public double Heading(double s, double reach = 400) { var a = At(s - reach); var b = At(s + reach); return Math.Atan2(b[1] - a[1], b[0] - a[0]); }
        public double Bend(double s) { var d = Heading(s + 500) - Heading(s - 500); return Math.Abs(Math.IEEERemainder(d, 2 * Math.PI)) / 1000; } // 1/cm
    }

    /// <summary>A test driver: another player over a real connection, only without a person. It keeps to its own side of the road.</summary>
    public class Bot : IDisposable
    {
        readonly Client _c; readonly System.Threading.Thread _t; volatile bool _stop; readonly Func<FromGame> _game; readonly Func<string, Road> _road; readonly double _pace, _lane; readonly int _n, _all; /* which of the three kinds of driver, and which of all */ readonly string _car; readonly bool _echo;
        public Client Client { get { return _c; } }
        public Bot(System.Net.IPEndPoint host, string code, int n, Line line, Func<FromGame> game, Func<string, Road> road, bool echo = false)
        {
            _all = n; _n = n % 3; _lane = new[] { -130.0, 130.0, 0.0 }[_n]; _game = game; _road = road; _pace = new[] { 1.0, 0.93, 1.07 }[n % 3]; _car = new[] { "SkodaFabiaRSRally2/SkodaFabiaRSRally2", "LanciaDeltaS4Evo2GroupS/LanciaDeltaS4Evo2GroupS", "SubaruImprezaS3/SubaruImprezaS3" }[n % 3];
            _echo = echo; _c = new Client(host, code, "Test driver " + (n + 1), true, line); if (echo) _t = Safe.Thread(Echo); else _t = Safe.Thread(Run);
        }
        /// <summary>Where a grid place is on the road, in cm along it, and how far to the side. The same sums as in the game's part: 9 m from one to the next, less where the road before the line is too short for so many cars.</summary>
        public static double[] Grid(Road r, int slot, int cars) { return new[] { Math.Max(500, r.Line - 1200 - slot * Math.Max(250, Math.Min(900, (r.Line - 1700) / Math.Max(1, cars - 1)))), slot % 2 == 0 ? -90.0 : 90.0 }; }
        /// <summary>Drives what the host drove 2, 4, 6 and so on seconds ago, picture by picture, in the same car: real motion, to see how it looks from outside.</summary>
        void Echo()
        {
            var late = 2000.0 * (_all + 1); var q = new Queue<FromGame>(); uint seen = 0; double heard = Clock.Ms;
            while (!_stop)
            {
                System.Threading.Thread.Sleep(2); var now = Clock.Ms; var g = _game(); if (g != null && g.Seq != seen) { seen = g.Seq; q.Enqueue(g); }
                while (q.Count > 0 && (q.Peek().Sure ? q.Peek().S.T : q.Peek().Arrived) + late <= now)
                {
                    g = q.Dequeue(); heard = now; g.S.Touch = null; /* its hits were the host's, not ours */ var l = _c.Now(); bool same = l.Race == g.Race && l.Phase != Phase.Lobby; _c.Tell(g.Car, g.Stage, g.OnStage, l.Race, same && g.Finish > 0 ? g.Finish + late : -1, same ? g.Splits.Select(x => x > 0 ? x + (float)late / 1000 : -1).ToArray() : null, g.Damage, same && g.Home);
                    if (g.OnStage && g.Sure) { var o = g.S; o.T += late; _c.Move(o); }
                }
                if (now - heard > 16000) _c.Tell("", "", false, 0, -1);
            }
        }
        void Run()
        {
            Road road = null; double s = 0, v = 0, side = 0, lane = _lane, slide = 0, rev = 1700, gas = 0, last = Clock.Ms, fin = -1, yaw0 = 0, drift = 0, spin = 0, tilt = 0, bend = 0, again = 0; var contact = new Contact(); contact.Me = -1; uint race = 0; string stage = ""; var splits = Player.NoSplits();
            while (!_stop)
            {
                System.Threading.Thread.Sleep(16); var now = Clock.Ms; var dt = Math.Min(0.05, (now - last) / 1000); last = now; if (dt <= 0) continue; var g = _game(); bool on = g != null && g.OnStage && g.Stage != "";
                if (on && (road == null || g.Stage != stage)) { road = _road(g.Stage); stage = g.Stage; if (road != null) { s = road.Line + 1500 + _all * 900; side = _lane; v = 0; contact.Calm(now / 1000); } } if (!on) road = null;
                var l = _c.Now(); var me = l.Of(_c.Id); if (road == null || me == null) { _c.Tell(_car, stage, false, l.Race, -1); continue; }
                if (l.Phase == Phase.Countdown && now > again) { again = now + 400; road = _road(stage) ?? road; } // a circuit is as long as the host has given it laps, and the game lays it out anew a moment after the race is called
                if (l.Race != race) { race = l.Race; road = _road(stage) ?? road; fin = -1; splits = Player.NoSplits(); var p = Grid(road, me.Slot, l.Players.Count); s = p[0]; side = p[1]; v = 0; yaw0 = 0; drift = 0; spin = 0; tilt = 0; contact.Calm(now / 1000); }
                double go = l.Go + me.Slot * l.Gap * 1000, h = _c.HostNow, want = 0, end = 6000 - _all * 600;
                if (l.Phase != Phase.Lobby && h >= go + 350 && s < road.Finish + end) { want = 3300 * _pace; for (double a = 0; a < 9000; a += 500) { var b = road.Bend(s + a); if (b > 1e-6) want = Math.Min(want, Math.Sqrt(Math.Pow(Math.Sqrt(620 * _pace / b), 2) + 2 * 500 * a)); } }
                foreach (var o_ in _c.Cars().Values) // the cars are solid: stay behind a slower one until there is room beside it
                {
                    var gap = o_.S - s; if (gap <= 0 || gap > 1500 + v * 1.5) continue; var q = road.At(o_.S); var a = road.Heading(o_.S, 250); var at = (o_.Y - q[1]) * Math.Cos(a) - (o_.X - q[0]) * Math.Sin(a); if (Math.Abs(at) > 500) continue;
                    if (gap < 1500 + v * 0.5) lane = at > 0 ? at - 230 : at + 230; if (Math.Abs(at - side) < 210) want = Math.Min(want, Math.Max(0, Math.Sqrt(o_.Vx * o_.Vx + o_.Vy * o_.Vy) + (gap - 700) * 0.8));
                }
                double turning = 0; var acc = Math.Max(-700, Math.Min(380, (want - v) * 3)); v = Math.Max(v < 0 ? v : 0, v + acc * dt);
                if (h >= go || l.Phase == Phase.Lobby) // knocked by another car: along the road it is slower or faster for it, across the road it slides until the tyres have caught it
                {
                    var q = road.At(s); double a = road.Heading(s, 250), c0 = Math.Cos(a), n0 = Math.Sin(a);
                    var w0 = bend + spin * Math.PI / 180; var b = new Body { X = q[0] - n0 * side, Y = q[1] + c0 * side, Yaw = a * 180 / Math.PI - 90 + slide + tilt, Vx = v * c0 - drift * n0, Vy = v * n0 + drift * c0, W = w0 };
                    contact.Me = _c.Id; if (contact.Step(b, q[2], _c.Cars(), now / 1000, dt)) { v = Math.Max(-1500, b.Vx * c0 + b.Vy * n0); drift = b.Vy * c0 - b.Vx * n0; spin = Math.Max(-300, Math.Min(300, spin + (b.W - w0) * 180 / Math.PI)); }
                    var lean = tilt; tilt += spin * dt; spin -= Math.Sign(spin) * Math.Min(Math.Abs(spin), 250 * dt); if (spin == 0) tilt *= Math.Exp(-dt / 0.8); lean = (tilt - lean) / dt; turning = lean;
                    drift -= Math.Sign(drift) * Math.Min(Math.Abs(drift), 900 * dt); side += drift * dt; if (Math.Abs(side) > 420) { side = Math.Sign(side) * 420; drift = 0; }
                }
                s += v * dt; if (s > road.Finish + end) v = 0; if (v > 100 || lane != _lane) side += Math.Max(-60 * dt, Math.Min(60 * dt, lane - side)); lane = _lane; if (fin < 0 && l.Phase != Phase.Lobby && s >= road.Finish) fin = h - go; if (l.Phase != Phase.Lobby && h > go) for (int i = 0; i < Player.Sectors && i < road.Marks.Length; i++) if (splits[i] < 0 && s >= road.Marks[i]) splits[i] = (float)((h - go) / 1000);
                var x = road.At(s); var yaw = road.Heading(s, 250); var turn = yaw0 == 0 || dt <= 0 ? 0 : Math.IEEERemainder(yaw - yaw0, 2 * Math.PI) / dt; yaw0 = yaw; bend = turn; var was = slide; slide += (Math.Max(-22, Math.Min(22, turn * 180 / Math.PI * 0.7)) * Math.Min(1, v / 1200) - slide) * Math.Min(1, dt * 4); var up = Math.Atan2(road.At(s + 135)[2] - road.At(s - 135)[2], 270); double c = Math.Cos(yaw), n = Math.Sin(yaw), deg = 180 / Math.PI;
                double kmh = v * 0.036, low = 0; int gear = 0; var tops = new[] { 55.0, 85, 115, 145, 250 }; while (gear < 4 && kmh > tops[gear]) low = tops[gear++]; var rpm = kmh < 3 ? 1700 : Math.Max(1700, 7300 * kmh / tops[gear]); rev += (rpm - rev) * Math.Min(1, dt * 9); gas += ((acc > 20 ? 1 : 0) - gas) * Math.Min(1, dt * 6);
                var o = new State { T = now, Flags = 1, Touch = contact.Touch(now / 1000) }; o.Set(new[] { x[0] - n * side, x[1] + c * side, x[2], 0, yaw * deg - 90 + slide + tilt, -up * deg, v * c - drift * n, v * n + drift * c, v * Math.Sin(up), acc * c - v * turn * n, acc * n + v * turn * c, turn * deg + (slide - was) / dt + turning, v < 50 ? 0 : Math.Max(-30, Math.Min(30, Math.Atan(turn * 260 / v) * deg - slide)), s, rev, gas, acc < -150 ? 1 : 0, _n % 2 }.Select(q => (float)q).ToArray());
                _c.Tell(_car, stage, true, race, fin, (float[])splits.Clone(), null, fin > 0 && v < 1); _c.Move(o);
            }
        }
        public void Dispose() { _stop = true; _t.Join(500); _c.Dispose(); }
    }
}
