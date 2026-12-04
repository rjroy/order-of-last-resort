#!/usr/bin/env bash
set -euo pipefail
proof=$1
dest=$2
test ! -e "$dest"
font=$(fc-match -f '%{file}' sans-serif)
args=(magick)
for row in 'ready move emergence' 'strike defeat rear'; do
  args+=('(')
  read -ra poses <<< "$row"
  for pose in "${poses[@]}"; do
    args+=('(' '(' "$proof/$pose.png" -resize 435x ')'
      '(' -size 435x37 'xc:#332d28' -font "$font" -pointsize 18
      -fill '#f0e3ce' -gravity center -annotate +0+0 "$pose" ')' -append ')')
  done
  args+=(+append ')')
done
"${args[@]}" -append -depth 8 -strip -define png:exclude-chunks=date,time "$dest"
