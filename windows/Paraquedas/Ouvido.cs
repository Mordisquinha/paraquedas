using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Speech.Synthesis;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Channels;
using System.Threading.Tasks;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using Whisper.net;

namespace Paraquedas;

/// Corta o som em falas pelo volume: começa acima do ruído da sala e termina depois de 0,7 s de silêncio.
public sealed class Corte
{
    public const int Taxa = 16000, Bloco = 480; readonly List<float> fala = new(), antes = new(); double ruido = 0.004; int altos, quietos; bool dentro;
    public bool Falando => dentro;
    public float[]? Receber(float[] b)
    {
        double e = 0; foreach (var x in b) e += x * x; e = Math.Sqrt(e / b.Length); var alto = e > Math.Max(0.006, ruido * 3); if (!dentro) ruido += (e - ruido) * (e > ruido ? 0.01 : 0.1);
        if (!dentro)
        {
            antes.AddRange(b); if (antes.Count > Taxa * 4 / 10) antes.RemoveRange(0, antes.Count - Taxa * 4 / 10); altos = alto ? altos + 1 : 0; if (altos < 3) return null;
            dentro = true; quietos = 0; fala.Clear(); fala.AddRange(antes); antes.Clear(); return null;
        }
        fala.AddRange(b); quietos = alto ? 0 : quietos + 1; if (quietos * Bloco < Taxa * 7 / 10 && fala.Count < Taxa * 28) return null;
        dentro = false; altos = 0; var r = fala.ToArray(); fala.Clear(); return r.Length - quietos * Bloco < Taxa * 6 / 10 ? null : r; // tosse, clique, batida
    }
    public void Limpar() { dentro = false; altos = quietos = 0; fala.Clear(); antes.Clear(); }
}

