p=$(ls | grep -m1 'tiff$' | sed 's/_[0-9]*\.tiff$//'); ~/ffmpeg -y -framerate 20 -i "${p}_%d.tiff" -c:v h264_videotoolbox -b:v 20M o.mp4
