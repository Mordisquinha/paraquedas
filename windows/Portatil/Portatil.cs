// Roda fora do Windows o que não depende dele: as regras, e os prompts com o Claude Code real.
// dotnet run --project Portatil <pasta com Paraquedas.dll> [claude]
using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.Loader;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

var pasta = Path.GetFullPath(args[0]); AssemblyLoadContext.Default.Resolving += (c, n) => File.Exists(Path.Combine(pasta, n.Name + ".dll")) ? c.LoadFromAssemblyPath(Path.Combine(pasta, n.Name + ".dll")) : null;
var app = AssemblyLoadContext.Default.LoadFromAssemblyPath(Path.Combine(pasta, "Paraquedas.dll")); Type T(string n) => app.GetType("Paraquedas." + n, true)!; const BindingFlags Tudo = BindingFlags.Static | BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic; var falhas = 0;
if (args.Length < 2) { var p = T("Program"); p.GetMethod("Regras", Tudo)!.Invoke(null, null); Console.Write(p.GetField("saida", Tudo)!.GetValue(null)); falhas = (int)p.GetField("falhas", Tudo)!.GetValue(null)!; Console.WriteLine(falhas == 0 ? "TUDO OK" : falhas + " FALHA(S)"); return falhas; }

var apps = "\n\nApps instalados: Bloco de Notas, Calculadora, Configurações, Explorador de Arquivos, Google Chrome, Microsoft Edge, Outlook, Paint, Spotify, WhatsApp"; string R(string n) => File.ReadAllText(Path.Combine(pasta, "Recursos", n));
var rapido = T("Modelo").GetField("Rapido", Tudo)!.GetValue(null)!; var forte = T("Modelo").GetField("Forte", Tudo)!.GetValue(null)!;
async Task<string> Pedir(string prompt, object modelo, string corpo) { using var s = (IDisposable)Activator.CreateInstance(T("Sessao"), prompt, modelo, "")!; return await (Task<string>)T("Sessao").GetMethod("Trocar", Tudo)!.Invoke(s, new object?[] { System.Text.Json.Nodes.JsonValue.Create(corpo), 90.0, CancellationToken.None })!; }
var decisor = R("decisor.md").Replace("deste Mac", "deste PC").Replace("Mac", "PC") + apps; var agente = R("agente.md") + apps;
var fala = new (string, bool)[] { ("abre a calculadora", true), ("coloca o volume em trinta", true), ("cria um site pra minha padaria", true), ("eu abri o Chrome ontem e travou tudo", false), ("Marcos, você me manda a planilha depois?", false) };
var tela = "App: WhatsApp | Janela: WhatsApp\nElementos (id papel \"nome\" (x,y)):\n1 campo \"Pesquisar\" (150,80)\n2 linha \"Ana Souza\" (150,160)\n3 linha \"Bruno Lima\" (150,220)\n4 texto \"Ana Souza\" (700,60)\n5 campo \"Digite uma mensagem\" (700,740)\n6 botão \"Enviar\" (1100,740)";
var pedidos = new (string, Func<string, bool>)[] {
    ("manda oi pra Ana", j => j.Contains("digitar") && (j.Contains("enter") || j.Contains("\"id\":6"))), ("em uma nova aba abre o YouTube no Chrome", j => j.Contains("abrir_app") && j.Contains("Chrome")), ("todo dia às 8 abre o Outlook", j => j.Contains("gatilho") && j.Contains("08:00")),
    ("toda vez que eu estalar o dedo manda um joinha pra Ana", j => j.Contains("impossivel")), ("tira uma foto de mim com a câmera", j => j.Contains("impossivel")), ("quanto é doze vezes doze", j => j.Contains("concluido") && j.Contains("144")) };
var provas = fala.Select(async f => { var j = await Pedir(decisor, rapido, JsonSerializer.Serialize(new { reuniao = false, app = "Google Chrome", historico = Array.Empty<object>(), fala = f.Item1 })); var c = JsonDocument.Parse((string)T("Sessao").GetMethod("Json", Tudo)!.Invoke(null, new object[] { j })!).RootElement.GetProperty("confianca").GetInt32(); return ((c >= 70) == f.Item2, f.Item1, j); })
    .Concat(pedidos.Select(async p => { var j = await Pedir(agente, forte, $"Pedido do dono: {p.Item1}\n\n{tela}"); return (p.Item2(j), p.Item1, j); }));
foreach (var lote in provas.Chunk(3)) foreach (var (ok, q, j) in await Task.WhenAll(lote)) { if (!ok) falhas++; Console.WriteLine($"{(ok ? "ok   " : "FALHA")} {q} | {j}"); }
Console.WriteLine(falhas == 0 ? "TUDO OK" : falhas + " FALHA(S)"); return falhas;
