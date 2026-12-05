#!/usr/bin/env python3
"""Prints the app's TestFlight status from App Store Connect: builds, beta review,
groups, public link and tester invites. Read-only."""
import os
import time

import jwt
import requests

KEY_ID = os.environ["ASC_KEY_ID"]
ISSUER = os.environ["ASC_ISSUER_ID"]
KEY = os.environ["ASC_KEY_P8"]
BUNDLE = "com.theuncubicle.playball"
API = "https://api.appstoreconnect.apple.com/v1"

token = jwt.encode(
    {"iss": ISSUER, "iat": int(time.time()), "exp": int(time.time()) + 1200, "aud": "appstoreconnect-v1"},
    KEY, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})
S = requests.Session()
S.headers["Authorization"] = f"Bearer {token}"


def get(path, **params):
    r = S.get(API + path, params=params, timeout=30)
    if r.status_code >= 400:
        print(f"  ! {path}: HTTP {r.status_code} {r.text[:300]}")
        return {"data": []}
    return r.json()


app = get("/apps", **{"filter[bundleId]": BUNDLE})["data"][0]
app_id = app["id"]
print(f"App: {app['attributes']['name']} ({app_id})")

print("\nBuilds:")
builds = get("/builds", **{"filter[app]": app_id, "sort": "-uploadedDate", "limit": 5, "include": "buildBetaDetail"})
details = {d["id"]: d["attributes"] for d in builds.get("included", [])}
for b in builds["data"]:
    a = b["attributes"]
    rel = b["relationships"]["buildBetaDetail"]["data"]
    d = details.get(rel["id"], {}) if rel else {}
    print(f"  build {a['version']}: processing={a['processingState']} expired={a['expired']} "
          f"internal={d.get('internalBuildState')} external={d.get('externalBuildState')}")
    for s in get("/betaAppReviewSubmissions", **{"filter[build]": b["id"]})["data"]:
        print(f"    beta review: {s['attributes'].get('betaReviewState')} submitted {s['attributes'].get('submittedDate')}")

print("\nGroups:")
for g in get(f"/apps/{app_id}/betaGroups")["data"]:
    a = g["attributes"]
    kind = "internal" if a.get("isInternalGroup") else "external"
    print(f"  {a['name']} ({kind}) publicLinkEnabled={a.get('publicLinkEnabled')} link={a.get('publicLink')}")
    gb = get(f"/betaGroups/{g['id']}/builds")["data"]
    print(f"    builds: {[x['attributes']['version'] for x in gb]}")
    for t in get(f"/betaGroups/{g['id']}/betaTesters")["data"]:
        ta = t["attributes"]
        print(f"    tester {ta.get('email')}: state={ta.get('state')} inviteType={ta.get('inviteType')}")

print("\nBeta app info:")
for loc in get(f"/apps/{app_id}/betaAppLocalizations")["data"]:
    a = loc["attributes"]
    print(f"  {a.get('locale')}: feedbackEmail={a.get('feedbackEmail')} privacy={a.get('privacyPolicyUrl')} "
          f"description={'set' if a.get('description') else 'MISSING'}")
rd = get(f"/apps/{app_id}/betaAppReviewDetail").get("data") or {}
if rd:
    a = rd["attributes"]
    print(f"  review contact: {'set' if a.get('contactEmail') and a.get('contactPhone') else 'MISSING'} "
          f"demoAccountRequired={a.get('demoAccountRequired')}")
