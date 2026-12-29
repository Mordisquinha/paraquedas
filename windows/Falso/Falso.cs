// Imita o Claude Code nos testes: respostas fixas, sem rede nem login. Prova o caminho no Windows, não a inteligência.
using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json.Nodes;

Console.OutputEncoding = new UTF8Encoding(false); Console.InputEncoding = new UTF8Encoding(false);
var regra = Array.IndexOf(args, "--system-prompt-file") is >= 0 and var i ? File.ReadAllText(args[i + 1]) : ""; var projeto = args.Contains("--append-system-prompt");
void Fim(string r) { Console.WriteLine(new JsonObject { ["type"] = "result", ["is_error"] = false, ["result"] = r, ["session_id"] = "falso-1" }.ToJsonString()); Console.Out.Flush(); }
if (projeto)
{
    var fala = Console.In.ReadToEnd(); File.WriteAllText("feito.txt", fala); Console.WriteLine("{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"name\":\"Write\",\"input\":{\"file_path\":\"C:\\\\x\\\\feito.txt\"}}]}}"); Fim("Criei o arquivo feito.txt."); return;
}
var turno = 0; var texto = "";
while (Console.In.ReadLine() is { } l)
{
    var c = JsonNode.Parse(l)!["message"]!["content"]!; var t = c is JsonArray a ? string.Join("\n", a.Select(x => (string?)x!["text"] ?? "")) : (string)c!; turno++;
    if (!regra.StartsWith("Você controla")) { Fim("{\"confianca\":95,\"acao\":\"outra\",\"alvo\":\"\",\"texto\":\"\",\"simples\":false}"); continue; }
    if (turno == 1) { texto = t.Split('“', '”').ElementAtOrDefault(1) ?? ""; Fim("{\"passos\":[{\"acao\":\"abrir_app\",\"alvo\":\"Notepad\"}]}"); }
    else if (turno == 2) Fim(new JsonObject { ["passos"] = new JsonArray(new JsonObject { ["acao"] = "digitar", ["texto"] = texto }) }.ToJsonString());
    else Fim(t.Contains(texto) ? "{\"passos\":[{\"acao\":\"concluido\",\"texto\":\"Escrevi no Bloco de Notas\"}]}" : turno > 5 ? "{\"passos\":[{\"acao\":\"impossivel\",\"texto\":\"o texto não apareceu na lista\"}]}" : "{\"passos\":[{\"acao\":\"esperar\"}]}");
}
