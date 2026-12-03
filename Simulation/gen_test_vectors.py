"""
gen_test_vectors.py
Reference model for the SHA-256 hardware (uses Python's hashlib).
Writes test_vectors.txt:  <length_bytes> <message_hex or -> <expected_digest>
Run:  python3 gen_test_vectors.py
"""
import hashlib

def vectors():
    v = [
        ("empty",               b""),
        ("abc",                 b"abc"),
        ("hello",               b"hello"),
        ("1 byte",              b"a"),
        ("NIST 448-bit",        b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
        ("55 bytes (max 1 block)", b"a" * 55),
        ("56 bytes (2 blocks)", b"a" * 56),
        ("63 bytes",            b"a" * 63),
        ("64 bytes (exact block)", b"a" * 64),
        ("65 bytes",            b"a" * 65),
        ("119 bytes",           bytes(range(119))),
        ("120 bytes",           bytes(range(120))),
        ("quick brown fox",     b"The quick brown fox jumps over the lazy dog"),
        ("200 bytes pattern",   bytes((7 * i + 3) & 0xFF for i in range(200))),
        ("1000 bytes biometric-like", bytes((i * i + 17 * i + 5) & 0xFF for i in range(1000))),
    ]
    return v

if __name__ == "__main__":
    with open("test_vectors.txt", "w") as f:
        f.write("# SHA-256 test vectors (reference: Python hashlib)\n")
        f.write("# format: <name> | <length in bytes> | <message hex> | <expected SHA-256>\n")
        for name, m in vectors():
            f.write(f"{name} | {len(m)} | {m.hex() or '-'} | {hashlib.sha256(m).hexdigest()}\n")
    print("test_vectors.txt written")
