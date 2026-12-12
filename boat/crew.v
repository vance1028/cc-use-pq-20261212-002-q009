// Seat order: port bow, starboard bow, port stern, starboard stern.
module crew (
    input wire [3:0] eligible,
    input wire [31:0] peaks,
    input wire [63:0] areas,
    input wire [7:0] skew_limit,
    input wire [15:0] balance_limit,
    input wire aborted,
    input wire manual,
    output wire [16:0] port,
    output wire [16:0] starboard,
    output wire [16:0] difference,
    output wire [7:0] spread,
    output wire [3:0] leaders,
    output wire [3:0] laggards,
    output wire port_heavy,
    output wire clean,
    output wire aligned,
    output wire balanced,
    output wire qualified,
    output wire [17:0] thrust,
    output reg [3:0] cue
);
    wire [7:0] a = peaks[7:0];
    wire [7:0] b = peaks[15:8];
    wire [7:0] c = peaks[23:16];
    wire [7:0] d = peaks[31:24];
    wire [7:0] bow_min = a < b ? a : b;
    wire [7:0] stern_min = c < d ? c : d;
    wire [7:0] bow_max = a > b ? a : b;
    wire [7:0] stern_max = c > d ? c : d;
    wire [7:0] early = bow_min < stern_min ? bow_min : stern_min;
    wire [7:0] late = bow_max > stern_max ? bow_max : stern_max;
    assign clean = &eligible && !aborted && !manual;
    assign spread = clean ? late - early : 8'hff;
    assign leaders = clean ? {
        d == early, c == early, b == early, a == early
    } : 4'b0;
    assign laggards = clean ? {
        d == late, c == late, b == late, a == late
    } : 4'b0;
    assign port = {1'b0, areas[15:0]} + {1'b0, areas[47:32]};
    assign starboard = {1'b0, areas[31:16]} + {1'b0, areas[63:48]};
    assign port_heavy = port > starboard;
    assign difference = port_heavy ? port - starboard : starboard - port;
    assign aligned = clean && spread <= skew_limit;
    assign balanced = clean && difference <= {1'b0, balance_limit};
    assign qualified = aligned && balanced;
    wire [16:0] usable = port_heavy ? starboard : port;
    assign thrust = qualified ? {usable, 1'b0} : 18'b0;

    // A coach gets one primary cue. The flags keep all applicable causes.
    always @* begin
        if (manual)
            cue = 4'd7;
        else if (aborted)
            cue = 4'd6;
        else if (!clean)
            cue = 4'd5;
        else if (!aligned && !balanced)
            cue = 4'd4;
        else if (!aligned)
            cue = 4'd3;
        else if (!balanced)
            cue = port_heavy ? 4'd1 : 4'd2;
        else
            cue = 4'd0;
    end
endmodule
