// Bitwise 2-out-of-3 majority voter.
// If one of the three inputs is wrong, the other two outvote it.
module majority_voter #(parameter W = 1) (
    input  wire [W-1:0] a, b, c,
    output wire [W-1:0] y,
    output wire         mismatch   // 1 when the three inputs are not all equal
);
    assign y = (a & b) | (a & c) | (b & c);
    assign mismatch = (a != b) | (a != c);
endmodule
