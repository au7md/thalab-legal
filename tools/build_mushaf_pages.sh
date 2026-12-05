#!/usr/bin/env sh
# Builds the bundled mushaf page images.
#
# Source: quranpedia / quran.ws SVG renderings of the King Fahd Complex Hafs
# mushaf (see NOTICE.md in quranpedia/quran-svg: the KFQC artwork may be used
# free in websites and software; the quran.ws contribution is CC BY 4.0 with
# attribution waived inside a product).
#
# Downloads the 604 page SVGs, rasterises each to WebP, and leaves the result in
# assets/mushaf so `flutter build` can bundle it. Nothing here is committed to
# git; the build regenerates it. SVGs are cached in work/svg between runs and
# their SHA-256 digests are written to work/svg/SHA256SUMS.
set -eu

VERSION="${MUSHAF_VERSION:-v1.1.1}"
EDITION="${MUSHAF_EDITION:-hafs-kfqc}"
WIDTH="${MUSHAF_WIDTH:-1440}"
QUALITY="${MUSHAF_QUALITY:-82}"
OUT="${1:-assets/mushaf}"
BASE="https://cdn.quran.ws/svg/pages/${VERSION}/${EDITION}"
SVG_DIR="work/svg"
PAGES="${MUSHAF_PAGES:-1-604}"

# Rasteriser: rsvg-convert + cwebp when present (GitHub runners), else ImageMagick.
RSVG=""
if command -v rsvg-convert >/dev/null 2>&1 && command -v cwebp >/dev/null 2>&1; then
  RSVG="yes"
fi
MAGICK=""
if [ -z "$RSVG" ]; then
  MAGICK="magick"
  command -v magick >/dev/null 2>&1 || MAGICK="convert"
fi

mkdir -p "$OUT" "$SVG_DIR"

first=${PAGES%-*}
last=${PAGES#*-}

failed=0
p=$first
while [ "$p" -le "$last" ]; do
  n=$(printf '%03d' "$p")
  svg="$SVG_DIR/$n.svg"
  if [ ! -s "$svg" ]; then
    if ! curl -fsS --retry 3 --retry-delay 2 --max-time 60 -o "$svg.part" "$BASE/$n.svg"; then
      echo "download failed: page $n"
      rm -f "$svg.part"
      failed=1
      p=$((p + 1))
      continue
    fi
    mv "$svg.part" "$svg"
  fi
  if [ -n "$RSVG" ]; then
    if ! rsvg-convert -w "$WIDTH" -b white -o "$OUT/page_$n.png" "$svg" \
      || ! cwebp -quiet -q "$QUALITY" -m 4 "$OUT/page_$n.png" -o "$OUT/page_$n.webp"; then
      echo "rasterise failed: page $n"
      failed=1
    fi
    rm -f "$OUT/page_$n.png"
  elif ! "$MAGICK" -background white -density 300 "$svg" -resize "${WIDTH}x" -quality "$QUALITY" "$OUT/page_$n.webp"; then
    echo "rasterise failed: page $n"
    failed=1
  fi
  p=$((p + 1))
done

[ "$failed" -eq 0 ] || { echo "one or more pages failed"; exit 1; }

if [ "$first" -eq 1 ] && [ "$last" -eq 604 ]; then
  count=$(ls "$OUT" | grep -c '^page_.*\.webp$' || true)
  if [ "$count" -ne 604 ]; then
    echo "expected 604 pages in $OUT, found $count"
    exit 1
  fi
  small=$(find "$OUT" -name 'page_*.webp' -size -5k | wc -l)
  if [ "$small" -ne 0 ]; then
    echo "$small page(s) came out under 5 KB, which means a bad render"
    exit 1
  fi
fi

if command -v sha256sum >/dev/null 2>&1; then
  ( cd "$SVG_DIR" && sha256sum ./*.svg > SHA256SUMS )
fi

echo "mushaf pages: $(du -sh "$OUT" | cut -f1) in $OUT"
