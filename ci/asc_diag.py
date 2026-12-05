#!/usr/bin/env python3
"""Read-only: lists Play Ball bundle IDs, their capabilities, and provisioning profiles."""
import os, time, jwt, requests
tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200, "aud": "appstoreconnect-v1"},
                 os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
S = requests.Session(); S.headers["Authorization"] = f"Bearer {tok}"
API = "https://api.appstoreconnect.apple.com/v1"
r = S.get(API + "/bundleIds", params={"filter[identifier]": "com.theuncubicle.playball,com.theuncubicle.playball.watchkitapp,com.theuncubicle.playball.watchkitapp.widgets", "limit": 50})
print("bundleIds HTTP", r.status_code)
for b in r.json().get("data", []):
    a = b["attributes"]; print(" ", a["identifier"], a.get("platform"), b["id"])
    c = S.get(f"{API}/bundleIds/{b['id']}/bundleIdCapabilities").json()
    print("    caps:", [x["attributes"]["capabilityType"] for x in c.get("data", [])])
    p = S.get(f"{API}/bundleIds/{b['id']}/profiles").json()
    print("    profiles:", [(x["attributes"]["name"], x["attributes"]["profileType"], x["attributes"]["profileState"]) for x in p.get("data", [])])
r = S.get(API + "/certificates", params={"limit": 20})
print("certificates HTTP", r.status_code, [(c["attributes"]["certificateType"], c["attributes"].get("displayName")) for c in r.json().get("data", [])])

# Detail of the app's existing App Store profile (which certificate it uses).
r = S.get(API + "/profiles", params={"filter[name]": "iOS Team Store Provisioning Profile: com.theuncubicle.playball", "include": "certificates"}).json()
for p in r.get("data", []):
    print("profile", p["attributes"]["name"], p["attributes"]["platform"], "certs:", [c["id"] for c in p["relationships"]["certificates"]["data"]])
for c in r.get("included", []):
    print("  cert", c["id"], c["attributes"]["certificateType"], c["attributes"].get("displayName"), c["attributes"].get("expirationDate"))

# One-time fix, only when asked: make the widget's App Store profile with the same certificate.
if os.environ.get("MAKE_WIDGET_PROFILE") == "1":
    certs = [c["id"] for c in r.get("included", [])]
    wid = [b["id"] for b in S.get(API + "/bundleIds", params={"filter[identifier]": "com.theuncubicle.playball.watchkitapp.widgets"}).json()["data"]
           if b["attributes"]["identifier"] == "com.theuncubicle.playball.watchkitapp.widgets"][0]
    body = {"data": {"type": "profiles", "attributes": {"name": "Play Ball Widgets App Store", "profileType": "IOS_APP_STORE"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": wid}},
                              "certificates": {"data": [{"type": "certificates", "id": c} for c in certs]}}}}
    x = S.post(API + "/profiles", json=body)
    print("create widget profile HTTP", x.status_code, x.text[:600])
