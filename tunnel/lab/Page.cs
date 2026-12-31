// The mod's own page in the menu without the game: orders go into cmd.txt, ui.txt is read back. page.exe URL DIR SECONDS host CODEFILE | join CODEFILE
using System; using System.IO; using System.Linq; using System.Threading;
namespace W2W
{
    static class Page
    {
        static void Main(string[] a)
        {
            var dir = Path.GetFullPath(a[1]); if (Directory.Exists(dir)) Directory.Delete(dir, true); Directory.CreateDirectory(dir + "/net"); InGame.News = ""; InGame.Service = a[0]; InGame.Start(dir + "/net"); double end = Clock.Ms + double.Parse(a[2]) * 1000;
            Func<string> ui = () => { try { return File.ReadAllText(dir + "/link/ui.txt"); } catch (IOException) { return ""; } }; Func<string, string> has = k => { var l = ui().Split('\n').FirstOrDefault(x => x.StartsWith(k + "|")); return l == null ? "" : l.Substring(k.Length + 1); };
            Action<string> order = s => { while (File.Exists(dir + "/link/cmd.txt")) Thread.Sleep(5); File.WriteAllText(dir + "/link/cmd.tmp", s + "\n"); File.Move(dir + "/link/cmd.tmp", dir + "/link/cmd.txt"); };
            var t = Clock.Ms; var host = a[3] == "host"; if (host) order("host|Ana"); else { while (!File.Exists(a[4])) Thread.Sleep(50); t = Clock.Ms; order("join|Bor|" + File.ReadAllText(a[4])); }
            while (Clock.Ms < t + 45000 && has("state") != (host ? "host" : "guest") && (has("said") == "" || has("state") == "connecting")) Thread.Sleep(10); Console.WriteLine(has("state") + " after " + ((Clock.Ms - t) / 1000).ToString("0.00") + " s, easy=" + has("easy") + " said=" + has("said"));
            if (host) { File.WriteAllText(a[4] + ".tmp", has("code")); File.Move(a[4] + ".tmp", a[4]); order("list|" + (a.Length > 5 ? a[5] : "1") + "\nstage|Wales/Weles1||Wales: Fedw Fain|7250|0"); }
            Thread.Sleep((int)Math.Max(0, end - Clock.Ms)); Console.WriteLine("at the end: " + has("state") + ", players " + ui().Split('\n').Count(l => l.StartsWith("p|")) + ", stage " + has("stage") + ", list " + has("list") + ", said=" + has("said")); if (has("state") != "off") order("leave"); Thread.Sleep(700); Console.WriteLine("ended: " + has("state")); Environment.Exit(0);
        }
    }
}
