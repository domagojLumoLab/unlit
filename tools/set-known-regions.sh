#!/bin/sh
# XcodeGen derives knownRegions only from .lproj folders, not from .xcstrings, so the project would
# list just Base and en. Writes the five supported languages (Base kept) after every generate.
# Anything else, Croatian for example, then falls back to the development region, English.
set -eu
PBX="${1:-QuitCoach.xcodeproj/project.pbxproj}"
perl -0pi -e 's/knownRegions = \(.*?\);/knownRegions = (\n\t\t\t\ten,\n\t\t\t\tBase,\n\t\t\t\tde,\n\t\t\t\tfr,\n\t\t\t\tes,\n\t\t\t\tit,\n\t\t\t);/s' "$PBX"
