`timescale 1ns/1ps
module crypto_system_tb;
    reg aclk=0, aresetn=0; always #5 aclk=~aclk;
    reg [6:0] awaddr, araddr; reg awvalid=0, wvalid=0, arvalid=0, bready=1, rready=1; reg [31:0] wdata;
    wire awready, wready, bvalid, arready, rvalid; wire [31:0] rdata; wire [1:0] bresp, rresp; wire irq;
    crypto_top dut(.aclk(aclk),.aresetn(aresetn),
        .s_axi_awaddr(awaddr),.s_axi_awvalid(awvalid),.s_axi_awready(awready),
        .s_axi_wdata(wdata),.s_axi_wstrb(4'hF),.s_axi_wvalid(wvalid),.s_axi_wready(wready),
        .s_axi_bresp(bresp),.s_axi_bvalid(bvalid),.s_axi_bready(bready),
        .s_axi_araddr(araddr),.s_axi_arvalid(arvalid),.s_axi_arready(arready),
        .s_axi_rdata(rdata),.s_axi_rresp(rresp),.s_axi_rvalid(rvalid),.s_axi_rready(rready),.irq(irq));

    task wr(input [6:0] a, input [31:0] d); begin
        @(posedge aclk); awaddr<=a; wdata<=d; awvalid<=1; wvalid<=1;
        wait(awready&&wready); @(posedge aclk); awvalid<=0; wvalid<=0; wait(bvalid); @(posedge aclk);
    end endtask
    task rd(input [6:0] a, output [31:0] d); begin
        @(posedge aclk); araddr<=a; arvalid<=1; wait(arready); @(posedge aclk); arvalid<=0;
        wait(rvalid); d=rdata; @(posedge aclk);
    end endtask

    reg [31:0] t; reg [255:0] res; integer i, errs=0;
    reg [127:0] key = 128'h000102030405060708090a0b0c0d0e0f;
    reg [255:0] dig = 256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad;
    reg [255:0] exp;
    task run_msg; begin
        wr(7'h08,3);                                      // last block holds 3 valid bytes ("abc")
        wr(7'h20,32'h61626300); wr(7'h24,0); wr(7'h28,0); wr(7'h2C,0);  // block word0..3
        wr(7'h00,32'h1);                                  // start
        t=0; while(!t[3]) rd(7'h04,t);                    // wait need_block
        wr(7'h00,32'h6);                                  // push + last
        t=0; while(!t[1] && !t[2]) rd(7'h04,t);           // wait done/error
        if (t[2]) begin $display("FAIL: error flag"); errs=errs+1; end
        for (i=0;i<8;i=i+1) begin rd(7'h30+4*i,t); res[255-32*i -: 32]=t; end
    end endtask

    initial begin
        #50 aresetn=1; #50;
        wr(7'h10,key[127:96]); wr(7'h14,key[95:64]); wr(7'h18,key[63:32]); wr(7'h1C,key[31:0]);
        wr(7'h00,32'h8);                                   // key_load
        t=0; while(!t[4]) rd(7'h04,t);
`ifdef MOCK_CORES
        exp = {dig[255:128]^key, dig[127:0]^key};          // mock AES = XOR
`else
        exp = 256'hb92b29e0ac1832e951be04d75c5aee67c2d85083607de3e7cc68d1adeea0569c; // AES128(key=00..0f, SHA256("abc")) from ref_check.py
`endif
        run_msg;
        $display("result  = %h", res); $display("expected = %h", exp);
        if (res!==exp) begin $display("FAIL: mismatch"); errs=errs+1; end
`ifdef MOCK_CORES
        if (dut.u_sha.last_keep_seen!==16'hE000) begin $display("FAIL: keep=%h (want e000)", dut.u_sha.last_keep_seen); errs=errs+1; end
`endif
        run_msg;                                           // second message, key stays loaded
        if (res!==exp) begin $display("FAIL: 2nd mismatch"); errs=errs+1; end
        if (errs==0) $display("PASS"); else $display("FAILED (%0d errors)", errs);
        $finish;
    end
    initial begin #2000000 $display("TIMEOUT"); $finish; end
endmodule
