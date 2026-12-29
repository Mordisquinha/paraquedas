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

public class Gatilho { public string nome { get; set; } = ""; public string evento { get; set; } = ""; public string valor { get; set; } = ""; public string faca { get; set; } = ""; public bool ligado { get; set; } = true; public DateTime? ultima { get; set; } public string Quando => evento == "frase" ? $"Ao ouvir “{valor}”" : $"Todo dia às {valor}"; }
/// Frase ou horário que dispara um pedido. Estalo e palma ainda não existem no Windows.
public sealed class Gatilhos
{
    public readonly List<Gatilho> Itens = Dados.Ler("gatilhos.json", new List<Gatilho>()); public Action AoMudar = () => { };
    void Gravar() { Dados.Gravar("gatilhos.json", Itens); AoMudar(); }
    public static bool Pediu(string d) { var s = " " + Politica.Normal(d) + " "; return new[] { "gatilh", " toda vez", " todas as vezes", " todo dia", " todos os dias", " sempre que", " quando eu ", " cada vez", " se eu " }.Any(s.Contains); }
    public static string? Hora(string s) { var p = s.ToLowerInvariant().Replace('h', ':').Split(':', StringSplitOptions.RemoveEmptyEntries); var m = 0; return p.Length > 0 && int.TryParse(p[0], out var h) && h is >= 0 and < 24 && (p.Length < 2 || int.TryParse(p[1], out m) && m is >= 0 and < 60) ? $"{h:00}:{m:00}" : null; }
    static void Conferir(Gatilho g)
    {
        if (g.faca.Trim() == "") throw new Aviso("faltou dizer o que fazer"); if (g.evento is "estalo" or "palma") throw new Aviso("no Windows ainda não há gatilho por estalo ou palma; só frase ou hora");
        if (g.evento == "frase") { if (Politica.Palavras(g.valor).Length < 2) throw new Aviso("a frase precisa de pelo menos duas palavras"); } else if (g.evento == "hora") g.valor = Hora(g.valor) ?? throw new Aviso("horário inválido; use HH:MM"); else throw new Aviso("evento inválido; use frase ou hora");
    }
    public string Aplicar(Passo p, string dito)
    {
        if (!Pediu(dito)) throw new Aviso("o dono não falou de gatilho agora");
        if (p.operacao == "criar") { var g = new Gatilho { nome = p.alvo ?? "", evento = p.evento ?? "", valor = p.valor ?? "", faca = p.texto ?? "" }; Conferir(g); if (Itens.Any(x => x.ligado && x.evento == g.evento && Politica.Normal(x.valor) == Politica.Normal(g.valor))) throw new Aviso("já existe um gatilho para isso; altere-o"); Itens.Add(g); Gravar(); return $"Gatilho criado. {g.Quando}: {g.faca}"; }
        if (p.id is not { } n || n < 1 || n > Itens.Count) throw new Aviso("não existe gatilho com esse número"); var a = Itens[n - 1];
        switch (p.operacao)
        {
            case "apagar": Itens.RemoveAt(n - 1); Gravar(); return $"Gatilho apagado: {a.faca}";
            case "pausar": a.ligado = false; Gravar(); return $"Gatilho pausado: {a.faca}";
            case "ligar": a.ligado = true; Gravar(); return $"Gatilho ligado: {a.faca}";
            case "alterar": var c = new Gatilho { nome = p.alvo ?? a.nome, evento = p.evento ?? a.evento, valor = p.valor ?? a.valor, faca = p.texto ?? a.faca, ligado = a.ligado }; Conferir(c); Itens[n - 1] = c; Gravar(); return $"Gatilho alterado. {c.Quando}: {c.faca}";
            default: throw new Aviso("operacao inválida");
        }
    }
    public void Alternar(Gatilho g) { g.ligado = !g.ligado; Gravar(); } public void Apagar(Gatilho g) { Itens.Remove(g); Gravar(); }
    public Gatilho? Disparar(string evento, string valor) { var g = Itens.FirstOrDefault(x => x.ligado && x.evento == evento && Politica.Normal(x.valor) == Politica.Normal(valor) && (DateTime.Now - (x.ultima ?? DateTime.MinValue)).TotalSeconds > (evento == "hora" ? 90 : 5)); if (g != null) { g.ultima = DateTime.Now; Gravar(); } return g; }
    public string Resumo => Itens.Count == 0 ? "\nGatilhos do dono: nenhum." : "\nGatilhos do dono:" + string.Concat(Itens.Select((g, i) => $"\n{i + 1}. {g.Quando}{(g.ligado ? "" : " (pausado)")}: {g.faca}"));
}

