# /// script
# requires-python = ">=3.13"
# dependencies = ["pyjwt[crypto]==2.15.1", "requests==2.34.2"]
# ///
"""Create (or refresh) the Mac App Development profile for ichain via the App Store Connect API.

Registers this Mac (its Provisioning UDID) if the team does not know it yet, so running this
on each of your Macs adds that Mac and reissues the profile covering all of them.

    set -a; . ./local.env; set +a
    uv run provision.py   # writes ./embedded.provisionprofile

Reads from the environment (see local.env.example):
    ASC_KEY_ID, ASC_ISSUER_ID   App Store Connect API team key (Developer or Admin role)
    ASC_KEY_PATH                its .p8 (default ~/.appstoreconnect/private_keys/AuthKey_<id>.p8)
    BUNDLE_ID                   e.g. com.example.ichain
    SIGN_IDENTITY               your "Apple Development: ..." identity in the login keychain
"""
import os, re, subprocess, time, base64, pathlib, jwt, requests

import sys
RELEASE = "--release" in sys.argv  # Developer ID profile for the notarized build (release.sh)
KEY_ID, ISSUER = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
BUNDLE_ID = os.environ["BUNDLE_ID"]
CERT_NAME = os.environ["RELEASE_IDENTITY" if RELEASE else "SIGN_IDENTITY"]
PROFILE_NAME = "ichain Developer ID" if RELEASE else "ichain Mac Development"
KEY_PATH = os.environ.get("ASC_KEY_PATH", f"~/.appstoreconnect/private_keys/AuthKey_{KEY_ID}.p8")

key = pathlib.Path(KEY_PATH).expanduser().read_text()
now = int(time.time()) - 120  # backdated: a local clock a few seconds ahead of Apple's gets a 401
token = jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 1000, "aud": "appstoreconnect-v1"},
                   key, algorithm="ES256", headers={"kid": KEY_ID})
s = requests.Session()
s.headers["Authorization"] = f"Bearer {token}"
API = "https://api.appstoreconnect.apple.com/v1"


def call(method, path, **kw):
    r = s.request(method, API + path, **kw)
    if r.status_code >= 400:
        raise SystemExit(f"{method} {path}: {r.status_code} {r.text[:500]}")
    return r.json() if r.content else {}


# 1. bundle id
found = call("GET", "/bundleIds", params={"filter[identifier]": BUNDLE_ID})["data"]
found = [b for b in found if b["attributes"]["identifier"] == BUNDLE_ID]
bundle = found[0] if found else call("POST", "/bundleIds", json={"data": {"type": "bundleIds", "attributes": {
    "identifier": BUNDLE_ID, "name": "ichain", "platform": "MAC_OS"}}})["data"]

# 2. this Mac (a Developer ID profile lists no devices)
devices = [] if RELEASE else call("GET", "/devices", params={"filter[platform]": "MAC_OS", "filter[status]": "ENABLED", "limit": 200})["data"]
hw = subprocess.run(["system_profiler", "SPHardwareDataType"], capture_output=True, text=True).stdout
udid = re.search(r"Provisioning UDID: (\S+)", hw).group(1)
if not RELEASE and udid not in {d["attributes"]["udid"] for d in devices}:
    name = subprocess.run(["scutil", "--get", "ComputerName"], capture_output=True, text=True).stdout.strip()
    devices.append(call("POST", "/devices", json={"data": {"type": "devices", "attributes": {
        "name": name, "udid": udid, "platform": "MAC_OS"}}})["data"])
    print(f"registered this Mac: {name}")

# 3. dev certificate matching the identity in the keychain
pem = subprocess.run(["security", "find-certificate", "-c", CERT_NAME, "-p"], capture_output=True, text=True).stdout
local = "".join(pem.strip().splitlines()[1:-1])
certs = call("GET", "/certificates", params={"limit": 200})["data"]
cert = next((c for c in certs if c["attributes"].get("certificateContent") == local), None)
if not cert:
    raise SystemExit(f"no ASC certificate matches '{CERT_NAME}' in the keychain")

# 4. replace the profile (profiles cannot be edited; a new device needs a new one)
for p in call("GET", "/profiles", params={"filter[name]": PROFILE_NAME})["data"]:
    call("DELETE", f"/profiles/{p['id']}")
rel = {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
       "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}
if not RELEASE:
    rel["devices"] = {"data": [{"type": "devices", "id": d["id"]} for d in devices]}
prof = call("POST", "/profiles", json={"data": {"type": "profiles",
    "attributes": {"name": PROFILE_NAME, "profileType": "MAC_APP_DIRECT" if RELEASE else "MAC_APP_DEVELOPMENT"},
    "relationships": rel}})["data"]
out = pathlib.Path(__file__).with_name("release.provisionprofile" if RELEASE else "embedded.provisionprofile")
out.write_bytes(base64.b64decode(prof["attributes"]["profileContent"]))
print(f"wrote {out} ({len(devices)} Macs)")
