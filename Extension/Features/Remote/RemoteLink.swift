@preconcurrency import AVFoundation
import CoreMedia
import Foundation
@preconcurrency import Network

/// The connection with the PC, on a queue of its own: sends the phone's mouse and keys, reads the PC's messages and
/// decodes its screen (H.264) straight into the picture's renderer, and tells the session the rest (`Event`).
nonisolated final class RemoteLink: @unchecked Sendable {
    enum Event: Sendable {
        /// `pc`, `port`, `addresses`: who the PC is and where (to save it); `key`: given after the code, to come back
        /// without it.
        case welcome(width: Int, height: Int, name: String, pc: String, port: Int, addresses: [String], key: String?)
        case denied(String)
        case cursor(x: Double, y: Double, visible: Bool)
        /// The cursor's picture: its size and hot spot in the PC's pixels, RGBA rows (straight alpha).
        case shape(width: Int, height: Int, hotX: Int, hotY: Int, rgba: Data)
        case locked(Bool)
        case ended(String?)
    }

    private let queue = DispatchQueue(label: "vn.id.thinhnd.extension.remote", qos: .userInteractive)
    private let endpoints: [NWEndpoint]
    /// The addresses being tried, at once; the first ready one becomes `connection`.
    private var tries: [NWConnection] = []
    private var failedTries = 0
    private var connection: NWConnection?
    private let hello: Data
    private let video: VideoStream
    private let onEvent: @Sendable (Event) -> Void
    private var buffer: [UInt8] = []
    private var head = 0
    private var ended = false
    private var pinger: DispatchSourceTimer?
    /// Seconds since the connection was made (on the queue's timer), and when a fresh stream was last asked for.
    private var ticks = 0
    private var keyAskedAt = Date.distantPast

    init(
        target: RemoteTarget, code: String, key: String?, device: String, renderer: AVSampleBufferVideoRenderer,
        onEvent: @escaping @Sendable (Event) -> Void
    ) {
        endpoints = target.endpoints
        // a saved PC: its key instead of the code
        let greeting = key.map { ["key": $0, "name": device] } ?? ["code": code, "name": device]
        let json = (try? JSONSerialization.data(withJSONObject: greeting)) ?? Data()
        hello = RemoteMessage.frame(RemoteMessage.hello, json)
        video = VideoStream(renderer: renderer)
        self.onEvent = onEvent
    }

    private static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.connectionTimeout = 8
        return NWParameters(tls: nil, tcp: tcp)
    }

    /// Every address at once (the Wi-Fi one and Tailscale's); 10 seconds without an answer: over.
    func start() {
        queue.async { [self] in
            for endpoint in endpoints {
                let attempt = NWConnection(to: endpoint, using: Self.parameters())
                attempt.stateUpdateHandler = { [weak self] state in self?.tried(attempt, state) }
                tries.append(attempt)
                attempt.start(queue: queue)
            }
            if tries.isEmpty { finish(nil) }
            queue.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let self, self.connection == nil else { return }
                self.finish(String(localized: "Máy tính không trả lời.", bundle: .app))
            }
        }
    }

    func close() {
        queue.async { [self] in
            finish(nil)
        }
    }

    // ---- the phone's ----

    func send(_ data: Data) {
        queue.async { [self] in
            connection?.send(content: data, completion: .contentProcessed { _ in })
        }
    }

    // ---- the connection ----

    private func tried(_ attempt: NWConnection, _ state: NWConnection.State) {
        guard connection == nil, !ended else { return }
        switch state {
        case .ready:
            connection = attempt
            for other in tries where other !== attempt {
                other.stateUpdateHandler = nil
                other.cancel()
            }
            tries = []
            attempt.stateUpdateHandler = { [weak self] state in self?.changed(state) }
            ready()
        case .failed(let error), .waiting(let error):
            attempt.stateUpdateHandler = nil
            attempt.cancel()
            failedTries += 1
            if failedTries >= tries.count { finish(error.localizedDescription) }
        default:
            break
        }
    }

    private func ready() {
        guard let connection else { return }
        connection.send(content: hello, completion: .contentProcessed { _ in })
        receive()
        // every second: a ping every 5, and a fresh stream asked for when no picture was shown for 3 seconds (else
        // the picture stays black while the cursor still moves)
        video.shownAt = Date()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.ticks += 1
            if self.ticks % 5 == 0 { self.send(RemoteMessage.frame(RemoteMessage.ping)) }
            let now = Date()
            if now.timeIntervalSince(self.video.shownAt) > 3, now.timeIntervalSince(self.keyAskedAt) > 3 {
                self.keyAskedAt = now
                self.send(RemoteMessage.frame(RemoteMessage.keyframe))
            }
        }
        timer.resume()
        pinger = timer
    }

    private func changed(_ state: NWConnection.State) {
        switch state {
        case .failed(let error), .waiting(let error):
            finish(error.localizedDescription)
        case .cancelled:
            finish(nil)
        default:
            break
        }
    }

    private func receive() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] data, _, complete, error in
            guard let self, !self.ended else { return }
            if let data, !data.isEmpty {
                self.buffer.append(contentsOf: data)
                self.parse()
            }
            if let error {
                self.finish(error.localizedDescription)
            } else if complete {
                self.finish(nil)
            } else {
                self.receive()
            }
        }
    }

    /// Every whole message in the buffer.
    private func parse() {
        while buffer.count - head >= 5 {
            let kind = buffer[head]
            let length = Int(buffer[head + 1]) << 24 | Int(buffer[head + 2]) << 16 | Int(buffer[head + 3]) << 8
                | Int(buffer[head + 4])
            guard buffer.count - head - 5 >= length else { break }
            let payload = buffer[(head + 5)..<(head + 5 + length)]
            head += 5 + length
            handle(kind, payload)
            if ended { return }
        }
        if head > 0, head == buffer.count || head > 1 << 20 {
            buffer.removeFirst(head)
            head = 0
        }
    }

    private func handle(_ kind: UInt8, _ payload: ArraySlice<UInt8>) {
        switch kind {
        case RemoteMessage.video:
            video.feed(payload)
        case RemoteMessage.cursor where payload.count >= 9:
            let x = Double(RemoteMessage.float(payload, at: 0))
            let y = Double(RemoteMessage.float(payload, at: 4))
            onEvent(.cursor(x: x, y: y, visible: payload[payload.startIndex + 8] != 0))
        case RemoteMessage.shape where payload.count >= 8:
            let start = payload.startIndex
            let number = { (at: Int) in Int(payload[start + at]) << 8 | Int(payload[start + at + 1]) }
            let width = number(0)
            let height = number(2)
            guard width > 0, height > 0, payload.count == 8 + width * height * 4 else { break }
            onEvent(.shape(width: width, height: height, hotX: number(4), hotY: number(6),
                           rgba: Data(payload[(start + 8)...])))
        case RemoteMessage.welcome:
            let value = (try? JSONSerialization.jsonObject(with: Data(payload))) as? [String: Any] ?? [:]
            onEvent(.welcome(
                width: value["width"] as? Int ?? 1920, height: value["height"] as? Int ?? 1080,
                name: value["name"] as? String ?? "", pc: value["pc"] as? String ?? "",
                port: value["port"] as? Int ?? Int(RemoteMessage.port),
                addresses: value["addresses"] as? [String] ?? [], key: value["key"] as? String))
        case RemoteMessage.denied:
            let value = (try? JSONSerialization.jsonObject(with: Data(payload))) as? [String: Any] ?? [:]
            onEvent(.denied(value["reason"] as? String ?? ""))
            finish(nil, silent: true)
        case RemoteMessage.locked where !payload.isEmpty:
            onEvent(.locked(payload[payload.startIndex] != 0))
        case RemoteMessage.bye:
            finish("bye")
        default:
            break
        }
    }

    private func finish(_ reason: String?, silent: Bool = false) {
        guard !ended else { return }
        ended = true
        pinger?.cancel()
        pinger = nil
        for attempt in tries {
            attempt.stateUpdateHandler = nil
            attempt.cancel()
        }
        tries = []
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        if !silent { onEvent(.ended(reason)) }
    }
}

