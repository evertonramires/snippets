# snippets

## TIFF sequence → MP4 (macOS, hardware encoder, 20 fps, numeric frame order)

Run inside the TIFF folder. Needs `~/ffmpeg`.

```sh
p=$(ls | grep -m1 'tiff$' | sed 's/_[0-9]*\.tiff$//'); ~/ffmpeg -y -framerate 20 -i "${p}_%d.tiff" -c:v h264_videotoolbox -b:v 20M o.mp4
```

Get `~/ffmpeg` (Intel Mac):

```sh
cd ~ && curl -L ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffmpeg.zip -o f.zip && unzip -o f.zip && chmod +x ffmpeg
```
