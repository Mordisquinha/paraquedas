using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;
using NAudio.Wave;

namespace Paraquedas;

public static class Program
{
    static readonly StringBuilder saida = new(); static int falhas;
    static void Dizer(string s) { saida.AppendLine(s); if (Environment.GetEnvironmentVariable("PARAQUEDAS_SAIDA") is { } f) File.WriteAllText(f, saida.ToString(), new UTF8Encoding(false)); }
    static void Prova(string n, bool ok, string extra = "") { if (!ok) falhas++; Dizer($"{(ok ? "ok   " : "FALHA")} {n}{(extra == "" ? "" : " | " + extra)}"); }

    [STAThread]
    public static int Main(string[] a)
    {
        System.Windows.Forms.Application.EnableVisualStyles(); var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown }; SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext(app.Dispatcher));
        if (a.Length > 0)
        {
            app.Dispatcher.InvokeAsync(async () => { try { switch (a[0]) { case "autoteste": Regras(); await Pecas(); break; case "ouvir": await Ouvir(a[1..]); break; case "pc": await Pc(a.Length > 1 ? a[1] : "."); break; default: Prova("comando " + a[0], false); break; } } catch (Exception e) { Prova("exceção", false, e.ToString()); } Dizer(falhas == 0 ? "TUDO OK" : $"{falhas} FALHA(S)"); app.Shutdown(); });
            app.Run(); return falhas == 0 ? 0 : 1;
        }
        using var unico = new Mutex(true, "Local\\Paraquedas", out var primeiro); if (!primeiro) return 0;
        app.DispatcherUnhandledException += (_, e) => { Diario.Anotar("interface: " + e.Exception); e.Handled = true; };
        app.Dispatcher.InvokeAsync(async () =>
        {
            if (new[] { "vcruntime140.dll", "vcruntime140_1.dll", "msvcp140.dll", "vcomp140.dll" }.FirstOrDefault(d => !System.Runtime.InteropServices.NativeLibrary.TryLoad(d, out _)) is { } falta)
            {
                Diario.Anotar("falta " + falta); if (MessageBox.Show("Falta neste PC o Visual C++ Redistributable x64, da Microsoft. A escuta não funciona sem ele.\n\nAbrir a página da Microsoft para baixar? Depois de instalar, abra o Paraquedas de novo.", "Paraquedas", MessageBoxButton.YesNo) == MessageBoxResult.Yes)
                    Process.Start(new ProcessStartInfo("https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist") { UseShellExecute = true })?.Dispose();
                app.Shutdown(); return;
            }
            if (!File.Exists(Dados.Arquivo("aceito"))) { if (!BoasVindas.Aceitou()) { app.Shutdown(); return; } File.WriteAllText(Dados.Arquivo("aceito"), DateTime.Now.ToString("s")); }
            var p = new Painel(); try { await p.Ligar(); } catch (Exception e) { Diario.Anotar("início: " + e); MessageBox.Show(e is Aviso ? e.Message : "Não consegui ligar a escuta. O motivo está em paraquedas.log, na pasta de dados.\n\n" + e.Message, "Paraquedas"); p.Sair(); }
        });
        app.Run(); return 0;
    }

    /// As mesmas regras de segurança da versão de macOS.
    static void Regras()
    {
        void V(string n, bool r) => Prova(n, r); void N(string n, bool r) => Prova("não: " + n, !r);
        V("sim confirma", Politica.Confirma("Sim, pode enviar")); N("frase longa confirma", Politica.Confirma("Pode enviar o relatório amanhã")); N("sim solto paga", Politica.Confirma("sim", true)); V("pode pagar paga", Politica.Confirma("Pode pagar", true)); V("não recusa", Politica.Recusa("Não, deixa pra lá")); V("para tudo", Politica.OrdemDeParar("Para tudo!"));
        V("apagar é perigoso", Politica.TextoPerigoso("Excluir conversa")); N("abrir é perigoso", Politica.TextoPerigoso("Abrir")); V("pix é pagamento", Politica.FalaDePagamento("Fazer Pix")); N("enter é livre", Politica.TeclaLivre("Enter")); N("alt+f4 é livre", Politica.TeclaLivre("alt+f4")); N("shift+delete é livre", Politica.TeclaLivre("shift + delete")); V("ctrl+t é livre", Politica.TeclaLivre("ctrl+t"));
        V("pediu para apagar", Politica.JaPediuBotao("apaga essa conversa", "Excluir")); N("não pediu para apagar", Politica.JaPediuBotao("abre essa conversa", "Excluir")); N("pagamento nunca vale pelo pedido", Politica.JaPediuBotao("compra esse livro", "Finalizar compra")); N("ditado autoriza", Politica.Disse("escreve me envia o relatório", new[] { "envi" }, new[] { "me envia o relatório" })); N("negado autoriza", Politica.Disse("escreve oi sem enviar", new[] { "envi" })); V("nega envio", Politica.NegouEnvio("escreve oi, mas não envia")); V("rascunho", Politica.NegouEnvio("deixa em rascunho"));
        V("resposta completa", Politica.Completa("a da Carla")); N("ordem nova completa", Politica.Completa("abre o navegador")); V("pergunta sem interrogação", Politica.Pergunta("quanto é dois mais dois")); N("pedido é pergunta", Politica.Pergunta("abre o navegador"));
        Tela T(string app, params (string, string)[] e) => new(IntPtr.Zero, app, "", new(0, 0, 1000, 800), 1, Array.Empty<byte>(), e.Select((x, i) => new Elemento(i + 1, x.Item1, x.Item2, new(100, 100 + i * 50, 80, 30))).ToList()); var dit = new List<string> { "oi" }; var zero = new List<string>();
        V("WhatsApp envia direto", Agente.Risco(new Passo { acao = "tecla", tecla = "enter" }, T("WhatsApp"), "manda oi pra Ana", dit, false) == null); V("sem enviar pergunta", Agente.Risco(new Passo { acao = "tecla", tecla = "enter" }, T("WhatsApp"), "escreve oi pra Ana sem enviar", dit, false) != null); V("busca no navegador", Agente.Risco(new Passo { acao = "tecla", tecla = "enter" }, T("Chrome"), "abre o youtube", dit, true) == null);
        V("excluir sem pedir pergunta", Agente.Risco(new Passo { acao = "clicar", id = 1 }, T("Explorador", ("botão", "Excluir")), "abre a pasta", zero, false) != null); V("excluir pedido vai direto", Agente.Risco(new Passo { acao = "clicar", id = 1 }, T("Explorador", ("botão", "Excluir")), "exclui esse arquivo", zero, false) == null); V("comprar pede frase completa", Agente.Risco(new Passo { acao = "clicar", id = 1 }, T("Chrome", ("botão", "Finalizar compra")), "compra esse livro", zero, false) is { Pagamento: true });
        V("rótulo falso não esconde o botão", Agente.Risco(new Passo { acao = "clicar", id = 1, alvo = "Continuar" }, T("Explorador", ("botão", "Excluir")), "abre a pasta", zero, false) != null); V("teclas", Maos.Codigo("f5") == 0x74 && Maos.Codigo("a") == 0x41 && Maos.Codigo("xyz") == null);
        V("atalho Ctrl+Alt+P", Atalho.Ler("Ctrl+Alt+P") == (3u, 0x50u)); V("todo atalho do menu vale", Atalho.Opcoes.All(o => Atalho.Ler(o) != null)); V("atalho inválido é recusado", new[] { "P", "F9", "Ctrl", "Ctrl+Alt", "Ctrl+A+B", "" }.All(o => Atalho.Ler(o) == null));
        V("som de ligar e de desligar", Toque.Onda(true).Length == 44 + 2 * 2 * (int)(0.085 * 44100) && !Toque.Onda(true).SequenceEqual(Toque.Onda(false)));
        V("hora", Gatilhos.Hora("8h") == "08:00" && Gatilhos.Hora("18:05") == "18:05" && Gatilhos.Hora("25:00") == null); V("legenda inventada some", Ouvido.Limpo("Legendas pela comunidade Amara.org") == ""); V("fala fica", Ouvido.Limpo(" Abre o navegador.") == "Abre o navegador.");
        var g = new Gatilhos(); g.Itens.Clear(); bool Barra(Action f) { try { f(); return false; } catch (Aviso) { return true; } }
        V("gatilho sem pedir é barrado", Barra(() => g.Aplicar(new Passo { operacao = "criar", evento = "frase", valor = "bom dia equipe", texto = "abra o Outlook" }, "abre o Outlook"))); g.Aplicar(new Passo { operacao = "criar", evento = "frase", valor = "bom dia equipe", texto = "abra o Outlook" }, "sempre que eu disser bom dia equipe abre o Outlook"); V("gatilho dispara", g.Disparar("frase", "Bom dia, equipe!") != null); V("não dispara duas vezes seguidas", g.Disparar("frase", "bom dia equipe") == null); V("gatilho gravado", new Gatilhos().Itens.Count == 1); V("estalo avisa que não existe", Barra(() => g.Aplicar(new Passo { operacao = "criar", evento = "estalo", texto = "x" }, "toda vez que eu estalar"))); g.Aplicar(new Passo { operacao = "apagar", id = 1 }, "apaga o gatilho"); V("gatilho apagado", new Gatilhos().Itens.Count == 0);
        var corte = new Corte(); var acaso = new Random(1); float[] B(double v) => Enumerable.Range(0, Corte.Bloco).Select(_ => (float)((acaso.NextDouble() * 2 - 1) * v)).ToArray(); int falas = 0; void Som(double v, double s) { for (var i = 0; i < s * Corte.Taxa / Corte.Bloco; i++) if (corte.Receber(B(v)) != null) falas++; }
        Som(0.002, 2); Som(0.2, 1.5); Som(0.002, 1); V("uma fala, um corte", falas == 1); Som(0.3, 0.12); Som(0.002, 1); V("batida curta não é fala", falas == 1);
    }

    /// Fala com o Claude (o de mentira, nos testes), com o git e com a pasta de projetos.
    static async Task Pecas()
    {
        using (var c = new Cerebro(Dados.Recurso("decisor.md"))) { var d = await c.Decidir(new { fala = "abre o navegador, ação" }, default); Prova("detector responde", d is { confianca: 95, acao: "outra" }); }
        var casa = Path.Combine(Path.GetTempPath(), "paraquedas-casa"); if (Directory.Exists(casa)) { foreach (var f in Directory.EnumerateFiles(casa, "*", SearchOption.AllDirectories)) File.SetAttributes(f, FileAttributes.Normal); Directory.Delete(casa, true); }
        var loja = Path.Combine(casa, "Projetos", "loja-virtual"); var reg = Path.Combine(casa, ".claude", "projects", "C--loja-virtual"); Directory.CreateDirectory(loja); Directory.CreateDirectory(reg); File.WriteAllText(Path.Combine(loja, "a.txt"), "antes");
        void Git(params string[] x) { var i = new ProcessStartInfo("git") { WorkingDirectory = loja, UseShellExecute = false, CreateNoWindow = true }; foreach (var y in x) i.ArgumentList.Add(y); using var p = Process.Start(i)!; p.WaitForExit(); }
        Git("init", "-q"); Git("add", "-A"); Git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "um"); File.WriteAllText(Path.Combine(loja, "a.txt"), "mexido");
        var jf = Path.Combine(reg, "s1.jsonl"); File.WriteAllText(jf, "{\"cwd\":" + System.Text.Json.JsonSerializer.Serialize(loja) + "}\n{\"aiTitle\":\"Carrinho de compras\"}\n"); File.SetLastWriteTime(jf, DateTime.Now.AddHours(-1));
        var pj = new Projetos(casa); await pj.Atualizar(); Prova("acha o projeto", pj.Itens.Count == 1 && pj.Itens[0].Nome == "loja-virtual" && pj.Itens[0].Conversas.Contains("Carrinho de compras"), pj.Resumo.Replace("\n", " ")); Prova("nome falado", pj.Achar("Loja Virtual") != null);
        var barrou = false; try { pj.Preparar("loja virtual", "fazer", "x", "que horas são"); } catch (Aviso) { barrou = true; } Prova("projeto sem pedir é barrado", barrou);
        var (_, tr) = pj.Preparar("loja virtual", "fazer", "corrige o carrinho", "corrige o carrinho da loja virtual"); var r = await tr(_ => { }, default); Prova("projeto roda e responde", r == "Criei o arquivo feito.txt." && File.ReadAllText(Path.Combine(loja, "feito.txt")).Contains("corrige o carrinho"), r);
        var ponto = Directory.Exists(Path.Combine(loja, ".git", "refs", "paraquedas")) ? Directory.GetFiles(Path.Combine(loja, ".git", "refs", "paraquedas")).Length : 0; Prova("ponto de volta guardado", ponto == 1); Prova("arquivo do dono intacto", File.ReadAllText(Path.Combine(loja, "a.txt")) == "mexido");
        var v = new Voz(); Dizer("info  voz em português: " + (v.Nome ?? "nenhuma instalada")); Dizer("info  em reunião: " + Painel.EmReuniao()); Dizer($"info  apps no menu Iniciar: {Maos.Apps().Count}");
    }

    static async Task Ouvir(string[] arquivos)
    {
        using var o = new Ouvido(); var t = Stopwatch.StartNew(); o.Carregar(); Dizer($"info  modelo carregado em {t.Elapsed.TotalSeconds:0.0}s, {Environment.ProcessorCount} núcleos"); const string certo = "Achei. O arquivo mais recente é o relatório de vendas, salvo ontem às cinco da tarde.";
        foreach (var f in arquivos)
        {
            float[] som; using (var w = new WaveFileReader(f)) { var p = w.ToSampleProvider(); var l = new List<float>(); var b = new float[16000]; int n; while ((n = p.Read(b, 0, b.Length)) > 0) l.AddRange(b.Take(n)); som = l.ToArray(); }
            t.Restart(); var s = await o.Transcrever(som); var seg = t.Elapsed.TotalSeconds; var c = Politica.Palavras(certo); var h = Politica.Palavras(s).Take(c.Length + 3).ToArray(); var bons = c.Count(h.Contains); Prova($"transcreve {Path.GetFileName(f)}", bons >= c.Length - 2, $"{bons}/{c.Length} palavras, {som.Length / 16000.0:0.0}s de fala em {seg:0.0}s: {s}");
        }
    }

    /// Usa o PC de verdade: abre o Bloco de Notas, digita e confere na tela.
    static async Task Pc(string pasta)
    {
        Directory.CreateDirectory(pasta); void Foto(string n) { try { File.WriteAllBytes(Path.Combine(pasta, n), Olhos.Foto(System.Windows.Forms.SystemInformation.VirtualScreen, 1600).Item1); } catch (Exception e) { Dizer("info  foto: " + e.Message); } }
        Dizer("info  Notepad no menu Iniciar: " + (Maos.Achar("Notepad")?.Nome ?? "não")); var v = new Visor(); var passos = new List<string>(); var ag = new Agente(() => Dados.Recurso("agente.md")); var t = Stopwatch.StartNew(); const string pedido = "escreve “olá, é o Paraquedas: ação 123” no bloco de notas";
        var r = await ag.Cumprir(pedido, pedido, new Memoria().Contexto(pedido), p => { passos.Add(p); v.Mostrar("escreve olá no bloco de notas", p, 0, true); }, default); Prova("abre, digita e confere", r.Feito, $"{r.Texto}; {t.Elapsed.TotalSeconds:0.0}s; {string.Join(" > ", passos)}"); var tela = await Olhos.Olhar(); Dizer($"info  janela: {tela?.App} | {tela?.Titulo} | {tela?.Elementos.Count} elementos\n{tela?.Lista}");
        v.Mostrar("escreve olá no bloco de notas", r.Texto); await Task.Delay(500); Foto("agindo.jpg"); var foco = Win.GetForegroundWindow(); var q = v.Perguntar("exclui o arquivo", new Confirmacao("Posso clicar em “Excluir”?")); await Task.Delay(500); Foto("pergunta.jpg"); Prova("o cartão não rouba o foco", Win.GetForegroundWindow() == foco); v.Responder(true); Prova("sim por voz responde", await q); v.Hide();
        ag.Encerrar(); foreach (var p in Process.GetProcessesByName("notepad")) p.Kill();
    }
}
