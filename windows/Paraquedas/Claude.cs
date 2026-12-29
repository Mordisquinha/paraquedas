using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace Paraquedas;

public record Modelo(string Nome, string Esforco) { public static readonly Modelo Rapido = new("sonnet", "low"), Forte = new("opus", "medium"), Maximo = new("opus", "xhigh"); }
public class Aviso : Exception { public Aviso(string t) : base(t) { } }

/// Conversa com o Claude Code deste PC, com o login do dono. Chaves de API são retiradas do ambiente.
public sealed class Sessao : IDisposable
{
    readonly Process p; readonly string arquivo;
    public bool Viva { get { try { return !p.HasExited; } catch { return false; } } }
    public static string? Achar()
    {
        var e = Environment.GetEnvironmentVariable("PARAQUEDAS_CLAUDE"); if (!string.IsNullOrEmpty(e)) return File.Exists(e) ? e : null;
        var casa = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile); var npm = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData) + @"\npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe";
        return new[] { casa + @"\.local\bin\claude.exe", npm }.Concat((Environment.GetEnvironmentVariable("PATH") ?? "").Split(';').Where(d => d.Length > 0).Select(d => Path.Combine(d.Trim('"'), "claude.exe"))).FirstOrDefault(File.Exists);
    }
    public static ProcessStartInfo Inicio(string pasta, IEnumerable<string> args)
    {
        var bin = Achar() ?? throw new Aviso("Não achei o Claude Code. Instale, faça login e abra o Paraquedas de novo.");
        var i = new ProcessStartInfo(bin) { WorkingDirectory = pasta, UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, StandardInputEncoding = new UTF8Encoding(false), StandardOutputEncoding = Encoding.UTF8 };
        foreach (var a in args) i.ArgumentList.Add(a);
        foreach (var k in i.Environment.Keys.Where(k => k.StartsWith("ANTHROPIC_", StringComparison.OrdinalIgnoreCase)).ToArray()) i.Environment.Remove(k);
        return i;
    }
    public Sessao(string prompt, Modelo m, string ferramentas = "")
    {
        arquivo = Path.Combine(Path.GetTempPath(), $"paraquedas-{Guid.NewGuid():N}.md"); File.WriteAllText(arquivo, prompt, new UTF8Encoding(false)); // prompt longo não cabe na linha de comando
        var a = new List<string> { "-p", "--model", m.Nome, "--effort", m.Esforco, "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--tools", ferramentas, "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands", "--no-session-persistence", "--system-prompt-file", arquivo };
        if (ferramentas.Length > 0) a.AddRange(new[] { "--allowedTools", ferramentas });
        p = Process.Start(Inicio(Path.GetTempPath(), a))!; p.ErrorDataReceived += (_, _) => { }; p.BeginErrorReadLine();
    }
    public async Task<string> Trocar(JsonNode conteudo, double limite, CancellationToken ct = default)
    {
        using var c = CancellationTokenSource.CreateLinkedTokenSource(ct); c.CancelAfter(TimeSpan.FromSeconds(limite));
        var l = new JsonObject { ["type"] = "user", ["message"] = new JsonObject { ["role"] = "user", ["content"] = conteudo } }.ToJsonString();
        try
        {
            await p.StandardInput.WriteLineAsync(l.AsMemory(), c.Token); await p.StandardInput.FlushAsync(c.Token);
            while (await p.StandardOutput.ReadLineAsync(c.Token) is { } s)
            {
                JsonNode? o; try { o = JsonNode.Parse(s); } catch (JsonException) { continue; }
                if ((string?)o?["type"] != "result") continue;
                if (o!["is_error"]?.GetValue<bool>() == true || (string?)o["result"] is not { } r) throw new Aviso("O Claude Code respondeu com erro. Confira se o login está feito.");
                return r;
            }
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested) { Dispose(); throw new Aviso("O Claude demorou demais para responder."); }
        catch (OperationCanceledException) { Dispose(); throw; }
        throw new Aviso("O Claude Code fechou sem responder. Confira se o login está feito.");
    }
    public static string? Json(string r) { int a = r.IndexOf('{'), b = r.LastIndexOf('}'); return a >= 0 && b > a ? r[a..(b + 1)] : null; }
    public void Dispose() { try { if (!p.HasExited) p.Kill(true); } catch { } try { File.Delete(arquivo); } catch { } }
}

public class Decisao { public int confianca { get; set; } public string acao { get; set; } = "nenhuma"; public string alvo { get; set; } = ""; public string texto { get; set; } = ""; public bool? simples { get; set; } }

/// Decide se a fala era para ele. Mantém um Claude já aberto à espera da próxima.
public sealed class Cerebro : IDisposable
{
    readonly string prompt; Sessao? pronto; public Cerebro(string p) { prompt = p; }
    public void Aquecer() { if (pronto?.Viva != true) { pronto?.Dispose(); pronto = null; try { pronto = new Sessao(prompt, Modelo.Rapido); } catch (Exception e) { Diario.Anotar("cerebro: " + e.Message); } } }
    public async Task<Decisao?> Decidir(object contexto, CancellationToken ct)
    {
        Aquecer(); var s = pronto; pronto = null; if (s == null) return null; Aquecer();
        using (s) { var j = Sessao.Json(await s.Trocar(JsonSerializer.Serialize(contexto, Dados.Json), 12, ct)); return j == null ? null : JsonSerializer.Deserialize<Decisao>(j); }
    }
    public void Dispose() => pronto?.Dispose();
}
