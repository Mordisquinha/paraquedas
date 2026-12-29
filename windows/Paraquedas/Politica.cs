using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace Paraquedas;

/// O que ele pode fazer sem perguntar. As mesmas regras da versão de macOS.
public static class Politica
{
    public static string Normal(string s)
    {
        var b = new StringBuilder();
        foreach (var c in (s ?? "").Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) b.Append(char.IsLetterOrDigit(c) ? char.ToLowerInvariant(c) : ' ');
        return string.Join(' ', b.ToString().Split(' ', StringSplitOptions.RemoveEmptyEntries));
    }
    public static string[] Palavras(string s) => Normal(s).Split(' ', StringSplitOptions.RemoveEmptyEntries);
    static bool Comeca(string p, IEnumerable<string> raizes) => raizes.Any(r => p.StartsWith(r, StringComparison.Ordinal));

    static readonly string[] Perigosas = "envi manda apag exclu delet remov public posta compra pagar pague pagamento assinar confirm transfer send remove publish buy pay submit purchase finaliz lixeira trash erase limpar sair encerrar esvazi reinici deslig restart redefin desinstal uninstall formatar shutdown".Split(' ');
    static readonly string[] DeEnvio = { "envi", "send", "manda" };
    static readonly string[] DePagamento = "pagar pague pagamento compra finaliz pay buy purchase checkout transfer pix".Split(' ');
    static readonly HashSet<string> TeclasDeRisco = new() { "enter", "return", "delete", "backspace", "alt+f4", "ctrl+w", "ctrl+shift+w", "ctrl+q", "ctrl+f4", "win+l", "ctrl+alt+delete", "shift+delete", "ctrl+enter" };
    public static bool TextoPerigoso(string s) => Palavras(s).Any(p => Comeca(p, Perigosas));
    public static bool FalaDePagamento(string s) => Palavras(s).Any(p => Comeca(p, DePagamento));
    public static bool SoEnvio(string s) { var ps = Palavras(s).Where(p => Comeca(p, Perigosas)).ToArray(); return ps.Length > 0 && ps.All(p => Comeca(p, DeEnvio)); }
    public static string Tecla(string? t) => (t ?? "").ToLowerInvariant().Replace(" ", "").Replace("cmd+", "ctrl+").Replace("control+", "ctrl+").Replace("windows+", "win+").Replace("return", "enter");
    public static bool TeclaLivre(string t) { var k = Tecla(t); return !TeclasDeRisco.Contains(k) && !new[] { "enter", "delete", "backspace" }.Contains(k.Split('+').Last()); }

    static readonly HashSet<string> Afirma = new("sim pode faz faca ok okay beleza claro confirmo confirma confirmado aham uhum isso certo perfeito positivo manda envia vai bora".Split(' '));
    static readonly HashSet<string> Acompanha = new("fazer enviar mandar apagar excluir fechar publicar clicar abrir escolher apertar digitar continuar seguir ir mesmo ver com certeza por favor tudo bem ta bom e ai la paraquedas".Split(' '));
    /// A resposta inteira tem de ser um "sim". Pagamento pede a frase completa.
    public static bool Confirma(string s, bool pagamento = false)
    {
        var p = Palavras(s).ToList(); if (p.Count > 1 && p[^1] == "paraquedas") p.RemoveAt(p.Count - 1);
        if (pagamento) return new[] { "pode fazer", "sim pode fazer", "pode pagar", "sim pode pagar", "pode comprar", "sim pode comprar", "confirmo o pagamento" }.Contains(string.Join(' ', p));
        return p.Count is >= 1 and <= 6 && p.Any(Afirma.Contains) && p.All(x => Afirma.Contains(x) || Acompanha.Contains(x));
    }
    static readonly HashSet<string> Naos = new() { "nao", "nao nao", "nao envia", "nao enviar", "nao manda", "nao pode", "nao pode enviar", "nao pode fazer", "nao faz", "nao faca", "nao precisa", "nao quero", "nao obrigado", "melhor nao", "agora nao", "deixa", "nao deixa", "deixa pra la", "nao deixa pra la", "esquece" };
    public static bool Recusa(string s) => OrdemDeParar(s) || Naos.Contains(Normal(s));
    public static bool OrdemDeParar(string s) => new[] { "para", "pare", "para tudo", "cancela", "cancelar", "para ai", "pode parar", "stop" }.Contains(Normal(s));

