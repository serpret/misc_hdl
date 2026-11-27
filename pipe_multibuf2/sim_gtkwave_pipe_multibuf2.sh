#!/bin/bash
iverilog -o sim_pipe_multibuf2.vvp tb_pipe_multibuf2.v pipe_multibuf2.v
vvp sim_pipe_multibuf2.vvp
gtkwave sim_pipe_multibuf2.vcd
