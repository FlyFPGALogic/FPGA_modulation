module controls #(parameter integer DEBOUNCE=500000)(
 input wire clk,rst, input wire [3:0] keys,
 input wire valid,input wire [3:0] contacts,input wire [9:0] tx,ty,
 output reg [2:0] mode, output reg [1:0] scale, output reg zoom,hold);
 reg [18:0] cnt[0:3];
 reg [3:0] stable,press;
 reg down;
 integer i;
 always @(posedge clk) begin
    for(i=0;i<4;i=i+1) begin
        press[i]<=0;
        if(rst) begin stable[i]<=1; cnt[i]<=0; end
        else if(keys[i]==stable[i]) cnt[i]<=0;
        else if(cnt[i]==DEBOUNCE-1) begin
            stable[i]<=keys[i]; press[i]<=!keys[i]; cnt[i]<=0;
        end else cnt[i]<=cnt[i]+1'b1;
    end
 end
 wire tap=valid && !down && contacts==1 && ty>=224 && ty<272 && tx<480;
 wire [2:0] choice=press[0]?3'd1:press[1]?3'd2:press[2]?3'd3:3'd4;
 wire [2:0] target=|press ? (mode==choice?3'd0:choice) : (mode==4?3'd0:mode+3'd1);
 always @(posedge clk) begin
    if(rst) begin down<=0; mode<=0; scale<=1; zoom<=0; hold<=0; end
    else begin
        if(valid) down<=contacts!=0;
        if(|press || (tap && tx<120)) begin
            mode<=target; hold<=0; zoom<=0;
            scale<=target==4?2'd0:2'd1;
        end else if(tap) begin
            if(tx<240) begin scale<=scale==2?2'd0:scale+2'd1; hold<=0; end
            else if(tx<360) zoom<=!zoom;
            else hold<=!hold;
        end
    end
 end
endmodule

