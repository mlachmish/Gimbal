#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
id=family.lachmish.gimbal.sdPlugin
mkdir -p "work/plugin/$id/images" outputs
cp StreamDeck/"$id"/* "work/plugin/$id/"
cp work/images/*.png "work/plugin/$id/images/"
(cd work/plugin && COPYFILE_DISABLE=1 zip -q -X -r ../Gimbal.streamDeckPlugin "$id" -x '*.DS_Store')
cp work/Gimbal.streamDeckPlugin outputs/
unzip -tq outputs/Gimbal.streamDeckPlugin
