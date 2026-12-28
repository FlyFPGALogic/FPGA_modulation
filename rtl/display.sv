module display(input wire clk,rst,demo,input wire [2:0] mode,input wire [1:0] scale,
 input wire zoom,hold,locked,visible,input wire [15:0] trace,
 input wire [23:0] freq,input wire [11:0] pp,lo,hi,
 output wire frame,output wire [8:0] addr,output reg [15:0] rgb,
 output reg hs,vs,pclk,output wire bl,output reg de);
 // 50 MHz / 6, change RGB on falling edge. 525 x 286 total.
 reg [2:0] phase;
 reg [9:0] h;
 reg [8:0] v;
 wire active=h>=43 && h<523 && v>=12 && v<284;
 wire [8:0] x=h[8:0]-9'd43;
 wire [8:0] y=v-9'd12;
 assign addr=x;
 assign frame=h==0 && v==0 && phase==0;
 assign bl=!rst;
 localparam [15:0] NAVY=16'h08e4,PANEL=16'h1166,MINT=16'h36fa,
   GOLD=16'hfe69,WHITE=16'hefdf,FAINT=16'h8d17,GRID=16'h19c8;
 reg [7:0] font[0:2047];
 initial $readmemh("rtl/font.hex",font);
 function automatic [23:0] number(input [11:0] d);
    number={4'h3,d[11:8],4'h3,d[7:4],4'h3,d[3:0]};
 endfunction
 wire [47:0] hz=freq==0?"------":{number(freq[23:12]),number(freq[11:0])};
 wire [39:0] channel=mode==1?"I    ":mode==2?"Q    ":mode==3?"ENV  ":mode==4?"ADC  ":"DEMOD";
 wire [39:0] speed=scale==0?" 20US":scale==1?"500US":"  2MS";
 reg [79:0] label_text;
 reg [15:0] ink,bg;
 reg [2:0] block_id;
 reg [3:0] pos;
 reg [7:0] code,glyph;
 reg [15:0] pixel;
 reg [8:0] upper,lower;
 wire [10:0] a={3'b0,trace[15:8]}*3'd5;
 wire [10:0] b={3'b0,trace[7:0]}*3'd5;
 // The screen centre is code 128. Unsigned underflow above the top
 // is clamped to zero so a segment spanning the viewport stays visible.
 function automatic [8:0] row(input [10:0] val,input z);
    row=z ? (val>1088?9'd0:9'd272-val[10:2]) : 9'd192-{1'b0,val[10:3]};
 endfunction
 reg [5:0] gx,gy;
 always @(posedge clk) begin
    if(rst) begin gx<=0; gy<=0; end
    else if(phase==5) begin
        gx<=h==42 || gx==39 ? 6'd0:gx+6'd1;
        if(h==524) gy<=v==43 || gy==39 ? 6'd0:gy+6'd1;
    end
 end
 always @* begin
    block_id=x<80?3'd0:x<160?3'd1:x<240?3'd2:x<320?3'd3:x<400?3'd4:3'd5;
    pos=x[6:3]-block_id*4'd10;
    bg=PANEL; ink=WHITE; label_text="          ";
    if(y<32) begin
        if(y>=8 && y<24) case(block_id)
            0: begin label_text=demo?" DEMO AM  ":" EXT ADC  "; ink=demo?GOLD:MINT; end
            1: label_text={"DAC ",channel," "};
            2: begin label_text=hold?"  HOLD    ":"  RUN     "; ink=hold?GOLD:MINT; end
            3: label_text=locked?((demo && mode==4)?" AM SYNC  ":" RISE +   "):" AUTO     ";
            4: label_text=" 2 MS/S   ";
            default: begin label_text=" 8 BIT    "; ink=FAINT; end
        endcase
    end else if(y<192) begin
        if(x<400) begin
            bg=NAVY;
            if(gx==0 || gy==0) bg=GRID;
            if(y==112 || x==200) bg=16'h332d;
            if((y>=110 && y<=114 && gx[2:0]==0) ||
               (x>=198 && x<=202 && gy[2:0]==0)) bg=FAINT;
            if(visible && y+1'b1>=upper && y<=lower+1'b1) bg=MINT;
        end else begin
            ink=FAINT;
            case(y[7:4])
                2: label_text=" FREQ  HZ ";
                3: begin label_text={"  ",hz,"  "}; ink=WHITE; end
                5: label_text=" P-P CODE ";
                6: begin label_text={"    ",number(pp),"   "}; ink=GOLD; end
                8: begin label_text={" HI  ",number(hi),"  "}; ink=WHITE; end
                9: begin label_text={" LO  ",number(lo),"  "}; ink=WHITE; end
                11: begin label_text=(hi==12'h255 || lo==0)?"   RAIL   ":"          "; ink=GOLD; end
                default: label_text="          ";
            endcase
        end
    end else if(y<224) begin
        bg=NAVY; ink=FAINT;
        if(y>=200 && y<216) case(block_id)
            0: label_text=" TIME/DIV ";
            1: begin label_text={speed,"     "}; ink=WHITE; end
            2: label_text=" CODE/DIV ";
            3: begin label_text=zoom?" 32       ":" 64       "; ink=WHITE; end
            4: label_text=" CENTER   ";
            default: label_text=" 128      ";
        endcase
    end else begin
        if(x<120) begin bg=16'h038e; label_text="   SOURCE "; end
        else if(x<240) label_text="   TIME   ";
        else if(x<360) label_text="   GAIN   ";
        else begin bg=hold?16'h9b23:16'h024a; label_text=hold?"   RUN    ":"   HOLD   "; end
        pos=x[6:3]-(x<120?4'd2:x<240?4'd1:x<360?4'd0:4'd15);
        if(y<240 || y>=256 || pos>=10) label_text="          ";
        if(x==119 || x==239 || x==359 || y==224) bg=NAVY;
    end
 end
 always @(posedge clk) begin
    upper<=row(a,zoom); lower<=row(b,zoom);
    code<=pos<10 ? label_text[(9-pos)*8+:8] : 8'h20;
    glyph<=font[{code[6:0],y[3:0] ^ ((y<32 || (y>=192 && y<224))?4'h8:4'h0)}];
    pixel<=glyph[7-x[2:0]]?ink:bg;
    if(rst) begin
        phase<=0; h<=0; v<=0; pclk<=0; de<=0; hs<=0; vs<=0; rgb<=0;
    end else begin
        phase<=phase==5?3'd0:phase+3'd1;
        if(phase==2) pclk<=1;
        if(phase==5) begin
            pclk<=0; hs<=h<41; vs<=v<10; de<=active; rgb<=active?pixel:16'd0;
            h<=h==524?10'd0:h+10'd1;
            if(h==524) v<=v==285?9'd0:v+9'd1;
        end
    end
 end
endmodule





