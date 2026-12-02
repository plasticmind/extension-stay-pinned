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
# licensed assets. The script then writes lab.json with the date of the lab's
# latest commit, checks the staged files, and runs wrangler deploy. With
# --dry-run, it stages and checks without publishing.

set -euo pipefail

slug=stay-pinned
root=$(cd "$(dirname "$0")/.." && pwd)
stage_dir="$root/.deploy"
dest="$stage_dir/labs/$slug"

stage() {
  # The landing page, the privacy policy (served at privacy), its images, the icon, the store screenshots, and a zip of
  # extension/ for the download button. The page must link to the current zip.
  local version zip_name
  version=$(node -p "require('./extension/manifest.json').version")
  zip_name="stay-pinned-$version.zip"
  if ! grep -q "$zip_name" site/index.html; then
    echo "Error: site/index.html doesn't link to $zip_name. Update the version on the page." >&2
    exit 1
  fi
  mkdir -p "$dest/images"
  cp site/index.html site/privacy.html site/preview.webp site/og.jpg "$dest/"
  cp extension/icons/icon.svg "$dest/"
  cp store/images/screenshot-*.png "$dest/images/"
  (cd extension && zip -r -X -q "$dest/$zip_name" . -x '.*' -x '*/.*')
}

rm -rf "$stage_dir"
mkdir -p "$dest"
(cd "$root" && stage)
find "$stage_dir" -name .DS_Store -delete
# lab.json "updated": the author date of the latest commit to this lab's own work
# (in this folder). Commits that only publish the lab don't count, so publishing
# an old project doesn't make it look new. Mark those with a subject that starts
# "Labs:" (or "<type>(labs):" in a conventional-commit repository), or with a
# note: git notes --ref=labs add -m labs-publish <commit>
updated=$(cd "$root" && git log -1 --format=%aI --notes=labs -E --invert-grep \
  --grep='^(Labs:|[a-z]+\(labs\)!?:|labs-publish$)' -- . 2>/dev/null || true)
if [[ -z "$updated" ]]; then
  echo "Warning: found no commits for this lab, so lab.json uses the current time." >&2
  updated=$(date -u +%Y-%m-%dT%H:%M:%SZ)
fi
printf '{"updated": "%s"}\n' "$updated" > "$dest/lab.json"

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
