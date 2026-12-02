import XCTest
@testable import CinderCore

final class FoundationTests: XCTestCase {
    /// NIST FIPS 180-4 example vectors plus the one-million-'a' vector.
    func test_UT_SHA_01_nistVectors() {
        XCTAssertEqual(SHA256.hex(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(SHA256.hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(SHA256.hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
                       "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        XCTAssertEqual(SHA256.hex([UInt8](repeating: 0x61, count: 1_000_000)),
                       "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    /// Incremental updates must equal one-shot hashing for every split point around the 64-byte block size.
    func test_UT_SHA_02_incremental() {
        let data = (0..<200).map { UInt8($0 % 251) }
        let whole = SHA256.hash(data)
        for split in [0, 1, 55, 56, 63, 64, 65, 127, 128, 199, 200] {
            var s = SHA256(); s.update(data[..<split]); s.update(data[split...])
            XCTAssertEqual(s.finalize(), whole, "split \(split)")
        }
    }

    func test_UT_JSON_01_canonicalIsOrderIndependent() throws {
        let a = try JSONValue.parse(#"{"b": 1, "a": [true, null, 1.5, "x\"y"], "c": {"z": 0, "y": -2}}"#)
        let b = try JSONValue.parse(#"{"c":{"y":-2,"z":0},"a":[true,null,1.5,"x\"y"],"b":1}"#)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.canonicalString(), #"{"a":[true,null,1.5,"x\"y"],"b":1,"c":{"y":-2,"z":0}}"#)
        XCTAssertEqual(try JSONValue.parse(a.canonicalString()), a, "canonical output must parse back to the same value")
    }

    func test_UT_JSON_02_numbersAndStrings() throws {
        XCTAssertEqual(try JSONValue.parse("3"), .int(3))
        XCTAssertEqual(try JSONValue.parse("3.0"), .double(3))
        XCTAssertEqual(JSONValue.double(3).canonicalString(), "3.0")
        XCTAssertEqual(JSONValue.double(0.1).canonicalString(), "0.1")
        XCTAssertEqual(try JSONValue.parse("-1.25e2"), .double(-125))
        XCTAssertEqual(try JSONValue.parse("18446744073709551615"), .uint(.max), "UInt64 max stays exact")
        XCTAssertEqual(JSONValue.uint(.max).canonicalString(), "18446744073709551615")
        XCTAssertEqual(try JSONValue.parse("18446744073709551616"), .double(18_446_744_073_709_551_616), "beyond UInt64 falls back to double")
        XCTAssertEqual(try JSONValue.parse(#""é🎲 Ω""#), .string("é🎲 Ω"))
        XCTAssertEqual(JSONValue.string("a\nb\u{01}").canonicalString(), #""a\nb\u0001""#)
    }

    func test_UT_JSON_03_rejectsInvalid() {
        for bad in [#"{"a":1,"a":2}"#, "[1,]", "{", "01", "1.", "tru", #""\x""#, "[1] 2", #"{"a" 1}"#] {
            XCTAssertThrowsError(try JSONValue.parse(bad), bad)
        }
        XCTAssertThrowsError(try JSONValue.parse(#"{"a":1,"a":2}"#)) { error in
            XCTAssertEqual(error as? JSONParseError, .duplicateKey("a", at: 7))
        }
        // Invalid UTF-8 inside a string (lone continuation byte, truncated sequence, overlong encoding).
        for bytes: [UInt8] in [[0x22, 0x80, 0x22], [0x22, 0x61, 0xC3, 0x22], [0x22, 0xC0, 0xAF, 0x22]] {
            XCTAssertThrowsError(try JSONValue.parse(Data(bytes))) {
                guard case .invalidUTF8? = $0 as? JSONParseError else { return XCTFail("\($0)") }
            }
        }
        // Valid multi-byte text, also mixed with escapes.
        XCTAssertEqual(try JSONValue.parse(#""Gravevelden ✦ ë \u00e9 🎲""#), .string("Gravevelden ✦ ë é 🎲"))
    }

    func test_UT_JSON_04_codableBridge() throws {
        struct S: Codable, Equatable { var id: String; var n: Int; var xs: [Double] }
        let s = S(id: "die.bone", n: 3, xs: [0.5, 2])
        let v = try JSONValue.encode(s)
        XCTAssertEqual(v["id"], "die.bone")
        XCTAssertEqual(try v.decode(S.self), s)
    }

    func test_contentID_format() {
        XCTAssertTrue(ContentID("die.bone").isWellFormed)
        XCTAssertTrue(ContentID("gear.weapon.bone_cleaver").isWellFormed)
        XCTAssertTrue(ContentID("gearBase.sword").isWellFormed)
        XCTAssertEqual(ContentID("die.enemy.d6").kind, .die)
        for bad in ["die", "die.", "dice.bone", "die.Bone", "die.bone-2", ".bone", "die..bone", "die.bone "] {
            XCTAssertFalse(ContentID(bad).isWellFormed, bad)
        }
        XCTAssertFalse(ContentID.looksLikeReference("die.bone.name"))
        XCTAssertEqual(ContentKind.allCases.count, 27)
    }
}
