#!/bin/bash
# tiff2video.sh - turn folders of TIFF frames into MP4 videos (macOS, hardware encoder)
#
# Point it at one folder. Every folder inside it (at any depth) that has
# .tif/.tiff files gets its own video. Frames are ordered by the last number in
# the file name (…_7.tiff before …_10.tiff). Same settings for all folders.
# Videos go to <folder>/videos/, previews to <folder>/videos/previews/. Existing videos with the same settings are
# skipped, so you can stop with Ctrl+C and re-run to continue.
#
# Run:  bash <(curl -sL raw.githubusercontent.com/evertonramires/snippets/main/tiff2video.sh)
# or:   bash tiff2video.sh /path/to/folder

set -u
set -o pipefail

exec 3<"${T2V_INPUT:-/dev/tty}" || { echo "ERROR: needs an interactive terminal" >&2; exit 1; }
BITRATE=20M

IS_MAC=0; [ "$(uname -s)" = Darwin ] && IS_MAC=1
mac_open() { [ "$IS_MAC" = 1 ] && open "$1"; return 0; }
say()  { printf '%s\n' "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
ask()  { # ask "question" default -> REPLY
  printf '%s [%s]: ' "$1" "$2"
  IFS= read -r REPLY <&3 || { printf '\n'; die "no more input"; }
  [ -z "$REPLY" ] && REPLY=$2
  return 0
}
is_num() { printf '%s' "$1" | grep -Eq '^[0-9]*\.?[0-9]+$'; }
ask_num() { # ask_num "question" default -> NUM
  while :; do
    ask "$1" "$2"
    if is_num "$REPLY" && [ "$(awk "BEGIN{print ($REPLY>0)}")" = 1 ]; then NUM=$REPLY; return 0; fi
    say "  Please type a number greater than 0, like $2"
  done
}
hms() { local s=$1; printf '%02d:%02d:%02d' $((s/3600)) $((s%3600/60)) $((s%60)); }
clean_path() { # handles drag-and-drop paths: trailing space, quotes, "\ " escapes
  printf '%s' "$1" | sed -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' \
    -e "s/^'\(.*\)'\$/\1/" -e 's/^"\(.*\)"$/\1/' -e 's/\\\(.\)/\1/g'
}

# ---------- ffmpeg ----------
FF=""
if [ -x "$HOME/ffmpeg" ]; then FF="$HOME/ffmpeg"
elif command -v ffmpeg >/dev/null 2>&1; then FF=$(command -v ffmpeg)
else
  case $(uname -m) in arm64) A=arm64 ;; *) A=amd64 ;; esac
  say "ffmpeg not found. Downloading it to ~/ffmpeg ..."
  ( cd "$HOME" && curl -fL "https://ffmpeg.martin-riedl.de/redirect/latest/macos/$A/release/ffmpeg.zip" -o ffmpeg.zip \
    && unzip -o -q ffmpeg.zip && rm -f ffmpeg.zip && chmod +x ffmpeg ) || die "ffmpeg download failed"
  FF="$HOME/ffmpeg"
fi

ENC="h264_videotoolbox"
if ! "$FF" -hide_banner -loglevel error -f lavfi -i color=s=256x256 -frames:v 1 -c:v h264_videotoolbox -f null - </dev/null 2>/dev/null; then
  ENC="libx264"
  say "Note: hardware encoder not available here, using CPU encoder (slower)."
fi
if [ "$ENC" = h264_videotoolbox ]; then ENC_OPTS="-c:v h264_videotoolbox -b:v $BITRATE"
else ENC_OPTS="-c:v libx264 -preset veryfast -b:v $BITRATE"; fi

# ---------- temp dir + Ctrl+C ----------
TMP=$(mktemp -d "${TMPDIR:-/tmp}/tiff2video.XXXXXX") || die "cannot create temp folder"
PART=""
cleanup() { [ -n "$PART" ] && rm -f "$PART"; rm -rf "$TMP"; }
trap cleanup EXIT
trap 'printf "\n\nStopped. Finished videos are kept; run again to continue.\n"; exit 130' INT TERM

# ---------- folder ----------
ROOT=${1:-}
if [ -z "$ROOT" ]; then
  say "Drag the main folder into this window (or type its path), then press Enter:"
  IFS= read -r ROOT <&3 || ROOT=""
fi
ROOT=$(clean_path "$ROOT")
[ "$ROOT" != "/" ] && ROOT=${ROOT%/}
[ -d "$ROOT" ] || die "folder not found: $ROOT"
ROOT=$(cd "$ROOT" && pwd -P)
OUT="$ROOT/videos"

