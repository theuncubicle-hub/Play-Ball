#!/usr/bin/env python3
"""Fills in the App Store listing for Let's Play Ball in App Store Connect:
name, subtitle, privacy URL, category, age rating, description, keywords,
copyright, price, review contact and screenshots. Safe to run again."""
import hashlib
import json
import os
import sys
import time

import jwt
import requests

KEY_ID, ISSUER, KEY = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY_P8"]
BUNDLE = "com.theuncubicle.playball"
API = "https://api.appstoreconnect.apple.com"
CFG = json.load(open(os.path.join(os.path.dirname(__file__), "store_listing.json")))
ONLY = set(sys.argv[1:])  # optional: run only some steps

token = jwt.encode({"iss": ISSUER, "iat": int(time.time()), "exp": int(time.time()) + 1200, "aud": "appstoreconnect-v1"},
                   KEY, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})
S = requests.Session()
S.headers.update({"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
problems = []


def call(method, path, body=None, ok_fail=False, **params):
    r = S.request(method, API + path, params=params or None, data=json.dumps(body) if body else None, timeout=60)
    if r.status_code >= 400:
        msg = f"{method} {path}: HTTP {r.status_code} {r.text[:5000]}"
        print("  ! " + msg)
        if not ok_fail:
            problems.append(msg)
        return None
    return r.json() if r.text else {}


def step(name):
    return not ONLY or name in ONLY


if "allapps" in ONLY:  # read-only overview of every app on the account
    for a in call("GET", "/v1/apps", limit=50)["data"]:
        vs = call("GET", f"/v1/apps/{a['id']}/appStoreVersions", limit=4)["data"]
        print(a["attributes"]["name"], "|", [(v["attributes"]["versionString"], v["attributes"]["appStoreState"]) for v in vs])
    sys.exit(0)
app = call("GET", "/v1/apps", **{"filter[bundleId]": BUNDLE})["data"][0]
app_id = app["id"]
print(f"App {app_id}: {app['attributes']['name']}")

# ---- App info: name, subtitle, privacy URL, category, age rating ----
infos = call("GET", f"/v1/apps/{app_id}/appInfos")["data"]
info = next((i for i in infos if i["attributes"].get("appStoreState", i["attributes"].get("state")) not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0])
print("App info", info["id"], info["attributes"].get("state") or info["attributes"].get("appStoreState"))

if step("info"):
    locs = call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]
    attrs = {"subtitle": CFG["subtitle"], "privacyPolicyUrl": CFG["privacyUrl"]}
    en = next((l for l in locs if l["attributes"]["locale"] == "en-US"), None)
    if en:
        call("PATCH", f"/v1/appInfoLocalizations/{en['id']}", {"data": {"type": "appInfoLocalizations", "id": en["id"], "attributes": attrs}})
        if en["attributes"]["name"] != CFG["name"]:
            call("PATCH", f"/v1/appInfoLocalizations/{en['id']}", {"data": {"type": "appInfoLocalizations", "id": en["id"], "attributes": {"name": CFG["name"]}}})
    else:
        call("POST", "/v1/appInfoLocalizations", {"data": {"type": "appInfoLocalizations", "attributes": {"locale": "en-US", **attrs},
             "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}}}})
    call("PATCH", f"/v1/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "GAMES"}},
        "primarySubcategoryOne": {"data": {"type": "appCategories", "id": "GAMES_SPORTS"}},
        "primarySubcategoryTwo": {"data": {"type": "appCategories", "id": "GAMES_CASUAL"}}}}})
    call("PATCH", f"/v1/apps/{app_id}", {"data": {"type": "apps", "id": app_id,
         "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
    print("  name / subtitle / privacy URL / category / content rights sent")

if "names" in ONLY:
    locs = call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]
    en = next(l for l in locs if l["attributes"]["locale"] == "en-US")
    original = en["attributes"]["name"]
    print(f"Name check (current name: {original})")
    for cand in CFG.get("nameCandidates", []):
        r = S.patch(API + f"/v1/appInfoLocalizations/{en['id']}", data=json.dumps({"data": {"type": "appInfoLocalizations", "id": en["id"], "attributes": {"name": cand}}}), timeout=60)
        print(f"  {'AVAILABLE ' if r.status_code < 400 else 'taken     '} {cand}" + ("" if r.status_code < 400 else f"  ({r.json()['errors'][0]['code']})"))
    S.patch(API + f"/v1/appInfoLocalizations/{en['id']}", data=json.dumps({"data": {"type": "appInfoLocalizations", "id": en["id"], "attributes": {"name": original}}}), timeout=60)
    print(f"  name put back to {original}")

if step("age"):
    ad = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
    if ad:
        ad = ad["data"]
        new = {}
        for k, v in ad["attributes"].items():
            if k in ("kidsAgeBand", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber", "ageRatingOverride", "koreaAgeRatingOverride") or k.endswith(("Url", "Number")):
                continue
            if isinstance(v, bool) or (v is None and k.startswith(("is", "has", "unrestricted", "gambling", "advertising", "lootBox", "messaging", "parental", "userGenerated", "ageAssurance", "healthOrWellness"))):
                new[k] = False
            elif isinstance(v, str) or v is None:
                new[k] = "NONE"
        for k in [k for k in new if k in ("ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride")]:
            new[k] = "NONE"
        # Retry, dropping any attribute Apple says doesn't belong.
        for _ in range(6):
            r = S.patch(API + f"/v1/ageRatingDeclarations/{ad['id']}", data=json.dumps(
                {"data": {"type": "ageRatingDeclarations", "id": ad["id"], "attributes": new}}), timeout=60)
            if r.status_code < 400:
                print("  age rating: everything set to none (4+)"); break
            errs = r.json().get("errors", [])
            changed = False
            for e in errs:
                k = e.get("source", {}).get("pointer", "").split("/")[-1]
                det = e.get("detail", "")
                if k not in new:
                    continue
                if "Expected a BOOLEAN" in det and new[k] is not False:
                    new[k] = False; changed = True
                elif ("Expected a STRING" in det or "Expected one of" in det) and new[k] != "NONE":
                    new[k] = "NONE"; changed = True
            if not changed:
                print("  ! age", r.text[:800]); problems.append("age rating: " + r.text[:400]); break

# ---- Version: description, keywords, copyright, review contact ----
vers = call("GET", f"/v1/apps/{app_id}/appStoreVersions", **{"filter[platform]": "IOS"})["data"]
ver = next((v for v in vers if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "PENDING_DEVELOPER_RELEASE", "WAITING_FOR_REVIEW", "IN_REVIEW")), None)
if not ver:
    print("No editable version. Latest:", [(v["attributes"]["versionString"], v["attributes"]["appStoreState"]) for v in vers][:3])
    sys.exit(0)
if False:
    ver = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": "1.0"},
               "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
print("Version", ver["attributes"]["versionString"], ver["attributes"]["appStoreState"])

if step("version"):
    call("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {"type": "appStoreVersions", "id": ver["id"],
         "attributes": {"copyright": CFG["copyright"], "releaseType": "MANUAL"}}})
    vlocs = call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")["data"]
    attrs = {"description": CFG["description"], "keywords": CFG["keywords"], "promotionalText": CFG["promo"],
             "supportUrl": CFG["supportUrl"]}
    en = next((l for l in vlocs if l["attributes"]["locale"] == "en-US"), None)
    if en:
        call("PATCH", f"/v1/appStoreVersionLocalizations/{en['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": en["id"], "attributes": attrs}})
    else:
        en = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations", "attributes": {"locale": "en-US", **attrs},
                  "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})["data"]
    print("  description / keywords / promo / support URL / copyright sent")

