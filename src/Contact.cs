// How the test drivers' cars are hit: the same sums as game/ACR W2W/Scripts/contact.lua (and motion.lua) has for the players' cars, with the same numbers. Change both together.
// Centimetres, degrees and seconds; a car drives along its Y. See contact.lua for the why.
using System;
using System.Collections.Generic;

namespace W2W
{
    public class Body { public double X, Y, Yaw, Vx, Vy, W /* rad/s */, Hx = 88, Hy = 217, M = 1150; }

    public class Contact
    {
        public const double Bounce = 0.15, Rub = 0.4, Apart = 100, Pull = 3, High = 110, Round = 0.8, CutX = 28, CutY = 36, Big = 120, Least = 60, Skew = 0.02, Wait = 0.25; public static bool Turn = false; // must be the same as TURN in contact.lua
        static double Rad(double d) { return d * Math.PI / 180; }
        static double Clamp(double v, double a, double b) { return v < a ? a : v > b ? b : v; }
        static double Reach(Body b, double a) { a = Math.Abs(a); var s = Math.Sqrt(Math.Max(0, 1 - a * a)); return Math.Max(a * b.Hx + s * (b.Hy - CutY), a * (b.Hx - CutX) + s * b.Hy); }
        static readonly double[,] Axes = { { 1, 0 }, { 0, 1 }, { 0.789, 0.614 }, { -0.789, 0.614 } }, Corner = { { 1, 1, 0, 1 }, { 1, 1, 1, 0 }, { -1, 1, 1, 0 }, { -1, 1, 0, 1 }, { -1, -1, 0, 1 }, { -1, -1, 1, 0 }, { 1, -1, 1, 0 }, { 1, -1, 0, 1 } };
        /// <summary>How deep two cars are in each other (0 or less: not at all), and the way from A to B.</summary>
        public static double[] Meet(Body A, Body B)
        {
            double dx = B.X - A.X, dy = B.Y - A.Y, ca = Math.Cos(Rad(A.Yaw)), sa = Math.Sin(Rad(A.Yaw)), cb = Math.Cos(Rad(B.Yaw)), sb = Math.Sin(Rad(B.Yaw)), best = 1e9, deep = 1e9, nx = 0, ny = 0; double[] X = new double[8], Y = new double[8], T = new double[8];
            for (int i = 0; i < 8; i++)
            {
                double c = i < 4 ? ca : cb, s = i < 4 ? sa : sb, ax = Axes[i % 4, 0] * c - Axes[i % 4, 1] * s, ay = Axes[i % 4, 0] * s + Axes[i % 4, 1] * c, d = dx * ax + dy * ay; if (d < 0) { ax = -ax; ay = -ay; d = -d; }
                var over = Reach(A, ax * ca + ay * sa) + Reach(B, ax * cb + ay * sb) - d; if (over <= 0) { if (deep > 0 || over < deep) { deep = over; nx = ax; ny = ay; } }
                else if (deep > 0) { X[i] = ax; Y[i] = ay; T[i] = over / (200 + Math.Max(0, (A.Vx - B.Vx) * ax + (A.Vy - B.Vy) * ay)); best = Math.Min(best, T[i]); }
            }
            if (deep <= 0) return new[] { deep, nx, ny }; nx = ny = 0; for (int i = 0; i < 8; i++) { var w = 1 - (T[i] - best) / (best * 0.25 + 0.012); if (w > 0) { nx += X[i] * w; ny += Y[i] * w; } }
            var l = Math.Sqrt(nx * nx + ny * ny); if (l < 0.01) { nx = 1; ny = 0; l = 1; } nx /= l; ny /= l; return new[] { Reach(A, nx * ca + ny * sa) + Reach(B, nx * cb + ny * sb) - dx * nx - dy * ny, nx, ny };
        }
        /// <summary>The middle of what two outlines share, B moved by sx, sy; null when they share nothing.</summary>
        public static double[] Spot(Body A, Body B, double sx, double sy)
        {
            var p = new List<double[]>(); double c = Math.Cos(Rad(A.Yaw)), s = Math.Sin(Rad(A.Yaw)), bx = B.X - A.X + sx, by = B.Y - A.Y + sy; for (int i = 0; i < 8; i++) { double x = Corner[i, 0] * (A.Hx - Corner[i, 2] * CutX), y = Corner[i, 1] * (A.Hy - Corner[i, 3] * CutY); p.Add(new[] { x * c - y * s, x * s + y * c }); }
            c = Math.Cos(Rad(B.Yaw)); s = Math.Sin(Rad(B.Yaw));
            for (int i = 0; i < 8; i++)
            {
                int k = i % 4, f = i < 4 ? 1 : -1; double ax = f * (Axes[k, 0] * c - Axes[k, 1] * s), ay = f * (Axes[k, 0] * s + Axes[k, 1] * c), h = Reach(B, ax * c + ay * s) + bx * ax + by * ay; var q = new List<double[]>();
                for (int j = 0; j < p.Count; j++) { var a = p[(j + p.Count - 1) % p.Count]; var b = p[j]; double d1 = a[0] * ax + a[1] * ay - h, d2 = b[0] * ax + b[1] * ay - h; if ((d1 <= 0) != (d2 <= 0)) { var t = d1 / (d1 - d2); q.Add(new[] { a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t }); } if (d2 <= 0) q.Add(b); }
                p = q; if (p.Count == 0) return null;
            }
            double area = 0, gx = 0, gy = 0; for (int j = 0; j < p.Count; j++) { var a = p[j]; var b = p[(j + 1) % p.Count]; var w = a[0] * b[1] - b[0] * a[1]; area += w; gx += (a[0] + b[0]) * w; gy += (a[1] + b[1]) * w; }
            if (Math.Abs(area) < 1) { gx = gy = 0; foreach (var a in p) { gx += a[0]; gy += a[1]; } return new[] { A.X + gx / p.Count, A.Y + gy / p.Count }; } return new[] { A.X + gx / (3 * area), A.Y + gy / (3 * area) };
        }
        static double Lazy(Body b) { return Turn ? 12 / (b.M * Round * 4 * (b.Hx * b.Hx + b.Hy * b.Hy)) : 0; }
        /// <summary>One hit: the change of speed and turning for A and for B; null when they part already.</summary>
        public static double[] Hit(Body A, Body B, double x, double y, double nx, double ny, double apart)
        {
            double ax = x - A.X, ay = y - A.Y, bx = x - B.X, by = y - B.Y, ia = Lazy(A), ib = Lazy(B), ma = 1 / A.M, mb = 1 / B.M, rx = B.Vx - B.W * by - A.Vx + A.W * ay, ry = B.Vy + B.W * bx - A.Vy - A.W * ax, vn = rx * nx + ry * ny, want = Math.Max(vn < -100 ? -Bounce * vn : 0, apart); if (vn >= want) return null;
            double an = ax * ny - ay * nx, bn = bx * ny - by * nx, j = (want - vn) / (ma + mb + an * an * ia + bn * bn * ib), tx = -ny, ty = nx, vt = rx * tx + ry * ty; vt = vt > 0 ? Math.Max(0, vt - 40) : Math.Min(0, vt + 40);
            double at = ax * ty - ay * tx, bt = bx * ty - by * tx, f = Clamp(-vt / (ma + mb + at * at * ia + bt * bt * ib), -Rub * j, Rub * j), jx = nx * j + tx * f, jy = ny * j + ty * f; return new[] { -jx * ma, -jy * ma, -(ax * jy - ay * jx) * ia, jx * mb, jy * mb, (bx * jy - by * jx) * ib };
        }