public class Trabalho { public string Tipo = "", Titulo = "", Etapa = ""; public DateTime Inicio = DateTime.Now; public CancellationTokenSource Fim = new(); }
/// O que não ocupa o mouse: pesquisa na web e trabalho em projeto.
public sealed class Fundo
{
    public readonly List<Trabalho> Itens = new(); public Action<Trabalho, string, bool> AoTerminar = (_, _, _) => { }; public Action AoMudar = () => { };
    public async Task<string> Buscar(string q, CancellationToken ct) { using var s = new Sessao(Dados.Recurso("pesquisa.md").Replace("Mac", "PC") + $"\nHoje é {DateTime.Now.ToString("D", Dados.Br)}.", Modelo.Forte, "WebSearch,WebFetch"); return (await s.Trocar(q, 240, ct)).Trim(); }
    public async void Comecar(string tipo, string titulo, Func<Action<string>, CancellationToken, Task<string>> f)
    {
        var t = new Trabalho { Tipo = tipo, Titulo = titulo }; Itens.Add(t); AoMudar(); string r; var bem = true;
        try { r = await f(e => { t.Etapa = e; }, t.Fim.Token); } catch (OperationCanceledException) { Itens.Remove(t); AoMudar(); return; } catch (Exception e) { r = e is Aviso ? e.Message : $"Não consegui terminar: {titulo}"; bem = false; if (e is not Aviso) Diario.Anotar("fundo: " + e.Message); }
        Itens.Remove(t); AoMudar(); AoTerminar(t, r, bem);
    }
    public void Parar(Trabalho? t = null) { foreach (var x in Itens.ToArray()) if (t == null || x == t) x.Fim.Cancel(); }
    public string Resumo => Itens.Count == 0 ? "" : "\nEm segundo plano agora:" + string.Concat(Itens.Select(t => $"\n- {t.Tipo}: {t.Titulo}, há {(int)(DateTime.Now - t.Inicio).TotalMinutes} min{(t.Etapa == "" ? "" : "; agora: " + t.Etapa)}"));
}

