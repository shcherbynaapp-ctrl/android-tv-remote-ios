#!/usr/bin/env python3
"""Register an iOS app in Firebase (if needed) and download its GoogleService-Info.plist.

Reads the service account JSON from the FIREBASE_SERVICE_ACCOUNT environment
variable (a GitHub secret). Nothing secret is printed or written to the repo.

Usage: firebase_ios_config.py --bundle-id com.example.app [--display-name "Name"] [--out path]
Optional env: FIREBASE_PROJECT_ID (defaults to the project of the service account).
"""
import argparse, base64, json, os, subprocess, sys, tempfile, time
import urllib.error, urllib.parse, urllib.request

API = "https://firebase.googleapis.com/v1beta1"
SCOPES = "https://www.googleapis.com/auth/firebase https://www.googleapis.com/auth/cloud-platform"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def fail(msg: str):
    print(f"::error::{msg}")
    sys.exit(1)


def access_token(sa: dict) -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    token_uri = sa.get("token_uri", "https://oauth2.googleapis.com/token")
    claims = b64url(json.dumps({
        "iss": sa["client_email"], "scope": SCOPES, "aud": token_uri,
        "iat": now, "exp": now + 3600,
    }).encode())
    unsigned = f"{header}.{claims}".encode()
    fd, key_path = tempfile.mkstemp()
    try:
        with os.fdopen(fd, "w") as f:
            f.write(sa["private_key"])
        os.chmod(key_path, 0o600)
        sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                             input=unsigned, capture_output=True, check=True).stdout
    finally:
        os.remove(key_path)
    body = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": f"{header}.{claims}.{b64url(sig)}",
    }).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(token_uri, data=body)) as r:
            return json.load(r)["access_token"]
    except urllib.error.HTTPError as e:
        fail(f"Google sign-in with the service account failed: HTTP {e.code} "
             f"{e.read().decode(errors='replace')[:300]}")


def call(token: str, method: str, url: str, body=None) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")[:600]
        fail(f"Firebase API {method} {url.split('?')[0]} -> HTTP {e.code}: {detail}")


def find_app(token: str, project: str, bundle_id: str):
    page = ""
    while True:
        url = f"{API}/projects/{project}/iosApps?pageSize=100"
        if page:
            url += "&pageToken=" + urllib.parse.quote(page)
        res = call(token, "GET", url)
        for app in res.get("apps", []):
            if app.get("bundleId") == bundle_id:
                return app["appId"]
        page = res.get("nextPageToken")
        if not page:
            return None


APP_LIMIT = 30  # Firebase allows at most 30 apps (iOS + Android + Web) in one project


def count_apps(token: str, project: str) -> int:
    """Counts all apps in the project: the limit is shared by every platform."""
    total = 0
    for kind in ("iosApps", "androidApps", "webApps"):
        page = ""
        while True:
            url = f"{API}/projects/{project}/{kind}?pageSize=100"
            if page:
                url += "&pageToken=" + urllib.parse.quote(page)
            res = call(token, "GET", url)
            total += len(res.get("apps", []))
            page = res.get("nextPageToken")
            if not page:
                break
    return total


def report_count(n: int):
    msg = f"Firebase: {n} of {APP_LIMIT} apps used in the shared project, {APP_LIMIT - n} left"
    print(msg)
    if n >= APP_LIMIT - 5:
        print(f"::warning::{msg}")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as f:
            f.write(f"**{msg}**\n\n")


def create_app(token: str, project: str, bundle_id: str, name: str) -> str:
    op = call(token, "POST", f"{API}/projects/{project}/iosApps",
              {"bundleId": bundle_id, "displayName": name})
    for _ in range(60):
        if op.get("done"):
            if "error" in op:
                fail(f"Firebase could not create the app: {op['error']}")
            return op["response"]["appId"]
        time.sleep(3)
        op = call(token, "GET", f"{API}/{op['name']}")
    fail("Timed out waiting for Firebase to create the app")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--bundle-id", required=True)
    p.add_argument("--display-name", default="")
    p.add_argument("--out", default="")
    args = p.parse_args()

    raw = os.environ.get("FIREBASE_SERVICE_ACCOUNT", "").strip()
    if not raw:
        fail("Secret FIREBASE_SERVICE_ACCOUNT is not set")
    if not raw.startswith("{"):
        raw = base64.b64decode(raw).decode()
    try:
        sa = json.loads(raw)
    except json.JSONDecodeError:
        fail("FIREBASE_SERVICE_ACCOUNT is not valid JSON (paste the whole downloaded .json file)")
    project = os.environ.get("FIREBASE_PROJECT_ID") or sa.get("project_id")
    if not project:
        fail("Could not determine the Firebase project ID")

    token = access_token(sa)
    app_id = find_app(token, project, args.bundle_id)
    used = count_apps(token, project)
    report_count(used)
    if app_id:
        print(f"Firebase: iOS app for {args.bundle_id} already exists")
    else:
        if used >= APP_LIMIT:
            fail(f"The shared Firebase project already has {used} apps (limit {APP_LIMIT}). "
                 "Remove an unused app there before adding a new one.")
        app_id = create_app(token, project, args.bundle_id, args.display_name or args.bundle_id)
        print(f"Firebase: registered new iOS app for {args.bundle_id}")

    if args.out:
        cfg = call(token, "GET", f"{API}/projects/{project}/iosApps/{app_id}/config")
        with open(args.out, "wb") as f:
            f.write(base64.b64decode(cfg["configFileContents"]))
        print("Firebase: GoogleService-Info.plist downloaded")


if __name__ == "__main__":
    main()
