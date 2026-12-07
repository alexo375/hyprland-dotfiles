#!/usr/bin/env bash

echo "return 0" > ~/.config/colors/rounding.lua
ln -sf ~/.config/RofiScripts/Rounding/RoundingThemes/0px/rofiradius.rasi ~/.config/colors/rofiradius.rasi
ln -sf ~/.config/RofiScripts/Rounding/RoundingThemes/0px/waybarradius.css ~/.config/colors/waybarradius.css
hyprctl reload >/dev/null 2>&1
pkill -SIGUSR2 waybar >/dev/null 2>&1 || true