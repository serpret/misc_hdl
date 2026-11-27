// this is a valid ready handshake buffer (basically a axi stream skid buffer)
//  with room for more than 2 peices of data
// (its effectively a mini-FIFO, but its not optimized to use blockram
//  so I dont recommend using it with much more than 8 or 16 depth)
//
// o_up_rdy1  will fall once this module has 2 or more entries buffered inside it
// o_up_rdy2  will fall once there is no more space available
//
// i_up_push has no effect if o_up_rdy2 is low


module pipe_multibuf2 #(
	parameter WIDTH = 32,
	parameter DEPTH = 8  //actual depth is DEPTH-1

)(
	input i_clk,
	input i_rst,

	input i_up_push,
	output reg o_up_rdy1,
	output reg o_up_rdy2,
	input [WIDTH-1:0] i_up_dat,

	output [ $clog2( DEPTH)-1:0] o_up_num_avail,

	output reg o_dn_val,
	input  i_dn_rdy,
	output reg [WIDTH-1:0] o_dn_dat

);

	localparam WIDTH_IDX = $clog2( DEPTH) ;
	reg [WIDTH_IDX-1:0] widx;
	reg [WIDTH_IDX-1:0] ridx;
	reg [WIDTH_IDX-1:0] ridx_plus1;
	reg [WIDTH_IDX-1:0] num_avail;
	reg [WIDTH-1:0] registers [ DEPTH-1:0];
	wire we = i_up_push & o_up_rdy2;
	wire dn_hs = o_dn_val & i_dn_rdy;
	wire dec_num_avail =  we && !dn_hs;
	wire inc_num_avail = !we &&  dn_hs;


	always @(posedge i_clk) begin
		if(i_rst) begin
			widx <= 0;
			ridx <= 0;
			ridx_plus1 <= 1;
			num_avail <= DEPTH -1;
		end
		else begin
			if(we) begin
				if (widx == (DEPTH-1) )
					widx <= 0;
				else
					widx <= widx + 1;
			end

			if(dn_hs) begin
				if (ridx == (DEPTH-1) )
					ridx <= 0;
				else
					ridx <= ridx + 1;

				if (ridx_plus1 == (DEPTH-1) )
					ridx_plus1 <= 0;
				else
					ridx_plus1 <= ridx_plus1 + 1;
			end

			if (dec_num_avail   )
				num_avail <= num_avail - 1;
			else if ( inc_num_avail )
				num_avail <= num_avail + 1;
		end
	end

	always @(posedge i_clk) begin
		if (we) begin
			registers[widx] <= i_up_dat;
		end
	end

	always @(posedge i_clk) begin

		if(dn_hs) begin
			if (num_avail == (DEPTH-2))
				o_dn_dat <= i_up_dat;	
			else 
				o_dn_dat <= registers[ridx_plus1];
		end
		else begin
			if (num_avail == (DEPTH-1))
				o_dn_dat <= i_up_dat;
			else
				o_dn_dat <= registers[ridx];

		end
		
		//if(we && num_avail == (DEPTH-1)) 
		//	o_dn_dat <= i_up_dat;
		//else if ( dn_hs)
		//	o_dn_dat <= registers[ridx_plus1];
		//else
		//	o_dn_dat <= registers[ridx];

	end

	always @(posedge i_clk) begin
		if (i_rst)
			o_up_rdy2 <= 1'b1;
		else if (num_avail == 1 && dec_num_avail) 
			o_up_rdy2 <= 1'b0;
		else if (inc_num_avail )
			o_up_rdy2 <= 1'b1;
	end

	always @(posedge i_clk) begin
		if (i_rst)
			o_up_rdy1 <= 1'b1;
		else if (num_avail == (DEPTH-2) && dec_num_avail) 
			o_up_rdy1 <= 1'b0;
		else if (num_avail == (DEPTH-3) && inc_num_avail )
			o_up_rdy1 <= 1'b1;
	end

	always @(posedge i_clk) begin
		if(i_rst)
			o_dn_val <= 1'b0;
		else if (dec_num_avail)
			o_dn_val <= 1'b1;
		else if (num_avail == (DEPTH-2) && inc_num_avail)
			o_dn_val <= 1'b0;
	end

	assign o_up_num_avail = num_avail;

endmodule

