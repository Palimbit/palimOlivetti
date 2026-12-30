// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Directed bench of palim_ioc02: the IOC02 sequences of BIOS REL-1.42
// (PCS 286) and REL-1.14 (PCS 386SX), run against the part the way the BIOS
// runs them, with the BIOS decisions checked; then the register rules on
// every control value, the decode of 060h-06Fh and 065h, and reset.
// F000 offsets of each BIOS are given at each sequence (docs/ioc02.md).
// With +define+REFERENCE the bench also runs random accesses on palim_ioc02
// and on a reference module of the same behaviour (pcs386sx_ioc02, access/
// done bus) side by side and compares every read and every register.
module ioc02_tb;
    logic clk = 0;
    always #5 clk = !clk;
    logic reset = 1;
    logic cs = 0, ior = 0, iow = 0;
    logic [2:0] a = 0;
    logic [7:0] d_in = 0;
    wire [7:0] d_out, control, data, reg_6c;
    wire d_oe, claim;

    palim_ioc02 dut (.clk(clk), .reset(reset), .cs(cs), .a(a), .ior(ior), .iow(iow), .d_in(d_in),
                     .d_out(d_out), .d_oe(d_oe), .claim(claim), .control(control), .data(data), .reg_6c(reg_6c));

    integer checks = 0, errors = 0;
    task automatic check(input bit ok, input string what);
        checks++;
        if (!ok) begin
            errors++;
            $display("FAIL %s", what);
        end
    endtask

    // The board decode used here: the part is selected for 068h-06Fh.
    function automatic logic board_cs(input logic [15:0] port);
        return port[15:3] == 13'h000d;
    endfunction

    logic last_claim;
    task automatic wr(input logic [15:0] port, input logic [7:0] v);
        @(negedge clk);
        cs = board_cs(port); a = port[2:0]; d_in = v; iow = 1;
        #1 last_claim = claim;
        @(negedge clk);
        iow = 0; cs = 0;
    endtask

    // A read the part does not answer returns FFh (the floating bus).
    task automatic rd(input logic [15:0] port, output logic [7:0] v);
        @(negedge clk);
        cs = board_cs(port); a = port[2:0]; ior = 1;
        #1 begin
            v = d_oe ? d_out : 8'hff;
            last_claim = claim;
        end
        @(negedge clk);
        ior = 0; cs = 0;
    endtask

    // Port 61h is the board's, not the part's: the BIOS reads it, writes 65h
    // and restores it. Only the 65h write reaches this bench.
    task automatic write_65h(input logic [7:0] v);
        logic [7:0] c, d, x;
        c = control; d = data; x = reg_6c;
        wr(16'h0065, v);
        check(!last_claim && control == c && data == d && reg_6c == x, $sformatf("65h <- %02Xh not taken", v));
    endtask

    // BIOS 1.42 F000:80DC-8127 and BIOS 1.14 F000:045F-04CC (cold start):
    // 68h <- 1Eh; 6Ah <- A0h; 65h <- A0h; 6Ah <- A0h, or A2h when 378h does
    // not read back; 65h <- the same; 68h <- 22h.
    task automatic cold_start(input bit lpt_answers);
        logic [7:0] v;
        wr(16'h0068, 8'h1e);
        wr(16'h006a, 8'ha0);
        write_65h(8'ha0);
        v = lpt_answers ? 8'ha0 : 8'ha2;
        wr(16'h006a, v);
        write_65h(v);
        wr(16'h0068, 8'h22);
        check(control == 8'h22 && data == v, $sformatf("cold start leaves 68h 22h and the latch %02Xh", v));
    endtask

    // BIOS 1.42 F000:3C14-3CAD / BIOS 1.14 F000:0A47-0B07, the POST test of
    // the part. Returns AH (0 pass, 1 control, 2 data, 3 closed latch taken)
    // and whether 1.42 takes its IOC02 path (6Ah bit 2 clear at 3C14).
    task automatic post_test(output logic [7:0] ah, output bit ioc_path);
        logic [7:0] v, bl, bh;
        rd(16'h006a, v);
        ioc_path = !v[2];
        ah = 8'hff;
        if (ioc_path) begin
            rd(16'h0068, bl);
            wr(16'h0068, 8'h1e);
            rd(16'h006a, v); bh = v ^ 8'h20;
            wr(16'h0068, 8'h55); rd(16'h0068, v);
            if ((v & 8'h1f) != 8'h15) ah = 1;
            else begin
                wr(16'h0068, 8'haa); rd(16'h0068, v);
                if ((v & 8'h1f) != 8'h0a) ah = 1;
            end
            if (ah == 8'hff) begin
                wr(16'h0068, 8'h18);
                wr(16'h006a, 8'h55); rd(16'h006a, v);
                if (((v ^ 8'h20) & 8'h3f) != 8'h15) ah = 2;
                else begin
                    wr(16'h006a, 8'haa); rd(16'h006a, v);
                    if (((v ^ 8'h20) & 8'h3f) != 8'h2a) ah = 2;
                end
            end
            if (ah == 8'hff) begin
                wr(16'h0068, 8'h00);
                wr(16'h006a, 8'h55); rd(16'h006a, v);
                ah = ((v ^ 8'h20) & 8'h3f) == 8'h15 ? 8'd3 : 8'd0;
            end
            wr(16'h0068, 8'h1e);
            wr(16'h006a, bh);
            wr(16'h0068, bl);
            check(control == bl && data == bh, "POST test restores 68h and the latch");
        end
    endtask

    // BIOS 1.42 F000:3CCA-3CED / BIOS 1.14 F000:0B35-0B5B: before the device
    // probes, 68h <- 1Eh; 6Ah <- 00h; 68h <- 06h (1.42 only when 6Ah bit 2
    // reads clear).
    task automatic probe_init(output bit ioc_path);
        logic [7:0] v;
        rd(16'h006a, v);
        ioc_path = !v[2];
        if (ioc_path) begin
            wr(16'h0068, 8'h1e);
            wr(16'h006a, 8'h00);
            wr(16'h0068, 8'h06);
        end
    endtask

    // BIOS 1.42 F000:3D17-3D42 / BIOS 1.14 F000:0B5C-0B91: DL <- 68h;
    // 68h <- 1Eh; DH <- 6Ah XOR 20h; DX <- (DX OR BX) AND CX; 6Ah <- DH;
    // 68h <- DL.
    task automatic probe_update(input logic [15:0] bx, input logic [15:0] cx);
        logic [7:0] v;
        logic [15:0] dx;
        rd(16'h0068, dx[7:0]);
        wr(16'h0068, 8'h1e);
        rd(16'h006a, v); dx[15:8] = v ^ 8'h20;
        dx = (dx | bx) & cx;
        wr(16'h006a, dx[15:8]);
        wr(16'h0068, dx[7:0]);
    endtask

    // BIOS 1.14 F000:0965-0995, end of POST: 68h <- 68h OR 18h; 6Ch <- 3Ch;
    // 6Ah <- (6Ah OR 04h) XOR 20h; 68h <- 68h AND E7h.
    task automatic end_of_post_114();
        logic [7:0] v;
        rd(16'h0068, v); wr(16'h0068, v | 8'h18);
        wr(16'h006c, 8'h3c);
        rd(16'h006a, v); wr(16'h006a, (v | 8'h04) ^ 8'h20);
        rd(16'h0068, v); wr(16'h0068, v & 8'he7);
    endtask

    // The probe outcomes of both BIOSes (1.42 F000:3D73-3EA6, called from
    // 5013-5023, 51E8, 527F; 1.14 F000:0B92-0C9D): BX and CX given to the
    // update routine when no device answers at the address.
    localparam logic [15:0] HDC_BX = 16'h0100, HDC_CX = 16'hfffe;    // 1F7h busy
    localparam logic [15:0] FDC_BX = 16'h0800, FDC_CX = 16'hffff;    // 3F4h
    localparam logic [15:0] LPT1_BX = 16'h2202, LPT1_CX = 16'hffff;  // 378h silent
    localparam logic [15:0] LPT2_BX = 16'h2200, LPT2_CX = 16'hfffd;  // 278h silent
    localparam logic [15:0] COM1_BX = 16'h1004, COM1_CX = 16'hffff;  // 3FAh
    localparam logic [15:0] COM2_BX = 16'h1000, COM2_CX = 16'hfffb;  // 2FAh

    task automatic do_reset();
        @(negedge clk); reset = 1;
        @(negedge clk); reset = 0;
    endtask

    // A machine's boot as both BIOSes run it. which: bit 0 = 378h answers,
    // bit 1 = 278h answers, bit 2 = 3F8h answers, bit 3 = 2F8h answers,
    // bit 4 = fixed disk answers, bit 5 = floppy controller answers.
    task automatic boot(input string bios, input logic [5:0] which, input bit cold);
        logic [7:0] ah, c, d;
        bit path;
        if (cold) cold_start(which[0]);
        post_test(ah, path);
        check(path, {bios, ": 6Ah bit 2 reads clear, the IOC02 path"});
        check(ah == 0, $sformatf("%s: POST test passes (AH %0d)", bios, ah));
        probe_init(path);
        check(path && control == 8'h06 && data == 8'h00, {bios, ": probe start 68h 06h, latch 00h"});
        c = 8'h06; d = 8'h00;
        if (!which[0]) begin
            probe_update(LPT1_BX, LPT1_CX); c = (c | 8'h02); d = d | 8'h22;
        end else if (!which[1]) begin
            probe_update(LPT2_BX, LPT2_CX); c = c & 8'hfd; d = d | 8'h22;
        end
        if (!which[2]) begin
            probe_update(COM1_BX, COM1_CX); c = c | 8'h04; d = d | 8'h10;
        end else if (!which[3]) begin
            probe_update(COM2_BX, COM2_CX); c = c & 8'hfb; d = d | 8'h10;
        end
        if (!which[4]) begin
            probe_update(HDC_BX, HDC_CX); c = c & 8'hfe; d = d | 8'h01;
        end
        if (!which[5]) begin
            probe_update(FDC_BX, FDC_CX); d = d | 8'h08;
        end
        check(control == c && data == d,
              $sformatf("%s probes %b: 68h %02Xh (want %02Xh), latch %02Xh (want %02Xh)", bios, which, control, c, data, d));
        if (bios == "1.14") begin
            end_of_post_114();
            check(control == c && data == (d | 8'h04) && reg_6c == 8'h3c,
                  $sformatf("1.14 %b end of POST with 68h %02Xh: latch %02Xh (want %02Xh), 6Ch 3Ch", which, c | 8'h18, data, d | 8'h04));
        end
    endtask

    logic [7:0] v, w;
    logic r, wq;
    integer i, k;
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;

        // Reset: the registers clear; 6Ah reads 20h (bit 2 clear).
        check(control == 0 && data == 0 && reg_6c == 0, "reset clears the registers");
        rd(16'h0068, v); check(v == 8'h00 && last_claim, "68h reads 00h after reset");
        rd(16'h006a, v); check(v == 8'h20 && last_claim, "6Ah reads 20h after reset");

        // Both BIOSes, cold and warm, over every probe outcome.
        for (k = 0; k < 64; k++) begin
            do_reset(); boot("1.42", k[5:0], 1);
            boot("1.42", k[5:0], 0);
            do_reset(); boot("1.14", k[5:0], 1);
        end

        // Control: every value reads back; the latch is written only with
        // bits 4-3 = 11 and reads (bit 5 inverted) under every value.
        do_reset();
        for (i = 0; i < 256; i++) begin
            wr(16'h0068, 8'h18); wr(16'h006a, 8'h5a);
            wr(16'h0068, i[7:0]); rd(16'h0068, v);
            check(v == i[7:0], $sformatf("68h reads back %02Xh", i[7:0]));
            rd(16'h006a, v);
            check(v == (8'h5a ^ 8'h20), $sformatf("6Ah reads the latch with 68h %02Xh", i[7:0]));
            wr(16'h006a, ~i[7:0]);
            w = i[4:3] == 2'b11 ? ~i[7:0] : 8'h5a;
            check(data == w, $sformatf("6Ah write with 68h %02Xh %s", i[7:0], i[4:3] == 2'b11 ? "taken" : "refused"));
            rd(16'h006a, v);
            check(v == (w ^ 8'h20), $sformatf("6Ah read after the write with 68h %02Xh", i[7:0]));
        end

        // One latch: written with 68h = 18h, read with every value.
        wr(16'h0068, 8'h18); wr(16'h006a, 8'hc3);
        for (i = 0; i < 256; i++) begin
            wr(16'h0068, i[7:0]); rd(16'h006a, v);
            check(v == 8'he3, $sformatf("the latch written with 18h reads with 68h %02Xh", i[7:0]));
        end

        // 6Ch: taken whatever 68h holds, never read.
        wr(16'h0068, 8'h00); wr(16'h006c, 8'ha5);
        check(reg_6c == 8'ha5 && last_claim, "6Ch taken with 68h 00h");
        wr(16'h0068, 8'h1e); wr(16'h006c, 8'h3c);
        check(reg_6c == 8'h3c && last_claim, "6Ch taken with 68h 1Eh");
        rd(16'h006c, v); check(v == 8'hff && !last_claim, "6Ch read not answered");

        // Decode inside 060h-06Fh: only 68h, 6Ah (read and write) and 6Ch
        // (write) are answered; 065h is outside the select.
        for (i = 16'h60; i < 16'h70; i++) begin
            r = i == 16'h68 || i == 16'h6a;
            wq = r || i == 16'h6c;
            wr(16'h0068, 8'h18); wr(16'h006a, 8'h00); wr(16'h006c, 8'h00); wr(16'h0068, 8'h18);
            rd(i[15:0], v);
            check(last_claim == r && (r || v == 8'hff), $sformatf("read of %03Xh %s", i[11:0], r ? "answered" : "not answered"));
            wr(i[15:0], 8'h7e);
            check(last_claim == wq, $sformatf("write of %03Xh %s", i[11:0], wq ? "answered" : "not answered"));
            check(control == (i == 16'h68 ? 8'h7e : 8'h18) && data == (i == 16'h6a ? 8'h7e : 8'h00)
                  && reg_6c == (i == 16'h6c ? 8'h7e : 8'h00), $sformatf("write of %03Xh reaches only its register", i[11:0]));
        end
        write_65h(8'h04);
        @(negedge clk); cs = 0; a = 0; iow = 1; d_in = 8'h99;
        @(negedge clk); iow = 0;
        check(control == 8'h18, "no write without cs");

        // Reset in use.
        wr(16'h0068, 8'hff); wr(16'h006a, 8'hff); wr(16'h006c, 8'hff);
        do_reset();
        check(control == 0 && data == 0 && reg_6c == 0, "reset clears the registers in use");

`ifdef REFERENCE
        reference_lockstep();
`endif
        if (errors == 0) $display("PASS ioc02: %0d control checks", checks);
        else $display("FAIL ioc02: %0d of %0d checks", errors, checks);
        $finish;
    end

`ifdef REFERENCE
    // The reference: one access pulse, answered with done one clock later.
    logic r_access = 0, r_writing = 0;
    logic [15:0] r_port = 0;
    logic [7:0] r_wdata = 0;
    wire r_done, r_selected;
    wire [7:0] r_rdata, r_control, r_data, r_6c;
    pcs386sx_ioc02 reference (.clk(clk), .reset(reset), .access(r_access), .writing(r_writing), .port(r_port),
                              .wdata(r_wdata), .done(r_done), .rdata(r_rdata), .selected(r_selected),
                              .control(r_control), .data(r_data), .port6c(r_6c));
    task automatic reference_lockstep();
        logic [15:0] port;
        logic [7:0] value, mine;
        bit write;
        integer n, rand_seed;
        rand_seed = 20261220;
        for (n = 0; n < 200000; n++) begin
            case ($unsigned($random(rand_seed)) % 10)
                0: port = 16'h0060; 1: port = 16'h0064; 2: port = 16'h0065; 3: port = 16'h0068;
                4: port = 16'h0069; 5: port = 16'h006a; 6: port = 16'h006b; 7: port = 16'h006c;
                8: port = 16'h006e; default: port = 16'h006f;
            endcase
            if ($unsigned($random(rand_seed)) % 3 == 0) port = 16'h0068;
            write = $random(rand_seed);
            value = $random(rand_seed);
            if (value[0] && port == 16'h0068) value[4:3] = 2'b11;
            @(negedge clk);
            r_access = 1; r_writing = write; r_port = port; r_wdata = value;
            cs = board_cs(port); a = port[2:0]; d_in = value; iow = write; ior = !write;
            #1 begin
                mine = d_oe ? d_out : 8'hff;
                check(claim == r_selected, $sformatf("lockstep %0d: claim of %03Xh", n, port));
            end
            @(negedge clk);
            r_access = 0; cs = 0; iow = 0; ior = 0;
            if (!write) check(!r_selected || r_rdata == mine, $sformatf("lockstep %0d: read of %03Xh", n, port));
            check(control == r_control && data == r_data && reg_6c == r_6c, $sformatf("lockstep %0d: registers", n));
            if (n % 50000 == 49999) do_reset();
        end
    endtask
`endif
endmodule
