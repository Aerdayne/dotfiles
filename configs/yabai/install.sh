#!/bin/sh
# yabai 7.1.25, the newest release, doesn't support macOS 27: its scripting addition refuses that version, so
# creating, focusing, moving and destroying spaces do nothing. Until a release supports it, this builds yabai
# from upstream's source at the commit below plus macos-27-scripting-addition.patch, and installs it where
# Homebrew would, which the Brewfile leaves free on macOS 27. On other macOS versions this does nothing.
# To update: change the commit, and the patch if upstream changed the files it touches, then run this again.
# A build has a new hash, so it stops yabai: the installer's next steps renew the sudoers entry and start it
# again. macOS wants yabai allowed under Accessibility once more only after the first build (see README.md).
set -eu

[ "$(sw_vers -productVersion | cut -d . -f 1)" = 27 ] || exit 0

commit=b96339d1f8c2bbb45387154da830e96c987a116c
patch=$(cd "$(dirname "$0")" && pwd)/macos-27-scripting-addition.patch
binary=/opt/homebrew/bin/yabai
record=$HOME/.local/state/yabai/source-build
inputs="$commit $(shasum -a 256 "$patch" | cut -d ' ' -f 1)"

if [ -f "$record" ] && [ -f "$binary" ] &&
  [ "$(cat "$record")" = "$inputs $(shasum -a 256 "$binary" | cut -d ' ' -f 1)" ]; then
  exit 0
fi

echo "Building yabai from $commit with the macOS 27 patch"
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
git -C "$build" init -q
git -C "$build" fetch -q --depth 1 https://github.com/asmvik/yabai.git "$commit"
git -C "$build" checkout -q FETCH_HEAD
git -C "$build" apply "$patch"
if ! make -C "$build" install >"$build/build.log" 2>&1; then
  cat "$build/build.log" >&2
  exit 1
fi
# macOS ties an Accessibility grant to the signature. Signed without an identity, every build needs a new grant;
# signed with our own certificate, all builds share one. The first run creates the certificate, and macOS then
# asks once whether codesign may use its key: choose Always Allow
identity=yabai-cert
if ! security find-identity -p codesigning | grep -q "\"$identity\""; then
  cat >"$build/$identity.conf" <<END
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = $identity
[extensions]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
END
  if ! {
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$build/$identity.conf" \
      -keyout "$build/$identity.key" -out "$build/$identity.crt" &&
      /usr/bin/openssl pkcs12 -export -name "$identity" -passout "pass:$identity" \
        -inkey "$build/$identity.key" -in "$build/$identity.crt" -out "$build/$identity.p12" &&
      security import "$build/$identity.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$identity" \
        -T /usr/bin/codesign -x
  } >"$build/certificate.log" 2>&1; then
    cat "$build/certificate.log" >&2
    exit 1
  fi
  echo "Created the code signing certificate $identity in the login keychain"
fi
codesign --force --sign "$identity" "$build/bin/yabai"

if launchctl print "gui/$(id -u)/com.asmvik.yabai" >/dev/null 2>&1; then
  yabai --stop-service
  echo "Stopped yabai"
fi
if brew list --formula yabai >/dev/null 2>&1; then
  brew uninstall --formula yabai
fi
rm -f "$binary"
cp "$build/bin/yabai" "$binary"
mkdir -p "$(dirname "$record")"
echo "$inputs $(shasum -a 256 "$binary" | cut -d ' ' -f 1)" >"$record"
echo "Installed yabai built from $commit with the macOS 27 patch"
