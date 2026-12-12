// Local feedback is synchronous with the completed beat. A slow external
// display cannot extend the period for which a seat is asked to correct.
module coach (
    input wire clk,
    input wire reset,
    input wire open,
    input wire drum,
    input wire taking,
    input wire [3:0] wet,
    input wire [3:0] present,
    input wire commit,
    input wire [3:0] cue,
    input wire [3:0] eligible,
    input wire [3:0] early,
    input wire [3:0] late,
    input wire port_heavy,
    input wire hit,
    input wire expired,
    input wire manual,
    input wire [7:0] streak,
    input wire [7:0] prior_best,
    input wire tick,
    output reg [3:0] ease,
    output reg [3:0] press,
    output reg [3:0] check_seat,
    output reg [3:0] move_earlier,
    output reg [3:0] move_later,
    output reg [3:0] contact,
    output reg [3:0] cue_latched,
    output reg [1:0] finish_light,
    output reg best_light,
    output reg [3:0] ticks_left,
    output wire active
);
    localparam PORT = 4'b0101;
    localparam STARBOARD = 4'b1010;
    localparam PORT_HIGH = 1;
    localparam STARBOARD_HIGH = 2;
    localparam PHASE = 3;
    localparam MIXED = 4;
    localparam INCOMPLETE = 5;

    wire steering = cue == PORT_HIGH || cue == STARBOARD_HIGH || cue == MIXED;
    wire timing = cue == PHASE || cue == MIXED;
    wire [3:0] heavy = port_heavy ? PORT : STARBOARD;
    wire [3:0] light = port_heavy ? STARBOARD : PORT;
    wire last_tick = tick && ticks_left == 1;
    assign active = ticks_left != 0;

    always @(posedge clk) begin
        if (reset || open) begin
            finish_light <= 0;
        end else if (commit) begin
            if (hit)
                finish_light <= 1;
            else if (expired)
                finish_light <= 2;
            else if (manual)
                finish_light <= 3;
        end
    end

    always @(posedge clk) begin
        if (reset || open || drum || commit) begin
            contact <= 0;
        end else if (taking) begin
            contact <= wet & present;
        end
    end

    always @(posedge clk) begin
        if (reset || open || drum) begin
            ticks_left <= 0;
            cue_latched <= 0;
            best_light <= 0;
            ease <= 0;
            press <= 0;
            check_seat <= 0;
            move_earlier <= 0;
            move_later <= 0;
        end else if (commit) begin
            cue_latched <= cue;
            ticks_left <= manual ? 4'd0 : 4'd8;
            ease <= steering ? heavy : 4'b0;
            press <= steering ? light : 4'b0;
            check_seat <= cue == INCOMPLETE ? ~eligible : 4'b0;
            move_earlier <= timing ? late : 4'b0;
            move_later <= timing ? early : 4'b0;
            best_light <= !manual && streak > prior_best;
        end else if (last_tick) begin
            ticks_left <= 0;
            best_light <= 0;
            ease <= 0;
            press <= 0;
            check_seat <= 0;
            move_earlier <= 0;
            move_later <= 0;
        end else if (tick && active) begin
            ticks_left <= ticks_left - 1'b1;
        end
    end
endmodule
