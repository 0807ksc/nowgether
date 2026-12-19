#!/bin/bash
set -euo pipefail
: "${1:?Pass the absolute path to the small ONNX model}"
test -f "$1"
scratch=$(mktemp -d)
mkdir -p "$scratch/render" "$scratch/poc/assets/moments"
cp "$1" "$scratch/render/full.onnx"
cp tools/moments/{surf.cpp,park.cpp,prepare.js,full.py} "$scratch/render/"
cp poc/assets/surf.webp "$scratch/poc/assets/"
cp poc/assets/moments/ballpark.png "$scratch/poc/assets/moments/"
cd "$scratch"
ffmpeg -v error -i poc/assets/surf.webp -pix_fmt rgb24 -f rawvideo -y render/source.raw
ffmpeg -loglevel error -i poc/assets/moments/ballpark.png -vf "crop=1116:1083:23:127,scale=518:518" -pix_fmt rgb24 -f rawvideo - | python3 render/full.py
node render/prepare.js
clang++ -std=c++17 -O3 -ffast-math render/surf.cpp -o render/surf
render/surf <render/source.raw | ffmpeg -v error -f rawvideo -pixel_format rgb24 -video_size 1280x960 -framerate 30 -i - -c:v libx264 -threads 4 -preset veryfast -crf 17 -pix_fmt yuv420p -y render/ocean.mp4
ffmpeg -v error -i render/ocean.mp4 -f f32le -ar 48000 -ac 2 -i render/surf.f32 -c:v copy -c:a aac -b:a 192k -movflags +faststart -y poc/assets/moments/breeze.mp4
clang++ -O3 render/park.cpp -o render/park
ffmpeg -v error -i poc/assets/moments/ballpark.png -vf "crop=1116:1083:23:127" -pix_fmt rgb24 -f rawvideo - | render/park | ffmpeg -loglevel error -f rawvideo -pix_fmt rgb24 -s 960x960 -r 30 -i - -c:v libx264 -preset fast -crf 16 -threads 5 -pix_fmt yuv420p -movflags +faststart -y poc/assets/moments/ballpark.mp4
echo "$scratch/poc/assets/moments"
