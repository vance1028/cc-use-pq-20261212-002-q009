module course (
    input wire clk,
    input wire reset,
    input wire open,
    input wire commit,
    input wire manual,
    input wire aborted,
    input wire clean,
    input wire aligned,
    input wire balanced,
    input wire qualified,
    input wire [17:0] thrust,
    input wire [7:0] spread,
    input wire [16:0] imbalance,
    input wire [3:0] eligible,
    input wire [23:0] goal,
    input wire [7:0] limit,
    input wire [7:0] beat,
    output reg [23:0] distance,
    output wire [23:0] next_distance,
    output wire [17:0] credit,
    output wire [7:0] next_streak,
    output wire [7:0] next_best,
    output wire [7:0] next_good,
    output wire [7:0] next_best_end,
    output wire hit,
    output wire expired,
    output wire terminal,
    output wire [7:0] next_invalid,
    output wire [7:0] next_cancelled,
    output wire [7:0] next_skewed,
    output wire [7:0] next_uneven,
    output wire [31:0] next_misses,
    output wire [7:0] next_worst_skew,
    output wire [16:0] next_worst_bias,
    output wire [7:0] next_fastest,
    output wire [17:0] next_strongest,
    output wire [25:0] next_total,
    output wire [7:0] next_attempts
);
    reg [7:0] good;
    reg [7:0] streak;
    reg [7:0] best;
    reg [7:0] best_end;
    reg [7:0] invalid;
    reg [7:0] cancelled;
    reg [7:0] skewed;
    reg [7:0] uneven;
    reg [31:0] misses;
    reg [7:0] worst_skew;
    reg [16:0] worst_bias;
    reg [7:0] fastest;
    reg [17:0] strongest;
    reg [25:0] total;
    reg [7:0] attempts;
    wire played = !manual && !aborted;
    wire valid = played && clean;
    wire earns = valid && qualified;
    wire [23:0] remaining = goal - distance;
    wire [17:0] push = earns ? thrust : 0;
    assign hit = earns && {6'b0, push} >= remaining;
    assign credit = hit ? remaining[17:0] : push;
    assign next_distance = distance + {6'b0, credit};
    assign expired = !manual && !hit && beat >= limit;
    assign terminal = hit || expired || manual;

    assign next_streak = manual ? streak :
                         earns ? streak + 1'b1 : 8'd0;
    wire improves = next_streak > best;
    assign next_best = improves ? next_streak : best;
    assign next_best_end = improves ? beat : best_end;
    assign next_good = good + earns;
    assign next_attempts = attempts + !manual;
    assign next_invalid = invalid + (played && !clean);
    assign next_cancelled = cancelled + aborted;
    assign next_skewed = skewed + (valid && !aligned);
    assign next_uneven = uneven + (valid && !balanced);
    assign next_worst_skew = valid && spread > worst_skew ?
                             spread : worst_skew;
    assign next_worst_bias = valid && imbalance > worst_bias ?
                             imbalance : worst_bias;
    wire stronger = push > strongest;
    assign next_fastest = stronger ? beat : fastest;
    assign next_strongest = stronger ? push : strongest;
    assign next_total = total + {8'b0, push};

    genvar seat;
    generate
        for (seat = 0; seat < 4; seat = seat + 1) begin: tally
            assign next_misses[seat*8 +: 8] =
                misses[seat*8 +: 8] + (played && !eligible[seat]);
        end
    endgenerate

    always @(posedge clk) begin
        if (reset || open) begin
            distance <= 0;
            good <= 0;
            streak <= 0;
            best <= 0;
            best_end <= 0;
            invalid <= 0;
            cancelled <= 0;
            skewed <= 0;
            uneven <= 0;
            misses <= 0;
            worst_skew <= 0;
            worst_bias <= 0;
            fastest <= 0;
            strongest <= 0;
            total <= 0;
            attempts <= 0;
        end else if (commit) begin
            distance <= next_distance;
            good <= next_good;
            streak <= next_streak;
            best <= next_best;
            best_end <= next_best_end;
            invalid <= next_invalid;
            cancelled <= next_cancelled;
            skewed <= next_skewed;
            uneven <= next_uneven;
            misses <= next_misses;
            worst_skew <= next_worst_skew;
            worst_bias <= next_worst_bias;
            fastest <= next_fastest;
            strongest <= next_strongest;
            total <= next_total;
            attempts <= next_attempts;
        end
    end
endmodule
