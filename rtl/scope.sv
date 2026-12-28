module scope(input wire clk,rst,demo,dac_mark,en,input wire [7:0] data,input wire [2:0] mode,
 input wire [1:0] scale,input wire zoom,hold,
 output wire [15:0] rgb,output wire hs,vs,pclk,bl,de);
 wire frame;
 wire [8:0] addr;
 reg [2:0] src;
 reg [1:0] rate;
 wire reset_src=rst || mode!=src;
 wire restart=reset_src || scale!=rate;
 // Adaptive Schmitt trigger. Refresh extrema every 10 ms.
 reg [14:0] window;
 reg [7:0] lo,hi,vmin,vmax;
 wire [7:0] mn=data<lo?data:lo;
 wire [7:0] mx=data>hi?data:hi;
 wire [8:0] sum={1'b0,vmin}+{1'b0,vmax};
 wire [7:0] mid=sum[8:1];
 wire [7:0] pp=vmax-vmin;
 // Narrow ADC hysteresis to count carriers through deep modulation.
 wire [7:0] hyst=(mode==4) ? {5'b0,pp[7:5]} : {3'b0,pp[7:3]};
 reg armed;
 wire crossing=armed && pp>=8 && data>=mid+hyst;
 reg [18:0] gate;
 reg [17:0] edges;
 reg [19:0] hz;
 reg measured;
 reg [1:0] settling;
 always @(posedge clk) begin
    src<=mode; rate<=scale;
    if(reset_src) begin
        window<=0; lo<=255; hi<=0; vmin<=128; vmax<=128;
        settling<=3; gate<=0; edges<=0; hz<=0; measured<=0; armed<=0;
    end else if(en) begin
        if(window==19999) begin
            window<=0; vmin<=mn; vmax<=mx; lo<=255; hi<=0;
        end else begin window<=window+1'b1; lo<=mn; hi<=mx; end
        if(pp<8 || crossing) armed<=0;
        else if(data<=mid-hyst) armed<=1;
        if(settling!=0) begin
            if(window==19999) settling<=settling-1'b1;
        end else if(gate==399999) begin
            hz<=({2'b0,edges}+crossing)*20'd5;
            measured<=1; gate<=0; edges<=0;
        end else begin
            gate<=gate+1'b1;
            if(crossing) edges<=edges+1'b1;
        end
    end
 end
 // Capture min/max in each pixel column. Connect consecutive buckets.
 reg [15:0] ram[0:1023];
 reg bank,ready,visible,capturing,locked,view_lock;
 reg [14:0] timeout_count;
 // External ADC: arm on a weak carrier cycle, then trigger on the
 // first rising crossing after a strong cycle. Keep frequency counting
 // independent of acquisition, including while a frame is held.
 reg [7:0] cycle_max;
 reg env_armed,have_cycle;
 wire [7:0] weak_level=mid+{2'b0,pp[7:2]};
 wire [7:0] strong_level=weak_level+{3'b0,pp[7:3]};
 wire env_hit=crossing && env_armed && cycle_max>=strong_level;
 always @(posedge clk) begin
    if(reset_src || mode!=4 || demo || pp<8) begin
        cycle_max<=0; env_armed<=0; have_cycle<=0;
    end else if(en) begin
        if(crossing) begin
            if(have_cycle && cycle_max<=weak_level) env_armed<=1;
            else if(env_hit) env_armed<=0;
            have_cycle<=1; cycle_max<=data;
        end else if(data>cycle_max) cycle_max<=data;
    end
 end
 // If the external input has no appreciable AM, use a carrier edge
 // after 8 ms. The existing 10 ms free-run timeout handles absent input.
 wire scope_trigger=mode!=4 ? crossing :
                    demo ? dac_mark : (env_hit || (timeout_count>=16000 && crossing));
 reg [8:0] col;
 reg [6:0] sub;
 reg [7:0] low,high;
 wire [6:0] terminal=rate==0?7'd0:rate==1?7'd24:7'd99;
 wire [7:0] bottom=data<low?data:low;
 wire [7:0] top=data>high?data:high;
 reg [15:0] trace;
 reg [7:0] view_lo,view_hi;
 reg [19:0] view_hz;
 reg [2:0] view_src;
 reg [1:0] view_rate;
 reg view_zoom,view_hold;
 always @(posedge clk) begin
    trace<=ram[{bank,addr}];
    if(frame) begin
        view_zoom<=zoom; view_hold<=hold;
        view_src<=src; view_rate<=rate;
    end
    if(restart) begin
        ready<=0; visible<=0; capturing<=0; timeout_count<=0; bank<=0;
        view_lo<=128; view_hi<=128; view_hz<=0; view_lock<=0;
    end else if(ready) begin
        if(frame && !hold) begin
            bank<=!bank; ready<=0; visible<=1; view_lock<=locked;
            view_lo<=vmin; view_hi<=vmax;
            view_hz<=measured && pp>=8 ? hz:20'd0;
        end
    end else if(en) begin
        if(!capturing) begin
            if(scope_trigger || timeout_count==19999) begin
                capturing<=1; locked<=scope_trigger; timeout_count<=0;
                col<=0; sub<=0; low<=data; high<=data;
            end else timeout_count<=timeout_count+1'b1;
        end else if(sub==terminal) begin
            ram[{!bank,col}]<={top,bottom};
            low<=data; high<=data; sub<=0;
            if(col==399) begin capturing<=0; ready<=1; end
            else col<=col+1'b1;
        end else begin low<=bottom; high<=top; sub<=sub+1'b1; end
    end
 end
 wire [23:0] freq,a,b,c;
 decimal_digits f(clk,view_hz,freq);
 decimal_digits p(clk,{12'd0,view_hi-view_lo},a);
 decimal_digits l(clk,{12'd0,view_lo},b);
 decimal_digits h(clk,{12'd0,view_hi},c);
 display lcd(clk,rst,demo,view_src,view_rate,view_zoom,view_hold,view_lock,
             visible,trace,freq,a[11:0],b[11:0],c[11:0],frame,addr,rgb,hs,vs,pclk,bl,de);
endmodule

module decimal_digits(input wire clk,input wire [19:0] value,output reg [23:0] digits);
 reg [4:0] n=0;
 reg [43:0] shift;
 reg [43:0] adjusted;
 integer i;
 always @* begin
    adjusted=shift;
    for(i=20;i<44;i=i+4)
        if(shift[i+:4]>=5) adjusted[i+:4]=shift[i+:4]+4'd3;
 end
 always @(posedge clk)
    if(n==0) begin digits<=shift[43:20]; shift<={24'd0,value}; n<=20; end
    else begin shift<=adjusted<<1; n<=n-1'b1; end
endmodule




