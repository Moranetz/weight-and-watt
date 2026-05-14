#!/usr/bin/env python3
"""
Register the Weight & Watt bundle IDs in the Apple Developer portal via ASC API.

What this DOES (API-able):
- Creates BundleId records for app + widget
- Enables HealthKit + App Groups capabilities on the app
- Enables App Groups capability on the widget
- Reports the bundle-id IDs and capability status

What this does NOT do (web-UI-only — Apple blocks the API):
- Create the App Group (group.com.melmarion.weightandwatt) — must do at developer.apple.com/account/resources/identifiers/list/applicationGroup
- Create the App in App Store Connect — must do at appstoreconnect.apple.com/apps
- Submit for review — see asc_submit.py later

Run:
    python3 scripts/asc_register.py
"""
import os, sys, json, time
from pathlib import Path
from datetime import datetime, timedelta
import urllib.request, urllib.error

try:
    import jwt  # PyJWT
except ImportError:
    print("Need PyJWT: pip3 install pyjwt cryptography", file=sys.stderr)
    sys.exit(1)

KEY_ID = os.environ["APP_STORE_CONNECT_API_KEY_KEY_ID"]
ISSUER_ID = os.environ["APP_STORE_CONNECT_API_KEY_ISSUER_ID"]
KEY_PATH = Path(os.environ["APP_STORE_CONNECT_API_KEY_KEY_FILEPATH"])

APP_BUNDLE_ID = "com.melmarion.weightandwatt"
WIDGET_BUNDLE_ID = "com.melmarion.weightandwatt.widget"
APP_GROUP = "group.com.melmarion.weightandwatt"

API_BASE = "https://api.appstoreconnect.apple.com/v1"


def jwt_token() -> str:
    private_key = KEY_PATH.read_text()
    now = int(time.time())
    payload = {
        "iss": ISSUER_ID,
        "iat": now,
        "exp": now + 1200,
        "aud": "appstoreconnect-v1",
    }
    return jwt.encode(payload, private_key, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})


def req(method: str, path: str, body=None) -> dict:
    url = path if path.startswith("http") else f"{API_BASE}{path}"
    data = json.dumps(body).encode() if body else None
    request = urllib.request.Request(url, data=data, method=method)
    request.add_header("Authorization", f"Bearer {jwt_token()}")
    request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request) as r:
            text = r.read().decode()
            return json.loads(text) if text else {}
    except urllib.error.HTTPError as e:
        body = e.read().decode()
        print(f"  HTTP {e.code} on {method} {path}\n  {body}", file=sys.stderr)
        try:
            return json.loads(body)
        except Exception:
            return {"error": body, "status": e.code}


def find_bundle_id(identifier: str) -> dict | None:
    res = req("GET", f"/bundleIds?filter[identifier]={identifier}&limit=1")
    items = res.get("data", [])
    return items[0] if items else None


def create_bundle_id(identifier: str, name: str) -> dict | None:
    body = {
        "data": {
            "type": "bundleIds",
            "attributes": {
                "identifier": identifier,
                "name": name,
                "platform": "IOS",
            },
        }
    }
    res = req("POST", "/bundleIds", body)
    return res.get("data")


def enable_capability(bundle_id: str, capability_type: str) -> bool:
    body = {
        "data": {
            "type": "bundleIdCapabilities",
            "attributes": {"capabilityType": capability_type},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": bundle_id}}
            },
        }
    }
    res = req("POST", "/bundleIdCapabilities", body)
    return "data" in res or res.get("errors", [{}])[0].get("code") == "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE"


def ensure_bundle_id(identifier: str, friendly: str) -> str | None:
    existing = find_bundle_id(identifier)
    if existing:
        print(f"  ✓ {identifier} exists ({existing['id']})")
        return existing["id"]
    print(f"  + creating {identifier}")
    created = create_bundle_id(identifier, friendly)
    if not created:
        print(f"  ✗ failed to create {identifier}")
        return None
    print(f"  ✓ created {identifier} ({created['id']})")
    return created["id"]


def main():
    print("Registering Weight & Watt bundle IDs via ASC API…\n")

    print("App bundle ID:")
    app_id = ensure_bundle_id(APP_BUNDLE_ID, "Weight and Watt")
    if app_id:
        print("  + enabling HEALTHKIT")
        enable_capability(app_id, "HEALTHKIT")
        print("  + enabling APP_GROUPS")
        enable_capability(app_id, "APP_GROUPS")

    print("\nWidget bundle ID:")
    widget_id = ensure_bundle_id(WIDGET_BUNDLE_ID, "Weight and Watt Widget")
    if widget_id:
        print("  + enabling APP_GROUPS")
        enable_capability(widget_id, "APP_GROUPS")

    print("\n" + "=" * 60)
    print("MANUAL STEPS REMAINING (Apple blocks these via API):")
    print("=" * 60)
    print(f"""
1. Create App Group  (developer.apple.com → Identifiers → App Groups → +)
     Description: Weight and Watt App Group
     Identifier:  {APP_GROUP}

2. Assign App Group to BOTH bundle IDs
     developer.apple.com → Identifiers → {APP_BUNDLE_ID}
       → Edit → App Groups → check {APP_GROUP} → Save
     Repeat for {WIDGET_BUNDLE_ID}

3. Create the app in App Store Connect
     appstoreconnect.apple.com → My Apps → + → New App
       Platform:    iOS
       Name:        Weight & Watt
       Bundle ID:   {APP_BUNDLE_ID}
       SKU:         WEIGHT-AND-WATT-001
       Primary lang: English (U.S.)

4. After the app exists in ASC, run:
     fastlane beta              (build + upload to TestFlight)
""")


if __name__ == "__main__":
    main()