say "Scanning $ROOT ..."
DIRS=(); COUNTS=(); TOTAL=0
while IFS= read -r d; do
  n=$(find "$d" -maxdepth 1 -type f \( -iname '*.tif' -o -iname '*.tiff' \) ! -name '.*' | wc -l | tr -d ' ')
  if [ "$n" -gt 0 ]; then DIRS[${#DIRS[@]}]=$d; COUNTS[${#COUNTS[@]}]=$n; TOTAL=$((TOTAL+n)); fi
done < <( { echo "$ROOT"; find "$ROOT" -mindepth 1 \( -name '.*' -o -path "$OUT" \) -prune -o -type d -print; } | sort )
NDIRS=${#DIRS[@]}
[ "$NDIRS" -gt 0 ] || die "no .tif/.tiff files found in $ROOT or its subfolders"

say ""
say "Found $NDIRS folder(s), $TOTAL frames total:"
i=0; while [ $i -lt "$NDIRS" ]; do
  rel=${DIRS[$i]#$ROOT}; rel=${rel#/}; [ -z "$rel" ] && rel="(main folder)"
  printf '  %3d. %s  (%s frames)\n' $((i+1)) "$rel" "${COUNTS[$i]}"; i=$((i+1))
done
say ""

# ---------- helpers ----------
link_frames() { # link_frames srcdir dstdir -> prints frame count; numbered 0000000.tif ...
  perl -e '
    my ($src,$dst)=@ARGV; opendir(my $dh,$src) or die "cannot read $src\n";
    my @f = grep { /\.tiff?$/i && !/^\./ && -f "$src/$_" } readdir $dh;
    sub k { my ($n) = $_[0] =~ /(\d+)\D*$/; defined $n ? $n : -1 }
    @f = sort { k($a) <=> k($b) or $a cmp $b } @f;
    my $i=0; for (@f) { symlink("$src/$_", sprintf("%s/%07d.tif",$dst,$i++)) or die "symlink failed: $!\n" }
    print scalar(@f), "\n";' "$1" "$2"
}
build_filter() { # uses C B -> FILTER
  FILTER="scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p"
  [ "$(awk "BEGIN{print ($C!=1)}")" = 1 ] && FILTER="$FILTER,eq=contrast=$C"
  [ "$(awk "BEGIN{print ($B!=1)}")" = 1 ] && FILTER="$FILTER,lutyuv=y='clip(val*$B,minval,maxval)'"
  return 0
}
out_name() { # out_name index -> OUTFILE
  local rel=${DIRS[$1]#$ROOT}; rel=${rel#/}
  [ -z "$rel" ] && rel=$(basename "$ROOT")
  rel=$(printf '%s' "$rel" | tr '/' '_')
  OUTFILE="$OUT/${rel}_c${C}_b${B}_${FPS}fps.mp4"
}

# ---------- settings + preview ----------
C=1.5; B=1; FPS=20; PSEC=5
while :; do
  say "Settings (press Enter to keep the value in brackets):"
  ask_num "  Contrast   (1 = unchanged, 1.5 = 50% more)" "$C";   C=$NUM
  ask_num "  Brightness (1 = unchanged, 1.2 = 20% brighter, 0.8 = darker)" "$B"; B=$NUM
  ask_num "  Frames per second" "$FPS"; FPS=$NUM
  build_filter

  while :; do
    say ""
    ask "Make a preview first? y = yes, n = skip to full run, c = change settings, q = quit" "y"
    case $REPLY in
      y|Y)
        ask_num "  Preview length in seconds" "$PSEC"; PSEC=$NUM
        ask "  Preview which folder? (number from the list above)" "1"
        p=$REPLY
        if ! printf '%s' "$p" | grep -Eq '^[0-9]+$' || [ "$p" -lt 1 ] || [ "$p" -gt "$NDIRS" ]; then say "  Not in the list, using 1."; p=1; fi
        p=$((p-1))
        rm -rf "$TMP/prev"; mkdir "$TMP/prev"
        link_frames "${DIRS[$p]}" "$TMP/prev" >/dev/null || { say "  Could not read frames."; continue; }
        PF=$(awk "BEGIN{n=int($PSEC*$FPS+0.5); print (n<1?1:n)}")
        mkdir -p "$OUT/previews" || die "cannot create $OUT/previews"
        PREV="$OUT/previews/preview_c${C}_b${B}_${FPS}fps.mp4"
        say "  Making a ${PSEC}s preview: LEFT = original, RIGHT = new settings ..."
        if "$FF" -hide_banner -loglevel error -y -framerate "$FPS" -i "$TMP/prev/%07d.tif" -frames:v "$PF" \
             -filter_complex "[0:v]scale=trunc(iw/4)*2:trunc(ih/4)*2,split[a][b];[b]$FILTER[n];[a]format=yuv420p[o];[o][n]hstack" \
             $ENC_OPTS "$PREV" </dev/null; then
          say "  Preview ready: $PREV"
          mac_open "$PREV"
        else
          say "  Preview failed (see error above)."
        fi
        ;;
      n|N) break 2 ;;
      c|C) say ""; continue 2 ;;
      q|Q) say "Bye."; exit 0 ;;
      *) say "  Type y, n, c or q." ;;
    esac
  done
