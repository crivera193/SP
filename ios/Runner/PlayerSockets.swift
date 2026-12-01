import CoreBluetooth
import Flutter

// One native stream pair per invitation. Only a consented GATT peer gets its PSM.
final class PlayerSockets {
    private let channel: FlutterMethodChannel
    private var links: [String: PlayerLink] = [:]
    init(_ messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "sp/player_socket", binaryMessenger: messenger)
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            if call.method == "supported" { result(true); return }
            guard let args = call.arguments as? [String: Any], let id = args["id"] as? String,
                  UUID(uuidString: id) != nil else { result(FlutterError(code:"id",message:"Invalid request",details:nil)); return }
            switch call.method {
            case "close":
                self.links.removeValue(forKey:id)?.close(); result(nil)
            case "send":
                guard let link = self.links[id], let body = args["body"] as? String,
                      link.send(body) else { result(FlutterError(code:"closed",message:"Message could not be sent",details:nil)); return }
                result(nil)
            case "listen", "connect":
                guard self.links[id] == nil, let address = args["device"] as? String,
                      let peer = UUID(uuidString:address) else { result(FlutterError(code:"peer",message:"Invalid peer",details:nil)); return }
                let link = PlayerLink(id, peer, call.method == "listen", args["psm"] as? Int ?? 0, result)
                self.links[id] = link
                link.emit = { [weak self, weak link] state, body in
                    guard let self = self, let link = link, self.links[id] === link else { return }
                    var event: [String:Any] = ["id":id,"state":state]
                    if let body = body { event["body"] = body }
                    self.channel.invokeMethod("event",arguments:event)
                    if state == "closed" { self.links.removeValue(forKey:id) }
                }
                link.start()
            default: result(FlutterMethodNotImplemented)
            }
        }
    }
}

private final class PlayerLink: NSObject, CBCentralManagerDelegate, CBPeripheralManagerDelegate, CBPeripheralDelegate, StreamDelegate {
    let id: String, peer: UUID, server: Bool
    var psm: CBL2CAPPSM
    var reply: FlutterResult?
    var emit: ((String,String?) -> Void)?
    var central: CBCentralManager?, manager: CBPeripheralManager?, remote: CBPeripheral?, channel: CBL2CAPChannel?
    var incoming = Data(), outgoing = Data()
    var ready = false, closed = false, opening = false
    init(_ id: String, _ peer: UUID, _ server: Bool, _ psm: Int, _ reply: @escaping FlutterResult) {
        self.id=id; self.peer=peer; self.server=server; self.psm=UInt16(clamping:psm); self.reply=reply
    }
    func start() {
        if server { manager=CBPeripheralManager(delegate:self,queue:.main) }
        else { central=CBCentralManager(delegate:self,queue:.main) }
        DispatchQueue.main.asyncAfter(deadline:.now()+30) { [weak self] in
            if let self = self, !self.ready { self.close() }
        }
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .unknown || central.state == .resetting { return }
        guard central.state == .poweredOn else { close(); return }
        if opening { return }; opening=true
        guard let p=central.retrievePeripherals(withIdentifiers:[peer]).first else { close(); return }
        remote=p; p.delegate=self; central.connect(p)
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        if !closed { peripheral.openL2CAPChannel(psm) }
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) { close() }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) { close() }
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        if peripheral.state == .unknown || peripheral.state == .resetting { return }
        guard peripheral.state == .poweredOn else { close(); return }
        if !opening { opening=true; peripheral.publishL2CAPChannel(withEncryption:true) }
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, didPublishL2CAPChannel PSM: CBL2CAPPSM, error: Error?) {
        guard error == nil, !closed else { if error == nil { peripheral.unpublishL2CAPChannel(PSM) }; close(); return }
        psm=PSM; reply?(Int(PSM)); reply=nil
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, didOpen channel: CBL2CAPChannel?, error: Error?) { attach(channel) }
    func peripheral(_ peripheral: CBPeripheral, didOpen channel: CBL2CAPChannel?, error: Error?) { attach(channel) }
    func attach(_ c: CBL2CAPChannel?) {
        guard let c=c else { close(); return }
        guard !closed, channel == nil, c.peer.identifier == peer else {
            c.inputStream.close(); c.outputStream.close(); return
        }
        channel=c
        for stream: Stream in [c.inputStream,c.outputStream] {
            stream.delegate=self; stream.schedule(in:.main,forMode:.common); stream.open()
        }
        if !server { outgoing.append(contentsOf:id.utf8); flush() }
    }
    func send(_ text: String) -> Bool {
        let bytes=Data(text.utf8)
        guard ready, !closed, (1...4096).contains(bytes.count), outgoing.count < 32768 else { return false }
        outgoing.append(UInt8(bytes.count >> 8)); outgoing.append(UInt8(bytes.count & 255)); outgoing.append(bytes); flush()
        return !closed
    }
    func stream(_ stream: Stream, handle event: Stream.Event) {
        guard !closed else { return }
        if event.contains(.errorOccurred) || event.contains(.endEncountered) { close(); return }
        if event.contains(.hasSpaceAvailable) { flush() }
        if event.contains(.hasBytesAvailable), let input = channel?.inputStream {
            var buf=[UInt8](repeating:0,count:4096)
            let n=input.read(&buf,maxLength:buf.count)
            guard n>0 else { close(); return }
            incoming.append(contentsOf:buf.prefix(n))
            if !ready {
                let proof=Data(id.utf8)
                guard incoming.count >= proof.count else { return }
                guard incoming.prefix(proof.count) == proof else { close(); return }
                incoming.removeFirst(proof.count)
                if server { outgoing.append(proof); flush() }
                ready=true; reply?(nil); reply=nil; emit?("connected",nil)
            }
            while incoming.count >= 2 {
                let header=Array(incoming.prefix(2))
                let len=Int(header[0])*256+Int(header[1])
                guard (1...4096).contains(len) else { close(); return }
                guard incoming.count >= len+2 else { return }
                guard let text=String(data:incoming.dropFirst(2).prefix(len),encoding:.utf8) else { close(); return }
                incoming.removeFirst(len+2); emit?("message",text)
            }
        }
    }
    func flush() {
        guard let out=channel?.outputStream else { return }
        while out.hasSpaceAvailable && !outgoing.isEmpty {
            let n=outgoing.withUnsafeBytes { ptr in
                out.write(ptr.bindMemory(to:UInt8.self).baseAddress!,maxLength:ptr.count)
            }
            if n<0 { close(); return }; if n==0 { return }; outgoing.removeFirst(n)
        }
    }
    func close() {
        if closed { return }; closed=true
        if let c=channel {
            for stream: Stream in [c.inputStream,c.outputStream] {
                stream.delegate=nil; stream.close(); stream.remove(from:.main,forMode:.common)
            }
        }
        if let remote=remote { central?.cancelPeripheralConnection(remote) }
        if server, psm != 0 { manager?.unpublishL2CAPChannel(psm) }
        reply?(FlutterError(code:"closed",message:"Bluetooth connection ended",details:nil)); reply=nil
        emit?("closed",nil)
    }
}
