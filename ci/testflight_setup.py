#!/usr/bin/env python3
"""One-time: creates the internal TestFlight group "Me" for Play Ball (all builds,
automatic) and adds the same internal testers as ORBIT's "Me" group."""
import os, time, jwt, requests
tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200, "aud": "appstoreconnect-v1"},
                 os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
S = requests.Session(); S.headers["Authorization"] = f"Bearer {tok}"
API = "https://api.appstoreconnect.apple.com/v1"
def app_id(bundle):
    return S.get(API + "/apps", params={"filter[bundleId]": bundle}).json()["data"][0]["id"]
pb, orbit = app_id("com.theuncubicle.playball"), app_id("com.theuncubicle.orbit")
groups = S.get(f"{API}/apps/{orbit}/betaGroups").json()["data"]
src = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
testers = S.get(f"{API}/betaGroups/{src['id']}/betaTesters").json()["data"] if src else []
print("ORBIT internal group:", src and src["attributes"]["name"], "testers:", len(testers))
mine = S.get(f"{API}/apps/{pb}/betaGroups").json()["data"]
g = next((x for x in mine if x["attributes"]["name"] == "Me"), None)
if not g:
    r = S.post(API + "/betaGroups", json={"data": {"type": "betaGroups",
        "attributes": {"name": "Me", "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": pb}}}}})
    print("create group HTTP", r.status_code, r.text[:300] if r.status_code >= 400 else "")
    g = r.json()["data"]
if testers:
    r = S.post(f"{API}/betaGroups/{g['id']}/relationships/betaTesters", json={"data": [{"type": "betaTesters", "id": t["id"]} for t in testers]})
    print("add testers HTTP", r.status_code, r.text[:1500].replace("\n", " ") if r.status_code >= 400 else "")
for b in S.get(f"{API}/builds", params={"filter[app]": pb, "limit": 5}).json()["data"]:
    print("build", b["attributes"]["version"], b["attributes"]["processingState"])
