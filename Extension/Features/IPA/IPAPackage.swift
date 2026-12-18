import Compression
import Foundation
import UIKit

/// What an .ipa holds, read straight from its ZIP directory without unpacking it: enough to show the preview and to
/// turn away a broken, unsafe or incompatible package before anything installed is touched. The runtime (zContainer)
/// unpacks and checks it again when it installs.
nonisolated struct IPAPackage: Sendable {
    var name: String
    var bundleID: String
    var version: String
    var build: String
    var minimumOS: String?
    var executable: String
    /// The CPU types of the executable ("arm64", "arm64e", "armv7"…).
    var architectures: [String]
    /// The executable is encrypted (an App Store copy): it cannot run here.
    var isEncrypted: Bool
    /// The size of the .ipa, and of everything in it once unpacked.
    var fileSize: Int64
    var unpackedSize: Int64
    var entryCount: Int
    /// The app's icon when the package carries it as a PNG (most do, beside Assets.car).
    var iconData: Data?

    /// iPhone / iPad only, per UIDeviceFamily (empty: iPhone).
    var deviceFamilies: [Int]

    /// The version people see, "1.2 (34)".
    var versionText: String { build.isEmpty || build == version ? version : "\(version) (\(build))" }
}

/// Why a package cannot be installed, with what to do (Vietnamese, like the rest of the app).
nonisolated enum IPAPackageError: LocalizedError, Equatable, Sendable {
    case unreadable
    case notZip
    case tooLarge
    case unsafePath(String)
    case link(String)
    case encryptedZip
    case unsupportedCompression
    case suspiciousSize
    case noApp
    case manyApps
    case noInfoPlist
    case badInfoPlist(String)
    case noExecutable(String)
    case notMachO
    case noARM64
    case encryptedApp
    case needsNewerIOS(String)
    case notEnoughSpace(Int64)

    var errorDescription: String? {
        switch self {
        case .unreadable: String(localized: "Không đọc được tệp. Có thể tệp chưa tải xong từ iCloud hoặc đã bị xoá.")
        case .notZip: String(localized: "Tệp này không phải gói IPA hợp lệ (không phải tệp ZIP).")
        case .tooLarge: String(localized: "Tệp quá lớn để cài.")
        case .unsafePath(let path): String(localized: "Gói có đường dẫn không an toàn (\(path)), nên không được cài.")
        case .link(let path): String(localized: "Gói có liên kết tượng trưng (\(path)), nên không được cài.")
        case .encryptedZip: String(localized: "Gói bị đặt mật khẩu (ZIP mã hoá), không giải nén được.")
        case .unsupportedCompression: String(localized: "Gói dùng kiểu nén không hỗ trợ.")
        case .suspiciousSize: String(localized: "Kích thước sau khi giải nén bất thường, gói có thể bị hỏng hoặc độc hại.")
        case .noApp: String(localized: "Không thấy ứng dụng trong gói (thiếu Payload/*.app).")
        case .manyApps: String(localized: "Gói có nhiều ứng dụng trong Payload, không biết cài ứng dụng nào.")
        case .noInfoPlist: String(localized: "Ứng dụng trong gói thiếu Info.plist.")
        case .badInfoPlist(let key): String(localized: "Info.plist của ứng dụng không hợp lệ (thiếu \(key)).")
        case .noExecutable(let name): String(localized: "Gói thiếu tệp chạy \(name).")
        case .notMachO: String(localized: "Tệp chạy của ứng dụng không phải chương trình iOS.")
        case .noARM64: String(localized: "Ứng dụng không có bản arm64 nên không chạy được trên iPhone này.")
        case .encryptedApp: String(localized: "Ứng dụng đã bị mã hoá (bản tải từ App Store), không chạy được. Hãy dùng bản IPA bạn tự build.")
        case .needsNewerIOS(let v): String(localized: "Ứng dụng cần iOS \(v) trở lên.")
        case .notEnoughSpace(let need): String(localized: "Không đủ dung lượng trống: cần khoảng \(ByteCountFormatter.string(fromByteCount: need, countStyle: .file)).")
        }
    }
}

