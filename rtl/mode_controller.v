// Mode controller: decides whether TMR should be on, from the alert messages.
//
// Safety features (all sizes are parameters; the values are decision D7):
//   Hysteresis      - it takes UP_COUNT alert messages in a row to switch
//                     protection on and DOWN_COUNT normal messages in a row to
//                     switch it off, so one odd message cannot flip the mode.
//   Minimum dwell   - after switching protection on, it stays on for at least
//                     DWELL_TICKS. (Switching ON is never delayed.)
//   Staleness watchdog - if no valid message arrives for STALE_TICKS, the
//                     controller goes to SAFE.
//   Fallback        - in SAFE, protection is forced on when FAILSAFE_PROTECT=1
//                     (decision D6); otherwise the last mode is held.
//   Illegal state   - any unknown state value leads to SAFE.
//
// "tick" is a slow strobe (for example once per millisecond) used for timing.
module mode_controller #(
    parameter [1:0] ON_LEVEL       = 2'd1,   // alert level at or above which we protect
    parameter integer UP_COUNT     = 2,
    parameter integer DOWN_COUNT   = 3,
    parameter integer RECOVER_COUNT= 3,      // fresh messages needed to leave SAFE
    parameter integer DWELL_TICKS  = 1000,
    parameter integer STALE_TICKS  = 5000,
    parameter FAILSAFE_PROTECT     = 1
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick,
    input  wire       alert_valid,   // one-cycle pulse: a checked alert message arrived
    input  wire [1:0] alert_level,   // 0 normal, 1 elevated, 2 extreme
    output reg        tmr_en,
    output reg  [1:0] state,
    output wire       stale
);
    localparam NORMAL = 2'd0, PROTECT = 2'd1, SAFE = 2'd2;

    reg [31:0] age, dwell;
    reg [7:0]  up_cnt, down_cnt, fresh_cnt;
    reg        last_high;

    wire high = (alert_level >= ON_LEVEL);
    assign stale = (age >= STALE_TICKS);

    always @(posedge clk) begin
        if (rst) begin
            state <= NORMAL; tmr_en <= 1'b0;
            age <= 0; dwell <= 0; up_cnt <= 0; down_cnt <= 0; fresh_cnt <= 0; last_high <= 1'b0;
        end else begin
            // message age and dwell timers
            if (alert_valid)                 age <= 0;
            else if (tick && !stale)         age <= age + 1;
            if (tick && dwell != 32'hFFFFFFFF) dwell <= dwell + 1;

            // count messages in a row
            if (alert_valid) begin
                last_high <= high;
                up_cnt    <= high ? ((up_cnt   != 8'hFF) ? up_cnt   + 8'd1 : up_cnt)   : 8'd0;
                down_cnt  <= high ? 8'd0 : ((down_cnt != 8'hFF) ? down_cnt + 8'd1 : down_cnt);
                fresh_cnt <= (fresh_cnt != 8'hFF) ? fresh_cnt + 8'd1 : fresh_cnt;
            end

            case (state)
                NORMAL: begin
                    tmr_en <= 1'b0;
                    if (stale) begin state <= SAFE; fresh_cnt <= 0; end
                    else if (up_cnt >= UP_COUNT) begin state <= PROTECT; tmr_en <= 1'b1; dwell <= 0; end
                end
                PROTECT: begin
                    tmr_en <= 1'b1;
                    if (stale) begin state <= SAFE; fresh_cnt <= 0; end
                    else if (down_cnt >= DOWN_COUNT && dwell >= DWELL_TICKS) begin state <= NORMAL; tmr_en <= 1'b0; end
                end
                SAFE: begin
                    if (FAILSAFE_PROTECT) tmr_en <= 1'b1;   // otherwise tmr_en keeps its last value
                    if (!stale && fresh_cnt >= RECOVER_COUNT) begin
                        if (last_high) begin state <= PROTECT; tmr_en <= 1'b1; dwell <= 0; end
                        else           begin state <= NORMAL;  tmr_en <= 1'b0; up_cnt <= 0; end
                    end
                end
                default: begin state <= SAFE; fresh_cnt <= 0; end
            endcase
        end
    end
endmodule
