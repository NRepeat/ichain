#!/bin/sh
# Publish a notarized ichain.app: GitHub Release + Homebrew cask in NRepeat/homebrew-tap.
#   sh release.sh 1.0.0
# Needs, in local.env: RELEASE_IDENTITY ("Developer ID Application: ..."), ASC_KEY_ID,
# ASC_ISSUER_ID; and release.provisionprofile from `uv run provision.py --release`.
set -eu
cd "$(dirname "$0")"
V=${1:?usage: sh release.sh VERSION}
set -a; . ./local.env; set +a
export GH_TOKEN=${GH_TOKEN:-$(gh auth token -u NRepeat)}  # gh's active account may be another one
GIT_AUTH='credential.helper=!f(){ echo username=x-access-token; echo password=$GH_TOKEN; }; f'
KEY=${ASC_KEY_PATH:-~/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8}
ZIP=build/ichain-$V.zip

PROFILE=release.provisionprofile IDENTITY=$RELEASE_IDENTITY VERSION=$V NO_INSTALL=1 sh build.sh
ditto -c -k --keepParent build/ichain.app "$ZIP"
xcrun notarytool submit "$ZIP" --key "$(eval echo "$KEY")" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait
xcrun stapler staple build/ichain.app
rm "$ZIP" && ditto -c -k --keepParent build/ichain.app "$ZIP"
spctl -a -vv build/ichain.app

gh release create "v$V" "$ZIP" -R NRepeat/ichain -t "v$V" --notes "brew install --cask nrepeat/tap/ichain"

SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
TAP=build/tap
gh repo clone NRepeat/homebrew-tap "$TAP" -- -q
mkdir -p "$TAP/Casks"
sed -e "s/@VERSION@/$V/" -e "s/@SHA256@/$SHA/" ichain.rb.in > "$TAP/Casks/ichain.rb"
git -C "$TAP" add Casks/ichain.rb
git -C "$TAP" commit -qm "ichain $V"
git -C "$TAP" -c credential.helper= -c "$GIT_AUTH" push -q
rm -rf build  # a leftover .app shows up in Spotlight next to the installed one
echo "released v$V: brew install --cask nrepeat/tap/ichain"
