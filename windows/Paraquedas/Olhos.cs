using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Automation;

namespace Paraquedas;

public static class Win
{
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int k);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int n);
    public static string Titulo(IntPtr h) { var s = new StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }
    public static int Pid(IntPtr h) { GetWindowThreadProcessId(h, out var p); return (int)p; }
    public static string App(IntPtr h) { try { using var p = Process.GetProcessById(Pid(h)); string? d = null; try { d = p.MainModule?.FileVersionInfo.FileDescription; } catch { } return string.IsNullOrWhiteSpace(d) ? p.ProcessName : d!; } catch { return ""; } }
    public static Rectangle Quadro(IntPtr h) { if (DwmGetWindowAttribute(h, 9, out var r, Marshal.SizeOf<RECT>()) != 0) GetWindowRect(h, out r); return Rectangle.FromLTRB(r.L, r.T, r.R, r.B); }
}

public record Elemento(int Id, string Papel, string Nome, Rectangle Quadro);
public record Tela(IntPtr Janela, string App, string Titulo, Rectangle Area, double Escala, byte[] Jpeg, List<Elemento> Elementos)
{
    public string Lista => string.Join("\n", Elementos.Select(e => $"{e.Id} {e.Papel} \"{e.Nome}\" ({(int)((e.Quadro.X + e.Quadro.Width / 2 - Area.X) * Escala)},{(int)((e.Quadro.Y + e.Quadro.Height / 2 - Area.Y) * Escala)})"));
}

/// Imagem da janela em foco e a lista do que há nela, pela automação do Windows.
public static class Olhos
{
    static IntPtr ultima;
    /// A janela do dono, nunca a do próprio Paraquedas.
    public static IntPtr EmFoco() { var h = Win.GetForegroundWindow(); if (h != IntPtr.Zero && Win.Pid(h) != Environment.ProcessId) ultima = h; return h != IntPtr.Zero && Win.Pid(h) != Environment.ProcessId ? h : ultima; }
    static readonly Dictionary<ControlType, string> Papeis = new()
    {
        [ControlType.Button] = "botão", [ControlType.SplitButton] = "botão", [ControlType.Edit] = "campo", [ControlType.Document] = "campo", [ControlType.Hyperlink] = "link", [ControlType.MenuItem] = "menu", [ControlType.CheckBox] = "caixa", [ControlType.RadioButton] = "opção",
        [ControlType.TabItem] = "aba", [ControlType.ListItem] = "linha", [ControlType.DataItem] = "linha", [ControlType.TreeItem] = "linha", [ControlType.ComboBox] = "lista", [ControlType.Slider] = "controle", [ControlType.Text] = "texto"
    };
    public static async Task<Tela?> Olhar(IntPtr? fixa = null)
    {
        var h = fixa ?? EmFoco(); if (h == IntPtr.Zero || Win.IsIconic(h)) return null; var q = Rectangle.Intersect(Win.Quadro(h), System.Windows.Forms.SystemInformation.VirtualScreen); if (q.Width < 40 || q.Height < 40) return null;
        var t = Task.Run(() => Elementos(h, q)); var pronto = await Task.WhenAny(t, Task.Delay(4000)) == t; List<Elemento> es = new();
        if (pronto) try { es = await t; } catch (Exception e) { Diario.Anotar("elementos: " + e.GetType().Name); } else Diario.Anotar("elementos: tempo esgotado");
        var (jpeg, escala) = Foto(q); return new Tela(h, Win.App(h), Win.Titulo(h), q, escala, jpeg, es);
    }
    public static (byte[], double) Foto(Rectangle q, int maximo = 1280)
    {
        var e = Math.Min(1.0, maximo / (double)Math.Max(q.Width, q.Height)); using var b = new Bitmap(q.Width, q.Height); using (var g = Graphics.FromImage(b)) g.CopyFromScreen(q.Location, Point.Empty, q.Size);
        using var m = new Bitmap(b, Math.Max(1, (int)(q.Width * e)), Math.Max(1, (int)(q.Height * e))); using var s = new MemoryStream(); using var ps = new EncoderParameters(1); ps.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 75L);
        m.Save(s, ImageCodecInfo.GetImageEncoders().First(c => c.MimeType == "image/jpeg"), ps); return (s.ToArray(), e);
    }
    static List<Elemento> Elementos(IntPtr h, Rectangle area)
    {
        var c = new CacheRequest { TreeScope = TreeScope.Element }; foreach (var p in new[] { AutomationElement.NameProperty, AutomationElement.ControlTypeProperty, AutomationElement.BoundingRectangleProperty, AutomationElement.IsPasswordProperty, AutomationElement.HelpTextProperty, ValuePattern.ValueProperty }) c.Add(p); c.Add(ValuePattern.Pattern);
        var cond = new AndCondition(new PropertyCondition(AutomationElement.IsOffscreenProperty, false), new PropertyCondition(AutomationElement.IsEnabledProperty, true), new OrCondition(Papeis.Keys.Select(k => (Condition)new PropertyCondition(AutomationElement.ControlTypeProperty, k)).ToArray()));
        var r = new List<Elemento>(); var texto = 0; var raiz = AutomationElement.FromHandle(h); AutomationElementCollection achados; using (c.Activate()) achados = raiz.FindAll(TreeScope.Descendants, cond);
        foreach (AutomationElement a in achados)
        {
            var b = a.Cached.BoundingRectangle; if (b.IsEmpty || double.IsInfinity(b.Width) || b.Width < 3 || b.Height < 3) continue; var q = new Rectangle((int)b.X, (int)b.Y, (int)b.Width, (int)b.Height);
            if (!area.Contains(q.X + q.Width / 2, q.Y + q.Height / 2)) continue; var papel = Papeis[a.Cached.ControlType]; var nome = a.Cached.Name ?? ""; if (nome == "") nome = a.Cached.HelpText ?? "";
            if (papel is "campo" or "lista") { var v = a.Cached.IsPassword ? "••••" : a.GetCachedPropertyValue(ValuePattern.ValueProperty, true) as string ?? ""; if (v != "") nome += (nome == "" ? "" : ": ") + v; }
            nome = nome.Replace('\n', ' ').Replace('\r', ' ').Replace('"', '\''); if (nome.Length > 120) nome = nome[..120] + "…"; if (nome == "" && papel is "texto" or "linha" && nome == "") continue; if (papel == "texto" && ++texto > 120) continue;
            r.Add(new Elemento(r.Count + 1, papel, nome, q)); if (r.Count >= 300) break;
        }
        return r;
    }
}
