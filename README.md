# snippets

## TIFF sequence → MP4 (macOS, hardware encoder, 20 fps, numeric frame order)

Run inside the TIFF folder. Needs `~/ffmpeg`. Sorts frames by the number after the last `_`, skips gaps.

Or: `curl -sL raw.githubusercontent.com/evertonramires/snippets/main/tiff2mp4.sh | sh`

```sh
ls | grep 'tiff$' | awk -F_ '{print $NF+0, $0}' | sort -n | sed "s/^[0-9]* /file '/;s/$/'/" > l.txt && ~/ffmpeg -y -r 20 -f concat -i l.txt -c:v h264_videotoolbox -b:v 20M o.mp4
```

Get `~/ffmpeg` (Intel Mac):

```sh
cd ~ && curl -L ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffmpeg.zip -o f.zip && unzip -o f.zip && chmod +x ffmpeg
```
