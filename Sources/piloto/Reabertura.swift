import AppKit

/// Fecha por completo e só então abre de novo. Duas cópias vivas ao mesmo tempo disputam o microfone, e ele fica piscando.
enum Reabertura {
    /// Um ajudante do próprio macOS espera este processo sair. Se o app não ficar de pé e houver o anterior, ele volta.
    private static let roteiro = #"""
    pid="$1"; app="$2"; antigo="$3"; i=0
    while kill -0 "$pid" 2>/dev/null; do i=$((i+1)); [ "$i" -eq 100 ] && kill -9 "$pid"; sleep 0.1; done
    sleep 0.5
    vivo() { ps -axo command= | grep -F "$app/Contents/MacOS/" | grep -qv grep; }
    tentar() { /usr/bin/open "$app"; n=0; while [ "$n" -lt 20 ]; do sleep 0.5; n=$((n+1)); [ "$n" -ge 6 ] && vivo && return 0; done; return 1; }
    tentar && exit 0
    if [ -n "$antigo" ] && [ -d "$antigo" ]; then mv "$app" "$(dirname "$antigo")/recusada.app" && mv "$antigo" "$app" && tentar; fi
    """#
    static func agendar(_ app: URL, anterior: URL? = nil) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", roteiro, "reabrir", "\(getpid())", app.path, anterior?.path ?? ""]
        p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try p.run()
    }
}
