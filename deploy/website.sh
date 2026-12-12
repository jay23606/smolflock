#!/bin/bash
# Puts the website on the server. First checks that its downloads exist.
set -euo pipefail
cd "$(dirname "$0")/.."
server=${1:-tecsior}

grep -oE 'https://github.com/[^"]+/releases/download/[^"]+' website/index.html | while read -r url; do
  curl -sfIL -o /dev/null "$url" < /dev/null || { echo "Not published yet: $url" >&2; exit 1; }
done
# The rsync of macOS cannot set permissions on the way.
rsync -rlt --delete website/ "$server:/var/www/smolflock/"
ssh "$server" "chmod -R u=rwX,go=rX /var/www/smolflock"
[[ $(curl -sf https://smolflock.zamansheikh.com/) == *'<title>SmolFlock'* ]] && echo 'The website is live.'
