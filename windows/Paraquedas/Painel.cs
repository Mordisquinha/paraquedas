using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Win32;
using F = System.Windows.Forms;

namespace Paraquedas;

/// Junta tudo: fala → era comigo? → faz → mostra e responde. Roda na linha da interface.
public sealed class Painel
{
    readonly Dispatcher ui = Dispatcher.CurrentDispatcher; readonly Visor visor = new(); readonly Ouvido ouvido = new(); readonly Voz voz = new(); readonly Memoria memoria = new(); readonly Gatilhos gatilhos = new(); readonly Fundo fundo = new(); readonly Projetos projetos = new();
    readonly Agente agente; Cerebro cerebro = null!; readonly F.NotifyIcon icone; readonly List<(string Texto, DateTime Em)> falas = new(); readonly Queue<(string Pedido, string Dito)> fila = new(); CancellationTokenSource? atual; bool pausado, saindo, agir = File.Exists(Dados.Arquivo("agir")); (string Pedido, DateTime Em)? duvida; string ultimaHora = "";
    readonly Atalho atalho; readonly System.Drawing.Icon aceso, apagado; bool pronto, ligando; DateTime surdoAte = DateTime.MinValue;
    public Painel()
    {
        agente = new Agente(() => Dados.Recurso("agente.md") + "\n\nApps instalados: " + string.Join(", ", Maos.Apps().Select(a => a.Nome).Take(250))) { Gatilhos = gatilhos, Fundo = fundo, Projetos = projetos, Confirmar = c => visor.Perguntar("Preciso do seu sim", c) };
        aceso = System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!)!; apagado = Atalho.Apagado(aceso); atalho = new Atalho(Pausar);
        icone = new F.NotifyIcon { Icon = aceso, Text = "Paraquedas: ouvindo", Visible = true, ContextMenuStrip = new F.ContextMenuStrip() }; icone.ContextMenuStrip.Opening += (_, e) => { Menu(); e.Cancel = false; };
        ouvido.Surdo = () => voz.Falando || pausado || DateTime.Now < surdoAte; ouvido.AoOuvir = s => ui.BeginInvoke(async () => { try { await Ouviu(s); } catch (Exception e) { Diario.Anotar("fala: " + e.GetType().Name + " " + e.Message); } });
        fundo.AoTerminar = (t, r, bem) => { memoria.Guardar(new Registro { pedido = $"{t.Tipo}: {t.Titulo}", resultado = r, feito = bem }); if (r.TrimEnd().EndsWith('?')) duvida = (t.Titulo, DateTime.Now); visor.Mostrar(t.Titulo, r, Tempo(r)); voz.Falar(r); };
        var relogio = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(120) }; relogio.Tick += (_, _) => Pulso(); relogio.Start();
    }
    static double Tempo(string s) => Math.Clamp(4 + s.Length / 14.0, 5, 40);
    public async Task Ligar()
    {
        visor.Mostrar("", "Preparando a escuta…"); await Task.WhenAll(projetos.Atualizar(), Task.Run(ouvido.Carregar), Task.Run(() => { Maos.Apps(); }));
        cerebro = new Cerebro(Dados.Recurso("decisor.md").Replace("deste Mac", "deste PC").Replace("Mac", "PC") + "\n\nApps instalados: " + string.Join(", ", Maos.Apps().Select(a => a.Nome).Take(250))); cerebro.Aquecer(); agente.Aquecer(); ouvido.Ouvir(); pronto = true; var tecla = Atalho.Gravado(); var livre = atalho.Usar(tecla);
        visor.Mostrar("", Sessao.Achar() == null ? "Ouço você, mas não achei o Claude Code neste PC. Instale e faça login." : (agir ? "Pronto. Pode falar." : "Pronto, só observando. Para eu fazer, escolha Agir no ícone perto do relógio.") + (voz.Nome == null ? " Não há voz em português no Windows, então respondo só por escrito." : "") + (!livre ? $" Outro programa já usa {tecla}: escolha outro atalho no ícone." : tecla != "" ? $" {tecla} liga e desliga a escuta." : ""), 8);
    }
    void Pulso()
    {
        if ((Win.GetAsyncKeyState(0x1B) & 1) != 0 && (atual != null || voz.Falando || visor.Perguntando)) Parar(); Olhos.EmFoco(); var h = DateTime.Now.ToString("HH:mm"); if (h == ultimaHora) return; ultimaHora = h;
        if (!pausado && gatilhos.Disparar("hora", h) is { } g) Pedir(g.faca, g.faca);
    }
    void Parar() { voz.Calar(); visor.Responder(false); fila.Clear(); if (atual != null) { atual.Cancel(); visor.Mostrar("", "Parei.", 3); } }
    /// Outro programa usando o microfone é sinal de chamada.
    public static bool EmReuniao()
    {
        try
        {
            using var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone"); if (k == null) return false; using var n = k.OpenSubKey("NonPackaged"); var eu = Environment.ProcessPath!.Replace('\\', '#');
            static bool Usa(RegistryKey p, string s) { using var x = p.OpenSubKey(s); return x?.GetValue("LastUsedTimeStart") is long a && a > 0 && x.GetValue("LastUsedTimeStop") is long b && b == 0; }
            return k.GetSubKeyNames().Any(s => s != "NonPackaged" && Usa(k, s)) || n != null && n.GetSubKeyNames().Any(s => !s.Equals(eu, StringComparison.OrdinalIgnoreCase) && Usa(n, s));
        }
        catch { return false; }
    }
    public async Task Ouviu(string s)
    {
        if (pausado || saindo) return;
        if (visor.Perguntando) { if (Politica.Recusa(s)) visor.Responder(false); else if (Politica.Confirma(s, visor.Pagamento)) visor.Responder(true); return; }
        if (Politica.OrdemDeParar(s) && (atual != null || voz.Falando)) { Parar(); return; }
        if (gatilhos.Disparar("frase", s) is { } g) { Pedir(g.faca, g.faca); return; }
        var agora = DateTime.Now; var antes = falas.Where(f => (agora - f.Em).TotalSeconds < 180).TakeLast(8).Select(f => new { quem = "alguém", texto = f.Texto, ha_s = (int)(agora - f.Em).TotalSeconds }).ToArray(); falas.Add((s, agora)); if (falas.Count > 40) falas.RemoveRange(0, 20);
        if (duvida is { } d && (agora - d.Em).TotalSeconds < 90 && Politica.Completa(s)) { duvida = null; Pedir($"{d.Pedido}\n(Você perguntou algo e o dono respondeu: {s})", d.Pedido + ". " + s); return; }
        Decisao? r; try { r = await cerebro.Decidir(new { reuniao = EmReuniao(), app = Win.App(Olhos.EmFoco()), historico = antes, fala = s, ultimas_acoes = memoria.Trocas() }, CancellationToken.None); } catch (Aviso e) { visor.Mostrar("", e.Message, 8); return; }
        if (pausado || r == null || r.acao == "nenhuma" || r.confianca < 50) return;
        if (r.confianca < 70 && !await visor.Perguntar(s, new Confirmacao("Isso era comigo?"))) { visor.Hide(); return; }
        if (r.simples == true && r.acao is "abrir_app" or "volume" && atual == null && agir) try { if (r.acao == "volume") Maos.Volume(r.alvo); else { visor.Mostrar(s, $"Abrindo {r.alvo}", 0, true); await Maos.Abrir(r.alvo); } Fim(s, s, r.acao == "volume" ? $"Volume em {r.alvo}" : $"Abri {r.alvo}", true, false); return; } catch (Aviso) { }
        Pedir(s, s);
    }
    async void Pedir(string pedido, string dito)
    {
        if (!agir) { visor.Mostrar(dito, "Entendi que era comigo, mas estou só observando. Para eu fazer, escolha Agir no ícone perto do relógio.", 8); return; }
        if (atual != null) { if (fila.Count < 5) fila.Enqueue((pedido, dito)); return; } fila.Enqueue((pedido, dito));
        while (fila.TryDequeue(out var p))
        {
            using var c = atual = new CancellationTokenSource(); voz.Calar(); visor.Mostrar(p.Dito, "Entendi", 0, true);
            try { var r = await agente.Cumprir(p.Pedido, p.Dito, memoria.Contexto(p.Dito) + gatilhos.Resumo + projetos.Resumo + fundo.Resumo, t => visor.Mostrar(p.Dito, t, 0, true), c.Token); Fim(p.Pedido, p.Dito, r.Texto, r.Feito, Politica.Pergunta(p.Dito) || !r.Feito); }
            catch (OperationCanceledException) { memoria.Guardar(new Registro { pedido = p.Pedido, resultado = "o dono interrompeu" }); }
            catch (Exception e) { if (e is not Aviso) Diario.Anotar("pedido: " + e); Fim(p.Pedido, p.Dito, e is Aviso ? e.Message : "Algo deu errado aqui. Tente de novo.", false, false); }
            finally { atual = null; }
        }
    }
    void Fim(string pedido, string dito, string texto, bool feito, bool fala) { memoria.Guardar(new Registro { pedido = pedido, resultado = texto, feito = feito, app = Win.App(Olhos.EmFoco()) }); duvida = texto.TrimEnd().EndsWith('?') ? (dito, DateTime.Now) : null; visor.Mostrar(dito, texto, Tempo(texto)); if (fala) voz.Falar(texto); }
    void Menu()
    {
        var m = icone.ContextMenuStrip!.Items; m.Clear(); F.ToolStripMenuItem I(string t, Action f) { var i = new F.ToolStripMenuItem(t); i.Click += (_, _) => f(); return i; } string Curto(string s) => s.Length > 60 ? s[..60] + "…" : s;
        var ouvir = I(pausado ? "Voltar a ouvir" : "Parar de ouvir", Pausar); ouvir.ShortcutKeyDisplayString = atalho.Atual; m.Add(ouvir); m.Add(I(agir ? "Modo: Agir (trocar para Observar)" : "Modo: Observar (trocar para Agir)", Trocar)); foreach (var t in fundo.Itens.ToArray()) m.Add(I($"Cancelar {t.Tipo}: {Curto(t.Titulo)}", () => fundo.Parar(t))); m.Add(new F.ToolStripSeparator());
        var g = new F.ToolStripMenuItem("Gatilhos"); if (gatilhos.Itens.Count == 0) g.DropDownItems.Add(new F.ToolStripMenuItem("Nenhum. Peça por voz: “sempre que eu disser…”") { Enabled = false });
        foreach (var x in gatilhos.Itens.ToArray()) { var i = new F.ToolStripMenuItem(Curto($"{x.Quando}: {x.faca}")) { Checked = x.ligado }; i.DropDownItems.Add(I(x.ligado ? "Pausar" : "Ligar", () => gatilhos.Alternar(x))); i.DropDownItems.Add(I("Apagar", () => gatilhos.Apagar(x))); g.DropDownItems.Add(i); } m.Add(g);
        var teclas = new F.ToolStripMenuItem("Atalho da escuta"); foreach (var o in Atalho.Opcoes.Append("")) { var i = I(o == "" ? "Nenhum" : o, () => TrocarAtalho(o)); i.Checked = o == atalho.Atual; teclas.DropDownItems.Add(i); } m.Add(teclas);
        m.Add(I("Abrir a pasta de dados", () => Process.Start(new ProcessStartInfo(Dados.Pasta) { UseShellExecute = true })?.Dispose())); m.Add(new F.ToolStripSeparator()); m.Add(I("Sair", Sair));
    }
    /// Começa observando: diz que entendeu, sem mexer em nada.
    void Trocar() { agir = !agir; var f = Dados.Arquivo("agir"); if (agir) File.WriteAllText(f, ""); else { Parar(); File.Delete(f); } visor.Mostrar("", agir ? "Agora eu faço o que você pedir. Esc interrompe." : "Agora só observo, sem mexer em nada.", 5); }
    /// Menu e atalho. Desligar fecha o microfone; o que já foi pedido continua.
    async void Pausar()
    {
        if (!pronto || ligando || saindo) return; void Estado() { icone.Icon = pausado ? apagado : aceso; icone.Text = pausado ? "Paraquedas: parado" : "Paraquedas: ouvindo"; } var livre = atual == null && !visor.Perguntando;
        if (!pausado) { pausado = true; ouvido.Parar(); Estado(); Toque.Tocar(false); if (livre) visor.Mostrar("", "Parei de ouvir. O microfone está fechado.", 3); return; }
        ligando = true;
        try
        {
            ouvido.Ouvir(); if (!await ouvido.Chegou(1500)) throw new Aviso("O microfone abriu, mas não entregou som. Confira se ele não está desligado no Windows."); if (saindo) return;
            surdoAte = DateTime.Now.AddMilliseconds(250); pausado = false; Estado(); Toque.Tocar(true); if (livre) visor.Mostrar("", "Voltei a ouvir.", 3); // o próprio som não pode virar começo de fala
        }
        catch (Exception e) { ouvido.Parar(); if (e is not Aviso) Diario.Anotar("microfone: " + e); visor.Mostrar("", e is Aviso ? e.Message : "Não consegui abrir o microfone. Outro programa pode estar usando.", 8); }
        finally { ligando = false; }
    }
    void TrocarAtalho(string s)
    {
        if (!atalho.Usar(s)) { visor.Mostrar("", $"Outro programa já usa {s}." + (atalho.Atual == "" ? "" : $" Continua valendo {atalho.Atual}."), 6); return; }
        File.WriteAllText(Dados.Arquivo("atalho"), s); visor.Mostrar("", s == "" ? "Sem atalho. Use o ícone para ligar e desligar." : $"{s} liga e desliga a escuta.", 4);
    }
    public void Sair() { saindo = true; atual?.Cancel(); fundo.Parar(); atalho.Dispose(); icone.Visible = false; icone.Dispose(); ouvido.Dispose(); cerebro?.Dispose(); agente.Encerrar(); Application.Current.Shutdown(); }
}
