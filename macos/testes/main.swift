import Foundation

// Sem acesso ao USB, às preferências do usuário ou ao app Atalhos.
let session = Session()
var bloqueios = 0
var aviso = ""
session.onLock = { bloqueios += 1 }
session.onInfo = { aviso = $0 }

let portas = Port(session) { ["simulada-a", "simulada-b"] }
portas.state = { aviso = $0 }
portas.tick(now: 0)
precondition(aviso.contains("mais de uma") && portas.connectedPath == nil)

let placa = "000000000001"
let outra = "000000000002"
session.selected = placa
func palmas(_ inicio: Double) {
    for pausa in [0.0, 0.3, 0.9] {
        session.receive("PALMAS/1 CLAP", now: inicio + pausa)
    }
    session.receive("PALMAS/1 MATCH", now: inicio + 1.0)
}

precondition(!session.receive("PALMAS/1 READY \(outra) TRAINED"))
session.receive("PALMAS/1 READY \(placa) TRAINED")
palmas(0)
precondition(bloqueios == 0 && aviso.contains("Acertou!"))

session.prepareArming(now: 10)
session.armed = true
session.receive("PALMAS/1 MATCH", now: 10)
precondition(bloqueios == 0)
palmas(12)
precondition(bloqueios == 1)
palmas(14)
precondition(bloqueios == 1)

session.receive("PALMAS/1 ERROR MICROPHONE", now: 30)
palmas(32)
precondition(bloqueios == 1)
session.unplug()
palmas(47)
precondition(bloqueios == 1)
precondition(!session.receive("PALMAS/1 READY \(outra) TRAINED"))
session.receive("PALMAS/1 READY \(placa) TRAINED")
session.armed = false
palmas(60)
precondition(bloqueios == 1 && aviso.contains("Acertou!"))
print("Tudo certo. O bloqueio simulado aconteceu uma única vez.")
