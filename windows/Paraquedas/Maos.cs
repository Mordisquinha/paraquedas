using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Automation;

namespace Paraquedas;

/// Mouse, teclado, apps e volume.
public static class Maos
{
    [StructLayout(LayoutKind.Sequential)] struct MOUSE { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
    [StructLayout(LayoutKind.Sequential)] struct TECLA { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
    [StructLayout(LayoutKind.Explicit)] struct UNIAO { [FieldOffset(0)] public MOUSE m; [FieldOffset(0)] public TECLA k; }
    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint tipo; public UNIAO u; }
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, INPUT[] i, int t);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    static void Mandar(params INPUT[] i) { if (SendInput((uint)i.Length, i, Marshal.SizeOf<INPUT>()) != i.Length) throw new Aviso("o Windows bloqueou o comando; o app pode estar aberto como administrador"); }
    static INPUT M(uint f, int d = 0) => new() { tipo = 0, u = new UNIAO { m = new MOUSE { flags = f, data = unchecked((uint)d) } } };
    static INPUT K(ushort vk, bool sobe) => new() { tipo = 1, u = new UNIAO { k = new TECLA { vk = vk, flags = (sobe ? 2u : 0) | (Estendida(vk) ? 1u : 0) } } };
    static INPUT U(char c, bool sobe) => new() { tipo = 1, u = new UNIAO { k = new TECLA { scan = c, flags = 4u | (sobe ? 2u : 0) } } };
    static bool Estendida(ushort v) => v is >= 0x21 and <= 0x28 or 0x2D or 0x2E or 0x5B;

    public static async Task Clicar(Point p, bool direito = false, int vezes = 1)
    {
        SetCursorPos(p.X, p.Y); await Task.Delay(40);
        for (var i = 0; i < Math.Clamp(vezes, 1, 3); i++) { Mandar(M(direito ? 8u : 2u)); await Task.Delay(25); Mandar(M(direito ? 16u : 4u)); await Task.Delay(45); }
    }
    public static async Task Arrastar(Point a, Point b)
    {
        SetCursorPos(a.X, a.Y); await Task.Delay(60); Mandar(M(2)); try { await Task.Delay(120); for (var i = 1; i <= 20; i++) { SetCursorPos(a.X + (b.X - a.X) * i / 20, a.Y + (b.Y - a.Y) * i / 20); await Task.Delay(15); } await Task.Delay(120); } finally { Mandar(M(4)); }
    }
    public static void Rolar(bool cima) { for (var i = 0; i < 5; i++) Mandar(M(0x800, cima ? 120 : -120)); }
    public static async Task Digitar(string t)
    {
        foreach (var c in t.Replace("\r\n", "\n")) { if (c == '\n') { Mandar(K(0x10, false), K(0x0D, false), K(0x0D, true), K(0x10, true)); } else Mandar(U(c, false), U(c, true)); await Task.Delay(4); } // shift+enter: quebra a linha sem enviar
    }
    static readonly Dictionary<string, ushort> Nomes = new()
    {
        ["ctrl"] = 0x11, ["shift"] = 0x10, ["alt"] = 0x12, ["win"] = 0x5B, ["enter"] = 0x0D, ["tab"] = 9, ["esc"] = 0x1B, ["escape"] = 0x1B, ["space"] = 0x20, ["espaco"] = 0x20, ["backspace"] = 8, ["delete"] = 0x2E, ["del"] = 0x2E, ["home"] = 0x24, ["end"] = 0x23, ["pageup"] = 0x21, ["pagedown"] = 0x22,
        ["left"] = 0x25, ["up"] = 0x26, ["right"] = 0x27, ["down"] = 0x28, ["printscreen"] = 0x2C, ["playpause"] = 0xB3, ["nexttrack"] = 0xB0, ["prevtrack"] = 0xB1, ["mute"] = 0xAD, ["+"] = 0xBB, ["-"] = 0xBD, [","] = 0xBC, ["."] = 0xBE
    };
    public static ushort? Codigo(string n) => Nomes.TryGetValue(n, out var v) ? v : n.Length == 1 && char.IsAsciiLetterOrDigit(n[0]) ? char.ToUpperInvariant(n[0]) : n.Length is 2 or 3 && n[0] == 'f' && int.TryParse(n[1..], out var f) && f is >= 1 and <= 24 ? (ushort)(0x6F + f) : null;
    public static void Tecla(string t)
    {
        var vs = Politica.Tecla(t).Split('+', StringSplitOptions.RemoveEmptyEntries).Select(n => Codigo(n) ?? throw new Aviso($"não conheço a tecla {t}")).ToArray(); if (vs.Length == 0) throw new Aviso("faltou a tecla");
        Mandar(vs.Select(v => K(v, false)).Concat(vs.Reverse().Select(v => K(v, true))).ToArray());
    }
    public static bool FocoEmTexto() { try { var e = AutomationElement.FocusedElement; return e != null && (e.Current.ControlType == ControlType.Edit || e.Current.ControlType == ControlType.Document); } catch { return false; } }

