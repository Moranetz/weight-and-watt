#!/usr/bin/env bash
# Pre-flight check for Weight & Watt before TestFlight upload or App Store submit.
# Run after every meaningful change to project.yml, Info.plist, or entitlements.
#
# Exit non-zero on any failure. Print a concise per-check status.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PASS=0
FAIL=0
WARN=0

ok()    { printf "  \033[32m✓\033[0m %s\n" "$1"; PASS=$((PASS+1)); }
fail()  { printf "  \033[31m✗\033[0m %s\n" "$1"; FAIL=$((FAIL+1)); }
warn()  { printf "  \033[33m!\033[0m %s\n" "$1"; WARN=$((WARN+1)); }
section(){ printf "\n\033[1m%s\033[0m\n" "$1"; }

APP_BUNDLE=com.melmarion.weightandwatt
WIDGET_BUNDLE=com.melmarion.weightandwatt.widget
APP_GROUP=group.com.melmarion.weightandwatt
TEAM_ID=Q242KWQD56

INFO=WeightAndWatt/Info.plist
APP_ENT=WeightAndWatt/WeightAndWatt.entitlements
WIDGET_ENT=WeightAndWattWidget/WeightAndWattWidget.entitlements

# 1. project.yml exists & app/widget targets present
section "1. project.yml structure"
if [ -f project.yml ]; then ok "project.yml present"; else fail "project.yml missing"; fi
grep -q "^  WeightAndWatt:" project.yml && ok "WeightAndWatt target" || fail "missing app target"
grep -q "^  WeightAndWattWidget:" project.yml && ok "WeightAndWattWidget target" || fail "missing widget target"
grep -q "^  WeightAndWattTests:" project.yml && ok "WeightAndWattTests target" || warn "no tests target"

# 2. Bundle IDs match
section "2. Bundle identifiers"
grep -q "PRODUCT_BUNDLE_IDENTIFIER: $APP_BUNDLE" project.yml && ok "app bundle = $APP_BUNDLE" || fail "app bundle mismatch"
grep -q "PRODUCT_BUNDLE_IDENTIFIER: $WIDGET_BUNDLE" project.yml && ok "widget bundle = $WIDGET_BUNDLE" || fail "widget bundle mismatch"
grep -q "DEVELOPMENT_TEAM: $TEAM_ID" project.yml && ok "team = $TEAM_ID" || fail "team mismatch"

# 3. Info.plist usage strings — required for HealthKit
section "3. HealthKit usage strings"
if [ -f "$INFO" ]; then
  grep -q NSHealthShareUsageDescription "$INFO" && ok "NSHealthShareUsageDescription present" || fail "NSHealthShareUsageDescription missing"
  grep -q NSHealthUpdateUsageDescription "$INFO" && ok "NSHealthUpdateUsageDescription present" || fail "NSHealthUpdateUsageDescription missing"
else
  fail "Info.plist missing at $INFO"
fi

# 4. Entitlements
section "4. Entitlements"
if [ -f "$APP_ENT" ]; then
  grep -q "com.apple.developer.healthkit" "$APP_ENT" && ok "app: HealthKit entitlement" || fail "app: HealthKit entitlement missing"
  grep -q "$APP_GROUP" "$APP_ENT" && ok "app: App Group $APP_GROUP" || fail "app: App Group missing"
else
  fail "app entitlements missing"
fi
if [ -f "$WIDGET_ENT" ]; then
  grep -q "$APP_GROUP" "$WIDGET_ENT" && ok "widget: App Group $APP_GROUP" || fail "widget: App Group missing"
else
  fail "widget entitlements missing"
fi

# 5. Display name
section "5. Display name"
grep -q "Weight &amp; Watt" "$INFO" 2>/dev/null && ok 'CFBundleDisplayName = "Weight & Watt"' || warn "display name not 'Weight & Watt'"

# 6. App icon present
section "6. App icon"
ICON=WeightAndWatt/Assets.xcassets/AppIcon.appiconset/icon-1024.png
if [ -f "$ICON" ]; then
  bytes=$(stat -f%z "$ICON")
  if [ "$bytes" -gt 5000 ]; then ok "icon-1024.png ($bytes bytes)"
  else warn "icon-1024.png suspiciously small ($bytes bytes)"; fi
else
  fail "icon-1024.png missing"
fi

# 7. Launch screen wired
section "7. Launch screen"
grep -q "LaunchBackground" "$INFO" && ok "UILaunchScreen → LaunchBackground" || warn "launch screen color not set"
[ -d WeightAndWatt/Assets.xcassets/LaunchBackground.colorset ] && ok "LaunchBackground.colorset exists" || warn "LaunchBackground asset missing"

# 8. Privacy / support URLs reachable
section "8. Public docs URLs"
for url in \
  "https://moranetz.github.io/weight-and-watt-docs/" \
  "https://moranetz.github.io/weight-and-watt-docs/privacy.html" \
  "https://moranetz.github.io/weight-and-watt-docs/support.html"; do
  code=$(curl -s -o /dev/null -w "%{http_code}" -L --max-time 8 "$url" 2>/dev/null || echo "ERR")
  if [ "$code" = "200" ]; then ok "$url"
  else fail "$url → $code"; fi
done

# 9. Build succeeds
section "9. Build"
if xcodebuild -project WeightAndWatt.xcodeproj -scheme WeightAndWatt \
   -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
   -derivedDataPath build -allowProvisioningUpdates build >/tmp/wandw_build.log 2>&1; then
  ok "xcodebuild succeeded"
else
  fail "xcodebuild failed (see /tmp/wandw_build.log)"
fi

# 10. Tests pass
section "10. Tests"
if xcodebuild -project WeightAndWatt.xcodeproj -scheme WeightAndWatt \
   -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
   -derivedDataPath build -allowProvisioningUpdates \
   -only-testing:WeightAndWattTests test >/tmp/wandw_test.log 2>&1; then
  ok "all tests pass"
else
  fail "tests failed (see /tmp/wandw_test.log)"
fi

# 11. Versions consistent
section "11. Marketing/build version"
mv=$(grep -E "MARKETING_VERSION:" project.yml | head -1 | awk '{print $2}' | tr -d '"')
cv=$(grep -E "CURRENT_PROJECT_VERSION:" project.yml | head -1 | awk '{print $2}' | tr -d '"')
[ -n "$mv" ] && ok "MARKETING_VERSION = $mv" || warn "no marketing version"
[ -n "$cv" ] && ok "CURRENT_PROJECT_VERSION = $cv" || warn "no build version"

# 12. ASC bundle IDs match dev portal
section "12. ASC bundle IDs registered"
if python3 scripts/asc_register.py 2>&1 | head -3 | grep -q "exists"; then
  ok "$APP_BUNDLE registered with Apple"
else
  warn "could not verify bundle id at Apple (network or auth)"
fi

# 13. Git clean
section "13. Git"
if git diff --quiet && git diff --cached --quiet; then
  ok "working tree clean"
else
  warn "uncommitted changes"
fi
ahead=$(git rev-list --count "@{u}..HEAD" 2>/dev/null || echo "0")
[ "$ahead" = "0" ] && ok "all commits pushed" || warn "$ahead commit(s) ahead of remote"

echo
printf "\033[1mResult:\033[0m %d passed, %d failed, %d warnings\n" "$PASS" "$FAIL" "$WARN"
[ "$FAIL" -eq 0 ] && exit 0 || exit 1
