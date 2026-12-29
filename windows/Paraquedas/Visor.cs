using System;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Threading;

namespace Paraquedas;

static class Cor
{
    public static readonly Brush Texto = Tinta(0xF4, 0xEF, 0xFF), Fraco = Tinta(0xB9, 0xA8, 0xDC), Roxo = Tinta(0x8B, 0x4D, 0xFF), Linha = Tinta(0x3A, 0x24, 0x66);
    static Brush Tinta(byte r, byte g, byte b) { var t = new SolidColorBrush(Color.FromRgb(r, g, b)); t.Freeze(); return t; }
    public static Brush Nebulosa() { var g = new RadialGradientBrush { GradientOrigin = new Point(0.15, 0), Center = new Point(0.15, 0), RadiusX = 1.1, RadiusY = 1.6 }; g.GradientStops.Add(new(Color.FromRgb(0x3B, 0x1A, 0x7A), 0)); g.GradientStops.Add(new(Color.FromRgb(0x16, 0x0A, 0x30), 0.5)); g.GradientStops.Add(new(Color.FromRgb(0x07, 0x04, 0x0F), 1)); return g; }
    public static Button Botao(string t, bool forte, Action f)
    {
        var b = new Button { Cursor = System.Windows.Input.Cursors.Hand, Focusable = false, Margin = new Thickness(0, 0, 8, 0), Content = t };
        var m = new FrameworkElementFactory(typeof(Border)); m.SetValue(Border.CornerRadiusProperty, new CornerRadius(14)); m.SetValue(Border.BackgroundProperty, forte ? Roxo : Linha); m.SetValue(Border.PaddingProperty, new Thickness(16, 6, 16, 7));
        var x = new FrameworkElementFactory(typeof(TextBlock)); x.SetValue(TextBlock.TextProperty, t); x.SetValue(TextBlock.ForegroundProperty, Texto); x.SetValue(TextBlock.FontSizeProperty, 13.0); x.SetValue(TextBlock.FontWeightProperty, FontWeights.SemiBold); m.AppendChild(x);
        b.Template = new ControlTemplate(typeof(Button)) { VisualTree = m }; b.Click += (_, _) => f(); return b;
    }
}

/// O cartão no alto da tela: o que ouviu, o que está fazendo, a resposta e as perguntas. Nunca rouba o foco.
public sealed class Visor : Window
{
    readonly TextBlock pedido = new() { FontSize = 12.5, Foreground = Cor.Fraco, TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 0, 0, 4) }, texto = new() { FontSize = 16, Foreground = Cor.Texto, TextWrapping = TextWrapping.Wrap, LineHeight = 23 };
    readonly StackPanel botoes = new() { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 12, 0, 0) }; readonly Border luz = new() { Width = 9, Height = 9, CornerRadius = new CornerRadius(5), Background = Cor.Roxo, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 7, 12, 0) };
    readonly DispatcherTimer some = new(); TaskCompletionSource<bool>? espera; public bool Perguntando => espera != null; public bool Pagamento { get; private set; }
    public Visor()
    {
        Title = "Paraquedas"; WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; Topmost = true; ShowInTaskbar = false; ShowActivated = false; ResizeMode = ResizeMode.NoResize; SizeToContent = SizeToContent.WidthAndHeight; FontFamily = new FontFamily("Segoe UI Variable Text, Segoe UI");
        var col = new StackPanel { MaxWidth = 470, MinWidth = 220 }; col.Children.Add(pedido); col.Children.Add(new ScrollViewer { Content = texto, MaxHeight = 300, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }); col.Children.Add(botoes);
        var l = new StackPanel { Orientation = Orientation.Horizontal }; l.Children.Add(luz); l.Children.Add(col);
        Content = new Border { Margin = new Thickness(24), Padding = new Thickness(20, 15, 22, 17), CornerRadius = new CornerRadius(22), Background = Cor.Nebulosa(), BorderBrush = Cor.Linha, BorderThickness = new Thickness(1), Child = l, Effect = new DropShadowEffect { BlurRadius = 26, ShadowDepth = 5, Opacity = 0.5, Color = Color.FromRgb(0x20, 0x08, 0x50) } };
        SizeChanged += (_, _) => { var a = SystemParameters.WorkArea; Left = a.Left + (a.Width - ActualWidth) / 2; Top = a.Top; }; some.Tick += (_, _) => { some.Stop(); if (!Perguntando && !IsMouseOver) Hide(); else if (!Perguntando) some.Start(); };
        SourceInitialized += (_, _) => { var h = new WindowInteropHelper(this).Handle; Win.SetWindowLong(h, -20, Win.GetWindowLong(h, -20) | 0x08000000 | 0x80); }; // não ativa, fora do Alt+Tab
    }
    public void Mostrar(string p, string t, double segundos = 0, bool agindo = false)
    {
        if (Perguntando) return; pedido.Text = p; pedido.Visibility = p == "" ? Visibility.Collapsed : Visibility.Visible; texto.Text = t; botoes.Children.Clear(); botoes.Visibility = Visibility.Collapsed; luz.Opacity = agindo ? 1 : 0.45; some.Stop(); if (!IsVisible) Show();
        if (segundos > 0) { some.Interval = TimeSpan.FromSeconds(segundos); some.Start(); }
    }
    /// Espera o sim por voz ou por clique. Sem resposta em 40 s, é não.
    public async Task<bool> Perguntar(string p, Confirmacao c)
    {
        Mostrar(p, c.Texto, 0, true); Pagamento = c.Pagamento; var e = espera = new(TaskCreationOptions.RunContinuationsAsynchronously); botoes.Children.Add(Cor.Botao("Fazer", true, () => Responder(true))); botoes.Children.Add(Cor.Botao("Não", false, () => Responder(false))); botoes.Visibility = Visibility.Visible;
        var r = await Task.WhenAny(e.Task, Task.Delay(40000)) == e.Task && await e.Task; if (espera == e) espera = null; botoes.Visibility = Visibility.Collapsed; return r;
    }
    public void Responder(bool sim) { var e = espera; espera = null; e?.TrySetResult(sim); }
}