    static List<(string Nome, string Id)>? apps;
    /// Tudo o que aparece no menu Iniciar, inclusive apps da Microsoft Store.
    public static List<(string Nome, string Id)> Apps()
    {
        if (apps != null) return apps; var r = new List<(string, string)>();
        try { dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")!)!; foreach (dynamic i in shell.NameSpace("shell:AppsFolder").Items()) r.Add(((string)i.Name, (string)i.Path)); } catch (Exception e) { Diario.Anotar("apps: " + e.Message); }
        return apps = r.Where(x => x.Item1.Length > 0).DistinctBy(x => x.Item1).OrderBy(x => x.Item1).ToList();
    }
    public static (string Nome, string Id)? Achar(string s)
    {
        var n = Politica.Normal(s); if (n == "") return null; var v = Apps().Select(a => (a, k: Politica.Normal(a.Nome))).ToArray();
        foreach (var f in new Func<string, bool>[] { k => k == n, k => k.StartsWith(n), k => (" " + k + " ").Contains(" " + n + " "), k => k.Length > 3 && n.Contains(k) }) { var x = v.Where(y => f(y.k)).OrderBy(y => y.k.Length).ToArray(); if (x.Length > 0) return x[0].a; }
        return null;
    }
    static IEnumerable<Process> ComJanela(string s) { var n = Politica.Normal(s); foreach (var p in Process.GetProcesses()) { var ok = false; try { ok = p.MainWindowHandle != IntPtr.Zero && p.Id != Environment.ProcessId && (Politica.Normal(p.ProcessName) == n || Politica.Normal(Win.App(p.MainWindowHandle)).Contains(n) || Politica.Normal(p.MainWindowTitle).EndsWith(n)); } catch { } if (ok) yield return p; else p.Dispose(); } }
    public static async Task Abrir(string nome)
    {
        var a = Achar(nome) ?? throw new Aviso($"não achei o app {nome}"); var ja = ComJanela(a.Nome).FirstOrDefault();
        if (ja != null) { if (Win.IsIconic(ja.MainWindowHandle)) Win.ShowWindow(ja.MainWindowHandle, 9); Mandar(K(0x12, false), K(0x12, true)); Win.SetForegroundWindow(ja.MainWindowHandle); await Task.Delay(300); return; } // o Alt libera a troca de janela em primeiro plano
        var antes = Win.GetForegroundWindow(); Process.Start(new ProcessStartInfo("explorer.exe", $"\"shell:AppsFolder\\{a.Id}\"") { UseShellExecute = true });
        for (var i = 0; i < 60; i++) { await Task.Delay(100); var h = Win.GetForegroundWindow(); if (h != antes && h != IntPtr.Zero && Win.Pid(h) != Environment.ProcessId) { await Task.Delay(400); return; } }
    }
    /// Pede para fechar, como o X da janela: o app ainda pode perguntar se salva.
    public static void Fechar(string nome) { var v = ComJanela(nome).ToArray(); if (v.Length == 0) throw new Aviso($"{nome} não está aberto"); foreach (var p in v) p.CloseMainWindow(); }
    public static void Volume(string v) { if (!int.TryParse(new string(v.Where(char.IsDigit).ToArray()), out var n)) throw new Aviso("faltou o volume"); using var e = new NAudio.CoreAudioApi.MMDeviceEnumerator(); var s = e.GetDefaultAudioEndpoint(NAudio.CoreAudioApi.DataFlow.Render, NAudio.CoreAudioApi.Role.Multimedia).AudioEndpointVolume; s.MasterVolumeLevelScalar = Math.Clamp(n, 0, 100) / 100f; if (n > 0) s.Mute = false; }
}
