import Foundation
import Darwin
import IOKit

final class Port {
    let session: Session
    let paths: () -> [String]
    var paused = false
    var state: (String) -> Void = { _ in }
    var connectedPath: String?
    private var fd: Int32 = -1
    private var bytes: [UInt8] = []
    private var droppingLine = false
    private var nextCandidate = 0
    private var probeAt = 0.0
    private var lastHello = -Double.infinity
    private var nextSearch = 0.0
    private var lastReady = 0.0

    init(_ session: Session, paths: @escaping () -> [String] = espPorts) {
        self.session = session
        self.paths = paths
    }

    /// Restringe HELLO às interfaces USB Serial/JTAG nativas dos ESP32, nunca às portas Bluetooth/modem comuns.
    static func espPorts() -> [String] {
        var iter: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOSerialBSDClient"),
            IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        var found: [String] = []
        while true {
            let service = IOIteratorNext(iter)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
            func number(_ key: String) -> Int? {
                (IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault, options) as? NSNumber)?.intValue
            }
            guard number("idVendor") == 0x303a, number("idProduct") == 0x1001,
                let path = IORegistryEntryCreateCFProperty(service, "IOCalloutDevice" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
                path.hasPrefix("/dev/cu.") else { continue }
            found.append(path)
        }
        return found.sorted()
    }

    func release() {
        if fd >= 0 { Darwin.close(fd) }
        fd = -1
        connectedPath = nil
        bytes.removeAll(keepingCapacity: true)
        droppingLine = false
        lastHello = -Double.infinity
        session.unplug()
    }

    func dropPendingInput() {
        if fd >= 0 { tcflush(fd, TCIFLUSH) }
        bytes.removeAll(keepingCapacity: true)
        droppingLine = false
    }

    @discardableResult
    func send(_ command: String) -> Bool {
        guard fd >= 0 else { return false }
        let data = Array(("PALMAS/1 " + command + "\n").utf8)
        let sent = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
        if sent != data.count {
            release()
            state("A comunicação parou. Reconecte o cabo.")
            return false
        }
        return true
    }

    private func connect(_ path: String) -> Bool {
        let opened = Darwin.open(path, O_RDWR | O_NONBLOCK | O_NOCTTY)
        guard opened >= 0 else { return false }
        var config = termios()
        // Não compartilha com um gravador ou outro programa lendo a mesma porta.
        guard ioctl(opened, TIOCEXCL) == 0, tcgetattr(opened, &config) == 0 else { Darwin.close(opened); return false }
        cfmakeraw(&config)
        config.c_cflag |= tcflag_t(CLOCAL | CREAD)
        config.c_cflag &= ~tcflag_t(HUPCL)
        cfsetispeed(&config, speed_t(B115200)); cfsetospeed(&config, speed_t(B115200))
        guard tcsetattr(opened, TCSANOW, &config) == 0 else { Darwin.close(opened); return false }
        tcflush(opened, TCIFLUSH)
        fd = opened
        connectedPath = path
        return true
    }

    func tick(now: Double = ProcessInfo.processInfo.systemUptime) {
        guard !paused else { return }
        if fd < 0 {
            guard now >= nextSearch else { return }
            nextSearch = now + 1
            let available = paths()
            guard !available.isEmpty else { state("Esperando a placa pelo cabo USB de dados."); return }
            if session.selected == nil && available.count > 1 {
                state("Tem mais de uma placa no USB. Conecte só a telinha que vai aprender as palmas.")
                return
            }
            let candidate = available[nextCandidate % available.count]
            nextCandidate = nextCandidate &+ 1
            guard connect(candidate) else { state("A porta USB está ocupada ou não pôde ser aberta. Feche o gravador da placa."); return }
            probeAt = now
            lastReady = now
            state("Conferindo se a placa tem o programa das palmas.")
        }
        var pollState = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = Darwin.poll(&pollState, 1, 0)
        if ready < 0 || (pollState.revents & Int16(POLLHUP | POLLERR | POLLNVAL)) != 0 {
            release(); state("O cabo foi desconectado. Vou aguardar a placa."); return
        }
        if pollState.revents & Int16(POLLIN) != 0 {
            var buffer = [UInt8](repeating: 0, count: 4096)
            let readCount = Darwin.read(fd, &buffer, buffer.count)
            if readCount < 0 && errno != EAGAIN && errno != EWOULDBLOCK {
                release(); state("A leitura do USB parou. Reconecte a placa."); return
            }
            for byte in buffer.prefix(max(0, readCount)) {
                if byte == 10 {
                    if !droppingLine, let line = String(bytes: bytes, encoding: .utf8) {
                        if !session.receive(line, now: now) {
                            release(); state("Essa não é a placa escolhida. Aguardando a sua."); return
                        }
                        if line.hasPrefix("PALMAS/1 READY "), session.device != nil { lastReady = now }
                    }
                    bytes.removeAll(keepingCapacity: true)
                    droppingLine = false
                } else if byte != 13, !droppingLine {
                    if bytes.count < 180 { bytes.append(byte) } else { droppingLine = true }
                }
            }
        }
        if session.device == nil && now - probeAt > 4 {
            release(); state("O programa das palmas não respondeu. Confira a gravação e o cabo."); return
        }
        if session.device != nil && now - lastReady > 15 {
            release(); state("A placa parou de responder. Vou procurar de novo."); return
        }
        let heartbeat = session.device == nil ? 0.7 : 5
        if now - lastHello >= heartbeat {
            lastHello = now
            _ = send("HELLO")
        }
    }
}
