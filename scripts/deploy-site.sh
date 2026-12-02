#!/usr/bin/env bash
# Deploy the Stay Pinned landing page to https://plasticmind.com/labs/stay-pinned/.
#
# Usage: scripts/deploy-site.sh [wrangler deploy options, such as --dry-run]
#
# The page runs as a Cloudflare Worker with static assets. wrangler.jsonc sets
# its route on plasticmind.com, so this repository deploys on its own and the
# plasticmind.com repository only links to it.
#
# The script stages these files in .deploy/labs/stay-pinned/:
# - site/index.html, site/preview.webp (the Labs card), and site/og.jpg (link previews)
# - the store screenshots from store/images/ and the icon from extension/icons/
# - stay-pinned-<version>.zip, built from extension/ for the download button
# - lab.json: {"updated": "<deploy time>"} for the Labs page's "Last updated" line

set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
stage="$root/.deploy"
dest="$stage/labs/stay-pinned"
version=$(node -p "require('$root/extension/manifest.json').version")
zip_name="stay-pinned-$version.zip"

if ! grep -q "$zip_name" "$root/site/index.html"; then
  echo "Error: site/index.html doesn't link to $zip_name. Update the version on the page." >&2
  exit 1
fi

rm -rf "$stage"
mkdir -p "$dest/images"
cp "$root/site/index.html" "$root/site/preview.webp" "$root/site/og.jpg" "$dest/"
cp "$root/extension/icons/icon.svg" "$dest/"
cp "$root"/store/images/screenshot-*.png "$dest/images/"
(cd "$root/extension" && zip -r -X -q "$dest/$zip_name" . -x '.*' -x '*/.*')
printf '{"updated": "%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$dest/lab.json"

echo "Staged $(find "$stage" -type f | wc -l | tr -d ' ') files ($(du -sh "$stage" | cut -f1)) in .deploy/"
cd "$root"
npx -y wrangler@4.170.0 deploy "$@"
