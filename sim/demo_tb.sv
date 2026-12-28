`timescale 1ns/1ps
module demo_tb;
 reg clk=0,rst_n=0;
 reg [3:0] keys=15;
 wire [7:0] dac;
 wire ad,pclk,de;
 wire [15:0] rgb;
 always #10 clk=~clk;
 iq_am #(.DEBOUNCE(20)) dut(.sys_clk(clk),.sys_rst_n(rst_n),.key(keys),
   .ad_data(8'h52),.ad_clk(ad),.dac_data(dac),.rgb_tft(rgb),.tft_clk(pclk),.tft_de(de));
 integer n=0,lo=255,hi=0,cycles=0,fd,k,pixels;
 real ideal,delta; reg [7:0] prev;
 always @(posedge clk) if(!dut.rst && dut.sample && dut.demo && n<32000) begin
    ideal=128+(14+112.0*(8000-(((3*n)%16000<8000)?8000-(3*n)%16000:(3*n)%16000-8000))/8000)*$cos(6.28318530718*((3*n+10)%100)/100);
    delta=dut.adc_code-ideal;
    if($isunknown(dut.adc_code)||delta>1.2||delta< -1.2) $fatal(1,"AM sample %d %d %f",n,dut.adc_code,ideal);
    n=n+1;
 end
 task automatic frame(input string path);
 begin
    @(posedge dut.monitor.frame);
    fd=$fopen(path,"w"); pixels=0;
    repeat(525*286) begin
        @(posedge pclk);
        if(de) begin
            if($isunknown(rgb)) $fatal(1,"RGB");
            $fdisplay(fd,"%04h",rgb); pixels++;
        end
    end
    $fclose(fd);
    if(pixels!=480*272) $fatal(1,"pixels");
 end endtask
 initial begin
    repeat(10) @(negedge clk); rst_n=1;
    repeat(40000) @(posedge ad);
    if(dut.demo!==1) $fatal(1,"default");
    prev=dac; repeat(16000) begin
        @(posedge ad);
        if(dac<lo) lo=dac;
        if(dac>hi) hi=dac;
        if(prev<128 && dac>=128) cycles++; prev=dac;
    end
    $display("DEMOD lo=%d hi=%d cycles/8ms=%d",lo,hi,cycles);
    if(lo<13||lo>25||hi<231||hi>242||cycles!=3) $fatal(1,"demod");
    wait(dut.monitor.view_hz==375);
    frame("sim/demod.hex");
    keys=7; repeat(5) @(posedge ad); keys=15;
    if(dut.mode!==4) $fatal(1,"KEY4");
    wait(dut.monitor.measured);
    $display("ADC hz=%d",dut.monitor.hz);
    if(dut.monitor.hz!==60000) $fatal(1,"carrier");
    wait(dut.monitor.view_hz==60000);
    frame("sim/adc.hex");
    keys=7; rst_n=0; repeat(20) @(negedge clk); rst_n=1;
    repeat(10) @(posedge ad); keys=15; repeat(10) @(posedge ad);
    if(dut.demo!==0 || dut.mode!==0 || dut.adc_code!==82) $fatal(1,"external");
    $display("PASS: demo source, DEMOD, ADC, RGB, external reset");
    $finish;
 end
 initial #700000000 $fatal(1,"timeout");
endmodule

