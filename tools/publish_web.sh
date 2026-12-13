#!/bin/zsh
# Bumps the version, rebuilds the web version and publishes it to GitHub Pages:
#   https://benjaminsargent.github.io/spelling-road/
# The game checks version.json, so her iPad offers a one-tap update.
set -e
cd "${0:A:h}/.."
GODOT=/Applications/Godot.app/Contents/MacOS/Godot

# Version = 1.<number of commits>, counting the version commit made here.
N=$(( $(git rev-list --count HEAD) + 1 ))
VERSION="1.$N"
sed -i '' "s/^config\/version=.*/config\/version=\"$VERSION\"/" project.godot
git add project.godot
git commit -q -m "Publish v$VERSION"
if [ -n "$(git status --porcelain)" ]; then
	echo "Note: uncommitted changes are included in this build but not committed."
fi

rm -rf build/web && mkdir -p build/web
$GODOT --headless --path . --export-release "Web" build/web/index.html
# Give the game file a per-version name so no browser can serve an old cached copy.
PACK="index-v$VERSION.pck"
mv build/web/index.pck "build/web/$PACK"
python3 - "$PACK" <<'PY'
import sys
pack = sys.argv[1]
p = "build/web/index.html"
s = open(p).read()
assert '"executable":"index"' in s and '"index.pck":' in s
s = s.replace('"executable":"index"', '"executable":"index","mainPack":"%s"' % pack, 1)
s = s.replace('"index.pck":', '"%s":' % pack, 1)
open(p, "w").write(s)
PY
echo "{\"version\": \"$VERSION\"}" > build/web/version.json
# The offline cache: lists every file with a hash, so it works with no internet.
python3 - "$VERSION" <<'PY'
import hashlib, json, os, sys
web = "build/web"
files = {}
for name in sorted(os.listdir(web)):
	if name in ("version.json", "sw.js") or name.startswith("."):
		continue
	files[name] = hashlib.md5(open(os.path.join(web, name), "rb").read()).hexdigest()[:12]
s = open("web/sw.js").read().replace("__VERSION__", sys.argv[1]).replace("__FILES__", json.dumps(files))
open(os.path.join(web, "sw.js"), "w").write(s)
PY

STAGE=$(mktemp -d)
cp -R build/web/. "$STAGE/"
touch "$STAGE/.nojekyll"
(cd "$STAGE" && git init -q -b gh-pages && git add -A && \
	git commit -q -m "Publish v$VERSION" && \
	git -c http.postBuffer=524288000 push -q -f https://github.com/BenjaminSargent/spelling-road.git gh-pages)
rm -rf "$STAGE"
git -c http.postBuffer=524288000 push -q
echo "Published v$VERSION. Live in about a minute; her iPad shows an update button within 5 minutes."