    static readonly (string[] pedido, string[] tela)[] Autoriza = new (string, string)[] {
        ("envi mand send", "envi manda send submit"), ("apag exclu delet remov limp lixeira tira tire", "apag exclu delet remov limpar lixeira trash erase"), ("public posta poste", "public posta publish"),
        ("sair saia sai encerr", "sair encerrar"), ("confirm", "confirm"), ("assin", "assinar"), ("fech", "encerrar"), ("esvazi limp", "esvazi lixeira"), ("reinici", "reinici restart"), ("deslig desativ", "deslig"), ("redefin", "redefin"), ("desinstal", "desinstal uninstall")
    }.Select(x => (x.Item1.Split(' '), x.Item2.Split(' '))).ToArray();
    static string SemDitado(string pedido, IEnumerable<string>? ditado, Func<string, bool>? tem, out bool misturado)
    {
        misturado = false; var s = " " + Normal(pedido) + " ";
        foreach (var d in (ditado ?? Array.Empty<string>()).Select(Normal).Where(d => d.Length > 0))
        { if (s.Contains($" {d} ")) s = s.Replace($" {d} ", " | "); else if (tem != null && d.Split(' ').Any(tem)) misturado = true; }
        return s;
    }
    static readonly string[] Negacao = { "nao", "sem", "nem", "nunca" };
    /// O dono disse isto com as próprias palavras? Texto ditado e pedido negado não contam.
    public static bool Disse(string pedido, string[] verbos, IEnumerable<string>? ditado = null)
    {
        var s = SemDitado(pedido, ditado, p => Comeca(p, verbos), out var mist); if (mist) return false;
        var ps = s.Split(' ', StringSplitOptions.RemoveEmptyEntries); var onde = Enumerable.Range(0, ps.Length).Where(i => Comeca(ps[i], verbos)).ToArray();
        return onde.Length > 0 && onde.All(i => !ps[Math.Max(0, i - 3)..i].Any(Negacao.Contains));
    }
    public static bool NegouEnvio(string pedido, IEnumerable<string>? ditado = null)
    {
        var ps = SemDitado(pedido, ditado, null, out _).Split(' ', StringSplitOptions.RemoveEmptyEntries);
        return Enumerable.Range(0, ps.Length).Any(i => ps[i].StartsWith("rascunh") || Comeca(ps[i], new[] { "envi", "mand" }) && ps[Math.Max(0, i - 3)..i].Any(Negacao.Contains)
            || Comeca(ps[i], new[] { "escrev", "digit" }) && i > 0 && new[] { "so", "apenas", "somente" }.Contains(ps[i - 1]));
    }
    public static bool JaPediuBotao(string pedido, string botao, IEnumerable<string>? ditado = null) =>
        !FalaDePagamento(botao) && Palavras(botao).Where(p => Comeca(p, Perigosas)).All(p => Autoriza.Any(a => Comeca(p, a.tela) && Disse(pedido, a.pedido, ditado)));
    static readonly Dictionary<string, string> TeclaPedida = new() { ["ctrl+w"] = "fech", ["alt+f4"] = "fech sair saia encerr", ["ctrl+q"] = "fech sair saia encerr", ["delete"] = "apag exclu delet remov limp lixeira" };
    public static bool JaPediuTecla(string pedido, string tecla, IEnumerable<string>? ditado = null) => TeclaPedida.TryGetValue(Tecla(tecla), out var v) && Disse(pedido, v.Split(' '), ditado);

    static readonly string[] Ordens = "abr fech clic clique escrev digit mostr vai va volt rol sob desc busc procur pesquis toc paus mand envi respond apag exclu remov tir coloc bot pon cri mud troc lig deslig esquec deix".Split(' ');
    /// Resposta curta a uma pergunta dele completa o pedido; uma ordem nova vale sozinha.
    public static bool Completa(string r) { var p = Palavras(r); return p.Length is > 0 and <= 8 && !Recusa(r) && p[0] != "nao" && !Comeca(p[0], Ordens); }
    public static bool Pergunta(string s)
    {
        if (s.Trim().EndsWith('?')) return true; var p = Palavras(s); if (p.Length == 0) return false; var b = p.Length > 1 ? p[1] : "";
        return "qual quais quem quando quanto quanta quantos quantas onde como cade sera".Split(' ').Contains(p[0]) || p[0] == "por" && b == "que" || p[0] is "o" or "que" && p.Take(3).Contains("que") || p[0] is "me" or "voce" && b is "diz" or "fala" or "explica" or "conta" or "sabe" or "acha";
    }
}