done

# ---------- full run ----------
mkdir -p "$OUT" || die "cannot create $OUT"
say ""
say "Starting: contrast $C, brightness $B, $FPS fps, encoder $ENC"
say "Videos go to: $OUT"
say "Press Ctrl+C to stop. Finished videos are kept; run again to continue."
say ""

DONE=0; OK=0; SKIP=0; FAILED=""; START=$SECONDS
i=0
while [ $i -lt "$NDIRS" ]; do
  n=${COUNTS[$i]}
  name=$(basename "${DIRS[$i]}"); [ ${#name} -gt 28 ] && name="…${name: -27}"
  out_name $i
  if [ -s "$OUTFILE" ]; then
    say "[$((i+1))/$NDIRS] $name: already done, skipping ($(basename "$OUTFILE"))"
    SKIP=$((SKIP+1)); DONE=$((DONE+n)); i=$((i+1)); continue
  fi
  rm -rf "$TMP/run"; mkdir "$TMP/run"
  ln_n=$(link_frames "${DIRS[$i]}" "$TMP/run") || { say "[$((i+1))/$NDIRS] $name: could not read frames, skipping"; FAILED="$FAILED\n  ${DIRS[$i]}"; DONE=$((DONE+n)); i=$((i+1)); continue; }
  PART="$OUTFILE.part"
  LOG="$TMP/ffmpeg.log"
  "$FF" -hide_banner -loglevel error -nostats -progress pipe:1 -y -framerate "$FPS" -i "$TMP/run/%07d.tif" \
        -vf "$FILTER" $ENC_OPTS -f mp4 "$PART" </dev/null 2>"$LOG" |
  while IFS='=' read -r k v; do
    case $k in
      fps) cur_fps=${v%%.*} ;;
      frame)
        f=$v; [ "$f" -gt "$ln_n" ] && f=$ln_n
        pf=$(( ln_n>0 ? f*100/ln_n : 100 ))
        g=$((DONE+f)); pg=$(( TOTAL>0 ? g*100/TOTAL : 100 ))
        el=$((SECONDS-START)); eta="--:--:--"
        [ "$g" -gt 0 ] && [ "$el" -gt 0 ] && eta=$(hms $(( (TOTAL-g)*el/g )))
        printf '\r\033[K[%d/%d] %s | frame %d/%d (%d%%) | total %d%% | %s fps | ETA %s' \
          $((i+1)) "$NDIRS" "$name" "$f" "$ln_n" "$pf" "$pg" "${cur_fps:-0}" "$eta"
        ;;
    esac
  done
  rc=$?
  if [ $rc -eq 0 ] && [ -s "$PART" ]; then
    mv -f "$PART" "$OUTFILE"; PART=""
    printf '\r\033[K[%d/%d] %s: done -> %s\n' $((i+1)) "$NDIRS" "$name" "$(basename "$OUTFILE")"
    OK=$((OK+1))
  else
    rm -f "$PART"; PART=""
    printf '\r\033[K[%d/%d] %s: FAILED\n' $((i+1)) "$NDIRS" "$name"
    tail -n 5 "$LOG" | sed 's/^/    /'
    FAILED="$FAILED\n  ${DIRS[$i]}"
  fi
  DONE=$((DONE+n)); i=$((i+1))
done

say ""
say "Finished in $(hms $((SECONDS-START))): $OK made, $SKIP skipped (already existed), $(printf "$FAILED" | grep -c .) failed."
[ -n "$FAILED" ] && printf "Failed folders:$FAILED\n"
say "Videos are in: $OUT"
mac_open "$OUT"
exit 0
