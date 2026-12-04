#!/bin/bash
set -eu
D=$(cd "$(dirname "$0")/.." && pwd); ROOT=$(cd "$D/../../../.." && pwd); A=$ROOT/.lore/work/games/company-of-unlikely-heroes/art/models
role=$1; name=$2; shift 2
case $role in caller) master=$A/captain/captain-candidate.blend;;north) master=$A/grunt/grunt-candidate.blend;;south) master=$A/valley-raider/valley-raider-animation.blend;;esac
case $name in outline|finish) output="$D/$role.blend"; test "$name" = finish || output="$D/evidence/$role-outline.blend"; cmd=(/usr/bin/blender -b "$master" -t 3 --python-exit-code 1 -P "$D/tools/build.py" -- "$role" "$name" "$output");;*) source=$D/$role.blend; test "$name" != outlineview || source="$D/evidence/$role-outline.blend";cmd=(/usr/bin/blender -b "$source" -t 3 --python-exit-code 1 -P "$D/tools/review.py" -- "$role" "$name" "$D");;esac
log=$D/evidence/$role-$name.log; printf '%q ' timeout 240 "${cmd[@]}" > "$log"; echo >> "$log"; set +e; timeout 240 "${cmd[@]}" >> "$log" 2>&1; code=$?;echo EXIT=$code >> "$log"; exit $code
