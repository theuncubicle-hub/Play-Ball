#!/usr/bin/env python3
"""Creates an App Store update version (if needed), attaches its build, sets
What's New and release type, and submits it together with an In-App Event in
one review submission. Safe to run again.

Env: VERSION (e.g. 1.0.1), BUILD (e.g. 29), EVENT_REF (event reference name),
     WHATS_NEW, AUTO_RELEASE (1 = release after approval), SUBMIT (1 = submit)."""
import json, os, sys, time, jwt, requests

BUNDLE, API = os.environ.get("BUNDLE", "com.theuncubicle.playball"), "https://api.appstoreconnect.apple.com"
VERSION, BUILD = os.environ["VERSION"], os.environ["BUILD"]
EVENT_REF = os.environ.get("EVENT_REF", "")
WHATS_NEW = os.environ.get("WHATS_NEW", "Bug fixes and improvements.")
AUTO = os.environ.get("AUTO_RELEASE") == "1"
SUBMIT = os.environ.get("SUBMIT") == "1"

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY_P8"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
S = requests.Session(); S.headers["Authorization"] = f"Bearer {token}"


def call(m, p, body=None, soft=False, **q):
    r = S.request(m, API + p, json=body, params=q or None, timeout=60)
    if r.status_code >= 400:
        msg = f"{m} {p} -> HTTP {r.status_code}: {r.text[:2500]}"
        if soft:
            print("note:", msg); return None
        sys.exit("::error::" + msg)
    return r.json() if r.text else {}


app_id = call("GET", "/v1/apps", **{"filter[bundleId]": BUNDLE})["data"][0]["id"]
vers = call("GET", f"/v1/apps/{app_id}/appStoreVersions", **{"filter[platform]": "IOS"}, limit=10)["data"]
print("Versions:", [(v["attributes"]["versionString"], v["attributes"]["appStoreState"]) for v in vers])
ver = next((v for v in vers if v["attributes"]["versionString"] == VERSION), None)
if not ver:
    ver = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
               "attributes": {"platform": "IOS", "versionString": VERSION},
               "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    print("Created version", VERSION)
state = ver["attributes"]["appStoreState"]
print("Version", VERSION, state)
if state not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
    print("Version is not editable; nothing to do."); sys.exit(0)

call("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {"type": "appStoreVersions", "id": ver["id"],
     "attributes": {"releaseType": "AFTER_APPROVAL" if AUTO else "MANUAL"}}})
print("Release type:", "AFTER_APPROVAL" if AUTO else "MANUAL")

# What's New on every localization
for l in call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")["data"]:
    call("PATCH", f"/v1/appStoreVersionLocalizations/{l['id']}", {"data": {"type": "appStoreVersionLocalizations",
         "id": l["id"], "attributes": {"whatsNew": WHATS_NEW}}}, soft=True)
    print("What's New set:", l["attributes"]["locale"])

# Build
b = None
for _ in range(20):
    b = call("GET", "/v1/builds", **{"filter[app]": app_id, "filter[version]": BUILD,
             "filter[preReleaseVersion.platform]": "IOS"})["data"]
    if b and b[0]["attributes"]["processingState"] == "VALID":
        break
    print("waiting for build", BUILD, b[0]["attributes"]["processingState"] if b else "not found"); time.sleep(30)
if not b:
    sys.exit(f"::error::build {BUILD} not found")
b = b[0]
if b["attributes"].get("usesNonExemptEncryption") is None:
    call("PATCH", f"/v1/builds/{b['id']}", {"data": {"type": "builds", "id": b["id"],
         "attributes": {"usesNonExemptEncryption": False}}})
call("PATCH", f"/v1/appStoreVersions/{ver['id']}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
print("Build", BUILD, "attached")

# Review details carry over from the last version? Make sure they exist.
rd = call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail", soft=True)
if not rd or not rd.get("data"):
    cfg_path = os.path.join(os.path.dirname(__file__), "store_listing.json")
    review = json.load(open(cfg_path)).get("review", {}) if os.path.exists(cfg_path) else {}
    attrs = {k: v for k, v in review.items() if k in ("contactFirstName", "contactLastName", "contactPhone",
             "contactEmail", "notes", "demoAccountRequired")}
    attrs.setdefault("demoAccountRequired", False)
    call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
         "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    print("Review details created")
else:
    print("Review details present")

ev = None
if EVENT_REF:
    events = call("GET", f"/v1/apps/{app_id}/appEvents", limit=50)["data"]
    ev = next((e for e in events if e["attributes"]["referenceName"] == EVENT_REF), None)
    print("Event:", (ev["id"], ev["attributes"].get("eventState")) if ev else "NOT FOUND")
    if not ev:
        sys.exit("::error::event not found")

if not SUBMIT:
    print("::notice::Prepared (not submitted)."); sys.exit(0)

time.sleep(10)
subs = call("GET", "/v1/reviewSubmissions", **{"filter[app]": app_id, "filter[platform]": "IOS"})["data"]
sub = next((x for x in subs if x["attributes"]["state"] in ("READY_FOR_REVIEW", "UNRESOLVED_ISSUES")), None)
if not sub:
    sub = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
               "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items", include="appStoreVersion,appEvent")["data"]
have_ver = any(i["relationships"].get("appStoreVersion", {}).get("data") for i in items)
have_ev = any(i["relationships"].get("appEvent", {}).get("data") for i in items)
if not have_ver:
    call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
         "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
         "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    print("Added version to submission")
if ev and not have_ev:
    call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
         "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
         "appEvent": {"data": {"type": "appEvents", "id": ev["id"]}}}}})
    print("Added event to submission")
done = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"],
            "attributes": {"submitted": True}}})
print("SUBMITTED:", done["data"]["attributes"].get("state"))
print(f"::notice title=Submitted::{VERSION} (build {BUILD})" + (f" + event {EVENT_REF}" if ev else ""))
