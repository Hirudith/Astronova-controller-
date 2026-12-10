// The mode controller, protected by permanent TMR: three copies and a voter.
// If an upset corrupts one copy, the other two outvote it.
// "disagree" tells the outside world that the copies differ (log it).
// Limits to state honestly: the three copies share clock, reset and inputs,
// and the output voter is a single point. The controller is protected, not immune.
module mode_controller_tmr #(
    parameter [1:0] ON_LEVEL = 2'd1,
    parameter integer UP_COUNT = 2, DOWN_COUNT = 3, RECOVER_COUNT = 3,
    parameter integer DWELL_TICKS = 1000, STALE_TICKS = 5000,
    parameter FAILSAFE_PROTECT = 1
) (
    input  wire       clk, rst, tick, alert_valid,
    input  wire [1:0] alert_level,
    output wire       tmr_en,
    output wire [1:0] state,
    output wire       stale,
    output wire       disagree
);
    wire [3:0] o0, o1, o2;
    genvar i;
    generate for (i = 0; i < 3; i = i + 1) begin : copy
        wire t; wire [1:0] s; wire st;
        (* DONT_TOUCH = "true" *) mode_controller #(
            .ON_LEVEL(ON_LEVEL), .UP_COUNT(UP_COUNT), .DOWN_COUNT(DOWN_COUNT), .RECOVER_COUNT(RECOVER_COUNT),
            .DWELL_TICKS(DWELL_TICKS), .STALE_TICKS(STALE_TICKS), .FAILSAFE_PROTECT(FAILSAFE_PROTECT)
        ) ctrl (.clk(clk), .rst(rst), .tick(tick), .alert_valid(alert_valid), .alert_level(alert_level),
                .tmr_en(t), .state(s), .stale(st));
    end endgenerate
    assign o0 = {copy[0].st, copy[0].s, copy[0].t};
    assign o1 = {copy[1].st, copy[1].s, copy[1].t};
    assign o2 = {copy[2].st, copy[2].s, copy[2].t};
    majority_voter #(.W(4)) vote (.a(o0), .b(o1), .c(o2), .y({stale, state, tmr_en}), .mismatch(disagree));
endmodule
