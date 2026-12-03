`timescale 1ns/1ps
module tb_input_frontend;
    reg [31:0] usb_joy0, usb_joy1, external_joy0, external_joy1;
    reg [15:0] usb_analog0_l, usb_analog0_r, usb_analog1_l, usb_analog1_r;
    reg [15:0] external_analog0_l, external_analog0_r, external_analog1_l, external_analog1_r;
    reg [8:0] usb_spinner0, usb_spinner1;
    reg [1:0] external_enable, external_valid;
    reg swap_p1p2, keyboard_enable, numstick_enable, pause_both;
    reg [20:0] keyboard_joystick;
    reg [11:0] numstick_keypad;
    wire [31:0] joy0, joy1, ref_joy0, ref_joy1;
    wire [15:0] analog0_l, analog0_r, analog1_l, ref_a0l, ref_a0r, ref_a1l;
    wire [8:0] spinner0, spinner1, ref_s0, ref_s1;
    jaguar_input_frontend dut (.*);

    // A protocol is outside this test. These are complete normalized snapshots.
    wire use0 = external_enable[0] && external_valid[0];
    wire use1 = external_enable[1] && external_valid[1];
    jaguar_upstream_reference reference (
        .joystick_0(use0 ? external_joy0 : usb_joy0),
        .joystick_1(use1 ? external_joy1 : usb_joy1),
        .analog_0_l(use0 ? external_analog0_l : usb_analog0_l),
        .analog_0_r(use0 ? external_analog0_r : usb_analog0_r),
        .analog_1_l(use1 ? external_analog1_l : usb_analog1_l),
        .analog_1_r(use1 ? external_analog1_r : usb_analog1_r),
        .spinner_0(usb_spinner0), .spinner_1(usb_spinner1),
        .swap_p1p2(swap_p1p2), .keyboard_joystick_en(keyboard_enable),
        .keyboard_joystick(keyboard_joystick), .numstick_en(numstick_enable),
        .numstick_keypad(numstick_keypad), .p1p2pause_active(pause_both),
        .joy0(ref_joy0), .joy1(ref_joy1),
        .a0l(ref_a0l), .a0r(ref_a0r), .a1l(ref_a1l), .s0(ref_s0), .s1(ref_s1)
    );
    reg [3:0] col_n;
    wire [5:0] row0, row1;
    jaguar_matrix_probe matrix0 (.joy(joy0), .col_n(col_n), .row_n(row0));
    jaguar_matrix_probe matrix1 (.joy(joy1), .col_n(col_n), .row_n(row1));
    function [5:0] expected_row;
        input [31:0] joy;
        input integer column;
        begin
            case (column)
                0: expected_row = ~{joy[3], joy[2], joy[1], joy[0], joy[4], joy[8]};
                1: expected_row = ~{joy[19], joy[15], joy[12], joy[9], joy[5], 1'b0};
                2: expected_row = ~{joy[18], joy[16], joy[13], joy[10], joy[6], 1'b0};
                3: expected_row = ~{joy[20], joy[17], joy[14], joy[11], joy[7], 1'b0};
                default: expected_row = 6'h3f;
            endcase
        end
    endfunction
    integer vectors = 0, matrix_checks = 0, i, j, p, b, s, seed = 32'h4a414755;
    task check;
        begin
            #1;
            if ({joy0,joy1,analog0_l,analog0_r,analog1_l,spinner0,spinner1} !==
                {ref_joy0,ref_joy1,ref_a0l,ref_a0r,ref_a1l,ref_s0,ref_s1})
                $fatal(1,"Upstream equivalence failed at vector %0d",vectors);
            for (j=0;j<5;j=j+1) begin
                col_n = j==4 ? 4'hf : ~(4'b1 << j);
                #1;
                if (row0 !== expected_row(ref_joy0,j) || row1 !== expected_row(ref_joy1,j))
                    $fatal(1,"Jaguar matrix/keypad mismatch at vector %0d column %0d",vectors,j);
                matrix_checks=matrix_checks+2;
            end
            vectors=vectors+1;
        end
    endtask
    initial begin
        usb_joy0=0; usb_joy1=0; external_joy0=0; external_joy1=0;
        usb_analog0_l=16'h1234; usb_analog0_r=16'h5678;
        usb_analog1_l=16'h9abc; usb_analog1_r=16'hdef0;
        external_analog0_l=16'h1122; external_analog0_r=16'h3344;
        external_analog1_l=16'h5566; external_analog1_r=16'h7788;
        usb_spinner0=9'h1a5; usb_spinner1=9'h05a;
        keyboard_enable=0; keyboard_joystick=0; numstick_enable=0; numstick_keypad=0;
        pause_both=0; swap_p1p2=0; external_enable=0; external_valid=0;
        check();
        // Every bus bit, both players, both swaps, each usable source.
        for(p=0;p<2;p=p+1) for(b=0;b<32;b=b+1) for(s=0;s<2;s=s+1) begin
            usb_joy0=p==0 ? 32'b1<<b : 0; usb_joy1=p==1 ? 32'b1<<b : 0;
            external_joy0=usb_joy0; external_joy1=usb_joy1;
            swap_p1p2=s; external_enable=0; external_valid=3; check();
            usb_joy0=0; usb_joy1=0; external_enable=3; check();
            // A disconnected external port must immediately stop overriding USB.
            external_valid=0; check();
        end
        usb_joy0=0; usb_joy1=0; external_enable=0; swap_p1p2=0;
        keyboard_enable=1;
        for(b=0;b<21;b=b+1) begin keyboard_joystick=21'b1<<b; check(); end
        keyboard_joystick=0; numstick_enable=1;
        for(b=0;b<12;b=b+1) begin numstick_keypad=12'b1<<b; check(); end
        // Chords, all enable/valid combinations, mixed USB/external ports,
        // upper bits, keyboard/Numstick precedence, swaps and simultaneous pause.
        for(i=0;i<2048;i=i+1) begin
            usb_joy0=$random(seed); usb_joy1=$random(seed);
            external_joy0=$random(seed); external_joy1=$random(seed);
            usb_analog0_l=$random(seed); usb_analog0_r=$random(seed);
            usb_analog1_l=$random(seed); usb_analog1_r=$random(seed);
            external_analog0_l=$random(seed); external_analog0_r=$random(seed);
            external_analog1_l=$random(seed); external_analog1_r=$random(seed);
            usb_spinner0=$random(seed); usb_spinner1=$random(seed);
            external_enable=i[1:0]; external_valid=i[3:2];
            swap_p1p2=i[4]; keyboard_enable=i[5]; numstick_enable=i[6]; pause_both=i[7];
            keyboard_joystick=$random(seed); numstick_keypad=$random(seed);
            check();
        end
        $display("PASS input_frontend vectors=%0d matrix_checks=%0d",vectors,matrix_checks);
        $finish;
    end
endmodule