        // ---- the same hit on both PCs: see contact.lua for the why, and for what the bytes are
        const double Open = 50, Last = 0.05, Span = 0.2, Near = 0.15, TellFor = 0.5, WaitFor = 0.3, LeastFix = 8, Gap = 15, Kg = 200, Weight = 1150; const int Ask = 1, Yes = 2, No = 3, Saw = 4;
        class Knock { public int N, Of, What; public double T, Till, X, Y, Said = -9; public bool Fixed; public Knock Asked, Mine, Took; /* the hit of ours that this one of theirs has become, and what of it came from them */ public double Fx, Fy, Fast; public bool Done; }
        class Pair { public State Last; public bool Known, Ghost = true, Theirs, Pass, Close; /* so near that it matters whether they are solid */ public double At = -9, Jumped = -9, SideX, SideY; public List<double[]> Kicks = new List<double[]>(), Small = new List<double[]>(); public List<Knock> Hits = new List<Knock>(), Asks = new List<Knock>(); public Knock Now; public List<double[]> Past = new List<double[]>(); }
        readonly Dictionary<int, Pair> _pairs = new Dictionary<int, Pair>(); double _calm = -9; readonly List<double[]> _mine = new List<double[]>(); int _number = new Random().Next(256);
        /// <summary>The number of this player. Of two the lower one is the referee.</summary>
        public int Me = -1; int Next() { return _number = (_number + 1) % 256; }
        /// <summary>This car was just put somewhere: nobody is hit until it is clear of everybody.</summary>
        public void Calm(double now) { _calm = now; }
        static double[] WasAt(List<double[]> l, double t) { double[] b = null; foreach (var p in l) if (p[0] <= t && (b == null || p[0] > b[0])) b = p; if (b == null || t - b[0] > 0.25) return null; var d = t - b[0]; return new[] { t, b[1] + b[4] * d, b[2] + b[5] * d, b[3], b[4], b[5] }; }
        static void Keep(List<double[]> l, double t, double x, double y, double yaw, double vx, double vy) { if (l.Count > 0 && t < l[l.Count - 1][0]) l.Clear(); l.Add(new[] { t, x, y, yaw, vx, vy }); if (l.Count > 64) l.RemoveAt(0); }
        /// <summary>Were they that close? How fast they closed in, or less than 0 when not.</summary>
        double Truth(Pair k, double t, Body a)
        {
            var p = WasAt(_mine, t - 0.03); var q = WasAt(k.Past, t - 0.03); if (p == null || q == null || Math.Abs(p[1] - q[1]) + Math.Abs(p[2] - q[2]) > 1500) return -1;
            var m = Meet(new Body { X = p[1], Y = p[2], Yaw = p[3], Vx = p[4], Vy = p[5], Hx = a.Hx, Hy = a.Hy }, new Body { X = q[1], Y = q[2], Yaw = q[3], Vx = q[4], Vy = q[5] }); double rx = p[4] - q[4], ry = p[5] - q[5]; return -m[0] < Gap + Math.Max(0, rx * m[1] + ry * m[2]) * 0.08 ? Math.Sqrt(rx * rx + ry * ry) : -1;
        }
        void Felt(Pair k, double t, double x, double y)
        {
            var h = k.Now; var size = x * x + y * y; if (h != null && (t < h.T || t > h.T + Span)) k.Now = h = null;
            if (h != null) { h.X += x; h.Y += y; if (size > Math.Pow(LeastFix * 2 * Weight, 2)) { h.Till = Math.Max(h.Till, Math.Min(t + Last, h.T + Span)); if (h.What != 0) h.Said = t; if (h.Asked != null) h.Asked.Done = false; } return; }
            if (size > Math.Pow(Open * Weight, 2)) { k.Now = h = new Knock { N = Next(), T = t, Till = t + Last, X = x, Y = y, Said = t }; k.Hits.Add(h); return; } k.Small.Add(new[] { t, x, y });
        }
        static void Add(Pair k, Knock h) { k.Hits.Add(h); if (k.Now == null || h.T > k.Now.T + Span) k.Now = h; }
        static void Fit(ref double x, ref double y, double fast, double ma, double mb) { double most = (fast * 1.35 + 80) / (1 / ma + 1 / mb), l = Math.Sqrt(x * x + y * y); if (l > most) { x *= most / l; y *= most / l; } }
        /// <summary>Between this car and one other: hears what they say, answers, and puts this car right.</summary>
        bool Agree(Pair k, int id, Body a, double now, bool calm)
        {
            var s = k.Last; var judge = Me < id; double dx = 0, dy = 0; k.Hits.RemoveAll(h => now - h.T > 1.5 || now < h.T - 1); k.Asks.RemoveAll(h => now - h.T > 1.5 || now < h.T - 1); k.Small.RemoveAll(h => now - h[0] > 1 || now < h[0] - 1);
            var w = State.Hits(s.Touch, 0, 0); k.Theirs = State.Ghost(w, Me);
            for (int i = 0; i < State.Many(w); i++) /* the upper bits of that byte are ghosts, of players 8 and up */
            {
                int at = 2 + i * State.TouchOne, what = w[at + 2]; if (w[at] != Me || (judge ? what != Ask : what != Yes && what != No && what != Saw)) continue; double t = s.T / 1000 - BitConverter.ToUInt16(w, at + 4) / 1000.0, x = BitConverter.ToInt16(w, at + 6) * Kg, y = BitConverter.ToInt16(w, at + 8) * Kg;
                var old = k.Asks.Find(q => q.N == w[at + 1] && Math.Abs(q.T - t) < 0.5); if (old != null) { if (old.X != x || old.Y != y || old.What != what) { old.X = x; old.Y = y; if (old.What == what && old.Took != null) { double fx = -x, fy = -y; Fit(ref fx, ref fy, old.Fast, a.M, Weight); old.Took.X += fx - old.Fx; old.Took.Y += fy - old.Fy; dx += (fx - old.Fx) / a.M; dy += (fy - old.Fy) / a.M; old.Fx = fx; old.Fy = fy; } else if (!judge) old.Done = false; old.What = what; } } else if (now - t < 1.2 && k.Asks.Count < 8) k.Asks.Add(new Knock { N = w[at + 1], What = what, Of = w[at + 3], T = t, X = x, Y = y });
            }
            foreach (var q in k.Asks)
            {
                if (q.Done) continue; Knock h = q.Mine; if (h == null) foreach (var m in k.Hits) if (m.What != No && !(judge && m.Of != 0) && !m.Fixed && Math.Abs(m.T - q.T) < Near && m.X * q.X + m.Y * q.Y < 0 && (h == null || Math.Abs(m.T - q.T) < Math.Abs(h.T - q.T))) h = m;
                if (h != null && now < h.Till && now >= h.T || h == null && q.What == Saw && calm) continue; if (h != null && q.What == Saw) { q.Done = true; continue; } double sx = 0, sy = 0; foreach (var m in k.Small) if (Math.Abs(m[0] - q.T) < 0.12) { sx += m[1]; sy += m[2]; }
                double fast = calm || k.Ghost ? -1 : Truth(k, q.T, a), x = -q.X, y = -q.Y; if (fast >= 0) Fit(ref x, ref y, fast, a.M, Weight);
                if (h == null && fast >= 0 && (q.What == Saw || judge && sx * q.X + sy * q.Y >= -0.2 * (q.X * q.X + q.Y * q.Y))) // they have had it before we did: then we have it now, all of it
                {
                    q.Done = true; q.Fx = x; q.Fy = y; q.Fast = fast; q.Took = new Knock { N = Next(), T = q.T, Till = Math.Max(q.T, Math.Min(now + Last, q.T + Span)), X = x, Y = y, Of = q.N, Said = now }; if (!judge) q.Mine = q.Took; Add(k, q.Took); dx += (x - sx) / a.M; dy += (y - sy) / a.M; continue;
                }
                if (q.What == Saw) continue;
                if (judge)
                {
                    if (h != null) { h.Of = q.N; h.What = Yes; h.Said = now; q.Done = true; }
                    else if (!calm && !k.Ghost && sx * q.X + sy * q.Y < -0.2 * (q.X * q.X + q.Y * q.Y)) { q.Done = true; Add(k, new Knock { N = Next(), T = q.T, Till = q.T, X = sx, Y = sy, Of = q.N, What = Yes, Said = now }); }
                    else if (now - q.T > WaitFor) { q.Done = true; k.Hits.Add(new Knock { N = Next(), T = q.T, Till = q.T, Of = q.N, What = No, Said = now }); }
                    continue;
                }
                q.Done = true; if (q.What == No) { foreach (var m in k.Hits) if ((m == q.Mine || m.N == q.Of) && Math.Abs(m.T - q.T) < Near) { m.What = No; m.Fixed = true; k.Kicks.Clear(); } continue; }
                if (calm || k.Ghost || h == null && fast < 0) continue; if (h != null) { sx = h.X; sy = h.Y; if (fast < 0) { x = sx; y = sy; } } double ex = (x - sx) / a.M, ey = (y - sy) / a.M; if (ex * ex + ey * ey > LeastFix * LeastFix) { dx += ex; dy += ey; } else { x = sx; y = sy; }
                if (h == null) Add(k, h = new Knock { N = -1, T = q.T, Till = q.T, Of = q.N }); h.X = x; h.Y = y; h.What = Yes; h.Fixed = true; h.Asked = q; q.Mine = h;
            }
            foreach (var h in k.Hits) if (h.What == 0 && (now >= h.Till || now < h.T)) { if (!judge) { h.What = Ask; h.Said = now; } else if (s.T / 1000 > h.T + 0.02) { if (Truth(k, h.T, a) >= 0) { h.What = Yes; h.Said = now; } else if (now - h.T > WaitFor) { h.What = No; h.Said = now; } } }
            a.Vx += dx; a.Vy += dy; return dx != 0 || dy != 0;
        }
        /// <summary>What the others hear of it, with this car's place at the moment `now`.</summary>
        public byte[] Touch(double now)
        {
            int ghosts = 0; var l = new List<KeyValuePair<int, Knock>>(); foreach (var p in _pairs) { if (p.Key >= 0 && p.Key < State.Ghosts && (p.Value.Ghost && p.Value.Close || now - _calm < 0.6)) ghosts |= 1 << p.Key; foreach (var h in p.Value.Hits) if (h.N >= 0 && now - h.Said < TellFor && now >= h.T) l.Add(new KeyValuePair<int, Knock>(p.Key, h)); }
            l.Sort((a, b) => b.Value.Said.CompareTo(a.Value.Said)); int n = Math.Min(State.TouchMost, l.Count); var r = new byte[2 + n * State.TouchOne]; r[0] = (byte)ghosts; r[1] = (byte)(ghosts >> 8 << 3 | n);
            for (int i = 0; i < n; i++) { int at = 2 + i * State.TouchOne; var h = l[i].Value; r[at] = (byte)l[i].Key; r[at + 1] = (byte)h.N; r[at + 2] = (byte)(h.What != 0 ? h.What : Me < l[i].Key ? Saw : Ask); r[at + 3] = (byte)h.Of; BitConverter.GetBytes((ushort)Clamp(Math.Floor((now - h.T) * 1000 + 0.5), 0, 65535)).CopyTo(r, at + 4); BitConverter.GetBytes((short)Clamp(Math.Floor(h.X / Kg + 0.5), -32767, 32767)).CopyTo(r, at + 6); BitConverter.GetBytes((short)Clamp(Math.Floor(h.Y / Kg + 0.5), -32767, 32767)).CopyTo(r, at + 8); }
            return r;
        }
        static void Felt(Pair p, State s) // see motion.lua
        {
            double d = s.T / 1000 - p.Last.T / 1000; if (d <= 0 || d > 0.3) return; double x = s.Vx - p.Last.Vx - p.Last.Ax * d, y = s.Vy - p.Last.Vy - p.Last.Ay * d, far = Math.Sqrt(x * x + y * y); if (far < Least || far < 4000 * d) return;
            for (int i = 0; i < p.Kicks.Count; i++) { var k = p.Kicks[i]; var size = k[1] * k[1] + k[2] * k[2]; if (size > Least * Least && x * k[1] + y * k[2] > 0.35 * size) { p.Kicks.RemoveAt(i); return; } }
        }
        /// <summary>One look at everybody else. Changes the speed and the turning of `a`; true when it was hit or pushed. `now` in seconds, in the clock of State.T.</summary>
        public bool Step(Body a, double z, Dictionary<int, State> cars, double now, double dt)
        {
            bool any = false, calm = now - _calm < 0.6; List<int> gone = null; foreach (var id in _pairs.Keys) if (!cars.ContainsKey(id)) (gone = gone ?? new List<int>()).Add(id); if (gone != null) foreach (var id in gone) _pairs.Remove(id); Keep(_mine, now, a.X, a.Y, a.Yaw, a.Vx, a.Vy);
            foreach (var one in cars)
            {
                Pair p; var s = one.Value; if (!_pairs.TryGetValue(one.Key, out p) || p.Known && s.T - p.Last.T > 1000) _pairs[one.Key] = p = new Pair(); // somebody else on that seat, or they were away: nothing counts from before
                if (!p.Known || p.Last.Seq != s.Seq) { if (p.Known) { Felt(p, s); double t = (s.T - p.Last.T) / 1000; if (Math.Abs(s.X - p.Last.X - s.Vx * t) + Math.Abs(s.Y - p.Last.Y - s.Vy * t) > 450) p.Jumped = now; } else p.Jumped = now; p.Kicks.RemoveAll(k => s.T / 1000 > k[0] + (k[1] * k[1] + k[2] * k[2] > Big * Big ? Wait + 2 * Clamp(now - s.T / 1000, 0, 0.2) : Skew)); p.Last = s; p.Known = true; Keep(p.Past, s.T / 1000, s.X, s.Y, s.Yaw, s.Vx, s.Vy); }
                if (Agree(p, one.Key, a, now, calm)) any = true;
                double age = now - s.T / 1000, d = Clamp(age, -0.1, 0.3), on = Clamp(age - 0.3, 0, 0.2); var b = new Body { X = s.X + s.Vx * d + s.Ax * d * d / 2 + (s.Vx + s.Ax * d) * on, Y = s.Y + s.Vy * d + s.Ay * d * d / 2 + (s.Vy + s.Ay * d) * on, Yaw = s.Yaw + s.YawRate * (d + on), Vx = s.Vx + s.Ax * d, Vy = s.Vy + s.Ay * d, W = Rad(Clamp(s.YawRate, -400, 400)) };
                foreach (var k in p.Kicks) { var e = Clamp(now - k[0], 0, 0.4); b.X += k[1] * e; b.Y += k[2] * e; b.Yaw += k[3] * e; b.Vx += k[1]; b.Vy += k[2]; b.W += Rad(k[3]); }
                var left = Math.Exp(-dt / 0.2); p.SideX *= left; p.SideY *= left; 
                if (!(Math.Abs(b.X - a.X) + Math.Abs(b.Y - a.Y) < 900 && Math.Abs(s.Z - z) < High && Math.Abs(b.Vx) < 12000 && Math.Abs(b.Vy) < 12000)) { p.Close = false; p.SideX = p.SideY = 0; if (age < 0.6 && !calm && now - p.Jumped >= 0.6) p.Ghost = false; continue; }
                p.Close = true; b.X += p.SideX; b.Y += p.SideY; bool quiet = calm || age >= 0.6 || now - p.Jumped < 0.6; var m = Meet(a, b); double deep = m[0], nx = m[1], ny = m[2]; if (quiet) p.Ghost = true; if (p.Ghost) { if (deep < -5 && !quiet) p.Ghost = false; else { p.SideX = p.SideY = 0; continue; } }
                if (p.Theirs) p.Pass = true; else if (p.Pass && deep < -5) p.Pass = false; if (p.Pass) { p.SideX = p.SideY = 0; continue; }
                bool first = now - p.At > 0.3; if (deep <= 0) continue;
                if (first && deep > 100 + Math.Max(0, (a.Vx - b.Vx) * nx + (a.Vy - b.Vy) * ny) * dt * 2) { p.Ghost = true; p.SideX = p.SideY = 0; continue; }
                p.SideX += nx * deep; p.SideY += ny * deep;
                var at = Spot(a, b, 0, 0) ?? new[] { a.X + nx * 80, a.Y + ny * 80 }; var off = Math.Sqrt(p.SideX * p.SideX + p.SideY * p.SideY); var h = Hit(a, b, at[0], at[1], nx, ny, off > 3 ? Math.Min(Apart, off * Pull) : 0); p.At = now; if (h == null) continue;
                if (!(Math.Sqrt(h[0] * h[0] + h[1] * h[1]) <= 4000)) continue; a.Vx += h[0]; a.Vy += h[1]; a.W += h[2]; any = true; Felt(p, now, h[0] * a.M, h[1] * a.M); if (p.Kicks.Count < 24) p.Kicks.Add(new[] { now, h[3], h[4], h[5] * 180 / Math.PI });
            }
            return any;
        }
    }
}
