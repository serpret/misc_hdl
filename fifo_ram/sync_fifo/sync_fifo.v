
// Copyright 2026 sergy pretetsky
// 
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of this software and associated documentation files 
// (the “Software”), to deal in the Software without restriction, 
// including without limitation the rights to use, copy, modify, merge, 
// publish, distribute, sublicense, and/or sell copies of the Software, 
// and to permit persons to whom the Software is furnished to do so.
// 
// THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, 
// EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE 
// WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR 
// PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE 
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, 
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, 
// TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE 
// SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

//--------------- sync_fifo -------------
// Synchronous Fifo with valid/ready handshake on upstream and downstream.
// Optimized for high clock frequency.
// All outputs are clock buffered
// 
// i_rdy_prog_cnt 
// 	set to the number free available spaces
// 	in the fifo. 
// 	Greater than this and o_up_rdy_prog=1, 
// 	less than this and o_up_rdy_prog=0.
// 	Set this at least 1 clock cycle before
// 	the valid ready upstream handshake
// --------------------------------------

module sync_fifo #(
	parameter WIDTH = 32,
	parameter DEPTH =  4  //must be > 3 
)(
	input  i_clk,
	input  i_rst,
	input  [ $clog2( DEPTH)-1:0] i_rdy_prog_count, //must be < (DEPTH), must be > 0 
	
	input              i_up_val,
	output             o_up_rdy,
	input  [WIDTH-1:0] i_up_dat,
	input              o_up_rdy_prog,	

	output             o_dn_val,
	input              i_dn_rdy,
	output [WIDTH-1:0] o_dn_dat

);

	localparam WIDTH_IDX = $clog2( DEPTH);
	localparam IDX_MAX =  DEPTH-1;  
	reg  [ WIDTH_IDX-1:0] widx;
	reg  [ WIDTH_IDX-1:0] widx_plus1;
	reg  [ WIDTH_IDX-1:0] widx_plus2;
	reg  [ WIDTH_IDX-1:0] ridx;
	reg  [ WIDTH_IDX-1:0] ridx_plus1;
	reg  [ WIDTH_IDX-1:0] num_avail;
	reg up_rdy;
	reg empty;
	reg prog_rdy;
	wire stgB_rdy;

	wire inc_widx = i_up_val && up_rdy;
	wire inc_ridx = stgB_rdy &  !empty;
	reg [WIDTH_IDX-1:0] buf_rdy_prog_count;

	always @(posedge i_clk) begin
		buf_rdy_prog_count <= i_rdy_prog_count;
	end

	assign o_up_rdy = up_rdy;
	assign o_up_rdy_prog = prog_rdy; 

	always @(posedge i_clk) begin
		if( i_rst) begin
			widx <= 0;
			widx_plus1 <= 1;
			widx_plus2 <= 2;
			ridx <= 0;
			ridx_plus1 <= 1;
			up_rdy <= 1'b1;
			empty <= 1'b1;
			prog_rdy <= 1'b1;
			num_avail <= DEPTH-1;
			num_avail_minus1 <= DEPTH-2;
		end
		else begin
			if( inc_widx) begin
				if (widx /= IDX_MAX)
					widx <= widx + 1'b1;
				else    
					widx <= 0;

				if (widx_plus1 /= IDX_MAX)
					widx_plus1 <= widx_plus1 + 1'b1;
				else    
					widx_plus1 <= 0;

				if (widx_plus2 /= IDX_MAX)
					widx_plus2 <= widx_plus2 + 1'b1;
				else    
					widx_plus2 <= 0;
			end

			if( inc_ridx) begin
				if( ridx /= IDX_MAX)
					ridx <= ridx + 1'b1;
				else
					ridx <= 0;

				if( ridx_plus1 /= IDX_MAX)
					ridx_plus1 <= ridx_plus1 + 1'b1;
				else
					ridx_plus1 <= 0;
			end

			case( {inc_widx, inc_ridx} ) 
				2'b00: num_avail <= num_avail; 
				2'b01: num_avail <= num_avail - 1;
				2'b10: num_avail <= num_avail + 1;
				2'b11: num_avail <= num_avail;
				default: num_avail <= num_avail;
			endcase

			case( {inc_widx, inc_ridx} ) 
				2'b00: num_avail_minus1 <= num_avail_minus1; 
				2'b01: num_avail_minus1 <= num_avail_minus1 - 1;
				2'b10: num_avail_minus1 <= num_avail_minus1 + 1;
				2'b11: num_avail_minus1 <= num_avail_minus1;
				default: num_avail_minus1 <= num_avail_minus1;
			endcase

			if( num_avail == buf_rdy_prog_count && inc_widx && !inc_ridx) 
				prog_rdy <= 1'b1;
			else if ( num_avail_minus1 == buf_rdy_prog_count && !inc_widx && inc_ridx)
				prog_rdy <= 1'b0;

			if ( widx == ridx )
				empty <= 1'b1;
			else if ( widx == ridx_plus1 && stgB_rdy)
				empty <= 1'b1;
			else
				empty <= 1'b0;
			
			if( widx_plus1 == ridx) 
				up_rdy <= 1'b0;
			else if ((widx_plus2 == ridx)  && i_up_val) 
				up_rdy <= 1'b0;
			else
				up_rdy <= 1'b1;
		end
	end


	dpram2 #(
		.WIDTH_DATA(WIDTH) ,
		.WIDTH_ADDR(WIDTH_IDX) ,
		.DEPTH(DEPTH)
	) u_ram (
		.i_clk(i_clk),
		.i_we(inc_widx),
		.i_wr_addr(widx), //[WIDTH_ADDR-1:0] 
		.i_rd_addr(ridx), //[WIDTH_ADDR-1:0] 
		.i_wr_data(i_up_dat), //[WIDTH_DATA-1:0] 
		.o_rd_data(stgB_dat)  //[WIDTH_DATA-1:0] 
	);

	// synchronize push pipe with ram latency
	//reg [1:0] pipe_push;
	//wire push = stgB_rdy & ~empty;
	always @(posedge i_clk) begin
		pipe_push <= { pipe_push[0], inc_ridx);
	end
		
	// num_avail not need for synthesis, just test point during sim
	wire [2:0]  sim_only_num_avail;

	// data pipe buffer to help receive data from a ram with multiclock
	// delay
	pipe_multibuf2 #(
		.WIDTH( WIDTH),
		.DEPTH( 6)  //actual depth is DEPTH-1
	
	)(
		.i_clk         (i_clk),
		.i_rst         (i_rst),
		.i_up_push     (pipe_push([1]),
		.o_up_rdy1     (stgB_rdy),
		.o_up_rdy2     (/*open*/),
		.i_up_dat      (stgB_dat),
		.o_up_num_avail(sim_only_num_avail),
		.o_dn_val      (o_dn_val),
		.i_dn_rdy      (i_dn_rdy),
		.o_dn_dat      (o_dn_dat)
	
	);

endmodule

