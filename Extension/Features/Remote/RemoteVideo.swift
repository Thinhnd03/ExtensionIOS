@preconcurrency import AVFoundation
import CoreMedia
import Foundation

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

    func feed(_ bytes: Data) {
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
