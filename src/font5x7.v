`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// 5x7 character ROM shared by plug-in apps (same font file as oled_compositor).
// ASCII 0x20..0x5F (space, digits, upper case, punctuation). bits[4] is the left
// column. Asynchronous read: register the inputs and/or the output in the caller.
//////////////////////////////////////////////////////////////////////////////////
module font5x7 (
    input  [7:0] ch,
    input  [2:0] row,
    output [4:0] bits
);
    (* rom_style = "distributed" *) reg [4:0] rom [0:511];
    initial $readmemh("font_5x7.mem", rom);

    wire [5:0] idx = (ch >= 8'h20 && ch < 8'h60) ? (ch - 8'h20) : 6'd0;
    assign bits = rom[{idx, row}];
endmodule
