import Foundation

/// Só aceita eventos depois de identificar o firmware. A porta pode mudar quando o cabo volta.
final class Session {
    private(set) var device: String?
    private(set) var trained = false
    private(set) var learning = false
    private var waitingForCancel = false
    private(set) var hardwareFault: String?

    private(set) var beats = 0
    var selected: String?
    var armed = false
    var onInfo: (String) -> Void = { _ in }
    var onChange: () -> Void = {}
    var onLock: () -> Void = {}
    private var lastMatch = -Double.infinity
    private var ignoreBefore = -Double.infinity
    private var recentBeats: [TimeInterval] = []

    func prepareArming(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        // Evita aproveitar um MATCH que já estivesse na fila enquanto o aluno confirmava.
        recentBeats.removeAll()
        ignoreBefore = now
        lastMatch = -Double.infinity
    }

    func requestLearning() {
        waitingForCancel = false
        recentBeats.removeAll()
        learning = true
        onChange()
    }

    func requestCancel() {
        waitingForCancel = true
        onChange()
    }

    func unplug() {
        waitingForCancel = false
        hardwareFault = nil
        recentBeats.removeAll()
        device = nil
        trained = false
        learning = false
        beats = 0
        onChange()
    }

    /// false pede que o monitor procure em outra porta USB.
    @discardableResult
    func receive(_ line: String, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard line.hasPrefix("PALMAS/1 ") else { return true }
        let words = line.split(separator: " ")
        let command = words.dropFirst().first
        if command == "READY" {
            guard words.count == 4, words[2].count == 12,
                words[2].allSatisfy({ "0123456789abcdefABCDEF".contains($0) }),
                ["TRAINED","UNTRAINED"].contains(words[3]) else { return false }
            let id = words[2].uppercased()
            guard selected == nil || selected == id, device == nil || device == id else { return false }
            let changed = device != id || trained != (words[3] == "TRAINED")
            device = id
            trained = words[3] == "TRAINED"
            if waitingForCancel {
                waitingForCancel = false; learning = false; beats = 0; recentBeats.removeAll()
                onInfo(trained ? "Ensino cancelado. O último ritmo guardado continua valendo." : "Ensino cancelado. A placa ainda não tem um ritmo.")
                onChange()
            } else if changed { onInfo(trained ? "A placa lembra do seu ritmo." : "A placa está pronta para aprender três palmas."); onChange() }
            return true
        }
        guard device != nil else { return true }
        switch line {
        case "PALMAS/1 LEARNING":
            recentBeats.removeAll()
            beats = 0; learning = true
            onInfo("Bata três palmas no ritmo que você inventou.")
        case "PALMAS/1 CLAP":
            beats += 1
            if trained && !learning && now >= ignoreBefore {
                recentBeats = Array(recentBeats.filter { now - $0 <= 4.5 }.suffix(2))
                recentBeats.append(now)
            }
            onInfo(learning ? "Ensino · palma \(beats) de 3." : "O microfone ouviu uma palma. Palmas detectadas: \(beats).")
        case "PALMAS/1 LEARNED":
            recentBeats.removeAll()
            trained = true; learning = false
            onInfo("Ritmo guardado na placa. Faça uma pausa e repita para testar.")
        case "PALMAS/1 MATCH":
            guard !learning, hardwareFault == nil, trained, recentBeats.count == 3,
                now - recentBeats[0] <= 4.5, now - recentBeats[2] <= 1.2 else { return true }
            recentBeats.removeAll()
            if armed {
                guard selected == device, now >= ignoreBefore, now - lastMatch >= 12 else { return true }
                lastMatch = now
                onInfo("Ritmo certo. Chamando o atalho do Mac.")
                onLock()
            } else {
                onInfo("Acertou! No teste, o Mac continua aberto.")
            }
        case "PALMAS/1 MISS":
            recentBeats.removeAll()
            onInfo("Ouvi três palmas, mas as pausas foram diferentes. Tente seu ritmo de novo.")
        default:
            if line.hasPrefix("PALMAS/1 ERROR ") {
                learning = false; waitingForCancel = false; recentBeats.removeAll()
                let reason = String(line.dropFirst(15))
                switch reason {
                case "MICROPHONE", "STORAGE":
                    if hardwareFault != reason {
                        hardwareFault = reason
                        onInfo(reason == "MICROPHONE" ? "O microfone da placa não respondeu. Tire e recoloque o cabo e confira a versão da placa." : "A placa não conseguiu ler ou guardar o ritmo na memória. Tire e recoloque o cabo. Se voltar a falhar, confira a gravação.")
                    }
                case "LEARN_TIMEOUT": onInfo("O tempo acabou. Clique em Ensinar meu ritmo e tente de novo.")
                case "RHYTHM_RANGE": onInfo("As pausas ficaram fora da faixa. Clique em Ensinar meu ritmo e deixe de 0,2 a 1,5 segundo entre palmas.")
                default: onInfo("A placa enviou um aviso desconhecido. Confira se está com o programa desta versão.")
                }
            }
        }
        onChange()
        return true
    }
}
