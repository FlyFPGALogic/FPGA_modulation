// EmbedFire EP4CE10 Pro J26, AD9280 + AD9708 parallel module.
module iq_am #(parameter integer DEBOUNCE=500000, parameter DEFAULT_DEMO=1)(
    input wire sys_clk,sys_rst_n,
    input wire [3:0] key,
    input wire [7:0] ad_data,
    output wire ad_clk,dac_clk,
    output reg [7:0] dac_data,
    output wire [15:0] rgb_tft,
    output wire hsync,vsync,tft_clk,tft_bl,tft_de,ctp_scl,ctp_rst_n,
    inout wire ctp_sda,ctp_int
);
    reg [2:0] startup = 3'b000;
    always @(posedge sys_clk or negedge sys_rst_n)
        if (!sys_rst_n) startup<=0;
        else startup<={startup[1:0],1'b1};
    wire rst = !startup[2];
    reg [3:0] key_meta, buttons;
    reg [4:0] divider;
    reg io_clk;
    reg [7:0] adc_code;
    reg sample;
    // Hold KEY4 through reset to select the physical ADC until next reset.
    reg select_meta,select_sync,demo,mask4;
    always @(posedge sys_clk) begin
        select_meta<=key[3]; select_sync<=select_meta;
        if(rst) begin demo<=DEFAULT_DEMO && select_sync; mask4<=!select_sync; end
        else if(divider==10 && buttons[3]) mask4<=0;

    end
    wire [7:0] simulated;
    wire sync_mark;
    reg adc_mark,dac_mark;
    am_source generator(sys_clk,rst,divider==12,simulated,sync_mark);
    // Match both adc_code and the ADC passthrough register.
    always @(posedge sys_clk) begin
        if(rst) begin adc_mark<=0; dac_mark<=0; end
        else if(divider==12) begin adc_mark<=sync_mark; dac_mark<=adc_mark; end
    end
    assign ad_clk=io_clk;
    assign dac_clk=io_clk;
    // Chip clocks rise at count 0. Capture ADC and change DAC at count 12,
    // 240 ns after the rising edge and 260 ns before the next rising edge.
    always @(posedge sys_clk) begin
        if (rst) begin
            key_meta<=15; buttons<=15; divider<=0; io_clk<=0;
            adc_code<=128; sample<=0;
        end else begin
            key_meta<=key; buttons<=key_meta;
            divider <= (divider==24) ? 5'd0 : divider+5'd1;
            sample <= divider==12;
            if (divider==0) io_clk<=1;
            if (divider==12) begin io_clk<=0; adc_code<=demo ? simulated : ad_data; end
        end
    end

    wire [2:0] mode;
    wire [1:0] scale;
    wire zoom,hold,touch;
    wire [9:0] tx,ty;
    wire [3:0] contacts;
    touch_panel #(.MS(50000),.QUARTER(140)) panel(
        .clk(sys_clk),.rst_n(!rst),.scl(ctp_scl),.sda(ctp_sda),.irq(ctp_int),
        .reset_n(ctp_rst_n),.status(),.event_valid(touch),.raw_x(tx),.raw_y(ty),.count(contacts));
    controls #(DEBOUNCE) ui(sys_clk,rst,{buttons[3] | mask4,buttons[2:0]},touch,contacts,tx,ty,mode,scale,zoom,hold);
    // Tag the registered data with the mode used on its write edge.
    reg [2:0] source;
    always @(posedge sys_clk) if(rst) source<=0; else if(divider==12) source<=mode;
    scope monitor(sys_clk,rst,demo,dac_mark,divider==0,dac_data,source,scale,zoom,hold,
                  rgb_tft,hsync,vsync,tft_clk,tft_bl,tft_de);
    wire signed [16:0] i_bb,q_bb;
    wire [16:0] envelope;
    wire bb_valid,env_valid;
    iq_core core(sys_clk,rst,sample,adc_code,i_bb,q_bb,bb_valid,envelope,env_valid);
    wire signed [17:0] ac;
    wire ac_valid;
    remove_dc dc(sys_clk,rst,env_valid,envelope,ac,ac_valid);

    // Convert signed Q8 to offset binary. Saturate instead of wrapping.
    function [7:0] to_dac;
        input signed [18:0] v;
        reg signed [19:0] rounded;
        begin
            rounded = {v[18],v} + 20'sd32896;
            if (rounded<0) to_dac=0;
            else if (rounded>=65536) to_dac=255;
            else to_dac=rounded[15:8];
        end
    endfunction
    wire signed [18:0] am_scaled = {ac,1'b0}; // x2
    wire signed [18:0] i_scaled = {{2{i_bb[16]}},i_bb};
    wire signed [18:0] q_scaled = {{2{q_bb[16]}},q_bb};
    wire [17:0] env_round = {1'b0,envelope}+18'd64;
    always @(posedge sys_clk) begin
        if (rst) dac_data<=128;
        else if (divider==12) begin
            if (mode==1) dac_data<=to_dac(i_scaled);
            else if (mode==2) dac_data<=to_dac(q_scaled);
            else if (mode==3) dac_data<= (|env_round[17:15]) ? 8'd255 : env_round[14:7];
            else if (mode==4) dac_data<=adc_code;
            else dac_data<=to_dac(am_scaled);
        end
    end
endmodule

// Subtract mean of last 400 envelopes (8 ms = three 375 Hz cycles).
// Suppress startup transient until a full window of settled FIR data exists.
module remove_dc(
    input wire clk,rst,en,
    input wire [16:0] env_in,
    output reg signed [17:0] ac,
    output reg valid
);
    reg [16:0] ring [0:399];
    reg [16:0] oldest,current;
    reg [8:0] addr;
    reg [7:0] warmup;
    reg full;
    reg [25:0] total;
    reg [33:0] mean_product;
    reg [1:0] pipe;
    wire accept = en && warmup==161;
    // Read is done ahead of the write (addr is stable for 1000 clocks).
    always @(posedge clk) begin
        oldest<=ring[addr];
        if (accept) ring[addr]<=env_in;
        if (rst) begin
            addr<=0; warmup<=0; full<=0; total<=0;
            pipe<=0; ac<=0; valid<=0;
        end else begin
            valid<=pipe[1];
            pipe<={pipe[0],accept && (full || addr==399)};
            if (en && warmup<161) warmup<=warmup+8'd1;
            if (accept) begin
                current<=env_in;
                total<=total+{9'd0,env_in}-(full ? {9'd0,oldest} : 26'd0);
                if (addr==399) begin addr<=0; full<=1; end
                else addr<=addr+9'd1;
            end
            // (total / 512) * (512 / 400), reciprocal in Q16
            mean_product<=total[25:9]*17'd83886;
            if (pipe[1]) ac<=$signed({1'b0,current})-$signed(mean_product[33:16]);
        end
    end
endmodule



