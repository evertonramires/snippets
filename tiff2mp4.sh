ls | grep 'tiff$' | awk -F_ '{print $NF+0, $0}' | sort -n | sed "s/^[0-9]* /file '/;s/$/'/" > l.txt && ~/ffmpeg -y -r 20 -f concat -i l.txt -c:v h264_videotoolbox -b:v 20M o.mp4
