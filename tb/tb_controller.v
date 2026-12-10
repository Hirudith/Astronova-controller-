// Testbench for the mode controller: hysteresis, dwell, stale alerts, fallback,
// and a deliberate fault inside one of the three controller copies.
`timescale 1ns/1ps
module tb_controller;
    reg clk = 0, rst = 1, tick = 0, alert_valid = 0;
    reg [1:0] alert_level = 0;
    always #5 clk = ~clk;
    integer tc = 0;
    always @(posedge clk) begin tc <= (tc == 9) ? 0 : tc + 1; tick <= (tc == 9); end

    wire tmr_en, stale, disagree; wire [1:0] state;
    mode_controller_tmr #(.UP_COUNT(2), .DOWN_COUNT(3), .RECOVER_COUNT(3), .DWELL_TICKS(20), .STALE_TICKS(50), .FAILSAFE_PROTECT(1))
        dut (.clk(clk), .rst(rst), .tick(tick), .alert_valid(alert_valid), .alert_level(alert_level),
             .tmr_en(tmr_en), .state(state), .stale(stale), .disagree(disagree));

    // second controller with the other fallback choice (hold last mode)
    wire tmr_hold; wire [1:0] state_hold;
    mode_controller #(.UP_COUNT(2), .DOWN_COUNT(3), .DWELL_TICKS(20), .STALE_TICKS(50), .FAILSAFE_PROTECT(0))
        dut_hold (.clk(clk), .rst(rst), .tick(tick), .alert_valid(alert_valid), .alert_level(alert_level),
                  .tmr_en(tmr_hold), .state(state_hold), .stale());

    integer errors = 0, checks = 0;
    task check(input integer got, input integer want, input [8*90:1] what);
        begin
            checks = checks + 1;
            if (got !== want) begin errors = errors + 1; $display("FAIL: %0s (got %0d, expected %0d)", what, got, want); end
            else $display("ok  : %0s", what);
        end
    endtask
    task msg(input [1:0] lvl);
        begin @(negedge clk) begin alert_level = lvl; alert_valid = 1; end @(negedge clk) alert_valid = 0; repeat (20) @(posedge clk); end
    endtask
    task ticks(input integer n); begin repeat (n * 10) @(posedge clk); end endtask

    initial begin
        repeat (3) @(posedge clk); @(negedge clk) rst = 0;
        msg(0);
        check(state, 0, "starts in NORMAL with TMR off");
        msg(2); 
        check(tmr_en, 0, "one alert message alone does not switch (hysteresis)");
        msg(0); msg(1); msg(2);
        check(tmr_en, 1, "two alert messages in a row switch protection on");
        msg(0); msg(0); msg(0);
        check(tmr_en, 1, "protection stays on until the minimum dwell time has passed");
        ticks(25); msg(0);
        check(tmr_en, 0, "after the dwell time, normal messages switch protection off");
        msg(2); msg(0); msg(2); msg(0);
        check(tmr_en, 0, "alternating messages do not cause switching");

        ticks(60);
        check(state, 2, "no messages for too long -> SAFE");
        check(tmr_en, 1, "SAFE with fail-safe fallback forces protection on");
        check(tmr_hold, 0, "SAFE with hold-last fallback keeps the previous mode");
        msg(0); msg(0);
        check(state, 2, "two fresh messages are not yet enough to leave SAFE");
        msg(0);
        check(state, 0, "three fresh normal messages return to NORMAL");
        check(tmr_en, 0, "protection off again after recovery");

        // upset inside one controller copy
        @(negedge clk) dut.copy[1].ctrl.state = 2'd1;
        @(negedge clk) dut.copy[1].ctrl.tmr_en = 1'b1;
        @(posedge clk); #1;
        check(tmr_en, 0, "a corrupted controller copy is outvoted");
        // illegal state value in a single (unprotected) controller goes to SAFE
        @(negedge clk) dut_hold.state = 2'd3;
        repeat (2) @(posedge clk); #1;
        check(state_hold, 2, "illegal state value leads to SAFE");

        if (errors == 0) $display("PASS tb_controller: %0d checks", checks);
        else             $display("FAILED tb_controller: %0d of %0d checks", errors, checks);
        $finish;
    end
endmodule
