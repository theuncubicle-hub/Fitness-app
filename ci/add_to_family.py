#!/usr/bin/env python3
"""After an upload: waits for the newest build to finish processing, sets its What to Test notes,
adds it to the Family tester group and submits it for TestFlight beta review.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, optional WHAT_TO_TEST.
"""
import os
import sys
import time

import jwt
import requests

BUNDLE = "com.theuncubicle.fitness"
GROUP = "Family"
API = "https://api.appstoreconnect.apple.com/v1"


def session():
    token = jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
         "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    s = requests.Session()
    s.headers["Authorization"] = f"Bearer {token}"
    return s


def call(method, path, **kw):
    r = session().request(method, API + path, timeout=30, **kw)
    if r.status_code >= 400 and r.status_code != 409:
        print(f"{method} {path}: HTTP {r.status_code} {r.text[:400]}")
        r.raise_for_status()
    return r.json() if r.text else {}


def main():
    app_id = call("GET", "/apps", params={"filter[bundleId]": BUNDLE})["data"][0]["id"]
    groups = call("GET", f"/apps/{app_id}/betaGroups")["data"]
    family = next((g for g in groups if g["attributes"]["name"] == GROUP), None)
    if not family:
        sys.exit(f"no tester group named {GROUP}")
    in_family = {b["id"] for b in call("GET", f"/betaGroups/{family['id']}/builds", params={"limit": 200})["data"]}
    started = time.time()
    build = None
    # Wait for the newest build that isn't in Family yet to appear and finish processing (up to 45 min).
    while time.time() - started < 45 * 60:
        builds = call("GET", "/builds", params={"filter[app]": app_id, "sort": "-uploadedDate", "limit": 1})["data"]
        if builds and builds[0]["id"] not in in_family:
            b = builds[0]
            state = b["attributes"].get("processingState")
            print("newest build", b["attributes"].get("version"), state)
            if state == "VALID":
                build = b
                break
            if state in ("FAILED", "INVALID"):
                sys.exit("build processing failed")
        else:
            print("waiting for the new build to show up")
        time.sleep(60)
    if not build:
        sys.exit("no new build finished processing in time")

    notes = (os.environ.get("WHAT_TO_TEST") or "").strip()
    if notes:
        locs = call("GET", f"/builds/{build['id']}/betaBuildLocalizations")["data"]
        en = next((l for l in locs if l["attributes"].get("locale", "").startswith("en")), None)
        if en:
            call("PATCH", f"/betaBuildLocalizations/{en['id']}", json={"data": {
                "type": "betaBuildLocalizations", "id": en["id"], "attributes": {"whatsNew": notes}}})
        else:
            call("POST", "/betaBuildLocalizations", json={"data": {
                "type": "betaBuildLocalizations", "attributes": {"locale": "en-US", "whatsNew": notes},
                "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})

    call("POST", f"/betaGroups/{family['id']}/relationships/builds",
         json={"data": [{"type": "builds", "id": build["id"]}]})
    print("added build", build["attributes"].get("version"), "to", GROUP)
    r = session().post(API + "/betaAppReviewSubmissions", timeout=30, json={"data": {
        "type": "betaAppReviewSubmissions", "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
    if r.status_code < 300:
        print("submitted for TestFlight beta review")
    else:
        # Usually "already submitted" or auto-approved; the build is in the group either way.
        print("beta review submission not needed or not accepted:", r.status_code, r.text[:200])


if __name__ == "__main__":
    main()
