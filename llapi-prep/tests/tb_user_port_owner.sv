`timescale 1ns/1ps
module tb_user_port_owner;
    reg clk_50m=0;
    always #10 clk_50m=~clk_50m;
    reg reset=1;
    reg [1:0] requested_mode=3;
    reg [6:0] user_in=0, llapi_out=0, snac_out=0;
    reg jaglink_tx=0;
    wire [6:0] user_out,llapi_in,snac_in;
    wire jaglink_rx,jaglink_enable,llapi_enable,snac_enable;
    wire [1:0] active_owner;
    jaguar_user_port_owner dut (.*);
    integer checks=0, from_mode,to_mode,i,seed=32'h50494e53;
    reg [1:0] previous_owner;
    task check;
        begin
            #1;
            if ((jaglink_enable && llapi_enable) || (jaglink_enable && snac_enable) ||
                (llapi_enable && snac_enable))
                $fatal(1,"More than one port owner");
            if (llapi_in !== (llapi_enable ? user_in : 7'h7f) ||
                snac_in !== (snac_enable ? user_in : 7'h7f) ||
                jaglink_rx !== (jaglink_enable ? user_in[2] : 1'b1))
                $fatal(1,"Inactive input isolation failed");
            case(active_owner)
                0: if(user_out !== {5'b11111,jaglink_tx,1'b1} || !jaglink_enable) $fatal(1,"JagLink routing");
                1: if(user_out !== llapi_out || !llapi_enable) $fatal(1,"LLAPI routing");
                2: if(user_out !== snac_out || !snac_enable) $fatal(1,"SNAC routing");
                3: if(user_out !== 7'h7f || {jaglink_enable,llapi_enable,snac_enable} !== 0) $fatal(1,"Released pins");
            endcase
            checks=checks+1;
        end
    endtask
    task tick;
        begin @(posedge clk_50m); check(); end
    endtask
    initial begin
        check(); tick(); @(negedge clk_50m); reset=0;
        for(from_mode=0;from_mode<4;from_mode=from_mode+1) begin
            for(to_mode=0;to_mode<4;to_mode=to_mode+1) begin
                @(negedge clk_50m); requested_mode=from_mode; tick(); tick();
                if(active_owner !== from_mode[1:0]) $fatal(1,"Failed to reach source owner");
                @(negedge clk_50m); requested_mode=to_mode;
                user_in=$random(seed);llapi_out=$random(seed);snac_out=$random(seed);jaglink_tx=$random(seed);
                tick();
                if(from_mode!=to_mode && from_mode!=3 && active_owner!==2'd3)
                    $fatal(1,"Missing full released period between owners");
                tick();
                if(active_owner !== to_mode[1:0]) $fatal(1,"Failed to reach destination owner");
            end
        end
        for(i=0;i<256;i=i+1) begin
            @(negedge clk_50m); previous_owner=active_owner;
            requested_mode=$random(seed); reset=(i%17==0);
            user_in=$random(seed);llapi_out=$random(seed);snac_out=$random(seed);jaglink_tx=$random(seed);
            check(); // reset must release pins without waiting for the next edge.
            tick();
            if(!reset && previous_owner!=3 && previous_owner!=requested_mode && active_owner!==2'd3)
                $fatal(1,"Rapid owner change skipped released interval");
        end
        $display("PASS user_port_owner checks=%0d transitions=16 rapid_cycles=256",checks);
        $finish;
    end
endmodule