if step("review") and CFG.get("review", {}).get("contactPhone"):
    rv = CFG["review"]
    attrs = {"contactFirstName": rv["contactFirstName"], "contactLastName": rv["contactLastName"], "contactPhone": rv["contactPhone"],
             "contactEmail": rv["contactEmail"], "demoAccountRequired": False, "notes": rv["notes"]}
    cur = call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail", ok_fail=True)
    if cur and cur.get("data"):
        call("PATCH", f"/v1/appStoreReviewDetails/{cur['data']['id']}", {"data": {"type": "appStoreReviewDetails", "id": cur["data"]["id"], "attributes": attrs}})
    else:
        call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
             "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    print("  review contact sent")

# ---- Price ----
if step("price"):
    want = CFG["priceUSD"]
    pts, nxt, found = [], f"/v1/apps/{app_id}/appPricePoints", None
    params = {"filter[territory]": "USA", "limit": 200}
    while nxt and not found:
        r = call("GET", nxt, **params) if params else S.get(nxt, timeout=60).json()
        params = None
        for p in r["data"]:
            if p["attributes"]["customerPrice"] == want:
                found = p
        nxt = r.get("links", {}).get("next")
        if nxt and nxt.startswith(API):
            nxt = nxt[len(API):] if False else nxt
    if not found:
        problems.append(f"price point {want} not found")
    else:
        body = {"data": {"type": "appPriceSchedules", "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}},
                    "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                    "manualPrices": {"data": [{"type": "appPrices", "id": "${p1}"}]}}},
                "included": [{"type": "appPrices", "id": "${p1}", "attributes": {"startDate": None},
                              "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": found["id"]}}}}]}
        if call("POST", "/v1/appPriceSchedules", body):
            print(f"  price set to ${want} (other countries follow Apple's matching prices)")
    # Make it available in every country (new apps start with none on some accounts).
    av = call("GET", f"/v1/apps/{app_id}/appAvailabilityV2", ok_fail=True)
    if not (av and av.get("data")):
        terrs, nxt = [], "/v1/territories"
        params = {"limit": 200}
        while nxt:
            r = call("GET", nxt, **params) if params else S.get(nxt, timeout=60).json()
            params = None
            terrs += [t["id"] for t in r["data"]]
            nxt = r.get("links", {}).get("next")
        inc = [{"type": "territoryAvailabilities", "id": f"${{t{i}}}", "attributes": {"available": True, "releaseDate": None, "preOrderEnabled": False},
                "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for i, t in enumerate(terrs)]
        body = {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}},
                    "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": x["id"]} for x in inc]}}},
                "included": inc}
        if call("POST", "/v2/appAvailabilities", body):
            print(f"  available in {len(terrs)} countries")
    else:
        print("  availability already set")

