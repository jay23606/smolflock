#!/bin/bash
# Puts the website on the server. First checks that its downloads exist.
set -euo pipefail
cd "$(dirname "$0")/.."
server=${1:-tecsior}

grep -oE 'https://github.com/[^"]+/releases/download/[^"]+' website/index.html | while read -r url; do
  curl -sfIL -o /dev/null "$url" || { echo "Not published yet: $url" >&2; exit 1; }
done
rsync -rlt --delete --chmod=D755,F644 website/ "$server:/var/www/smolflock/"
curl -sf https://smolflock.zamansheikh.com/ | grep -q '<title>SmolFlock' && echo 'The website is live.'
