import Cocoa
import Foundation

let shortcutName = "Trancar e apagar a tela (Mac)"
let jobName = "io.github.resolvicomai.trancanapalma.iniciar"
let shortcutTool = URL(fileURLWithPath: "/usr/bin/shortcuts")

func textField(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSTextField {
    let field = NSTextField(wrappingLabelWithString: text)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.maximumNumberOfLines = 0
    field.setContentCompressionResistancePriority(.required, for: .vertical)
    return field
}

final class MacApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Session()
    lazy var port = Port(model)
    let defaults = UserDefaults.standard
    var item: NSStatusItem!
    var window: NSWindow!
    var checker: Timer?
    var runningShortcut: Process?
    let modeLabel = textField("", size: 16, weight: .semibold)
    let boardLabel = textField("", size: 14)
    let activityLabel = textField("Conecte a telinha ES3C28P pelo cabo USB de dados.", size: 16, weight: .medium)
    let history = NSTextView()
    let learn = NSButton(), test = NSButton(), arm = NSButton(), off = NSButton(), usb = NSButton()
    var messages: [String] = []
    let stamp = DateFormatter()
    var connection = ""

    func applicationDidFinishLaunching(_ note: Notification) {
        stamp.dateFormat = "HH:mm:ss"
        model.selected = defaults.string(forKey: "board")
        model.armed = defaults.bool(forKey: "armed") && model.selected != nil && defaults.string(forKey: "shortcut") != nil
        model.onInfo = { [weak self] message in self?.log(message) }
        model.onChange = { [weak self] in self?.refresh() }
        model.onLock = { [weak self] in self?.lock() }
        port.state = { [weak self] text in self?.connection = text; self?.refresh() }
        makeWindow()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let icon = NSImage(systemSymbolName: "hands.clap", accessibilityDescription: "Tranca na Palma") {
            item.button?.image = icon
        } else { item.button?.title = "👏" }
        let menu = NSMenu()
        for (title, action) in [("Abrir Tranca na Palma", #selector(showWindow)), ("Desativar bloqueio", #selector(disarm)), ("Escolher outra placa…", #selector(chooseBoard))] {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: ""); entry.target = self; menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Sair do app", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        refresh()
        checker = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in self?.port.tick() }
        RunLoop.main.add(checker!, forMode: .common)
        if !CommandLine.arguments.contains("--background") { showWindow() }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ note: Notification) { checker?.invalidate(); port.release(); item = nil }

    func makeWindow() {
        window = NSWindow(contentRect: NSRect(x: 0,y: 0,width: 565,height: 480), styleMask: [.titled,.closable,.miniaturizable], backing: .buffered, defer: false)
        window.title = "Tranca na Palma"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("TrancaNaPalma.Window")
        let stack = NSStackView()
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        let host = window.contentView!
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: host.topAnchor, constant: 20)
        ])
        func add(_ view: NSView, full: Bool = true) {
            stack.addArrangedSubview(view)
            if full { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        }
        func row(_ buttons: [NSButton]) -> NSStackView {
            let group = NSStackView(views: buttons)
            group.orientation = .horizontal; group.spacing = 8; return group
        }
        let options: [(NSButton,String,Selector)] = [
            (learn,"Ensinar meu ritmo",#selector(startLearning)),
            (test,"Testar sem trancar",#selector(testMode)),
            (arm,"Ativar bloqueio",#selector(activateMode)),
            (off,"Desativar",#selector(disarm)),
            (usb,"Liberar USB",#selector(toggleUSB))
        ]
        for (button,title,sel) in options { button.title = title; button.bezelStyle = .rounded; button.target = self; button.action = sel }
        add(textField("Tranca na Palma", size: 26, weight: .bold))
        add(modeLabel)
        boardLabel.textColor = .secondaryLabelColor
        add(boardLabel)
        add(activityLabel)
        add(row([learn,test]), full: false)
        add(row([arm,off,usb]), full: false)
        add(textField("Últimos sinais da placa", size: 13, weight: .semibold))
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder
        history.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        history.isEditable = false; history.isSelectable = true
        history.textContainerInset = NSSize(width: 5,height: 6)
        history.isHorizontallyResizable = false; history.isVerticallyResizable = true
        history.autoresizingMask = [.width]
        history.textContainer?.widthTracksTextView = true
        scroll.documentView = history
        add(scroll); scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
        let foot = textField("Fechar a janela deixa o app na barra de menus. Para gravar a placa de novo, use Liberar USB.",size: 12)
        foot.textColor = .secondaryLabelColor
        add(foot)
        stack.bottomAnchor.constraint(lessThanOrEqualTo: host.bottomAnchor, constant: -14).isActive = true
    }

    @objc func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func log(_ text: String) {
        activityLabel.stringValue = text
        messages.append("\(stamp.string(from: Date()))  \(text)")
        if messages.count > 12 { messages.removeFirst(messages.count - 12) }
        history.string = messages.joined(separator: "\n")
        history.scrollToEndOfDocument(nil)
    }

    func refresh() {
        guard window != nil else { return }
        modeLabel.stringValue = model.armed ? "Bloqueio ativo · o ritmo certo vai trancar o Mac" : "Modo de teste · o Mac fica aberto"
        item?.button?.toolTip = "Tranca na Palma · " + (model.armed ? "bloqueio ativo" : "teste")
        if port.paused { boardLabel.stringValue = "USB livre para o gravador. Feche o gravador e clique em Procurar placa para voltar." }
        else if model.device != nil {
            boardLabel.stringValue = "Placa conectada · " + (model.trained ? "ritmo guardado" : "falta ensinar")
        } else { boardLabel.stringValue = connection.isEmpty ? "Procurando o programa das palmas pelo USB…" : connection }
        learn.isEnabled = !port.paused && model.hardwareFault == nil && model.device != nil
        arm.isEnabled = !port.paused && model.hardwareFault == nil && model.device != nil && model.trained && !model.learning && !model.armed
        test.isEnabled = !port.paused
        off.isEnabled = model.armed
        usb.title = port.paused ? "Procurar placa" : "Liberar USB"
    }

    var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents").appendingPathComponent(jobName + ".plist")
    }

    func loginAgent(enable: Bool, at urlOverride: URL? = nil) throws {
        let url = urlOverride ?? agentURL
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url)
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String:Any]
            guard plist?["Label"] as? String == jobName, (plist?["EnvironmentVariables"] as? [String:String])?["TRANCA_NA_PALMA"] == "1" else {
                throw NSError(domain:"Tranca na Palma",code:1,userInfo:[NSLocalizedDescriptionKey:"Já existe um item de início com esse nome. Ele foi preservado."])
            }
            if !enable { try fm.removeItem(at: url); return }
        }
        guard enable else { return }
        let plist: [String:Any] = [
            "Label":jobName,"RunAtLoad":true,"EnvironmentVariables":["TRANCA_NA_PALMA":"1"],
            "ProgramArguments":["/usr/bin/open","-gj","-a",Bundle.main.bundlePath,"--args","--background"]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist,format: .xml,options: 0)
        try fm.createDirectory(at: url.deletingLastPathComponent(),withIntermediateDirectories: true)
        try data.write(to: url,options: .atomic)
    }

    func switchToTest() {
        model.armed = false; defaults.set(false,forKey:"armed")
        do { try loginAgent(enable:false) }
        catch { log("O bloqueio foi desligado. Não consegui retirar o início automático: \(error.localizedDescription)") }
        refresh()
    }

    @objc func disarm() {
        switchToTest()
        log("Bloqueio desativado. O atalho não será executado.")
    }
    @objc func testMode() {
        switchToTest()
        if model.learning {
            if port.send("CANCEL") {
                model.requestCancel()
                log("Encerrando o ensino. Quando a placa responder, teste o último ritmo guardado.")
            }
            return
        }
        log(model.trained ? "Bata as três palmas. Quando aparecer “Acertou!”, o Mac continua aberto." : "Escolha Ensinar meu ritmo para guardar suas três palmas.")
    }
    @objc func startLearning() {
        guard let device = model.device else { return }
        switchToTest()
        model.selected = device; defaults.set(device,forKey:"board")
        if port.send("LEARN") { model.requestLearning(); log("Aguardando o sinal de ensino da placa…") }
    }
    @objc func chooseBoard() {
        let alert = NSAlert()
        alert.messageText = "Trocar a placa que pode trancar o Mac?"
        alert.informativeText = "Isso volta ao modo de teste. Deixe no cabo só a telinha que você quer usar. O ritmo da outra placa continua guardado nela."
        alert.addButton(withTitle:"Escolher outra placa"); alert.addButton(withTitle:"Cancelar")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        switchToTest()
        model.selected = nil
        defaults.removeObject(forKey:"board")
        port.release()
        port.paused = false
        log("Procurando a telinha. Confira a placa antes de ensinar ou ativar.")
        showWindow()
    }
    @objc func toggleUSB() {
        if port.paused {
            port.paused = false
            log("Procurando a telinha pelo USB.")
        } else {
            switchToTest()
            port.paused = true
            port.release()
            log("USB liberado para o gravador.")
        }
        refresh()
    }

    func selectedShortcut() throws -> String {
        let process = Process()
        let out = Pipe()
        process.executableURL = shortcutTool; process.arguments = ["list","--show-identifiers"]
        process.standardOutput = out; process.standardError = FileHandle.nullDevice
        try process.run()
        let bytes = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let prefix = shortcutName + " ("
        let text = String(decoding: bytes,as: UTF8.self)
        let identifiers: [String] = text.split(whereSeparator: \.isNewline).compactMap {
            let line = String($0)
            guard line.hasPrefix(prefix),line.hasSuffix(")") else { return nil }
            let id = String(line.dropFirst(prefix.count).dropLast())
            return UUID(uuidString:id) == nil ? nil : id
        }
        guard process.terminationStatus == 0,identifiers.count == 1 else {
            throw NSError(domain:"Tranca na Palma",code:2,userInfo:[NSLocalizedDescriptionKey:"No app Atalhos precisa existir exatamente um atalho chamado “\(shortcutName)”."])
        }
        return identifiers[0]
    }

    @objc func activateMode() {
        guard let board = model.device,model.hardwareFault == nil,model.trained,!model.learning else { return }
        let alert = NSAlert()
        alert.messageText = "Usar as palmas para trancar o Mac?"
        alert.informativeText = "Confira no app Atalhos se a única ação bloqueia a tela. Ao reconhecer seu ritmo, a placa vai chamar o atalho “\(shortcutName)”. Este app continuará na barra de menus e abrirá em segundo plano nos próximos logins. Mantenha o app nesta pasta. Você pode desligar tudo em Desativar."
        alert.addButton(withTitle:"Ativar bloqueio"); alert.addButton(withTitle:"Voltar ao teste")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard model.device == board,model.hardwareFault == nil,model.trained,!model.learning else { log("A placa foi desconectada durante a confirmação."); return }
        do {
            let id = try selectedShortcut()
            try loginAgent(enable:true)
            defaults.set(id,forKey:"shortcut")
            defaults.set(board,forKey:"board"); model.selected = board
            port.dropPendingInput()
            model.prepareArming()
            defaults.set(true,forKey:"armed"); model.armed = true
            log("Pronto. A próxima sequência correta vai chamar o atalho. Se o macOS pedir permissão, confira o nome do atalho antes de autorizar.")
        } catch { switchToTest(); log(error.localizedDescription) }
        refresh()
    }

    func lock() {
        guard model.armed, let id = defaults.string(forKey:"shortcut"),UUID(uuidString:id) != nil,
              runningShortcut?.isRunning != true else { return }
        let process = Process()
        process.executableURL = shortcutTool; process.arguments = ["run",id]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice; process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { [weak self] p in
            DispatchQueue.main.async {
                self?.runningShortcut = nil
                if p.terminationStatus != 0 {
                    self?.switchToTest()
                    self?.log("O app Atalhos devolveu erro \(p.terminationStatus). Confira o atalho “\(shortcutName)” antes de reativar.")
                }
            }
        }
        do { try process.run(); runningShortcut = process }
        catch { switchToTest(); log("Não consegui chamar o atalho: \(error.localizedDescription)") }
    }
}

let instance = NSApplication.shared
instance.setActivationPolicy(.accessory)
let delegate = MacApp()
instance.delegate = delegate
instance.run()