nonisolated extension IPAPackage {
    /// Reads and checks the package at `url` (a local copy: this reads it many times). Throws `IPAPackageError`.
    static func inspect(_ url: URL, systemVersion: String = IPAPackage.systemVersion) throws -> IPAPackage {
        let zip = try ZipReader(url: url)
        let entries = zip.entries

        // every name must stay inside the folder it is unpacked into, and nothing may be a link
        var unpacked: Int64 = 0
        for entry in entries {
            guard ZipReader.isSafePath(entry.name) else { throw IPAPackageError.unsafePath(entry.name) }
            if entry.isSymbolicLink { throw IPAPackageError.link(entry.name) }
            if entry.isEncrypted { throw IPAPackageError.encryptedZip }
            if entry.method != 0 && entry.method != 8 { throw IPAPackageError.unsupportedCompression }
            // a tiny entry that grows to gigabytes is a ZIP bomb, not an app
            if entry.uncompressedSize > 64 << 20, entry.uncompressedSize > max(entry.compressedSize, 1) * 1_000 {
                throw IPAPackageError.suspiciousSize
            }
            unpacked += entry.uncompressedSize
        }
        guard unpacked <= 20 << 30 else { throw IPAPackageError.suspiciousSize }

        // Payload/<Name>.app/: exactly one app
        var apps = Set<String>()
        for entry in entries {
            let parts = entry.name.split(separator: "/", omittingEmptySubsequences: false)
            if parts.count >= 3, parts[0] == "Payload", parts[1].hasSuffix(".app") { apps.insert(String(parts[1])) }
        }
        guard let app = apps.first else { throw IPAPackageError.noApp }
        guard apps.count == 1 else { throw IPAPackageError.manyApps }
        let root = "Payload/\(app)/"

        guard let plistEntry = entries.first(where: { $0.name == root + "Info.plist" }) else { throw IPAPackageError.noInfoPlist }
        guard plistEntry.uncompressedSize < 8 << 20,
              let plistData = try? zip.data(of: plistEntry),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { throw IPAPackageError.badInfoPlist("Info.plist") }

        guard let bundleID = plist["CFBundleIdentifier"] as? String, !bundleID.isEmpty else {
            throw IPAPackageError.badInfoPlist("CFBundleIdentifier")
        }
        guard let executable = plist["CFBundleExecutable"] as? String, !executable.isEmpty,
              !executable.contains("/"), executable != ".", executable != ".."
        else { throw IPAPackageError.badInfoPlist("CFBundleExecutable") }
        guard let execEntry = entries.first(where: { $0.name == root + executable }) else {
            throw IPAPackageError.noExecutable(executable)
        }

        // the executable's header: Mach-O, arm64, not encrypted
        let head = try zip.prefix(of: execEntry, count: 4 << 20)
        let machO = MachOHeader.read(head)
        guard machO.isMachO else { throw IPAPackageError.notMachO }
        guard machO.architectures.contains(where: { $0.hasPrefix("arm64") }) else { throw IPAPackageError.noARM64 }
        if machO.encrypted == true { throw IPAPackageError.encryptedApp }

        let minimumOS = plist["MinimumOSVersion"] as? String
        if let minimumOS, compareVersions(minimumOS, systemVersion) == .orderedDescending {
            throw IPAPackageError.needsNewerIOS(minimumOS)
        }

        let name = (plist["CFBundleDisplayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (plist["CFBundleName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? executable
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return IPAPackage(
            name: name, bundleID: bundleID,
            version: plist["CFBundleShortVersionString"] as? String ?? (plist["CFBundleVersion"] as? String ?? "?"),
            build: plist["CFBundleVersion"] as? String ?? "",
            minimumOS: minimumOS, executable: executable,
            architectures: machO.architectures, isEncrypted: machO.encrypted == true,
            fileSize: size, unpackedSize: unpacked, entryCount: entries.count,
            iconData: icon(in: zip, root: root, plist: plist),
            deviceFamilies: plist["UIDeviceFamily"] as? [Int] ?? [])
    }

    /// The largest PNG the Info.plist names as the app's icon (CFBundleIcons…), or a common icon file name.
    private static func icon(in zip: ZipReader, root: String, plist: [String: Any]) -> Data? {
        var names: [String] = []
        for key in ["CFBundleIcons", "CFBundleIcons~ipad"] {
            if let icons = plist[key] as? [String: Any], let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
               let files = primary["CFBundleIconFiles"] as? [String] {
                names += files
            }
        }
        names += plist["CFBundleIconFiles"] as? [String] ?? []
        names += ["AppIcon60x60", "Icon", "icon"]
        let candidates = zip.entries.filter { entry in
            guard entry.name.hasPrefix(root), entry.name.lowercased().hasSuffix(".png"), entry.uncompressedSize < 4 << 20 else { return false }
            let file = String(entry.name.dropFirst(root.count))
            guard !file.contains("/") else { return false }
            return names.contains { file.hasPrefix($0) }
        }
        for entry in candidates.sorted(by: { $0.uncompressedSize > $1.uncompressedSize }) {
            // Xcode's PNGs are "CgBI" (Apple's byte order): UIImage reads them; anything it cannot read is skipped
            if let data = try? zip.data(of: entry), UIImage(data: data) != nil { return data }
        }
        return nil
    }

    /// This iPhone's iOS version, "27.1".
    static var systemVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    /// "1.10" > "1.9"; missing parts are 0.
    static func compareVersions(_ a: String, _ b: String) -> ComparisonResult {
        let x = a.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        let y = b.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }
}

// MARK: - ZIP

/// The central directory of a ZIP file (ZIP64 included), and the data of single entries.
nonisolated struct ZipReader {
    struct Entry: Sendable {
        var name: String
        var method: UInt16
        var flags: UInt16
        var compressedSize: Int64
        var uncompressedSize: Int64
        var localHeaderOffset: Int64
        var madeBy: UInt16
        var externalAttributes: UInt32

        var isEncrypted: Bool { flags & 1 != 0 }
        /// Unix "made by" with the link file type in the mode bits.
        var isSymbolicLink: Bool { madeBy >> 8 == 3 && (externalAttributes >> 16) & 0o170000 == 0o120000 }
    }

    let url: URL
    let entries: [Entry]
    private let fileSize: Int64

    init(url: URL) throws {
        self.url = url
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw IPAPackageError.unreadable }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { throw IPAPackageError.unreadable }
        fileSize = Int64(size)
        guard fileSize >= 22 else { throw IPAPackageError.notZip }
        guard fileSize <= 16 << 30 else { throw IPAPackageError.tooLarge }

        // end of central directory: in the last 64 KiB + 22 bytes
        let tailLength = Int(min(fileSize, 65_557))
        let tail = try Self.read(handle, at: fileSize - Int64(tailLength), count: tailLength)
        guard let eocd = Self.lastIndex(of: 0x0605_4b50, in: tail) else { throw IPAPackageError.notZip }
        var count = Int64(tail.le16(eocd + 10))
        var directorySize = Int64(tail.le32(eocd + 12))
        var directoryOffset = Int64(tail.le32(eocd + 16))

        // ZIP64: the locator sits right before the end record
        if eocd >= 20, tail.le32(eocd - 20) == 0x0706_4b50 {
            let recordOffset = Int64(tail.le64(eocd - 20 + 8))
            let record = try Self.read(handle, at: recordOffset, count: 56)
            guard record.le32(0) == 0x0606_4b50 else { throw IPAPackageError.notZip }
            count = Int64(record.le64(32))
            directorySize = Int64(record.le64(40))
            directoryOffset = Int64(record.le64(48))
        }
        guard count > 0, count < 500_000, directoryOffset >= 0, directorySize > 0,
              directoryOffset + directorySize <= fileSize, directorySize < 512 << 20
        else { throw IPAPackageError.notZip }

        let directory = try Self.read(handle, at: directoryOffset, count: Int(directorySize))
        var list: [Entry] = []
        list.reserveCapacity(Int(count))
        var p = 0
        while list.count < count {
            guard p + 46 <= directory.count, directory.le32(p) == 0x0201_4b50 else { throw IPAPackageError.notZip }
            let nameLength = Int(directory.le16(p + 28)), extraLength = Int(directory.le16(p + 30))
            let commentLength = Int(directory.le16(p + 32))
            guard p + 46 + nameLength + extraLength + commentLength <= directory.count else { throw IPAPackageError.notZip }
            let nameData = directory.subdata(in: p + 46 ..< p + 46 + nameLength)
            let name = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)
            var compressed = Int64(directory.le32(p + 20)), uncompressed = Int64(directory.le32(p + 24))
            var offset = Int64(directory.le32(p + 42))
            // ZIP64 extra field: the values that are 0xFFFFFFFF above, in this order
            var e = p + 46 + nameLength
            let extraEnd = e + extraLength
            while e + 4 <= extraEnd {
                let id = directory.le16(e), length = Int(directory.le16(e + 2))
                if id == 0x0001 {
                    var q = e + 4
                    if uncompressed == 0xFFFF_FFFF, q + 8 <= e + 4 + length { uncompressed = Int64(directory.le64(q)); q += 8 }
                    if compressed == 0xFFFF_FFFF, q + 8 <= e + 4 + length { compressed = Int64(directory.le64(q)); q += 8 }
                    if offset == 0xFFFF_FFFF, q + 8 <= e + 4 + length { offset = Int64(directory.le64(q)) }
                }
                e += 4 + length
            }
            list.append(Entry(name: name, method: directory.le16(p + 10), flags: directory.le16(p + 8),
                              compressedSize: compressed, uncompressedSize: uncompressed, localHeaderOffset: offset,
                              madeBy: directory.le16(p + 4), externalAttributes: directory.le32(p + 38)))
            p += 46 + nameLength + extraLength + commentLength
        }
        entries = list
    }

    /// A name that unpacks inside its folder: relative, no "..", no backslash or NUL.
    static func isSafePath(_ name: String) -> Bool {
        if name.isEmpty || name.hasPrefix("/") || name.contains("\\") || name.contains("\0") { return false }
        return !name.split(separator: "/", omittingEmptySubsequences: false).contains("..")
    }

    /// The whole entry, unpacked.
    func data(of entry: Entry) throws -> Data {
        try prefix(of: entry, count: Int(entry.uncompressedSize))
    }

    /// The first `count` bytes of the entry, unpacked (less when the entry is shorter).
    func prefix(of entry: Entry, count: Int) throws -> Data {
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw IPAPackageError.unreadable }
        defer { try? handle.close() }
        let header = try Self.read(handle, at: entry.localHeaderOffset, count: 30)
        guard header.le32(0) == 0x0403_4b50 else { throw IPAPackageError.notZip }
        let start = entry.localHeaderOffset + 30 + Int64(header.le16(26)) + Int64(header.le16(28))
        guard start + entry.compressedSize <= fileSize else { throw IPAPackageError.notZip }
        let wanted = min(count, Int(entry.uncompressedSize))
        if entry.method == 0 {
            return try Self.read(handle, at: start, count: wanted)
        }
        return try Self.inflate(handle, at: start, compressedSize: entry.compressedSize, wanted: wanted)
    }

    /// Raw DEFLATE (what ZIP uses; Compression's ZLIB), read in chunks until `wanted` bytes come out.
    private static func inflate(_ handle: FileHandle, at start: Int64, compressedSize: Int64, wanted: Int) throws -> Data {
        guard wanted > 0 else { return Data() }
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw IPAPackageError.unsupportedCompression
        }
        defer { compression_stream_destroy(stream) }

        var output = Data(capacity: wanted)
        let chunk = 256 << 10
        let outBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer { outBuffer.deallocate() }
        var read: Int64 = 0
        try handle.seek(toOffset: UInt64(start))
        var input = Data()
        var finished = false
        while output.count < wanted && !finished {
            if input.isEmpty && read < compressedSize {
                let n = Int(min(Int64(chunk), compressedSize - read))
                input = handle.readData(ofLength: n)
                guard !input.isEmpty else { throw IPAPackageError.notZip }
                read += Int64(input.count)
            }
            let flags = read >= compressedSize ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
            let status: compression_status = input.withUnsafeBytes { raw in
                stream.pointee.src_ptr = raw.bindMemory(to: UInt8.self).baseAddress ?? UnsafePointer(outBuffer)
                stream.pointee.src_size = input.count
                stream.pointee.dst_ptr = outBuffer
                stream.pointee.dst_size = chunk
                return compression_stream_process(stream, flags)
            }
            let consumed = input.count - stream.pointee.src_size
            input = input.count > consumed ? input.subdata(in: consumed ..< input.count) : Data()
            output.append(outBuffer, count: chunk - stream.pointee.dst_size)
            switch status {
            case COMPRESSION_STATUS_END: finished = true
            case COMPRESSION_STATUS_OK:
                if consumed == 0 && chunk == stream.pointee.dst_size && read >= compressedSize { finished = true }
            default: throw IPAPackageError.notZip
            }
        }
        return output.count > wanted ? output.prefix(wanted) : output
    }

    private static func read(_ handle: FileHandle, at offset: Int64, count: Int) throws -> Data {
        guard offset >= 0, count >= 0 else { throw IPAPackageError.notZip }
        do {
            try handle.seek(toOffset: UInt64(offset))
            let data = try handle.read(upToCount: count) ?? Data()
            guard data.count == count else { throw IPAPackageError.notZip }
            return data
        } catch let error as IPAPackageError {
            throw error
        } catch {
            throw IPAPackageError.unreadable
        }
    }

    private static func lastIndex(of signature: UInt32, in data: Data) -> Int? {
        guard data.count >= 22 else { return nil }
        var i = data.count - 22
        while i >= 0 {
            if data.le32(i) == signature { return i }
            i -= 1
        }
        return nil
    }
}

