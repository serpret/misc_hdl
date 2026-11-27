`timescale 1ns/100ps

module tb;

	localparam WIDTH = 8;
	localparam DEPTH_UUT1 = 4;
	localparam DEPTH_UUT2 = 6;
	localparam WIDTH_NUM1 = $clog2( DEPTH_UUT1);
	localparam WIDTH_NUM2 = $clog2( DEPTH_UUT2);

	reg                     clk = 1'b0;   
	reg                     rst = 1'b1;
	reg                     A_push     ;
	wire                    A_rdy1     ;
	wire                    A_rdy2     ;
	reg    [WIDTH-1:0]      A_dat      ;
	wire   [WIDTH_NUM1-1:0] A_num_avail;
	wire                    B_val      ;
	wire                    B_rdy1     ;
	wire                    B_rdy2     ;
	wire   [WIDTH-1:0]      B_dat      ;
	wire                    B_push     ;
	wire   [WIDTH_NUM2-1:0] B_num_avail;
	wire                    C_val      ;
	wire                    C_rdy      ;
	wire   [WIDTH-1:0]      C_dat      ;

	// ------ tb clock gen -----------------
	always 
		#5 clk = !clk;

	// ------ 2x UUT in chain -----------------
	pipe_multibuf2 #(
		.WIDTH(  WIDTH),
		.DEPTH(  DEPTH_UUT1)  //actual depth is DEPTH-1
	
	) uut1 (
		.i_clk         (clk         ),
		.i_rst         (rst         ),
		.i_up_push     (A_push      ),
		.o_up_rdy1     (A_rdy1      ),
		.o_up_rdy2     (A_rdy2      ),
		.i_up_dat      (A_dat       ),
		.o_up_num_avail(A_num_avail ),
		.o_dn_val      (B_val       ),
		.i_dn_rdy      (B_rdy2      ),
		.o_dn_dat      (B_dat       )     
	
	);

	assign B_push = B_val;


	pipe_multibuf2 #(
		.WIDTH(  WIDTH),
		.DEPTH(  DEPTH_UUT2)  //actual depth is DEPTH-1
	
	) uut2 (
		.i_clk         (clk         ),
		.i_rst         (rst         ),
		.i_up_push     (B_push      ),
		.o_up_rdy1     (B_rdy1      ),
		.o_up_rdy2     (B_rdy2      ),
		.i_up_dat      (B_dat       ),
		.o_up_num_avail(B_num_avail ),
		.o_dn_val      (C_val       ),
		.i_dn_rdy      (C_rdy       ),
		.o_dn_dat      (C_dat       )     
	
	);

	reg en_random_rdy = 1'b0;
	reg tb_rdy;
	reg random_rdy;

	assign C_rdy = en_random_rdy ? random_rdy : tb_rdy;

	integer rand_rdy_seed = 42; //the answer to everything
	always @(posedge clk) begin
		random_rdy <= $random( rand_rdy_seed);	
	end


	// ------ monitor logic -----------------
	//

	localparam DEPTH_MON_FIFO = 256	;
	reg [WIDTH-1:0] mon_fifo_mem [ DEPTH_MON_FIFO-1:0];
	reg [7:0] mon_idx = 0;
	wire C_hs = C_val == 1'b1 && C_rdy == 1'b1;

	task push_uut( input [WIDTH-1:0] dat);
	begin
		A_dat  <= dat;
		A_push <= 1'b1;
		@(posedge clk);
		A_dat <= {WIDTH{1'bX}};
		A_push <= 1'b0;
	end
	endtask	

	task push_mon( input [WIDTH-1:0] dat);
	begin
		mon_fifo_mem[mon_idx] = dat;
		mon_idx = mon_idx + 1;
	end
	endtask

	
	task pop_mon( output [WIDTH-1:0] dat);
		integer pop_mon_idx;
	begin
		mon_idx = mon_idx - 1;
		dat = mon_fifo_mem[0];
		for(pop_mon_idx=0; pop_mon_idx<DEPTH_MON_FIFO; pop_mon_idx= pop_mon_idx+1) begin
			mon_fifo_mem[ pop_mon_idx] = mon_fifo_mem[ pop_mon_idx+1];
		end
	end
	endtask

	reg [WIDTH-1:0] pop_uut_dat;
	reg [WIDTH-1:0] pop_mon_dat;
	task pop_uut( output [WIDTH-1:0] dat);
		integer max_cnt;
	begin
		max_cnt = 64;
		tb_rdy <= 1'b1;
		@(posedge clk);
		while (C_val == 1'b0 && max_cnt > 0) begin
			@(posedge clk);
			max_cnt = max_cnt -1;
		end
		dat <= C_dat;
		tb_rdy <= 1'b0;
	end
	endtask

	// ---- monitor logic ------
	reg [7:0] test_num;

	always @(posedge clk) begin
		if(A_push && A_rdy2) begin
			push_mon( A_dat);			
		end

		if(C_hs) begin
			pop_mon( pop_mon_dat);
			if (pop_mon_dat !== C_dat) begin
				$error("test_num: %d, mimsatch: %h, %h", test_num, pop_mon_dat, C_dat);
			end
		end	
	end

	integer i;
	integer i2;
	reg [WIDTH-1:0] test_dat;
	reg test_push;
	integer rand_seed = 4; //chosen by fair dice roll. guaranteed to be random
	initial begin
		$dumpfile("sim_pipe_multibuf2.vcd");
		$dumpvars(0, tb);
		for( i=0; i< 4; i=i+1) begin
			$dumpvars(0, mon_fifo_mem[i]);
		end
		for( i=0; i< 4; i=i+1) begin
			$dumpvars(0, uut1.registers[i]);
		end

		test_num <= 8'h00;
		rst  <= 1'b1;
		A_push  <= 1'b0   ;
		A_dat <= {WIDTH{1'bX}}  ;
		tb_rdy <= 1'b0;
		en_random_rdy <= 1'b0;
		repeat(2) @(posedge clk);
		rst <= 1'b0;
		@(posedge clk);

		push_uut( 8'h01);
		pop_uut( pop_uut_dat);
		repeat(10) @(posedge clk);


		// full throughput with downstream open
		test_num <= 8'h01;
		tb_rdy <= 1'b1;
		for( i=0; i<32; i=i+1) begin
			test_dat = $random(rand_seed);
			push_uut( test_dat);
		end
		repeat(10) @(posedge clk);

		// full throughput with downstream randomly  open/close
		test_num <= 8'h02;
		A_push <= 1'b1;
		en_random_rdy <= 1'b1;
		for( i=0; i<32; i=i+1) begin
			test_dat = $random(rand_seed);
			A_dat <= test_dat;
			A_push <= 1'b1;

			@(posedge clk);
			i2 = 0;
			while (A_rdy2 !== 1'b1 && i2<64) begin
				@(posedge clk);	
				i2 = i2 +1;
			end

			//push_uut( test_dat);

		end
		en_random_rdy <= 1'b0;
		tb_rdy <= 1'b1;
		A_push <= 1'b0;

		repeat(10) @(posedge clk);

		// random throughput, downstream full open
		test_num <= 8'h03;
		for( i=0; i<32; i=i+1) begin
			test_dat = $random(rand_seed);
			A_dat <= test_dat;
			A_push <= $random(rand_seed);
			@(posedge clk);

		end
		A_push <= 1'b0;
		repeat(10) @(posedge clk);

		// random throughput, random downstream open
		test_num <= 8'h04;
		en_random_rdy <= 1'b1;
		for( i=0; i<32; i=i+1) begin
			test_dat = $random(rand_seed);
			A_dat <= test_dat;
			test_push = $random(rand_seed);
			A_push <= test_push;

			@(posedge clk);

			if( test_push === 1'b1) begin
				i2 = 0;
				while (A_rdy2 !== 1'b1 && i2<64) begin
					@(posedge clk);	
					i2 = i2 +1;
				end
			end

		end
		en_random_rdy <= 1'b0;
		tb_rdy <= 1'b1;
		A_push <= 1'b0;

		repeat(10) @(posedge clk);

		$finish;

	end

endmodule

