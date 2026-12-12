// Drawer for a 16 x 8 training panel. The ten-bit fractional distance
// is computed off the scan path. A completed view replaces the visible
// one between frames, never between rows.
module panel (
    input wire clk,
    input wire reset,
    input wire open,
    input wire [15:0] new_run,
    input wire commit,
    input wire [255:0] record,
    input wire [23:0] target,
    input wire scan_tick,
    output reg [2:0] row,
    output reg [15:0] columns,
    output reg [23:0] visible_key,
    output reg [9:0] progress,
    output reg visible,
    output wire frame_start,
    output reg [15:0] skipped
);
    reg [255:0] working;
    reg [24:0] remainder;
    reg [23:0] divisor;
    reg [9:0] quotient;
    reg [3:0] pending_bits;
    reg [255:0] queued;
    reg [23:0] queued_target;
    reg queued_valid;
    reg [255:0] prepared;
    reg [9:0] prepared_progress;
    reg prepared_valid;
    reg [255:0] display;
    wire busy = pending_bits != 0;
    wire done = pending_bits == 1;
    wire boundary = scan_tick && row == 7;
    wire latch = boundary && prepared_valid && !open;
    wire [24:0] doubled = remainder << 1;
    wire unit = doubled >= {1'b0, divisor};
    wire [24:0] reduced = unit ? doubled - {1'b0, divisor} : doubled;
    wire [9:0] next_quotient = {quotient[8:0], unit};
    wire full_scale = working[55:32] >= divisor;
    wire [9:0] ready_progress = full_scale ? 10'h3ff : next_quotient;
    wire drop_waiting = busy && commit && queued_valid;
    wire drop_prepared = done && prepared_valid && !latch;
    wire [16:0] skip_sum = {1'b0, skipped} + drop_waiting + drop_prepared;
    assign frame_start = visible && row == 0;

    // An OPEN is a blank training view for the next scan. The current
    // fully visible frame may still finish on the old run.
    always @(posedge clk) begin
        if (reset || open) begin
            working <= 0;
            divisor <= 0;
            pending_bits <= 0;
            remainder <= 0;
            quotient <= 0;
            queued_valid <= 0;
            queued <= 0;
            queued_target <= 0;
        end else if (busy) begin
            quotient <= next_quotient;
            remainder <= reduced;
            pending_bits <= pending_bits - 1'b1;
            if (commit) begin
                queued_valid <= 1;
                queued <= record;
                queued_target <= target;
            end
        end else if (queued_valid) begin
            working <= queued;
            remainder <= {1'b0, queued[55:32]};
            divisor <= queued_target;
            pending_bits <= 10;
            quotient <= 0;
            queued_valid <= commit;
            if (commit) begin
                queued <= record;
                queued_target <= target;
            end
        end else if (commit) begin
            working <= record;
            remainder <= {1'b0, record[55:32]};
            divisor <= target;
            pending_bits <= 10;
            quotient <= 0;
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            prepared <= 0;
            prepared_progress <= 0;
            prepared_valid <= 0;
            skipped <= 0;
        end else if (open) begin
            prepared <= {240'd0, new_run};
            prepared_progress <= 0;
            prepared_valid <= 1;
            skipped <= 0;
        end else begin
            if (done) begin
                prepared <= working;
                prepared_progress <= ready_progress;
                prepared_valid <= 1;
            end else if (latch) begin
                prepared_valid <= 0;
            end
            if (drop_prepared || drop_waiting)
                skipped <= skip_sum[16] ? 16'hffff : skip_sum[15:0];
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            display <= 0;
            row <= 0;
            visible <= 0;
            visible_key <= 0;
            progress <= 0;
        end else begin
            if (scan_tick)
                row <= row + 1'b1;
            if (latch) begin
                display <= prepared;
                visible <= 1;
                visible_key <= prepared[23:0];
                progress <= prepared_progress;
            end
        end
    end

    function [15:0] bar;
        input [4:0] length;
        integer n;
        begin
            bar = 0;
            for (n = 0; n < 16; n = n + 1)
                bar[n] = n < length;
        end
    endfunction

    function [15:0] seat_line;
        input [1:0] seat;
        input [255:0] view;
        reg [7:0] reason;
        reg [7:0] time_at_peak;
        reg [3:0] lit;
        reg [3:0] leader;
        reg [3:0] lag;
        begin
            reason = view[195 + 8*seat +: 8];
            time_at_peak = view[163 + 8*seat +: 8];
            lit = view[251:248];
            leader = view[158:155];
            lag = view[162:159];
            seat_line = 0;
            if (view[23:16] != 0 && !view[29]) begin
                seat_line[15] = lit[seat];
                seat_line[14] = leader[seat];
                seat_line[13] = lag[seat];
                seat_line[12] = view[28];
                if (lit[seat])
                    seat_line[7:0] = time_at_peak;
                else
                    seat_line[7:0] = reason;
            end
        end
    endfunction

    wire [4:0] completed = display[31] ? 5'd16 : {1'b0,progress[9:6]};
    wire [4:0] chain = display[87:80] > 16 ? 5'd16 : display[84:80];
    wire [4:0] record_chain = display[95:88] > 16 ? 5'd16 : display[92:88];
    always @* begin
        columns = 0;
        if (visible) begin
            case (row)
                0: columns = bar(completed);
                1: columns = bar(chain);
                2: columns = bar(record_chain);
                3: columns = seat_line(0, display);
                4: columns = seat_line(1, display);
                5: columns = seat_line(2, display);
                6: columns = seat_line(3, display);
                7: columns = {
                    display[79],
                    display[78],
                    display[77:74],
                    2'b0,
                    display[31:24]
                };
            endcase
        end
    end
endmodule