// MARK: - Mach-O

/// The architectures of a Mach-O (thin or fat) and, when the first bytes reach it, whether its arm64 code is
/// encrypted (LC_ENCRYPTION_INFO_64 with cryptid ≠ 0).
nonisolated struct MachOHeader {
    var isMachO = false
    var architectures: [String] = []
    var encrypted: Bool?

    static func read(_ data: Data) -> MachOHeader {
        var result = MachOHeader()
        guard data.count >= 32 else { return result }
        let magicBE = data.be32(0)
        if magicBE == 0xCAFE_BABE || magicBE == 0xCAFE_BABF {
            let is64 = magicBE == 0xCAFE_BABF
            let count = Int(data.be32(4))
            guard count > 0, count < 32 else { return result }
            result.isMachO = true
            let step = is64 ? 32 : 20
            for i in 0..<count {
                let p = 8 + i * step
                guard p + step <= data.count else { break }
                let type = data.be32(p), subtype = data.be32(p + 4) & 0x00FF_FFFF
                result.architectures.append(name(cpu: type, sub: subtype))
                let offset = is64 ? Int(data.be64(p + 8)) : Int(data.be32(p + 8))
                if type == 0x0100_000C, result.encrypted == nil, offset < data.count {
                    result.encrypted = encryption(in: data, at: offset)
                }
            }
            return result
        }
        let magic = data.le32(0)
        guard magic == 0xFEED_FACF || magic == 0xFEED_FACE else { return result }
        result.isMachO = true
        let type = data.le32(4), subtype = data.le32(8) & 0x00FF_FFFF
        result.architectures = [name(cpu: type, sub: subtype)]
        if magic == 0xFEED_FACF { result.encrypted = encryption(in: data, at: 0) }
        return result
    }

    private static func name(cpu: UInt32, sub: UInt32) -> String {
        switch cpu {
        case 0x0100_000C: sub == 2 ? "arm64e" : "arm64"
        case 0x0000_000C: "armv7"
        case 0x0100_0007: "x86_64"
        default: String(format: "cpu %x", cpu)
        }
    }

    /// Walks the load commands of the 64-bit header at `start`; nil when they go past the bytes read.
    private static func encryption(in data: Data, at start: Int) -> Bool? {
        guard start + 32 <= data.count, data.le32(start) == 0xFEED_FACF else { return nil }
        let count = Int(data.le32(start + 16))
        var p = start + 32
        for _ in 0..<count {
            guard p + 8 <= data.count else { return nil }
            let command = data.le32(p), size = Int(data.le32(p + 4))
            guard size >= 8 else { return nil }
            if command == 0x2C { // LC_ENCRYPTION_INFO_64
                guard p + 20 <= data.count else { return nil }
                return data.le32(p + 16) != 0
            }
            p += size
        }
        return false
    }
}

// MARK: - bytes

nonisolated extension Data {
    func le16(_ i: Int) -> UInt16 { UInt16(self[startIndex + i]) | UInt16(self[startIndex + i + 1]) << 8 }
    func le32(_ i: Int) -> UInt32 { UInt32(le16(i)) | UInt32(le16(i + 2)) << 16 }
    func le64(_ i: Int) -> UInt64 { UInt64(le32(i)) | UInt64(le32(i + 4)) << 32 }
    func be32(_ i: Int) -> UInt32 {
        UInt32(self[startIndex + i]) << 24 | UInt32(self[startIndex + i + 1]) << 16
            | UInt32(self[startIndex + i + 2]) << 8 | UInt32(self[startIndex + i + 3])
    }
    func be64(_ i: Int) -> UInt64 { UInt64(be32(i)) << 32 | UInt64(be32(i + 4)) }
}