# ---- Leave out territories (e.g. China mainland needs a government game license) ----
if "territories" in ONLY:
    av = call("GET", f"/v1/apps/{app_id}/appAvailabilityV2")["data"]
    nxt, params = f"/v2/appAvailabilities/{av['id']}/territoryAvailabilities", {"include": "territory", "limit": 200}
    while nxt:
        r = call("GET", nxt, **params) if params else S.get(nxt, timeout=60).json()
        params = None
        for ta in r["data"]:
            t = ta["relationships"]["territory"]["data"]["id"]
            if t in CFG.get("excludeTerritories", []):
                print(f"  {t}: available={ta['attributes'].get('available')}")
                if ta["attributes"].get("available"):
                    if call("PATCH", f"/v1/territoryAvailabilities/{ta['id']}", {"data": {"type": "territoryAvailabilities", "id": ta["id"], "attributes": {"available": False}}}):
                        print(f"  {t}: removed")
        nxt = r.get("links", {}).get("next")

# ---- Screenshots ----
def upload_set(loc_id, display, files):
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets")["data"]
    s = next((x for x in sets if x["attributes"]["screenshotDisplayType"] == display), None)
    if s:
        for old in call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"]:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
    else:
        s = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
                 "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})["data"]
    for f in files:
        data = open(f, "rb").read()
        res = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                   "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})
        if not res:
            continue
        shot = res["data"]
        for op in shot["attributes"]["uploadOperations"]:
            chunk = data[op["offset"]:op["offset"] + op["length"]]
            requests.request(op["method"], op["url"], data=chunk, headers={h["name"]: h["value"] for h in op["requestHeaders"]}, timeout=120)
        call("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
             "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        print(f"  uploaded {os.path.basename(f)} → {display}")


if step("screens"):
    vlocs = call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")["data"]
    en = next(l for l in vlocs if l["attributes"]["locale"] == "en-US")
    base = os.path.join(os.path.dirname(__file__), "..", "store", "screens")
    for display, folder in CFG["screenshotSets"].items():
        d = os.path.join(base, folder)
        files = sorted(os.path.join(d, f) for f in os.listdir(d) if f.endswith(".png")) if os.path.isdir(d) else []
        if files:
            upload_set(en["id"], display, files)
        else:
            print(f"  no screenshots in {folder}")

# ---- Attach the build ----
if step("build"):
    b = call("GET", "/v1/builds", **{"filter[app]": app_id, "filter[version]": CFG["buildNumber"], "filter[preReleaseVersion.platform]": "IOS"})["data"]
    if not b:
        problems.append(f"build {CFG['buildNumber']} not found")
    else:
        b = b[0]
        print(f"  build {CFG['buildNumber']}: {b['attributes']['processingState']}, encryption answered: {b['attributes'].get('usesNonExemptEncryption')}")
        if b["attributes"].get("usesNonExemptEncryption") is None:
            call("PATCH", f"/v1/builds/{b['id']}", {"data": {"type": "builds", "id": b["id"], "attributes": {"usesNonExemptEncryption": False}}})
        call("PATCH", f"/v1/appStoreVersions/{ver['id']}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
        print("  build attached to version", ver["attributes"]["versionString"])

# ---- Submit for review (only when asked by name) ----
if "submit" in ONLY and not problems:
    subs = call("GET", "/v1/reviewSubmissions", **{"filter[app]": app_id, "filter[platform]": "IOS"})["data"]
    print("  submissions:", [(x["id"][:8], x["attributes"]["state"]) for x in subs])
    sub = next((x for x in subs if x["attributes"]["state"] in ("UNRESOLVED_ISSUES", "READY_FOR_REVIEW")), None)
    if not sub:
        sub = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                   "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items")["data"]
    if not items:
        call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
             "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
             "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    if not problems:
        r = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
        if r:
            print("  SUBMITTED for review:", r["data"]["attributes"]["state"])

# ---- Release an approved version (only when asked by name) ----
if "release" in ONLY:
    v = call("GET", f"/v1/appStoreVersions/{ver['id']}")["data"] if ver else None
    print("  version state:", v["attributes"]["appStoreState"] if v else None)
    if v and v["attributes"]["appStoreState"] == "PENDING_DEVELOPER_RELEASE":
        if call("POST", "/v1/appStoreVersionReleaseRequests", {"data": {"type": "appStoreVersionReleaseRequests",
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}}):
            print("  RELEASED to the App Store")

print("\nDone." if not problems else "\nProblems:\n" + "\n".join(problems))
sys.exit(1 if problems else 0)
