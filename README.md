# snippets

## TIFF sequence → MP4 (macOS, hardware encoder, 20 fps, numeric frame order)

Run inside the TIFF folder. Needs `~/ffmpeg`. Sorts frames by the number after the last `_`, makes renumbered symlinks in `s/` (no copies), skips gaps.

Or: `curl -sL raw.githubusercontent.com/evertonramires/snippets/main/tiff2mp4.sh | sh`

```sh
rm -rf s; mkdir s && ls | grep 'tiff$' | awk -F_ '{print $NF+0, $0}' | sort -n | awk '{printf "ln -s ../%s s/%06d.tiff\n", $2, NR-1}' | sh && ~/ffmpeg -y -framerate 20 -i s/%06d.tiff -c:v h264_videotoolbox -b:v 20M o.mp4
```

Get `~/ffmpeg` (Intel Mac):

```sh
cd ~ && curl -L ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffmpeg.zip -o f.zip && unzip -o f.zip && chmod +x ffmpeg
```
