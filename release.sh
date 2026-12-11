#!/bin/zsh
# Builds Brooklyn.saver for Apple silicon and Intel, signs it with your Developer ID,
# has Apple notarize it and staples the ticket to it, so other Macs open it without
# the "unidentified developer" warning. The result is dist/Brooklyn-<version>.zip.
#
#   ./release.sh             the full build
#   ./release.sh --install   the same, then installs it in ~/Library/Screen Savers
#   ./release.sh --local     signed for this Mac only and not notarized (needs no
#                            Apple account): for trying a change, not for sharing
#
# The full build needs two things in your keychain, set up once:
#
#   1. A "Developer ID Application" certificate (paid Apple Developer Program):
#      Xcode > Settings > Accounts > your team > Manage Certificates… > + >
#      Developer ID Application. If you have several, name the one to use in
#      SIGN_IDENTITY, e.g. SIGN_IDENTITY="Developer ID Application: Name (TEAMID)".
#
#   2. Notarization credentials stored under a profile name. Create an
#      app-specific password at https://account.apple.com, then run
#        xcrun notarytool store-credentials "<profile>" --apple-id "<Apple ID>" --team-id "<TEAMID>"
#      It asks for the password and keeps it in the keychain. Tell this script the
#      profile name as NOTARY_PROFILE=<profile>, or in a file named release.config
#      next to it (git ignores that file):
#        NOTARY_PROFILE=<profile>
#        SIGN_IDENTITY=<certificate name>      (optional)
set -e
cd "$(dirname "$0")"

NAME="Brooklyn"
SAVER_NAME="$NAME.saver"
LOCAL=""
INSTALL=""
for arg in "$@"; do
  case "$arg" in
    --local)   LOCAL=1 ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

say()  { print -P "%B==> $1%b"; }
fail() { print -u2 -P "%F{red}ERROR:%f $1"; exit 1; }

# Settings from release.config, unless the environment already sets them.
if [ -f release.config ]; then
  while IFS='=' read -r key value; do
    value="${value%\"}"; value="${value#\"}"
    case "$key" in
      NOTARY_PROFILE) [ -n "$NOTARY_PROFILE" ] || NOTARY_PROFILE="$value" ;;
      SIGN_IDENTITY)  [ -n "$SIGN_IDENTITY" ]  || SIGN_IDENTITY="$value" ;;
    esac
  done < release.config
fi

