#!/bin/bash
while true; do
  v=$(i2cget -y 1 0x58 7 2>/dev/null)
  if [ -n "$v" ] && [ "$v" != "0xc0" ]; then
    i2cset -y 1 0x58 7 0xC0
    i2cset -y 1 0x58 5 0x1E
    i2cset -y 1 0x58 6 0x79
  fi
  sleep 0.5
done
