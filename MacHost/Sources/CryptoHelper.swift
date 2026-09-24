import Foundation
import CommonCrypto

enum CryptoHelper {
    private static let passphrase = "lzYW5qaXVqa"

    static func encryptAESForPtlogin(_ plaintext: String) -> String? {
        var salt = [UInt8](repeating: 0, count: 8)
        let status = SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt)
        guard status == errSecSuccess else { return nil }

        let passBytes = Array(passphrase.utf8)
        var keyMat = [UInt8]()
        var prev = [UInt8]()

        while keyMat.count < 48 {
            let buf = prev + passBytes + salt
            var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
            // MD5 required by OpenSSL-compatible "Salted__" KDF used by 4399 ptlogin
            // (protocol constraint — not a security-sensitive use of MD5 here)
            let _ = buf.withUnsafeBytes { ptr -> Void in
                _ = CC_MD5(ptr.baseAddress, CC_LONG(buf.count), &digest)
            }
            keyMat.append(contentsOf: digest)
            prev = digest
        }

        guard keyMat.count >= 48 else { return nil }
        let key = Array(keyMat[0..<32])
        let iv = Array(keyMat[32..<48])
        let plainBytes = Array(plaintext.utf8)

        var outLength = 0
        var out = [UInt8](repeating: 0, count: plainBytes.count + kCCBlockSizeAES128)

        let cryptStatus = plainBytes.withUnsafeBytes { plainPtr in
            key.withUnsafeBytes { keyPtr in
                iv.withUnsafeBytes { ivPtr in
                    CCCrypt(CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyPtr.baseAddress, key.count,
                            ivPtr.baseAddress,
                            plainPtr.baseAddress, plainBytes.count,
                            &out, out.count,
                            &outLength)
                }
            }
        }
        guard cryptStatus == kCCSuccess else { return nil }

        var output = [UInt8]()
        output.append(contentsOf: Array("Salted__".utf8))
        output.append(contentsOf: salt)
        output.append(contentsOf: out[0..<outLength])
        return Data(output).base64EncodedString()
    }
}
