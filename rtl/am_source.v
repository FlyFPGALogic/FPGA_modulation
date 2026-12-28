/* 2 MS/s: 60 kHz carrier, 375 Hz triangular AM, depth 80%.
   Each phase is stable for 25 system clocks. Register all math before capture. */
module am_source(input wire clk,rst,advance,output reg [7:0] code, output wire sync_mark);
    reg [13:0] phase;
    reg [6:0] carrier;
    // Sample 2222 of the exact 16000-sample joint repeat. Carrier index 76
    // is the first positive sample after the rising zero crossing.
    assign sync_mark = phase==14'd6666;
    reg signed [15:0] lut[0:127], wave;
    initial $readmemh("rtl/cos.hex",lut);
    wire [13:0] ramp = phase<8000 ? phase : 14'd16000-phase;
    reg [21:0] scaled;
    reg signed [8:0] amplitude;
    reg signed [24:0] product;
    wire signed [24:0] biased = product + 25'sd2105344; // 128.5 in Q14
    always @(posedge clk) begin
        if(rst) begin phase<=0; carrier<=10; end // +36 degrees, both I and Q visible
        else if(advance) begin
            phase<=phase>=15997 ? phase-14'd15997 : phase+14'd3;
            carrier<=carrier>=97 ? carrier-7'd97 : carrier+7'd3;
        end
        wave<=lut[carrier];
        scaled<=ramp*9'd459+22'd16384;
        amplitude<=9'd14+{2'b00,scaled[21:15]};
        product<=amplitude*wave;
        code<=biased[21:14];
    end
endmodule