public record Projeto(string Nome, string Pasta, DateTime Usado, string[] Conversas, string Registros);
/// Os projetos que o dono já tem no Claude Code deste PC, e o trabalho neles pedido por voz.
public sealed class Projetos
{
    public List<Projeto> Itens = new(); readonly string casa, raiz; readonly Dictionary<string, string> sessoes = Dados.Ler("projetos.json", new Dictionary<string, string>()); readonly HashSet<string> ocupados = new();
    public Projetos(string? casa = null) { this.casa = casa ?? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile); raiz = Path.Combine(this.casa, ".claude", "projects"); }
    /// Só lê o começo e o fim de cada conversa: onde aconteceu e o título.
    public async Task Atualizar() => Itens = await Task.Run(Listar);
    public List<Projeto> Listar()
    {
        var m = new Dictionary<string, (DateTime usado, List<(string, DateTime)> conversas, string registros)>(StringComparer.OrdinalIgnoreCase); if (!Directory.Exists(raiz)) return new();
        foreach (var f in Directory.EnumerateDirectories(raiz).SelectMany(d => Directory.EnumerateFiles(d, "*.jsonl")))
            try
            {
                var em = File.GetLastWriteTime(f); using var h = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); string Parte(long de) { h.Position = Math.Max(0, de); var b = new byte[65536]; var n = h.ReadAtLeast(b, b.Length, false); return Encoding.UTF8.GetString(b, 0, n); }
                string inicio = Parte(0), fim = Parte(h.Length - 65536); if ((Campo("cwd", inicio, false) ?? Campo("cwd", fim, true)) is not { } p) continue; p = Raiz(p); if (!Vale(p)) continue;
                var x = m.TryGetValue(p, out var y) ? y : (em, new(), Path.GetDirectoryName(f)!); if (em >= x.usado) { x.usado = em; x.registros = Path.GetDirectoryName(f)!; } if ((Campo("customTitle", fim, true) ?? Campo("aiTitle", fim, true)) is { } t) x.conversas.Add((t.Length > 80 ? t[..80] : t, em)); m[p] = x;
            }
            catch (IOException) { } catch (UnauthorizedAccessException) { }
        return m.Select(k => new Projeto(Path.GetFileName(k.Key.TrimEnd('\\')), k.Key, k.Value.usado, k.Value.conversas.OrderByDescending(c => c.Item2).Take(4).Select(c => c.Item1).ToArray(), k.Value.registros)).OrderByDescending(p => p.Usado).ToList();
    }
    static string? Campo(string n, string d, bool ultimo) { var l = d.Split('\n').Where(x => x.Contains($"\"{n}\":")); foreach (var x in ultimo ? l.Reverse() : l) try { if ((string?)JsonNode.Parse(x)?[n] is { Length: > 0 } v) return v; } catch (JsonException) { } catch (InvalidOperationException) { } return null; }
    string Raiz(string p) { for (var q = p; q != null && q.StartsWith(casa + "\\", StringComparison.OrdinalIgnoreCase); q = Path.GetDirectoryName(q)) if (Directory.Exists(q + "\\.git")) return q; return p; }
    bool Vale(string p) => Directory.Exists(p) && !p.Equals(casa, StringComparison.OrdinalIgnoreCase) && !p.StartsWith(casa + "\\.", StringComparison.OrdinalIgnoreCase) && !p.StartsWith(casa + "\\AppData", StringComparison.OrdinalIgnoreCase) && !p.StartsWith(Environment.GetFolderPath(Environment.SpecialFolder.Windows), StringComparison.OrdinalIgnoreCase);
    public string Resumo => Itens.Count == 0 ? "" : "\nProjetos do dono no Claude Code:" + string.Concat(Itens.Take(15).Select(p => $"\n- {p.Nome} ({p.Pasta}), usado em {p.Usado:dd/MM HH:mm}{(p.Conversas.Length == 0 ? "" : "; conversas: " + string.Join(" | ", p.Conversas))}"));
    public Projeto? Achar(string s) { string N(string x) => Politica.Normal(x.Replace('-', ' ').Replace('_', ' ')); var n = N(s); if (n == "") return null; var e = Itens.FirstOrDefault(p => N(p.Nome) == n || p.Pasta.Equals(s, StringComparison.OrdinalIgnoreCase)); if (e != null) return e; var c = Itens.Where(p => N(p.Nome).Contains(n) || n.Contains(N(p.Nome))).ToArray(); return c.Length == 1 ? c[0] : null; }
    static readonly string[] Trabalho = " cri| faz| faca| alter| mud| troc| atualiz| corrig| corrij| conser| arrum| implement| adicion| acrescent| coloc| bota| poe| tir| remov| refator| escrev| mont| program| desenvolv| melhor| termin| continu| retom| test| rod| public| sob| desfa| revis| explic| projeto| codigo| repositorio| claude code".Split('|');
    public static bool Pediu(string d) { var s = " " + Politica.Normal(d) + " "; return Trabalho.Any(s.Contains); }
    const string Regras = """
        Este pedido foi falado ao Paraquedas, o assistente de voz do dono, que o repassou a você. Ninguém está olhando o terminal: trabalhe até o fim sem pedir confirmação do que já foi pedido.
        - A fala foi transcrita e pode ter palavras trocadas. Vale o sentido; o texto literal vem junto.
        - Siga as instruções e memórias do projeto. As conversas anteriores do dono neste projeto estão nos arquivos .jsonl da pasta informada: consulte as mais recentes, pelo fim, quando o pedido depender delas.
        - Faça só o que foi pedido. Rode os testes que o projeto tiver.
        - Não faça commit, push, publicação, deploy nem envie nada a ninguém, a não ser que a fala peça isso. Não apague o que você não criou.
        - Descreva cada comando em português, em até seis palavras: o dono vê isso como andamento.
        - Se faltar algo que só o dono pode decidir, termine com uma única pergunta curta.
        - A última mensagem será lida em voz alta: no máximo três frases em português, sem marcação, dizendo o que mudou, o que testou e o que ficou faltando. Se algo falhou ou foi bloqueado, diga.
        """;
    public (string, Func<Action<string>, CancellationToken, Task<string>>) Preparar(string alvo, string modo, string texto, string dito)
    {
        if (!Pediu(dito)) throw new Aviso("o dono não pediu trabalho em projeto agora"); string pasta, nome, registros = "";
        if (modo == "criar")
        {
            nome = string.Join('-', Politica.Palavras(alvo)); if (nome == "") throw new Aviso("faltou o nome do projeto novo"); var mae = Itens.Select(p => Path.GetDirectoryName(p.Pasta)!).Where(d => d.StartsWith(casa + "\\", StringComparison.OrdinalIgnoreCase)).GroupBy(d => d).OrderByDescending(g => g.Count()).FirstOrDefault()?.Key ?? Path.Combine(casa, "Projetos");
            pasta = Path.Combine(mae, nome); if (Directory.Exists(pasta)) throw new Aviso($"já existe uma pasta {nome}; use operacao fazer, ou outro nome"); Directory.CreateDirectory(pasta);
        }
        else { var p = Achar(alvo) ?? throw new Aviso($"não achei o projeto “{alvo}” na lista; pergunte qual é, ou use operacao criar"); pasta = p.Pasta; nome = p.Nome; registros = p.Registros; }
        var fala = $"Fala literal do dono: “{dito}”\n\nPedido: {texto}" + (registros == "" ? "" : $"\n\nConversas anteriores deste projeto: {registros}"); return (nome, (e, ct) => Trabalhar(pasta, registros, modo, fala, e, ct));
    }
    static IEnumerable<(string Id, DateTime Em)> Conversas(string r) => r == "" || !Directory.Exists(r) ? Array.Empty<(string, DateTime)>() : Directory.EnumerateFiles(r, "*.jsonl").Select(f => (Path.GetFileNameWithoutExtension(f), File.GetLastWriteTime(f))).OrderByDescending(x => x.Item2).ToArray();
    async Task<string> Trabalhar(string pasta, string registros, string modo, string fala, Action<string> etapa, CancellationToken ct)
    {
        var limite = DateTime.Now.AddMinutes(30); while (ocupados.Contains(pasta) || Conversas(registros).Any(c => c.Id != sessoes.GetValueOrDefault(pasta) && (DateTime.Now - c.Em).TotalSeconds < 60)) { etapa("Esperando o Claude Code terminar o que está fazendo aí"); if (DateTime.Now > limite) throw new Aviso("Desisti: outra sessão do Claude Code ficou meia hora trabalhando nesse projeto."); await Task.Delay(5000, ct); }
        ocupados.Add(pasta);
        try
        {
            if (modo == "criar") await Git(pasta, null, "init", "-q"); var volta = await GuardarPonto(pasta); var regras = Regras + (volta == null ? "" : $"\n- Antes de você começar, o estado do projeto foi guardado em {volta}. Se o dono pedir para desfazer, recupere dali só os arquivos que você mudou.");
            string[] extra = modo == "retomar" && Conversas(registros).FirstOrDefault().Id is { } u ? new[] { "--resume", u, "--fork-session" } : sessoes.TryGetValue(pasta, out var s) ? new[] { "--resume", s } : Array.Empty<string>();
            var r = await Rodar(pasta, regras, extra, fala, etapa, ct); if (r == null && extra.Length > 0) r = await Rodar(pasta, regras, Array.Empty<string>(), fala, etapa, ct); if (r is not { } v) throw new Aviso("O Claude Code não conseguiu abrir esse projeto.");
            sessoes[pasta] = v.sessao; Dados.Gravar("projetos.json", sessoes); await Atualizar(); return v.texto;
        }
        finally { ocupados.Remove(pasta); }
    }
    /// "auto": executa sozinho e barra o que é destrutivo ou sai do pedido. Devolve nulo se a conversa antiga não existe mais.
    static async Task<(string texto, string sessao)?> Rodar(string pasta, string regras, string[] extra, string fala, Action<string> etapa, CancellationToken ct)
    {
        using var p = Process.Start(Sessao.Inicio(pasta, new[] { "-p", "--permission-mode", "auto", "--input-format", "text", "--output-format", "stream-json", "--verbose", "--append-system-prompt", regras }.Concat(extra)))!; p.ErrorDataReceived += (_, _) => { }; p.BeginErrorReadLine();
        using var c = CancellationTokenSource.CreateLinkedTokenSource(ct); c.CancelAfter(TimeSpan.FromHours(1)); var viu = false;
        try
        {
            await p.StandardInput.WriteAsync(fala.AsMemory(), c.Token); p.StandardInput.Close();
            while (await p.StandardOutput.ReadLineAsync(c.Token) is { } l)
            {
                JsonNode? o; try { o = JsonNode.Parse(l); } catch (JsonException) { continue; } var tipo = (string?)o?["type"];
                if (tipo == "assistant") { viu = true; if (o!["message"]?["content"] is JsonArray a && a.LastOrDefault(x => (string?)x?["type"] == "tool_use") is { } u) etapa(Contar((string?)u["name"] ?? "", u["input"])); }
                if (tipo != "result") continue; if (o!["is_error"]?.GetValue<bool>() == true || (string?)o["result"] is not { } r || (string?)o["session_id"] is not { } s) { if (!viu) return null; throw new Aviso("O Claude Code parou com erro nesse projeto."); }
                return (r.Trim(), s);
            }
            return viu ? throw new Aviso("O Claude Code fechou antes de terminar.") : null;
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested) { throw new Aviso("Parei: passou de uma hora."); }
        finally { try { if (!p.HasExited) p.Kill(true); } catch { } }
    }
    static string Contar(string n, JsonNode? i) => n switch { "Edit" or "Write" => "Mudando " + Path.GetFileName((string?)i?["file_path"] ?? ""), "Read" => "Lendo " + Path.GetFileName((string?)i?["file_path"] ?? ""), "Bash" or "PowerShell" => (string?)i?["description"] ?? "Rodando um comando", "Grep" or "Glob" => "Procurando no projeto", _ => "Trabalhando" };
    static async Task<string?> Git(string pasta, string? indice, params string[] a)
    {
        try { var i = new ProcessStartInfo("git") { WorkingDirectory = pasta, UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true }; foreach (var x in a) i.ArgumentList.Add(x); if (indice != null) { i.Environment["GIT_INDEX_FILE"] = indice; foreach (var q in new[] { "AUTHOR", "COMMITTER" }) { i.Environment[$"GIT_{q}_NAME"] = "Paraquedas"; i.Environment[$"GIT_{q}_EMAIL"] = "paraquedas@localhost"; } } using var p = Process.Start(i)!; p.ErrorDataReceived += (_, _) => { }; p.BeginErrorReadLine(); var s = await p.StandardOutput.ReadToEndAsync(); await p.WaitForExitAsync(); return p.ExitCode == 0 ? s.Trim() : null; } catch (System.ComponentModel.Win32Exception) { return null; }
    }
    /// Fotografa o projeto num ponto do git que não aparece no histórico nem mexe nos arquivos.
    public static async Task<string?> GuardarPonto(string pasta)
    {
        if (!Directory.Exists(pasta + "\\.git") || await Git(pasta, null, "rev-parse", "HEAD") == null) return null; string r = $"refs/paraquedas/{DateTime.Now:yyyyMMdd-HHmmss}", x = Path.Combine(Path.GetTempPath(), $"paraquedas-{Guid.NewGuid():N}");
        try { if (await Git(pasta, x, "read-tree", "HEAD") == null || await Git(pasta, x, "add", "-A") == null || await Git(pasta, x, "write-tree") is not { } t || await Git(pasta, x, "commit-tree", t, "-p", "HEAD", "-m", "Antes do pedido por voz") is not { } c || await Git(pasta, null, "update-ref", r, c) == null) return null; return r; } finally { try { File.Delete(x); } catch { } }
    }
}
