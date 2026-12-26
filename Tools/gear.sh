#!/bin/bash
# Photographs every piece of equipment for the shelves of the rental house (Content/gear). Run it after changing a model.
set -e
cd "$(dirname "$0")/../Packages/CinemaKit"
swift build -c release --product stageshot
.build/release/stageshot catalogue ../../Content/gear
du -sh ../../Content/gear
