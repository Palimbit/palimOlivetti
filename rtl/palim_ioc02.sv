// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Olivetti IOC02, the I/O control part of the PCS 286 and PCS 386SX boards
// (44-pin PLCC). No data sheet of the part is known: the registers below are
// what the BIOS code of both boards does with them (docs/ioc02.md); what it
// does not settle takes the smallest reading.
//
// Registers (I/O ports as the boards place them):
// - 68h, control: 8 bits, read back as written. Bits 4-3 = 11 open the data
//   latch for writes. Bits 2-0 are settings of the board's own devices
//   (fixed disk, parallel port address, serial port address); bits 7-5 are
//   stored. What the bits drive is outside this part's known function: they
//   are output as they are.
// - 6Ah, data: one 8-bit latch. A write is taken only while control bits
//   4-3 are 11. A read returns the latch with bit 5 inverted, whatever the
//   control register holds.
// - 6Ch: an 8-bit latch, write only; a read of 6Ch is not answered.
// - Other addresses of the select (odd ones and 6Eh) are not answered.
// - Reset clears the three registers.
//
// cs:     the board's select of the part (an I/O cycle to 068h-06Fh, no
//         DMA cycle).
// a:      address bits 2-0 of the cycle.
// ior:    read strobe; the part drives d_out while d_oe is high.
// iow:    write strobe; each clock with iow high and a decoded address
//         writes d_in into the register.
// claim:  the part answers this cycle (a decoded read or write).
// Everything runs from clk; the inputs must be synchronous to it.
module palim_ioc02 (
    input  logic       clk,
    input  logic       reset,
    input  logic       cs,
    input  logic [2:0] a,
    input  logic       ior,
    input  logic       iow,
    input  logic [7:0] d_in,
    output logic [7:0] d_out,
    output logic       d_oe,
    output logic       claim,
    output logic [7:0] control,
    output logic [7:0] data,
    output logic [7:0] reg_6c
);
    wire sel_control = cs && a == 3'd0;
    wire sel_data    = cs && a == 3'd2;
    wire sel_6c      = cs && a == 3'd4;
    wire data_open   = control[4:3] == 2'b11;

    assign d_oe  = ior && (sel_control || sel_data);
    assign d_out = sel_control ? control : data ^ 8'h20;
    assign claim = d_oe || (iow && (sel_control || sel_data || sel_6c));

    always_ff @(posedge clk) begin
        if (reset) begin
            control <= 8'h00;
            data    <= 8'h00;
            reg_6c  <= 8'h00;
        end else if (iow) begin
            if (sel_control) control <= d_in;
            if (sel_data && data_open) data <= d_in;
            if (sel_6c) reg_6c <= d_in;
        end
    end
endmodule
