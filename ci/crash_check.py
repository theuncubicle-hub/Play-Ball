#!/usr/bin/env python3
"""Read-only: lists recent TestFlight crash reports and feedback for Play Ball."""
import os, time, jwt, requests, json
tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200, "aud": "appstoreconnect-v1"},
                 os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
S = requests.Session(); S.headers["Authorization"] = f"Bearer {tok}"
API = "https://api.appstoreconnect.apple.com/v1"
app = S.get(API + "/apps", params={"filter[bundleId]": "com.theuncubicle.playball"}).json()["data"][0]["id"]
for path in ["betaFeedbackCrashSubmissions", "betaFeedbackScreenshotSubmissions"]:
    r = S.get(f"{API}/apps/{app}/{path}", params={"limit": 10})
    print(path, r.status_code)
    for d in r.json().get("data", []):
        a = d["attributes"]; print(json.dumps({k: a.get(k) for k in ["createdDate", "comment", "deviceModel", "osVersion", "appPlatform", "buildBundleId"]}))
        if path.startswith("betaFeedbackCrash"):
            lg = S.get(f"{API}/betaFeedbackCrashSubmissions/{d['id']}/crashLog")
            if lg.ok:
                txt = lg.json().get("data", {}).get("attributes", {}).get("logText", "")
                print("----- crash log -----"); print(txt[:6000])
r = S.get(f"{API}/builds", params={"filter[app]": app, "limit": 3, "sort": "-uploadedDate"}).json()
for b in r.get("data", []):
    bid = b["id"]; print("build", b["attributes"]["version"])
    d = S.get(f"{API}/builds/{bid}/diagnosticSignatures")
    print("  diagnostics", d.status_code, [ (x["attributes"].get("diagnosticType"), x["attributes"].get("signature")) for x in d.json().get("data", [])][:5] if d.ok else d.text[:200])
