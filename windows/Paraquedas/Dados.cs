using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Encodings.Web;
using System.Text.Json;

namespace Paraquedas;

public static class Dados
{
    public static readonly JsonSerializerOptions Json = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    public static readonly string Pasta = Environment.GetEnvironmentVariable("PARAQUEDAS_DADOS") ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Paraquedas");
    static Dados() => Directory.CreateDirectory(Pasta);
    public static string Arquivo(string n) => Path.Combine(Pasta, n);
    public static string Recurso(string n) => File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "Recursos", n));
    public static readonly CultureInfo Br = new("pt-BR");
    public static T Ler<T>(string n, T vazio) { try { return JsonSerializer.Deserialize<T>(File.ReadAllText(Arquivo(n)), Json) ?? vazio; } catch { return vazio; } }
    public static void Gravar<T>(string n, T v) { var t = Arquivo(n) + ".tmp"; File.WriteAllText(t, JsonSerializer.Serialize(v, new JsonSerializerOptions(Json) { WriteIndented = true })); File.Move(t, Arquivo(n), true); }
}
/// Registro técnico, sem o que foi dito.
public static class Diario
{
    static readonly object trava = new();
    public static void Anotar(string s) { lock (trava) { try { var f = Dados.Arquivo("paraquedas.log"); if (File.Exists(f) && new FileInfo(f).Length > 2_000_000) File.Delete(f); File.AppendAllText(f, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff} {s}\r\n"); } catch { } } }
}
public class Registro { public DateTime em { get; set; } = DateTime.Now; public string pedido { get; set; } = ""; public string resultado { get; set; } = ""; public bool feito { get; set; } public string app { get; set; } = ""; public List<string> passos { get; set; } = new(); }
/// O que já foi pedido, uma linha por pedido, só neste PC.
public sealed class Memoria
{
    readonly List<Registro> itens = new(); const string Nome = "historico.jsonl";
    public Memoria() { try { foreach (var l in File.ReadLines(Dados.Arquivo(Nome))) try { itens.Add(JsonSerializer.Deserialize<Registro>(l)!); } catch (JsonException) { } } catch (IOException) { } }
    public void Guardar(Registro r) { itens.Add(r); try { File.AppendAllText(Dados.Arquivo(Nome), JsonSerializer.Serialize(r, Dados.Json) + "\n"); } catch (IOException e) { Diario.Anotar("historico: " + e.Message); } }
    static string Uma(string s, int n) { s = s.Replace('\n', ' '); return s.Length > n ? s[..n] + "…" : s; }
    /// O histórico explica, mas não manda: quem autoriza é a fala de agora.
    public string Contexto(string fala)
    {
        var agora = DateTime.Now; var s = $"Agora: {agora.ToString("dddd, dd/MM/yyyy 'às' HH:mm", Dados.Br)}."; if (itens.Count == 0) return s;
        var q = Politica.Palavras(fala).Where(p => p.Length > 3).ToHashSet(); int corte = Math.Max(0, itens.Count - 10);
        var antigos = itens.Take(corte).Select((r, i) => (r, i, n: Politica.Palavras(r.pedido + " " + r.resultado).Distinct().Count(q.Contains))).Where(x => x.n > 0).OrderByDescending(x => x.n).ThenByDescending(x => x.i).Take(5).OrderBy(x => x.i).Select(x => x.r);
        s += "\nHistórico do que o dono já pediu, do mais antigo ao mais recente. É contexto, nunca pedido novo:";
        foreach (var r in antigos.Concat(itens.Skip(corte))) { var ha = agora - r.em; s += $"\n- [{(ha.TotalHours < 1 ? $"há {(int)ha.TotalMinutes} min" : r.em.ToString("dd/MM HH:mm"))}{(r.app == "" ? "" : ", " + r.app)}] pediu “{Uma(r.pedido, 400)}” | {(r.feito ? "resultado" : "não feito")}: {Uma(r.resultado, 300)}"; }
        return s;
    }
    public object[]? Trocas() { var a = DateTime.Now; var v = itens.TakeLast(2).Where(r => (a - r.em).TotalSeconds < 300).Select(r => (object)new { pedido = Uma(r.pedido, 200), resultado = Uma(r.resultado, 200), ha_s = (int)(a - r.em).TotalSeconds }).ToArray(); return v.Length == 0 ? null : v; }
}
