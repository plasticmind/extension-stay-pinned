#!/usr/bin/env bash
# Deploy this lab to https://plasticmind.com/labs/stay-pinned/.
#
# Usage: scripts/deploy-lab.sh [--dry-run]
#
# The lab runs as a Cloudflare Worker with static assets. wrangler.jsonc sets its
# route on plasticmind.com, so this repository deploys on its own and the
# plasticmind.com Labs page only links to it.
#
# stage() copies the files the lab needs into $dest. List files and folders by
# name; never copy a whole folder that could hold node_modules, .env files, or
# licensed assets. The script then writes lab.json, checks the staged files, and
# runs wrangler deploy. With --dry-run, it stages and checks without publishing.

set -euo pipefail

slug=stay-pinned
root=$(cd "$(dirname "$0")/.." && pwd)
stage_dir="$root/.deploy"
dest="$stage_dir/labs/$slug"

stage() {
  # The landing page, its images, the icon, the store screenshots, and a zip of
  # extension/ for the download button. The page must link to the current zip.
  local version zip_name
  version=$(node -p "require('./extension/manifest.json').version")
  zip_name="stay-pinned-$version.zip"
  if ! grep -q "$zip_name" site/index.html; then
    echo "Error: site/index.html doesn't link to $zip_name. Update the version on the page." >&2
    exit 1
  fi
  mkdir -p "$dest/images"
  cp site/index.html site/preview.webp site/og.jpg "$dest/"
  cp extension/icons/icon.svg "$dest/"
  cp store/images/screenshot-*.png "$dest/images/"
  (cd extension && zip -r -X -q "$dest/$zip_name" . -x '.*' -x '*/.*')
}

rm -rf "$stage_dir"
mkdir -p "$dest"
(cd "$root" && stage)
find "$stage_dir" -name .DS_Store -delete
printf '{"updated": "%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$dest/lab.json"

# The Labs page and link previews need these files.
for required in index.html preview.webp og.jpg; do
  if [[ ! -f "$dest/$required" ]]; then
    echo "Error: $required isn't staged. Add it in stage()." >&2
    exit 1
  fi
done

# Stop before publishing anything that shouldn't be public.
unsafe=$(find "$dest" \( -name node_modules -o -name .git -o -name '.env*' -o -name '*.pem' -o -name '*.key' -o -name '.dev.vars*' \) -print | head -5)
if [[ -n "$unsafe" ]]; then
  echo "Error: these staged files shouldn't be published:" >&2
  echo "$unsafe" >&2
  exit 1
fi

echo "Staged $(find "$dest" -type f | wc -l | tr -d ' ') files ($(du -sh "$dest" | cut -f1)) in .deploy/labs/$slug/:"
(cd "$dest" && find . -type f | sed 's|^\./|  |' | sort | head -40)

cd "$root"
npx -y wrangler@4.170.0 deploy "$@"
