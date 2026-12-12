// Classify recurring corrections over the last eight attempts of one run.
// A missed sample does not count as evidence of a timing error.
module debrief (
    input wire clk,
    input wire reset,
    input wire open,
    input wire commit,
    input wire manual,
    input wire aborted,
    input wire clean,
    input wire aligned,
    input wire balanced,
    input wire [3:0] eligible,
    input wire [3:0] leaders,
    input wire [3:0] laggards,
    input wire port_heavy,
    output wire [15:0] seat_errors,
    output wire [15:0] early_count,
    output wire [15:0] late_count,
    output wire [15:0] ease_count,
    output wire [15:0] corrections,
    output reg [3:0] observed
);
    function [3:0] count;
        input [7:0] mask;
        integer k;
        begin
            count = 0;
            for (k = 0; k < 8; k = k + 1)
                count = count + mask[k];
        end
    endfunction

    wire update = commit && !manual && !aborted;
    wire [3:0] heavy = port_heavy ? 4'b0101 : 4'b1010;
    always @(posedge clk) begin
        if (reset || open)
            observed <= 0;
        else if (update && observed < 8)
            observed <= observed + 1'b1;
    end

    genvar seat;
    generate
        for (seat = 0; seat < 4; seat = seat + 1) begin: trend
            reg [7:0] errors;
            reg [7:0] early;
            reg [7:0] late;
            reg [7:0] overloaded;
            wire leads = clean && !aligned && leaders[seat];
            wire trails = clean && !aligned && laggards[seat];
            wire heavy_side = clean && !balanced && heavy[seat];
            always @(posedge clk) begin
                if (reset || open) begin
                    errors <= 0;
                    early <= 0;
                    late <= 0;
                    overloaded <= 0;
                end else if (update) begin
                    errors <= {errors[6:0], !eligible[seat]};
                    early <= {early[6:0], leads};
                    late <= {late[6:0], trails};
                    overloaded <= {overloaded[6:0], heavy_side};
                end
            end

            wire [3:0] bad = count(errors);
            wire [3:0] quick = count(early);
            wire [3:0] slow = count(late);
            wire [3:0] forceful = count(overloaded);
            assign seat_errors[seat*4 +: 4] = bad;
            assign early_count[seat*4 +: 4] = quick;
            assign late_count[seat*4 +: 4] = slow;
            assign ease_count[seat*4 +: 4] = forceful;
            // Repeated invalid strokes take precedence over coaching.
            // Opposite timing errors cancel advice, not the raw counts.
            assign corrections[seat*4 +: 4] =
                bad >= 3 ? 4'b1000 :
                {1'b0, forceful >= 3, slow >= 3 && slow > quick,
                 quick >= 3 && quick > slow};
        end
    endgenerate
endmodule
