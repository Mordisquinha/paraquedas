using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Windows.Interop;

namespace Paraquedas;

/// Liga e desliga a escuta de qualquer programa. O Windows avisa quando a combinação é apertada; o app não lê o que se digita.
public sealed class Atalho : IDisposable
{
    public const string Padrao = "Ctrl+Alt+P"; public static readonly string[] Opcoes = { Padrao, "Ctrl+Alt+F10", "Pause" };
    readonly HwndSource janela; readonly Action aoApertar; bool registrado; public string Atual { get; private set; } = "";
    public Atalho(Action a) { aoApertar = a; janela = new HwndSource(new HwndSourceParameters("Paraquedas atalho") { ParentWindow = new IntPtr(-3), WindowStyle = 0, Width = 0, Height = 0 }); janela.AddHook(Mensagem); }
    IntPtr Mensagem(IntPtr h, int m, IntPtr w, IntPtr l, ref bool feito) { if (m == 0x0312 && w.ToInt32() == 1) { feito = true; aoApertar(); } return IntPtr.Zero; }
    /// Nada gravado: Ctrl+Alt+P. Gravado vazio: a pessoa preferiu ficar sem atalho.
    public static string Gravado() { try { var f = Dados.Arquivo("atalho"); if (!File.Exists(f)) return Padrao; var s = File.ReadAllText(f).Trim(); return s == "" || Ler(s) != null ? s : Padrao; } catch { return Padrao; } }
    /// Falso se outro programa já usa a combinação; nesse caso a anterior continua valendo.
    public bool Usar(string s)
    {
        var antes = Atual; Soltar(); if (s == "") return true;
        if (Registrar(s)) return true; if (antes != "") Registrar(antes); return false;
    }
    bool Registrar(string s) { if (Ler(s) is not { } t || !Win.RegisterHotKey(janela.Handle, 1, t.Mod | 0x4000, t.Tecla)) return false; registrado = true; Atual = s; return true; } // 0x4000: segurar não repete
    void Soltar() { if (registrado) Win.UnregisterHotKey(janela.Handle, 1); registrado = false; Atual = ""; }
    public static (uint Mod, uint Tecla)? Ler(string s)
    {
        uint m = 0, t = 0; foreach (var p in s.Split('+').Select(x => x.Trim().ToLowerInvariant()))
            if (p == "ctrl") m |= 2; else if (p == "alt") m |= 1; else if (p == "shift") m |= 4; else if (t != 0) return null; else if (p == "pause") t = 0x13;
            else if (p.Length == 1 && (char.IsAsciiLetter(p[0]) || char.IsAsciiDigit(p[0]))) t = char.ToUpperInvariant(p[0]); else if (p.StartsWith('f') && int.TryParse(p[1..], out var n) && n is >= 1 and <= 24) t = (uint)(0x6F + n); else return null;
        return t == 0 || m == 0 && t != 0x13 ? null : (m, t);
    }
    public void Dispose() { Soltar(); janela.Dispose(); }
    /// O mesmo ícone sem cor: mostra que o microfone está fechado.
    public static Icon Apagado(Icon i)
    {
        using var b = i.ToBitmap(); using var r = new Bitmap(b.Width, b.Height); using (var g = Graphics.FromImage(r)) using (var a = new ImageAttributes())
        { a.SetColorMatrix(new ColorMatrix(new[] { new[] { .3f, .3f, .3f, 0, 0 }, new[] { .59f, .59f, .59f, 0, 0 }, new[] { .11f, .11f, .11f, 0, 0 }, new[] { 0, 0, 0, .55f, 0 }, new[] { 0, 0, 0, 0, 1f } })); g.DrawImage(b, new Rectangle(0, 0, b.Width, b.Height), 0, 0, b.Width, b.Height, GraphicsUnit.Pixel, a); }
        return Icon.FromHandle(r.GetHicon());
    }
}

/// O som de ligar sobe; o de desligar desce. As mesmas notas da versão de Mac.
public static class Toque
{
    public static byte[] Onda(bool ligou, int taxa = 44100)
    {
        const double dura = 0.085; var n = (int)(dura * taxa); var pcm = new List<byte>();
        foreach (var f in ligou ? new[] { 587.33, 880 } : new[] { 880, 587.33 }) for (var i = 0; i < n; i++) { var t = (double)i / taxa; pcm.AddRange(BitConverter.GetBytes((short)(Math.Sin(2 * Math.PI * f * t) * Math.Min(1, t / 0.006) * Math.Min(1, (dura - t) / 0.045) * 0.16 * 32767))); }
        using var m = new MemoryStream(); using var w = new BinaryWriter(m); w.Write("RIFF"u8); w.Write(36 + pcm.Count); w.Write("WAVEfmt "u8); w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(taxa); w.Write(taxa * 2); w.Write((short)2); w.Write((short)16); w.Write("data"u8); w.Write(pcm.Count); w.Write(pcm.ToArray()); w.Flush(); return m.ToArray();
    }
    static System.Media.SoundPlayer? tocador;
    public static void Tocar(bool ligou) { try { tocador?.Stop(); tocador = new System.Media.SoundPlayer(new MemoryStream(Onda(ligou))); tocador.Play(); } catch (Exception e) { Diario.Anotar("toque: " + e.Message); } }
}