/// The PC's screen as H.264 (Annex B, cut anywhere): split into NAL units, gathered into frames, each frame shown at
/// once (no clock: the newest picture is always the one on screen). Lives on the link's queue.
nonisolated final class VideoStream {
    private let renderer: AVSampleBufferVideoRenderer
    private var pending: [UInt8] = []
    /// Where the NAL being read starts in `pending` (after its start code).
    private var nalStart: Int?
    private var scanFrom = 0
    private var sps: [UInt8]?
    private var pps: [UInt8]?
    private var format: CMVideoFormatDescription?
    /// The slices of the frame being gathered.
    private var slices: [[UInt8]] = []
    private var sliceIsKey = false
    /// After a new format or a decoder reset: nothing is shown until a key frame.
    private var needsKey = true
    /// When a picture was last given to the screen.
    var shownAt = Date()

    init(renderer: AVSampleBufferVideoRenderer) {
        self.renderer = renderer
    }

    func feed(_ bytes: ArraySlice<UInt8>) {
        pending.append(contentsOf: bytes)
        let count = pending.count
        var found: [(start: Int, code: Int)] = []
        pending.withUnsafeBufferPointer { p in
            var i = scanFrom
            while i + 2 < count {
                if p[i + 2] > 1 {
                    i += 3
                } else if p[i] == 0, p[i + 1] == 0, p[i + 2] == 1 {
                    found.append((i + 3, i))
                    i += 3
                } else {
                    i += 1
                }
            }
        }
        for mark in found {
            if let start = nalStart {
                var end = mark.code
                while end > start, pending[end - 1] == 0 { end -= 1 }
                if end > start { nal(Array(pending[start..<end])) }
            }
            nalStart = mark.start
        }
        scanFrom = max(count - 2, nalStart ?? 0)
        // keep only the NAL still being read
        let keep = nalStart ?? max(0, count - 2)
        if keep > 0 {
            pending.removeFirst(keep)
            scanFrom -= keep
            if nalStart != nil { nalStart = 0 }
        }
    }

    private func nal(_ unit: [UInt8]) {
        guard let header = unit.first else { return }
        switch header & 0x1F {
        case 7:
            flush()
            if sps != unit {
                sps = unit
                format = nil
            }
        case 8:
            flush()
            if pps != unit {
                pps = unit
                format = nil
            }
        case 1, 5:
            // first_mb_in_slice == 0 (its ue(v) is the bit 1): a new frame starts
            if unit.count > 1, unit[1] & 0x80 != 0 { flush() }
            slices.append(unit)
            if header & 0x1F == 5 { sliceIsKey = true }
        default:
            flush() // access unit delimiter, SEI, filler: the frame before is whole
        }
    }

    /// The frame gathered, to the screen.
    private func flush() {
        guard !slices.isEmpty else { return }
        defer {
            slices = []
            sliceIsKey = false
        }
        if format == nil {
            format = Self.format(sps: sps, pps: pps)
            needsKey = true
        }
        guard let format else { return }
        if needsKey {
            guard sliceIsKey else { return }
            needsKey = false
        }
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
            renderer.flush()
            if !sliceIsKey {
                needsKey = true
                return
            }
        }
        guard let sample = Self.sample(slices, format: format) else { return }
        renderer.enqueue(sample)
        shownAt = Date()
    }

    private static func format(sps: [UInt8]?, pps: [UInt8]?) -> CMVideoFormatDescription? {
        guard let sps, let pps else { return nil }
        var description: CMFormatDescription?
        let status = sps.withUnsafeBufferPointer { s in
            pps.withUnsafeBufferPointer { p -> OSStatus in
                guard let spsBase = s.baseAddress, let ppsBase = p.baseAddress else { return -1 }
                let pointers: [UnsafePointer<UInt8>] = [spsBase, ppsBase]
                let sizes = [s.count, p.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault, parameterSetCount: 2, parameterSetPointers: pointers,
                    parameterSetSizes: sizes, nalUnitHeaderLength: 4, formatDescriptionOut: &description)
            }
        }
        return status == noErr ? description : nil
    }

    /// The slices as one sample (each with its 4-byte length), shown as soon as it is decoded.
    private static func sample(_ slices: [[UInt8]], format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(slices.reduce(0) { $0 + $1.count + 4 })
        for slice in slices {
            let length = UInt32(slice.count)
            bytes.append(contentsOf: [UInt8(length >> 24 & 0xFF), UInt8(length >> 16 & 0xFF),
                                      UInt8(length >> 8 & 0xFF), UInt8(length & 0xFF)])
            bytes.append(contentsOf: slice)
        }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0, dataLength: bytes.count,
            flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr, let block
        else { return nil }
        let copied = bytes.withUnsafeBytes { raw -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(
                with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count)
        }
        guard copied == noErr else { return nil }
        var sample: CMSampleBuffer?
        var size = bytes.count
        guard CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format, sampleCount: 1,
            sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1, sampleSizeArray: &size,
            sampleBufferOut: &sample) == noErr, let sample
        else { return nil }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dictionary, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sample
    }
}
