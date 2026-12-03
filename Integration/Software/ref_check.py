# Golden reference: AES-128-ECB(key, SHA-256(msg)), two blocks. pip install pycryptodome
import hashlib, sys
from Crypto.Cipher import AES
msg = (sys.argv[1] if len(sys.argv)>1 else "abc").encode()
key = bytes(range(16))
d = hashlib.sha256(msg).digest()
print("sha256:", d.hex()); print("ct    :", AES.new(key, AES.MODE_ECB).encrypt(d).hex())
