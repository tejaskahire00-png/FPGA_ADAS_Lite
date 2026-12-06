#!/bin/sh
set -eu
cd "$(dirname "$0")/ffpga"
mkdir -p build/simulation
iverilog -g2012 -s adas_top_tb -o build/simulation/adas_top_tb.out -f adas_top_sources.f
vvp build/simulation/adas_top_tb.out "$@"