# ---- 0. What we are able to do ------------------------------------------------
if [ -z "$LOCAL" ]; then
  if [ -z "$SIGN_IDENTITY" ]; then
    SIGN_IDENTITY=$(security find-identity -v -p codesigning \
                    | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
  fi
  [ -n "$SIGN_IDENTITY" ] || fail "no “Developer ID Application” certificate in your keychain. See the notes at the top of this script."
  [ -n "$NOTARY_PROFILE" ] || fail "no notarization profile given: set NOTARY_PROFILE or put it in release.config. See the notes at the top of this script."
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
    || fail "notarytool cannot use the keychain profile “$NOTARY_PROFILE”. See the notes at the top of this script."
  say "Signing as: $SIGN_IDENTITY"
else
  SIGN_IDENTITY="-"
  say "Local build: signed for this Mac only, not notarized"
fi

# ---- 1. Build -------------------------------------------------------------------
VERSION=$(xcodebuild -project Brooklyn.xcodeproj -scheme Brooklyn -configuration Release -showBuildSettings 2>/dev/null \
          | awk '$1 == "MARKETING_VERSION" { print $3; exit }')
[ -n "$VERSION" ] || fail "could not read the version from the project"
say "Building $NAME $VERSION for Apple silicon and Intel…"
rm -rf build/release && mkdir -p build/release dist
xcodebuild -project Brooklyn.xcodeproj -scheme Brooklyn -configuration Release \
           -derivedDataPath build/DerivedData -destination "generic/platform=macOS" \
           CODE_SIGNING_ALLOWED=NO -quiet clean build
SAVER="build/release/$SAVER_NAME"
ditto "build/DerivedData/Build/Products/Release/$SAVER_NAME" "$SAVER"
ARCHS=$(lipo -archs "$SAVER/Contents/MacOS/$NAME")
[[ "$ARCHS" == *arm64* && "$ARCHS" == *x86_64* ]] || fail "expected a universal build, got: $ARCHS"

# ---- 2. Sign --------------------------------------------------------------------
say "Signing…"
SIGN_FLAGS=(--force --options runtime --sign "$SIGN_IDENTITY")
if [ -z "$LOCAL" ]; then SIGN_FLAGS+=(--timestamp); fi
# Nested code, if a later change adds any, is signed before the bundle around it.
if [ -d "$SAVER/Contents/Frameworks" ]; then
  find "$SAVER/Contents/Frameworks" -type f -name '*.dylib' -exec codesign "${SIGN_FLAGS[@]}" {} \;
fi
codesign "${SIGN_FLAGS[@]}" "$SAVER"
codesign --verify --strict --deep "$SAVER" || fail "the signature does not verify"

# ---- 3. Notarize and staple -----------------------------------------------------
if [ -z "$LOCAL" ]; then
  say "Sending it to Apple for notarization (usually a few minutes)…"
  UPLOAD="build/release/$NAME-upload.zip"
  ditto -c -k --keepParent "$SAVER" "$UPLOAD"
  RESULT=$(xcrun notarytool submit "$UPLOAD" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1) || true
  print -r -- "$RESULT" | grep -E "^ *(id|status):" | tail -2
  if ! print -r -- "$RESULT" | grep -q "status: Accepted"; then
    ID=$(print -r -- "$RESULT" | awk '/^ *id:/ { print $2; exit }')
    print -u2 -r -- "$RESULT" | tail -5
    [ -n "$ID" ] && xcrun notarytool log "$ID" --keychain-profile "$NOTARY_PROFILE" 2>&1 | head -40 >&2
    fail "Apple did not accept it. The log above says why."
  fi
  rm -f "$UPLOAD"
  xcrun stapler staple "$SAVER" >/dev/null || fail "could not staple the notarization ticket to it"
  xcrun stapler validate "$SAVER" >/dev/null || fail "the stapled ticket does not validate"
fi

# ---- 4. Zip ---------------------------------------------------------------------
if [ -z "$LOCAL" ]; then
  ZIP="dist/$NAME-$VERSION.zip"
else
  ZIP="dist/$NAME-$VERSION (local - do not share).zip"
fi
rm -f "$ZIP"
ditto -c -k --keepParent "$SAVER" "$ZIP"

# ---- 5. Check it the way a Mac that downloaded it will --------------------------
if [ -z "$LOCAL" ]; then
  say "Checking it the way a Mac that downloaded it will…"
  CHECK=$(mktemp -d)
  ditto -x -k "$ZIP" "$CHECK"
  xattr -w com.apple.quarantine "0081;$(printf %x "$(date +%s)");Safari;" "$CHECK/$SAVER_NAME"
  ASSESSMENT=$(spctl --assess --type open --context context:primary-signature -vv "$CHECK/$SAVER_NAME" 2>&1) || true
  print -r -- "$ASSESSMENT" | sed 's/^/    /'
  rm -rf "$CHECK"
  print -r -- "$ASSESSMENT" | grep -q "accepted" && print -r -- "$ASSESSMENT" | grep -q "Notarized Developer ID" \
    || fail "Gatekeeper would not accept it. Do not share it."
fi

# ---- 6. Install -----------------------------------------------------------------
if [ -n "$INSTALL" ]; then
  say "Installing in ~/Library/Screen Savers…"
  DEST="$HOME/Library/Screen Savers/$SAVER_NAME"
  mkdir -p "$HOME/Library/Screen Savers"
  rm -rf "$DEST"
  ditto "$SAVER" "$DEST"
  print "    Choose it in System Settings > Screen Saver. If System Settings was open, quit it first."
fi

say "Done"
print "    $(pwd)/$ZIP"
print "    $(du -h "$ZIP" | cut -f1) · version $VERSION · $ARCHS"
if [ -n "$LOCAL" ]; then print "\n    LOCAL build: other Macs will refuse to open it."; fi
