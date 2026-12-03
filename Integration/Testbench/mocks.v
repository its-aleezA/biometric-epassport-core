// Behavioural stand-ins. DO NOT add alongside the real sha256_top / aes128_top.
module sha256_top #(parameter DATA_WIDTH=128, parameter LITTLE_ENDIAN_IN=0)(
    input clk, rst, clear, input [DATA_WIDTH-1:0] data_in, input [DATA_WIDTH/8-1:0] data_keep,
    input data_valid, data_last, output reg data_ready, output reg [255:0] digest_out, output reg digest_valid,
    input digest_ready, output busy, output reg done, output reg protocol_error);
    reg [5:0] c; reg run; assign busy = run;
    reg [15:0] last_keep_seen; integer beats;
    always @(posedge clk) begin
        done <= 0;
        if (rst || clear) begin data_ready<=1; run<=0; c<=0; digest_out<=0; digest_valid<=0; protocol_error<=0; beats<=0; end
        else begin
            if (data_valid && data_ready) begin
                run<=1; beats<=beats+1;
                if (!data_last && data_keep!==16'hFFFF) protocol_error<=1;
                if (data_last) begin data_ready<=0; c<=1; last_keep_seen<=data_keep; end
            end
            if (c!=0) begin c<=c+1; if (c==20) begin c<=0; digest_valid<=1;
                digest_out <= 256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad; end end
            if (digest_valid && digest_ready) begin digest_valid<=0; done<=1; run<=0; data_ready<=1; end
        end
    end
endmodule
module aes128_top(input clk, reset, key_load, input [127:0] key, output reg key_ready, input start,
    input [127:0] plaintext, output ready, output busy, output reg valid, output done, output reg [127:0] ciphertext);
    reg [4:0] kc, bc; reg run; reg [127:0] k; assign busy=run; assign ready = key_ready & ~run; assign done = valid;
    always @(posedge clk) begin
        valid <= 0;
        if (reset) begin key_ready<=0; run<=0; kc<=0; bc<=0; end
        else begin
            if (key_load) begin k<=key; key_ready<=0; kc<=1; end
            if (kc!=0) begin kc<=kc+1; if (kc==11) begin kc<=0; key_ready<=1; end end
            if (start && ready) begin run<=1; bc<=1; ciphertext <= plaintext ^ k; end   // fake "cipher"
            if (bc!=0) begin bc<=bc+1; if (bc==11) begin bc<=0; run<=0; valid<=1; end end
        end
    end
endmodule
