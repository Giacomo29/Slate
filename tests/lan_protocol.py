"""Reference transcript for authenticated framing; no ESP32/macOS hardware required.
This tests the protocol rules, not the C++ or Swift I/O implementations.
"""
import hashlib
import hmac
import json

KEY = 'ab' * 32
SERVER = '0123456789abcdef' * 2
CLIENT = 'fedcba9876543210' * 2
SESSION = SERVER + '|' + CLIENT


def sign(direction, nonce, seq, payload):
    return hmac.new(KEY.encode(), f'{direction}|{nonce}|{seq}|'.encode() + payload,
                    hashlib.sha256).hexdigest()


def accept(frame, expected_seq, nonce, direction):
    seq, sig, payload = frame.split(b':', 2)
    if seq != str(expected_seq).encode():
        return False
    return hmac.compare_digest(sig, sign(direction, nonce, expected_seq, payload).encode())


def frame(direction, seq, payload):
    return f'{seq}:{sign(direction, SESSION, seq, payload)}:'.encode() + payload


p = json.dumps({'v': 1, 'type': 'tap', 'slot': 0, 'revision': 'ab'*16}, separators=(',', ':')).encode()
f = frame('S', 1, p)
assert accept(f, 1, SESSION, 'S')
assert not accept(f, 2, SESSION, 'S')  # replay in same connection
assert not accept(f, 1, SERVER + '|' + '0'*32, 'S')  # replay in later connection
assert not accept(f, 1, SESSION, 'C')  # reflection
assert not accept(f.replace(b'"slot":0', b'"slot":1'), 1, SESSION, 'S')
assert len('AUTH ' + CLIENT + ' ' + sign('A', SESSION, 0, b'')) == 102
assert len(frame('C', 1, json.dumps({'v':1,'type':'ota_chunk','offset':0,'data':'ab'*2048}).encode())) < 4750
print('LAN reference protocol checks passed')
