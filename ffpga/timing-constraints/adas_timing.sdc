
# ADAS Lite system clock
# PLL frequency: 12.5 MHz
# Clock period: 80 ns

create_clock -name sys_clk -period 80.0 -waveform {0.0 40.0} {clk}
