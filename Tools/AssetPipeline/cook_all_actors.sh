#!/bin/sh
# Cook the whole company: cook_all_actors.sh CACHE_DIR CONTENT_DIR
set -e
here=$(cd "$(dirname "$0")" && pwd)
blender=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
printf '%s\n' "Male_Adult_07 theo" "Female_Adult_11 mara" "Business_Female_01 ines" "Female_Adult_15 ruth" \
    "Male_Adult_03 walter" "Business_Male_05 julian" "Business_Male_04 otis" "Male_Adult_02 sam" |
    xargs -P 2 -L 1 sh -c '"$0" --background --factory-startup --disable-autoexec --python "$1/cook_actor.py" -- "$2/actors/$4" "$4" "$5" "$3" 2>&1 | grep -E "COOKED|Error|error:|Traceback" ' \
    "$blender" "$here" "$1" "$2"
# The crew, with textures half the size.
printf '%s\n' "Male_Adult_05 frank" "Female_Adult_04 nora" "Delivery_Male_01 viktor" "Male_Adult_04 leo" \
    "Female_Adult_09 anna" "Female_Adult_13 helen" "Male_Adult_11 bruno" "Female_Adult_12 mina" |
    xargs -P 2 -L 1 sh -c '"$0" --background --factory-startup --disable-autoexec --python "$1/cook_actor.py" -- "$2/actors/$4" "$4" "$5" "$3" 1024 2>&1 | grep -E "COOKED|Error|error:|Traceback" ' \
    "$blender" "$here" "$1" "$2"
# Whoever plays in the old films, in the clothes of that time: see costumes.py. Four of them are the same man: under a hat, in a skull, under a mask, and without it.
printf '%s\n' "Business_Male_06 kian" "Business_Male_02 navid" "Male_Adult_15 yusef" "Business_Female_03 laleh" "Male_Adult_15 erik 1024" "Male_Adult_15 anton" "Male_Adult_15 bare" "Business_Male_03 magnus" "Business_Male_01 felix" "Medical_Male_01 conrad" "Male_Adult_08 adam" "Female_Adult_07 iris" "Male_Adult_20 hugo" "Male_Adult_14 edgar 1024" "Business_Female_02 hattie 1024" |
    xargs -P 2 -L 1 sh -c '"$0" --background --factory-startup --disable-autoexec --python "$1/cook_actor.py" -- "$2/actors/$4" "$4" "$5" "$3" $6 2>&1 | grep -E "COOKED|Error|error:|Traceback" ' \
    "$blender" "$here" "$1" "$2"
python3 "$here/cook_hair.py" "$1" "$2"
"$blender" --background --factory-startup --disable-autoexec --python "$here/cook_mouths.py" -- "$2"
