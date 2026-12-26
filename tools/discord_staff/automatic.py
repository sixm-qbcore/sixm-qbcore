"""Authenticated lookups for this operator's registered SQLite server."""
import hashlib
import time
import requests


def digest(key):
    return hashlib.sha256(key.encode("ascii")).hexdigest()


def load_signer(path):
    import win32crypt
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
    return Ed25519PrivateKey.from_private_bytes(
        win32crypt.CryptUnprotectData(path.read_bytes(), None, None, None, 0)[1]
    )


def connected_links(db, signer, post=requests.post):
    players = {digest(key): key for key, in db.execute(
        "SELECT license FROM leonidamp_users WHERE length(license)=64 ORDER BY last_seen DESC LIMIT 2048"
    )}
    keys = list(players)
    result = {}
    seen = set()
    for i in range(0, len(keys), 256):
        batch = keys[i:i+256]
        now = int(time.time())
        message = f"LeonidaMP/query/v1/{now}/" + ",".join(batch)
        proof = signer.sign(message.encode("ascii")).hex()
        resp = post("https://sixm.run/api/v1/launcher/staff-link",
                    json={"keys": batch, "at": now, "proof": proof},
                    timeout=5, allow_redirects=False)
        if resp.status_code != 200:
            raise RuntimeError("Identity lookup unavailable")
        for row in resp.json()["links"]:
            key, uid, until = row["key"], row["id"], row["until"]
            if (key not in batch or uid in seen or players[key] in result
                    or not isinstance(uid,str) or not uid.isascii() or not uid.isdigit()
                    or not 17 <= len(uid) <= 20 or type(until) is not int):
                raise ValueError("Invalid link")
            if now < until <= now + 80:
                result[players[key]] = (uid, until)
                seen.add(uid)
    return result
