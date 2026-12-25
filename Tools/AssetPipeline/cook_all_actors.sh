#!/bin/sh
# Cook the whole company: cook_all_actors.sh CACHE_DIR CONTENT_DIR
set -e
here=$(cd "$(dirname "$0")" && pwd)
blender=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
printf '%s\n' "Male_Adult_07 theo" "Female_Adult_11 mara" "Business_Female_01 ines" "Female_Adult_15 ruth" \
    "Male_Adult_03 walter" "Business_Male_05 julian" "Business_Male_04 otis" "Male_Adult_02 sam" |
    xargs -P 2 -L 1 sh -c '"$0" --background --factory-startup --disable-autoexec --python "$1/cook_actor.py" -- "$2/actors/$4" "$4" "$5" "$3" 2>&1 | grep -E "COOKED|Error|error:|Traceback" ' \
    "$blender" "$here" "$1" "$2"
python3 "$here/cook_hair.py" "$1" "$2"
