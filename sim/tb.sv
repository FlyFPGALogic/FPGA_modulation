`timescale 1ns/1ps
module tb;
    reg clk=0,reset_n=0;
    reg [3:0] key=15;
    reg [7:0] adc=128,prev_adc;
    wire ad_clk,dac_clk;
    wire [7:0] dac;
    iq_am #(.DEBOUNCE(20),.DEFAULT_DEMO(0)) dut(.sys_clk(clk),.sys_rst_n(reset_n),.key(key),.ad_data(adc),.ad_clk(ad_clk),.dac_clk(dac_clk),.dac_data(dac),
      .rgb_tft(),.hsync(),.vsync(),.tft_clk(),.tft_bl(),.tft_de(),.ctp_scl(),.ctp_rst_n(),.ctp_sda(),.ctp_int());
    always #10 clk=~clk;
    localparam real PI=3.141592653589793;
    integer n,fd,idx,points,code,expected,errors=0,checks;
    real carrier,phi,ampl,tm,stim,tref,ref_am,err,sse,peak,phase;
    time prev_edge;
    function automatic real triangle(input real t);
        triangle=(2.0/PI)*$asin($sin(2*PI*375*t));
    endfunction
    function automatic integer clip(input integer a);
        clip=(a<0) ? 0 : (a>255 ? 255 : a);
    endfunction

    // Straight-binary ADC model with 3-clock latency and 25 ns tOD.
    always @(posedge ad_clk) begin
        if (n>0 && $time-prev_edge!=500) $fatal(1,"ADC period");
        prev_edge=$time;
        tm=(n-3)/2.0e6;
        stim=ampl*(1.0+0.8*triangle(tm))*$cos(2*PI*carrier*tm+phi);
        code=clip(132+$rtoi($floor(stim+0.5))); // +4 codes of offset
        adc <= #25 code;
        n=n+1;
    end
    // Sample the actual DAC pins on the DAC rising edge.
    always @(posedge dac_clk) begin
        if (checks>0) begin
            if (dac!==expected[7:0]) $fatal(1,"DAC mode %h got %d expected %d",key,dac,expected);
            checks=0;
        end
    end
    always @(negedge clk) if (reset_n && dut.ac_valid) begin
        // Last decimation boundary = 40*k+39. Account for the ADC,
        // two integrator delays, CIC3 (58.5 samples) and FIR (3200).
        tref=(40*$floor((n-1)/40.0)-1-3-2-58.5-3200)/2.0e6;
        ref_am=ampl*0.8*triangle(tref);
        err=$itor($signed(dut.ac))/256.0-ref_am;
        if ($isunknown({dut.ac,dut.i_bb,dut.q_bb,dut.envelope,dac})) $fatal(1,"X/Z");
        sse=sse+err*err;
        if (err<0) err=-err;
        if (err>peak) peak=err;
        points=points+1;
        if (idx==0 && ($signed(dut.i_bb)<=0 || ($signed(dut.q_bb)>256 || $signed(dut.q_bb)<-256))) errors++;
        if (idx==1 && ($signed(dut.q_bb)<=0 || ($signed(dut.i_bb)>256 || $signed(dut.i_bb)<-256))) errors++;
        if (key==15 && dut.mode==0) begin
            expected=clip(128+(($signed(dut.ac)*2+128)>>>8));
            @(negedge ad_clk);
            checks=1;
            $fwrite(fd,"%0d,%.9f,%.6f,%0d,%0d,%0d,%0d,%0d\n",idx,tref,ref_am,
                    $signed(dut.i_bb),$signed(dut.q_bb),dut.envelope,$signed(dut.ac),expected);
        end
    end
    task automatic test_mode(input [3:0] keys);
        integer j;
        begin
            @(negedge ad_clk); #50; key=keys;
            repeat(3) @(posedge ad_clk); key=15;
            for(j=0;j<125;j=j+1) begin
                @(negedge ad_clk);
                case(keys)
                    14: expected=clip(128+(($signed(dut.i_bb)+128)>>>8));
                    13: expected=clip(128+(($signed(dut.q_bb)+128)>>>8));
                    11: expected=clip((dut.envelope+64)>>7);
                    7: expected=prev_adc;
                endcase

                checks=1;
            end
            @(posedge ad_clk); #50; key=keys;
            repeat(3) @(posedge ad_clk); key=15;
            if(dut.mode!==0) $fatal(1,"toggle back");
        end
    endtask

    always @(posedge clk) if (dut.divider==12) prev_adc=dut.adc_code;
    initial begin
        fd=$fopen("sim/rtl.csv","w");
        $fwrite(fd,"test,t_ref_s,ideal_ac,i_q8,q_q8,env_q8,ac_q8,dac_code\n");
        for(idx=0;idx<4;idx=idx+1) begin
            reset_n=0; key=15; checks=0;
            repeat(10) @(negedge clk);
            n=0; points=0; sse=0; peak=0;
            carrier=(idx==2)?60100:60000;
            phase=(idx==0)?0:((idx==1)?90:57);
            // Compensate the ADC model's delay for the I/Q sign test.
            phi=phase*PI/180+2*PI*carrier*3/2e6;
            ampl=(idx==3)?0:50;
            reset_n=1;
            repeat(40000) @(posedge ad_clk);
            #100;
            if (points!=439 || $sqrt(sse/points)>0.55 || peak>2.5) errors++;
            $display("case=%0d fc=%.0f phase=%.0f A=%.0f N=%0d rms=%.5f peak=%.5f ADC codes",
                idx,carrier,phase,ampl,points,$sqrt(sse/points),peak);
            if (idx==2) begin test_mode(14); test_mode(13); test_mode(11); test_mode(7); end
        end
        $fclose(fd);
        if (errors) $fatal(1,"FAIL count=%0d",errors);
        $display("PASS: AM recovery, quadrature signs, reset, zero signal and DAC modes");
        $finish;
    end
    initial #100000000 $fatal(1,"timeout");
endmodule