/// Primeira abertura: diz o que ele ouve e envia antes de ligar o microfone.
public static class BoasVindas
{
    public static bool Aceitou()
    {
        var ok = false; var w = new Window { Title = "Paraquedas", Width = 560, SizeToContent = SizeToContent.Height, WindowStartupLocation = WindowStartupLocation.CenterScreen, ResizeMode = ResizeMode.NoResize, Background = Cor.Nebulosa(), FontFamily = new FontFamily("Segoe UI Variable Text, Segoe UI") };
        var s = new StackPanel { Margin = new Thickness(34, 28, 34, 30) }; void T(string t, double n, Brush c, double m, bool b = false) => s.Children.Add(new TextBlock { Text = t, FontSize = n, Foreground = c, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 0, m), FontWeight = b ? FontWeights.SemiBold : FontWeights.Normal, LineHeight = n * 1.45 });
        T("O Paraquedas ouve o tempo todo, sem palavra de ativação", 22, Cor.Texto, 14, true); T("Versão experimental, nunca testada num Windows. Começa só observando: ele diz quando entendeu, sem mexer em nada.", 13, Cor.Fraco, 16);
        foreach (var x in new[] { "O microfone fica aberto. O áudio é transcrito neste PC e não é gravado.", "O texto do que ele ouve vai para o Claude, com o seu login do Claude Code, para decidir se era com ele. Isso inclui conversas por perto: avise quem estiver junto.", "No modo Agir, quando você pede algo, ele envia também a imagem da janela aberta, e clica e digita no seu lugar.", "Ele pergunta antes de pagar, e antes de apagar ou enviar algo que você não pediu. Esc interrompe na hora." }) T("•  " + x, 14.5, Cor.Texto, 9);
        if (Sessao.Achar() == null) T("Não achei o Claude Code neste PC. Instale, faça login e abra o Paraquedas de novo.", 14, Cor.Fraco, 6, true);
        var l = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 16, 0, 0) }; l.Children.Add(Cor.Botao("Ligar o microfone e começar", true, () => { ok = true; w.Close(); })); l.Children.Add(Cor.Botao("Agora não", false, w.Close)); s.Children.Add(l); w.Content = s; w.ShowDialog(); return ok;
    }
}
