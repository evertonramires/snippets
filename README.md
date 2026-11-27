# snippets

## tiff2video.sh: TIFF folders → MP4 videos (interactive, recommended)

Asks for the folder, contrast (default 1.5), brightness (default 1) and fps (default 20). Makes a short side-by-side preview (original vs new settings) before the full run. Every subfolder with TIFFs gets its own video in `<folder>/videos/`. Shows folder x/y, frame x/y, % per folder, % total and ETA. Stop with Ctrl+C and run again to continue: finished videos are skipped. Downloads ffmpeg to `~/ffmpeg` if missing.

```sh
bash <(curl -sL raw.githubusercontent.com/evertonramires/snippets/main/tiff2video.sh)
```

Or keep a copy in your home folder (works offline after this) and run it from there:

```sh
curl -sL raw.githubusercontent.com/evertonramires/snippets/main/tiff2video.sh -o ~/tiff2video.sh && bash ~/tiff2video.sh
```

## TIFF sequence → MP4 (macOS, hardware encoder, 20 fps, numeric frame order)

Run inside the TIFF folder. Needs `~/ffmpeg`. Sorts frames by the number after the last `_`, makes renumbered symlinks in `s/` (no copies), skips gaps.

Or: `curl -sL raw.githubusercontent.com/evertonramires/snippets/main/tiff2mp4.sh | sh`

```sh
rm -rf s; mkdir s && ls | grep 'tiff$' | awk -F_ '{print $NF+0, $0}' | sort -n | perl -ane 'symlink("../$F[1]", sprintf("s/%06d.tiff",$.-1))' && ~/ffmpeg -y -framerate 20 -i s/%06d.tiff -c:v h264_videotoolbox -b:v 20M o.mp4
```

Get `~/ffmpeg` (Intel Mac):

```sh
cd ~ && curl -L ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffmpeg.zip -o f.zip && unzip -o f.zip && chmod +x ffmpeg
```

## Slow encode? Check for leftover ffmpeg runs and CPU throttling (macOS)

Run while it's encoding. More than one ffmpeg line means old runs are still going and sharing the CPU and disk. A `CPU_Speed_Limit` below 100 means the Mac is throttling because it's too hot.

```sh
ps -Ao pid,pcpu,etime,command | grep '[f]fmpeg'; pmset -g therm
```

## Same, with more contrast

`contrast=1.5` = 50% more contrast (1 = unchanged, 2 = double). Add `:brightness=0.05` for brighter (range -1 to 1).

```sh
rm -rf s; mkdir s && ls | grep 'tiff$' | awk -F_ '{print $NF+0, $0}' | sort -n | perl -ane 'symlink("../$F[1]", sprintf("s/%06d.tiff",$.-1))' && ~/ffmpeg -y -framerate 20 -i s/%06d.tiff -vf eq=contrast=1.5 -c:v h264_videotoolbox -b:v 20M o.mp4
```