/// Ouve pelo microfone e transcreve neste PC, com o Whisper. O áudio não sai daqui nem é gravado.
public sealed class Ouvido : IDisposable
{
    WaveInEvent? mic; WhisperFactory? fabrica; WhisperProcessor? w; readonly Corte corte = new(); readonly Channel<float[]> fila = Channel.CreateBounded<float[]>(new BoundedChannelOptions(6) { FullMode = BoundedChannelFullMode.DropOldest }); readonly CancellationTokenSource fim = new(); Task? laco;
    public Action<string> AoOuvir = _ => { }; public Action AoCaptar = () => { }; public Func<bool> Surdo = () => false; bool sujo; MMDevice? saida; int conta; TaskCompletionSource<bool> som = new();
    /// O microfone já está entregando som?
    public async Task<bool> Chegou(int ms) => await Task.WhenAny(som.Task, Task.Delay(ms)) == som.Task;
    public static string Modelo => Environment.GetEnvironmentVariable("PARAQUEDAS_MODELO") ?? Path.Combine(AppContext.BaseDirectory, "Modelo", "ggml-small-q5_1.bin");
    public void Carregar()
    {
        if (w != null) return; if (!File.Exists(Modelo)) throw new Aviso("Falta o arquivo de voz (pasta Modelo). Extraia o zip inteiro antes de abrir.");
        fabrica = WhisperFactory.FromPath(Modelo); w = fabrica.CreateBuilder().WithLanguage("pt").WithThreads(Math.Clamp(Environment.ProcessorCount - 2, 2, 8)).WithPrompt("Paraquedas, abre o Chrome, manda uma mensagem no WhatsApp.").Build();
    }
    public async Task<string> Transcrever(float[] v, CancellationToken ct = default)
    {
        Carregar(); if (v.Length < Corte.Taxa * 11 / 10) Array.Resize(ref v, Corte.Taxa * 11 / 10); var s = ""; await foreach (var x in w!.ProcessAsync(v, ct)) if (x.NoSpeechProbability < 0.8f) s += x.Text; return Limpo(s);
    }
    /// O Whisper inventa frases de legenda quando só há ruído.
    public static string Limpo(string s)
    {
        s = Regex.Replace(s, @"\[[^\]]*\]|\([^)]*\)|\*[^*]*\*|♪", "").Trim(); var n = Politica.Normal(s);
        return n == "" || new[] { "legendas pela comunidade", "amara org", "legenda adriana", "inscreva se no canal", "obrigado por assistir", "abre o chrome manda uma mensagem no whatsapp" }.Any(n.Contains) ? "" : s;
    }
    public void Ouvir()
    {
        if (WaveInEvent.DeviceCount == 0) throw new Aviso("Não encontrei um microfone neste PC."); laco ??= Task.Run(Laco); try { saida = new MMDeviceEnumerator().GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia); } catch { saida = null; }
        var resto = new List<float>(); var primeiro = som = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously); mic = new WaveInEvent { WaveFormat = new WaveFormat(Corte.Taxa, 16, 1), BufferMilliseconds = 60 };
        mic.DataAvailable += (_, e) =>
        {
            primeiro.TrySetResult(true); if (Surdo()) { corte.Limpar(); resto.Clear(); sujo = false; return; } for (var i = 0; i + 1 < e.BytesRecorded; i += 2) resto.Add(BitConverter.ToInt16(e.Buffer, i) / 32768f);
            while (resto.Count >= Corte.Bloco)
            {
                var b = resto.GetRange(0, Corte.Bloco).ToArray(); resto.RemoveRange(0, Corte.Bloco); var dentro = corte.Falando; var f = corte.Receber(b); if (corte.Falando && !dentro) { sujo = false; AoCaptar(); }
                // O som do próprio PC entra no microfone: vídeo e música não são o dono.
                if (corte.Falando && ++conta % 5 == 0) try { if (saida?.AudioMeterInformation.MasterPeakValue > 0.02f && !DeFone()) sujo = true; } catch { }
                if (f != null) { if (sujo) Diario.Anotar("ignorado: o PC estava tocando som"); else fila.Writer.TryWrite(f); }
            }
        };
        mic.RecordingStopped += (_, e) => { if (e.Exception != null) Diario.Anotar("microfone parou: " + e.Exception.Message); }; mic.StartRecording();
    }
    bool DeFone() { try { var n = Politica.Normal(saida!.FriendlyName); return n.Contains("fone") || n.Contains("headphone") || n.Contains("headset") || n.Contains("airpods"); } catch { return false; } }
    async Task Laco()
    {
        try { await foreach (var f in fila.Reader.ReadAllAsync(fim.Token)) try { var t = DateTime.Now; var s = await Transcrever(f, fim.Token); Diario.Anotar($"fala {f.Length / 16000.0:0.0}s transcrita em {(DateTime.Now - t).TotalSeconds:0.0}s"); if (s != "") AoOuvir(s); } catch (Exception e) when (e is not OperationCanceledException) { Diario.Anotar("transcrição: " + e.Message); } } catch (OperationCanceledException) { }
    }
    public void Parar() { mic?.StopRecording(); mic?.Dispose(); mic = null; corte.Limpar(); }
    public void Dispose() { fim.Cancel(); Parar(); w?.Dispose(); fabrica?.Dispose(); }
}

/// Responde em voz alta com a voz em português instalada no Windows. Sem uma, fica só o texto.
public sealed class Voz
{
    readonly SpeechSynthesizer? s; DateTime calou = DateTime.MinValue; public string? Nome;
    public Voz() { try { s = new SpeechSynthesizer(); Nome = s.GetInstalledVoices().Where(v => v.Enabled && v.VoiceInfo.Culture.Name.StartsWith("pt")).OrderByDescending(v => v.VoiceInfo.Culture.Name == "pt-BR").FirstOrDefault()?.VoiceInfo.Name; if (Nome != null) { s.SelectVoice(Nome); s.SetOutputToDefaultAudioDevice(); s.Rate = 1; s.SpeakCompleted += (_, _) => calou = DateTime.Now; } } catch (Exception e) { Nome = null; Diario.Anotar("voz: " + e.Message); } }
    public bool Falando => Nome != null && (s!.State == SynthesizerState.Speaking || (DateTime.Now - calou).TotalSeconds < 0.5);
    public void Falar(string t) { if (Nome == null) return; Calar(); t = Regex.Replace(t, @"\[([^\]]+)\]\([^)]*\)", "$1"); t = Regex.Replace(t, @"https?://\S+|\(?\bFontes?:.*$|[*_`#“”""]", ""); if (t.Trim() != "") s!.SpeakAsync(t); }
    public bool Calar() { if (Nome == null || s!.State != SynthesizerState.Speaking) return false; s.SpeakAsyncCancelAll(); return true; }
}
